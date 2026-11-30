import Foundation

// MARK: - Tu plata «ahora mismo»: la tarjeta (deuda, cupo, corte) y tus cajitas de ahorro
//
// Se guarda en `dinero.json` (privado, fuera de git) SOLO cuando confirmas una tarjeta de Jarvis con lo que leyó de tus capturas.
// Las cajitas son ahorro: NO cuentan como gasto. Pagar la tarjeta tampoco: las compras ya contaron cuando las hiciste.

/// «Mi tarjeta corta el 28 de cada mes; avísame 2 días antes». Se repite todos los meses.
public struct CorteRecordatorio: Codable, Equatable, Hashable, Sendable {
    public var dia: Int
    public var avisoDias: Int
    public init(dia: Int, avisoDias: Int = 2) { self.dia = dia; self.avisoDias = avisoDias }
}

public struct DineroBook: Codable, Equatable {
    public var tarjeta: CardSummary?
    public var cajitas: [Cajita]
    public var actualizado: Date?
    public var corte: CorteRecordatorio?
    /// El día del mes en que te pagan (tu «fecha de cobro»): hasta ahí te tiene que alcanzar la cajita de gastar.
    public var cobroDia: Int?
    /// Cuándo se actualizaron por última vez las cajitas y la tarjeta: lo que gastes DESPUÉS se resta de lo disponible.
    public var cajitasAl: Date?
    public var tarjetaAl: Date?
    /// Plata suelta en tus cuentas (la cuenta de Nu fuera de las cajitas, Davibank…): también se puede gastar, y se suma a la
    /// cajita Mes al calcular lo disponible. nil = no se sabe (se cuenta solo la cajita Mes, como antes).
    public var cuenta: Double?

    public init(tarjeta: CardSummary? = nil, cajitas: [Cajita] = [], actualizado: Date? = nil, corte: CorteRecordatorio? = nil,
                cobroDia: Int? = nil, cajitasAl: Date? = nil, tarjetaAl: Date? = nil, cuenta: Double? = nil) {
        self.tarjeta = tarjeta; self.cajitas = cajitas; self.actualizado = actualizado; self.corte = corte
        self.cobroDia = cobroDia; self.cajitasAl = cajitasAl; self.tarjetaAl = tarjetaAl; self.cuenta = cuenta
    }

    public var isEmpty: Bool { tarjeta == nil && cajitas.isEmpty && corte == nil && cobroDia == nil }

    /// El día del mes en que corta la tarjeta: el que dijiste hablando, o el de la captura.
    public var corteDia: Int? { corte?.dia ?? tarjeta?.corteDia }
    /// Cuántos días antes del corte te avisa (2 si no dijiste otra cosa).
    public var avisoDias: Int { corte?.avisoDias ?? 2 }
    public var ahorrado: Double { cajitas.reduce(0) { $0 + $1.saldo } }

    public static func decode(_ data: Data) -> DineroBook? {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .iso8601
        return try? d.decode(DineroBook.self, from: data)
    }

    public func encoded() -> Data? {
        let e = JSONEncoder()
        e.dateEncodingStrategy = .iso8601
        e.outputFormatting = [.prettyPrinted, .sortedKeys]
        return try? e.encode(self)
    }

    /// Cuándo es el próximo corte (a partir de hoy). Se repite TODOS los meses el mismo día (en un mes más corto, el último día).
    /// nil si no se conoce el día.
    public func nextCut(from now: Date, calendar cal: Calendar = .current) -> Date? {
        guard let day = corteDia else { return nil }
        return Self.next(day: day, from: now, calendar: cal)
    }

    /// La próxima fecha de cobro (hoy cuenta). Se repite todos los meses.
    public func nextPayday(from now: Date, calendar cal: Calendar = .current) -> Date? {
        guard let day = cobroDia else { return nil }
        return Self.next(day: day, from: now, calendar: cal)
    }

    /// La próxima vez que cae ese día del mes (hoy cuenta); en un mes más corto, el último día.
    static func next(day: Int, from now: Date, calendar cal: Calendar) -> Date? {
        guard (1...31).contains(day) else { return nil }
        let today = cal.startOfDay(for: now)
        func cut(inMonths offset: Int) -> Date? {
            guard let base = cal.date(byAdding: .month, value: offset, to: today) else { return nil }
            let last = (cal.range(of: .day, in: .month, for: base)?.upperBound ?? 29) - 1
            var c = cal.dateComponents([.year, .month], from: base)
            c.day = min(day, last)
            return cal.date(from: c)
        }
        if let d = cut(inMonths: 0), d >= today { return d }
        return cut(inMonths: 1)
    }

