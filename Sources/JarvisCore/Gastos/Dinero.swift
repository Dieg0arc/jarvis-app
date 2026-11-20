import Foundation

// MARK: - Tu plata «ahora mismo»: la tarjeta (deuda, cupo, corte) y tus cajitas de ahorro
//
// Se guarda en `dinero.json` (privado, fuera de git) SOLO cuando confirmas una tarjeta de Jarvis con lo que leyó de tus capturas.
// Las cajitas son ahorro: NO cuentan como gasto. Pagar la tarjeta tampoco: las compras ya contaron cuando las hiciste.

public struct DineroBook: Codable, Equatable {
    public var tarjeta: CardSummary?
    public var cajitas: [Cajita]
    public var actualizado: Date?

    public init(tarjeta: CardSummary? = nil, cajitas: [Cajita] = [], actualizado: Date? = nil) {
        self.tarjeta = tarjeta; self.cajitas = cajitas; self.actualizado = actualizado
    }

    public var isEmpty: Bool { tarjeta == nil && cajitas.isEmpty }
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

    /// Cuándo es el próximo corte (a partir de hoy). nil si no se conoce el día.
    public func nextCut(from now: Date, calendar cal: Calendar = .current) -> Date? {
        guard let day = tarjeta?.corteDia else { return nil }
        let today = cal.startOfDay(for: now)
        var comps = cal.dateComponents([.year, .month], from: today)
        if let m = tarjeta?.corteMes { comps.month = m }
        comps.day = day
        if var d = cal.date(from: comps) {
            if d < today { d = cal.date(byAdding: .month, value: 1, to: d) ?? d }
            if d < today, let y = cal.date(byAdding: .year, value: 1, to: d) { d = y }
            return d
        }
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

    private static let empty = "Todavía no me ha dicho cuánto tiene, señor. Arrástreme al chat las capturas de sus cajitas y de su tarjeta y las anoto."

    /// Respuestas con lo guardado, sin modelo. nil si la frase no pregunta por tu plata.
    public static func answer(_ text: String, book: DineroBook, now: Date, calendar cal: Calendar = .current) -> String? {
        let t = fold(text)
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