    /// El aviso de hoy: «Su tarjeta corta en 2 días (el 28 de noviembre). Debe $473.670; no olvide pagarla». nil si todavía no toca avisar
    /// (solo desde `avisoDias` días antes y hasta el día del corte).
    public func cutNotice(now: Date, calendar cal: Calendar = .current) -> String? {
        guard let next = nextCut(from: now, calendar: cal) else { return nil }
        let days = cal.dateComponents([.day], from: cal.startOfDay(for: now), to: next).day ?? 99
        guard (0...avisoDias).contains(days) else { return nil }
        let f = DateFormatter()
        f.locale = Locale(identifier: "es_ES")
        f.dateFormat = "d 'de' MMMM"
        let when = days == 0 ? "hoy" : days == 1 ? "mañana" : "en \(days) días"
        var s = "Señor, su tarjeta de crédito corta \(when) (\(f.string(from: next)))."
        if let deuda = tarjeta?.deuda, deuda > 0 { s += " Debe \(Pesos.format(Int(deuda.rounded())))." }
        return s + " No olvide pagarla."
    }
}

// MARK: - Órdenes habladas sobre la tarjeta

public enum CardOrder: Equatable, Sendable {
    /// «Mi fecha de corte es el 28; avísame dos días antes»: guarda el día (cada mes) y cuántos días antes avisar.
    case setCut(day: Int, daysBefore: Int?)
    /// «Quiero un recordatorio de la tarjeta, como el de iCloud»: activa el aviso con el día que ya se sabe.
    case enableReminder(daysBefore: Int?)
}

public enum CardTalk {
    private static func fold(_ s: String) -> String { MorningRoutine.words(s).joined(separator: " ") }

    private static let numbers = ["un": 1, "una": 1, "dos": 2, "tres": 3, "cuatro": 4, "cinco": 5, "seis": 6, "siete": 7]

    /// «dos días antes», «3 dias antes».
    static func daysBefore(_ t: String) -> Int? {
        guard let re = try? NSRegularExpression(pattern: #"\b(un|una|dos|tres|cuatro|cinco|seis|siete|\d)\s+dias?\s+antes\b"#),
              let m = re.firstMatch(in: t, range: NSRange(t.startIndex..., in: t)), let r = Range(m.range(at: 1), in: t) else { return nil }
        let w = String(t[r])
        return numbers[w] ?? Int(w)
    }

    /// El día del mes que dijiste: «el 28», «el día 28», «28 de noviembre».
    static func day(_ t: String) -> Int? {
        for p in [#"\b(?:el|dia)\s+(\d{1,2})\b(?!\s+(?:dias?|veces))"#, #"\b(\d{1,2})\s+de\s+(?:enero|febrero|marzo|abril|mayo|junio|julio|agosto|septiembre|setiembre|octubre|noviembre|diciembre)\b"#] {
            if let re = try? NSRegularExpression(pattern: p), let m = re.firstMatch(in: t, range: NSRange(t.startIndex..., in: t)),
               let r = Range(m.range(at: 1), in: t), let d = Int(t[r]), (1...31).contains(d) { return d }
        }
        return nil
    }

    /// Solo el día, como respuesta a «¿qué día corta su tarjeta?»: «el 28», «28», «el día 28».
    public static func plainDay(_ text: String) -> Int? {
        let t = fold(text)
        if let d = Int(t), (1...31).contains(d) { return d }
        return t.split(separator: " ").count <= 4 ? day(t) : nil
    }

    /// nil si la frase no habla de la fecha de corte ni de un recordatorio de la tarjeta (o es una pregunta: esas las contesta DineroAnswers).
    public static func parse(_ text: String) -> CardOrder? {
        let words = MorningRoutine.words(text)
        let t = words.joined(separator: " ")
        if text.contains("?") || ["cuando", "cuanto", "cual", "como", "donde", "quien"].contains(words.first ?? "") { return nil }
        let card = words.contains("tarjeta") || words.contains("credito")
        guard card else { return nil }
        let cutWord = words.contains { ["corte", "corta", "cortan", "cierre", "cierra"].contains($0) }
        if cutWord, let d = day(t) { return .setCut(day: d, daysBefore: daysBefore(t)) }
        let reminderWord = words.contains { $0.hasPrefix("recordatorio") || $0.hasPrefix("avis") || $0.hasPrefix("recuerd") || $0.hasPrefix("recordar") }
        if reminderWord, day(t) == nil { return .enableReminder(daysBefore: daysBefore(t)) }
        return nil
    }
}

public enum DineroAnswers {
    private static func peso(_ v: Double) -> String { Pesos.format(Int(v.rounded())) }

    private static func fold(_ s: String) -> String {
        " " + s.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "es_ES")).lowercased()
            .components(separatedBy: CharacterSet.alphanumerics.inverted).filter { !$0.isEmpty }.joined(separator: " ") + " "
    }

    private static func has(_ t: String, _ phrases: [String]) -> Bool { phrases.contains { t.contains(" \($0) ") } }

    private static func day(_ d: Date) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "es_ES")
        f.dateFormat = "d 'de' MMMM"
        return f.string(from: d)
    }

    /// «presupuesto / máximo / tope / límite» + «hoy / por día / diario», o «lo máximo que puedo gastar». No toca «mi presupuesto mensual».
    private static func asksDailyLimit(_ t: String) -> Bool {
        if t.contains(" gastado ") || t.contains(" gaste ") || t.contains(" llevo ") { return false }   // eso es lo ya gastado, no lo que puede gastar
        let limit = has(t, ["presupuesto", "maximo", "tope", "limite"])
        let daily = has(t, ["hoy", "por dia", "diario", "al dia", "del dia", "de hoy", "para hoy"])
        return (limit && daily) || (has(t, ["maximo"]) && t.contains(" gast"))
    }

    /// «cuánta plata me queda disponible», «cuánto me sobra», «qué me queda libre», «cuánto dinero tengo disponible»: lo que queda para gastar.
    /// No toca el cupo de la tarjeta, lo ahorrado ni la deuda (esas tienen su propia respuesta).
    private static func asksLeftOver(_ t: String) -> Bool {
        func any(_ parts: [String]) -> Bool { parts.contains { t.contains($0) } }
        if any([" cupo", " ahorr", " deuda", " tarjeta", " cajita", " metas "]) { return false }
        // Con una letra mal escrita también vale («plara», «dinro»).
        let typo = t.split(separator: " ").contains { w in ["plata", "dinero", "disponible"].contains { oneEditAway(String(w), $0) } }
        let money = typo || any([" plata ", " dinero ", " disponible", " libre", " mes ", " hoy ", " gastar"])
        let ask = any([" cuanto ", " cuanta ", " cual ", " que "])
        let left = any([" me queda ", " me quedan ", " me sobra ", " me sobran ", " queda disponible", " tengo disponible", " tengo libre", " hay disponible"])
        return money && ask && left
    }

    /// «sé puntual», «sé preciso», «más corto», «solo el valor»: pide la respuesta corta (solo vale como frase suelta, de pocas palabras).
    public static func asksShort(_ text: String) -> Bool {
        let t = fold(text)
        guard t.split(separator: " ").count <= 6 else { return false }
        return has(t, ["puntual", "preciso", "precisa", "concreto", "concreta", "breve", "corto", "corta", "resumido", "directo", "mas corto", "mas puntual",
                       "sin rodeos", "solo el valor", "solo la cifra", "solo el numero", "solo dime el valor", "solo dime la cifra", "solo dime el numero"])
    }

    /// ¿Habla de SU plata («cuánto tengo», «mi saldo», «me queda plata»)? Así, si ninguna regla la entendió, no se le deja al modelo, que inventa cifras.
    public static func isAboutMyMoney(_ text: String) -> Bool {
        let t = fold(text)
        let mine = has(t, ["mi", "mis", "tengo", "me", "debo", "gaste", "gastado", "queda", "quedan", "sobra"])
        let money = has(t, ["plata", "dinero", "saldo", "disponible", "cajita", "cajitas", "presupuesto", "ahorro", "ahorros", "deuda", "tarjeta"])
        return mine && money
    }

    /// ¿`a` es `b` con una letra de más, de menos o cambiada? (palabras de 5+ letras; las iguales cuentan.)
    private static func oneEditAway(_ a: String, _ b: String) -> Bool {
        let x = Array(a), y = Array(b)
        guard x.count >= 5, abs(x.count - y.count) <= 1 else { return false }
        var i = 0
        while i < min(x.count, y.count), x[i] == y[i] { i += 1 }
        if x.count == y.count { return i == x.count || x[(i + 1)...] == y[(i + 1)...] }
        let (long, short) = x.count > y.count ? (x, y) : (y, x)
        return long[(i + 1)...] == short[i...]
    }

    private static let empty = "Todavía no me ha dicho cuánto tiene, señor. Arrástreme al chat las capturas de sus cajitas y de su tarjeta y las anoto."

    /// Respuestas con lo guardado, sin modelo. nil si la frase no pregunta por tu plata.
    public static func answer(_ text: String, book: DineroBook, now: Date, gastos: [Gasto] = [], ingresos: [Ingreso] = [], calendar cal: Calendar = .current, life: LifeBook? = nil) -> String? {
        let t = fold(text)
        // «¿Cuánto puedo gastar hoy?», «¿cuánto tengo disponible?», «¿puedo gastar 80 mil?»: la cajita Mes menos la tarjeta, por día hasta el cobro.
        let spendQuestion = has(t, ["cuanto puedo gastar", "cuanto me puedo gastar", "cuanto tengo disponible", "cuanto tengo para gastar", "cuanto me queda para gastar",
                                    "cuanto me queda del mes", "cuanto gasto por dia", "plata disponible", "disponible para gastar", "cuanto me alcanza",
                                    "cuanta plata tengo disponible", "cuanta plata puedo gastar", "cuanto puedo gastar por dia", "cuanto tengo de disponible"])
            // «¿cuál es mi presupuesto máximo para hoy?», «mi tope de hoy», «lo máximo que puedo gastar»: la misma pregunta con otras palabras.
            || asksDailyLimit(t)
            // «cuánta plata puedo gastarme hoy», «cuánto me puedo gastar»: cualquier forma de «puedo gastar» con «cuánto/cuánta».
            || ((t.contains(" cuanto ") || t.contains(" cuanta ")) && (t.contains(" puedo gastar") || t.contains(" me puedo gastar")))
            || asksLeftOver(t)
        // «¿estás teniendo en cuenta todo lo que tengo que pagar?»: se contesta con lo que de verdad entra en la cuenta.
        let asksWhatCounts = has(t, ["teniendo en cuenta", "tienes en cuenta", "tiene en cuenta", "estas contando", "estas sumando", "incluye", "incluyes", "estas incluyendo"])
            && (t.contains(" pagar") || t.contains(" pagos") || t.contains(" suscripcion") || t.contains(" cobros") || t.contains(" gastos") || t.contains(" deudas"))
        let wantsToSpend = MoneyTalk.canSpend(text)
        if spendQuestion || wantsToSpend != nil || asksWhatCounts {
            guard let d = Presupuesto.calcular(book: book, gastos: gastos, ingresos: ingresos, now: now, calendar: cal, life: life) else {
                return "Todavía no sé cuánto tiene en su cajita de Mes, señor. Dígame, por ejemplo: «en la cajita de mes tengo 720 mil»."
            }
            if asksWhatCounts && wantsToSpend == nil { return Presupuesto.explain(d) }
            // «cuánta plata tengo disponible, solo dime el valor»: una sola frase con la cifra.
            if wantsToSpend == nil, t.contains(" solo "), has(t, ["valor", "cifra", "numero", "monto", "total", "cuanto"]) { return Presupuesto.onlyValue(d) }
            return wantsToSpend.map { Presupuesto.canSpend($0, d) } ?? Presupuesto.text(d)
        }
        let general = has(t, ["cuanto tengo en general", "cuanta plata tengo", "cuanto dinero tengo", "mi plata", "como estoy de plata", "como voy de plata",
                              "mi situacion financiera", "cual es mi situacion", "cuanto tengo en total", "como estoy de dinero"])
        let savings = has(t, ["cuanto tengo ahorrado", "cuanto tengo en ahorro", "cuanto tengo en ahorros", "cuanto tengo en las cajitas", "cuanto tengo en cajitas",
                              "mis ahorros", "cuanto he ahorrado", "cuanto ahorro tengo", "cuanto tengo guardado"])
        let debt = has(t, ["cuanto debo", "cuanto es mi deuda", "mi deuda", "deuda de la tarjeta", "cuanto debo en la tarjeta", "cuanto debo de la tarjeta",
                           "cuanto debo de tarjeta", "cuanto llevo en la tarjeta"])
        let limit = has(t, ["cuanto cupo", "cupo disponible", "cuanto me queda de cupo", "cupo de la tarjeta", "mi cupo"])
        let cut = has(t, ["cuando corta", "fecha de corte", "cuando es el corte", "dia de corte", "cuando cortan", "cuando me cortan"])
        // «¿cuánto tengo en metas?», «en el fondo de emergencia», «en el mes»
        let named: Cajita? = {
            guard t.contains(" cuanto tengo en ") || t.contains(" cuanto hay en ") else { return nil }
            let skip: Set<String> = ["de", "la", "el", "no", "tocar", "ahorro", "mi", "del", "las", "los"]
            return book.cajitas.first { c in
                fold(c.name).split(separator: " ").map(String.init).filter { !skip.contains($0) && $0.count >= 3 }
                    .contains { t.contains(" en el \($0) ") || t.contains(" en la \($0) ") || t.contains(" en \($0) ") || t.contains(" en mi \($0) ")
                        || t.contains(" en la cajita de \($0) ") || t.contains(" en el de \($0) ") }
            }
        }()
        guard general || savings || debt || limit || cut || named != nil else { return nil }
        if book.isEmpty { return empty }

        func stale() -> String {
            guard let at = book.actualizado, now.timeIntervalSince(at) > 3 * 86_400 else { return "" }
            return " (Lo anoté el \(day(at)); si cambió, arrástreme capturas nuevas.)"
        }

        if let c = named { return "En «\(c.name)» tiene \(peso(c.saldo)), señor.\(stale())" }
        if cut {
            guard let next = book.nextCut(from: now, calendar: cal) else { return "No tengo anotado el día de corte de su tarjeta, señor." }
            let days = cal.dateComponents([.day], from: cal.startOfDay(for: now), to: next).day ?? 0
            let when = days == 0 ? "hoy" : days == 1 ? "mañana" : "en \(days) días"
            return "Su tarjeta corta el \(day(next)) (\(when)), señor.\(stale())"
        }
        if limit {
            guard let cupo = book.tarjeta?.cupo else { return "No tengo anotado su cupo, señor." }
            return "Le quedan \(peso(cupo)) de cupo en la tarjeta, señor.\(stale())"
        }
        if debt {
            guard let card = book.tarjeta else { return "Todavía no tengo anotada su tarjeta, señor. Arrástreme la captura de la deuda." }
            var s = "Debe \(peso(card.deuda)) en la tarjeta"
            if let d = book.nextCut(from: now, calendar: cal) { s += "; corta el \(day(d))" }
            if let cupo = card.cupo { s += " y le quedan \(peso(cupo)) de cupo" }
            return s + ", señor.\(stale())"
        }
        if savings {
            guard !book.cajitas.isEmpty else { return "Todavía no tengo anotadas sus cajitas, señor. Arrástreme la captura." }
            let list = book.cajitas.map { "\($0.name) \(peso($0.saldo))" }
            return "Tiene ahorrado \(peso(book.ahorrado)): " + list.dropLast().joined(separator: ", ") + (list.count > 1 ? " y " : "") + (list.last ?? "") + ".\(stale())"
        }
        // En general: ahorro + tarjeta + lo que quedaría en limpio.
        var parts: [String] = []
        if !book.cajitas.isEmpty { parts.append("Tiene ahorrado \(peso(book.ahorrado)) en \(book.cajitas.count) cajitas") }
        if let card = book.tarjeta {
            var d = "debe \(peso(card.deuda)) en la tarjeta"
            if let cupo = card.cupo { d += " (le quedan \(peso(cupo)) de cupo)" }
            if let next = book.nextCut(from: now, calendar: cal) { d += " y corta el \(day(next))" }
            parts.append(d)
        }
        var out = parts.joined(separator: "; ").prefix(1).uppercased() + parts.joined(separator: "; ").dropFirst() + "."
        if let card = book.tarjeta, !book.cajitas.isEmpty {
            let net = book.ahorrado - card.deuda
            out += net >= 0 ? " Si pagara la tarjeta con sus ahorros, le quedarían \(peso(net))." : " Sus ahorros no alcanzan a cubrir la tarjeta: faltarían \(peso(-net))."
        }
        return out + stale()
    }
}
