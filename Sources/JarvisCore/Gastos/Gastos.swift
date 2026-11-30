import Foundation

// MARK: - Gastos del día a día (lógica pura, solo Foundation)
//
// Diego le dice o escribe «gasté 38 mil en almuerzo»; Jarvis entiende monto, categoría y nota, enseña una tarjeta
// y SOLO con el clic de Diego se guarda. Aquí vive todo lo que no necesita pantalla: entender la frase, sumar,
// proyectar el mes y contestar preguntas directas. Nada de esto inventa números: todo sale de lo anotado.

public enum Pesos {
    /// 1284000 → «$1.284.000»
    public static func format(_ n: Int) -> String {
        var out = ""
        for (i, ch) in String(abs(n)).reversed().enumerated() {
            if i > 0 && i % 3 == 0 { out.append(".") }
            out.append(ch)
        }
        return (n < 0 ? "-$" : "$") + String(out.reversed())
    }

    /// Para etiquetas de gráficas: 412000 → «$412k», 1284000 → «$1,3 M».
    public static func short(_ n: Int) -> String {
        if abs(n) >= 1_000_000 {
            let v = (Double(n) / 100_000).rounded() / 10
            let s = v == v.rounded() ? String(Int(v)) : String(v).replacingOccurrences(of: ".", with: ",")
            return "$\(s) M"
        }
        if abs(n) >= 1000 { return "$\(n / 1000)k" }
        return "$\(n)"
    }
}

public enum ExpenseCategory: String, CaseIterable, Codable, Hashable {
    case comida = "Comida"
    case universidad = "Universidad"
    case transporte = "Transporte"
    case ocio = "Ocio"
    case suscripciones = "Suscripciones"
    case mercado = "Mercado"
    case salud = "Salud"
    case otros = "Otros"

    private static let keywords: [(ExpenseCategory, [String])] = [
        (.suscripciones, ["netflix", "spotify", "suscripcion", "youtube", "icloud", "chatgpt", "claude", "disney", "hbo", "prime", "github", "membresia"]),
        (.transporte, ["bus", "taxi", "uber", "didi", "metro", "transmilenio", "gasolina", "pasaje", "moto", "parqueadero", "peaje", "cabify", "indrive", "tiquete", "vuelo"]),
        (.universidad, ["matricula", "universidad", "semestre", "libro", "fotocopia", "copias", "impresion", "curso", "laboratorio", "monografia", "inscripcion", "taller"]),
        // Comercios de las compras de la tarjeta («Farmatodo Centenario», «Oxxo Foresta Norte», «Tienda D1 …»).
        (.salud, ["farmatodo", "drogueria", "farmacia", "cruz verde", "la rebaja", "medico", "clinica", "odontolog", "optica", "eps "]),
        (.mercado, ["oxxo", "tienda d1", " d1 ", "exito", "jumbo", "olimpica", "carulla", "alkosto", "justo y bueno", " ara ", "tienda "]),
        (.ocio, ["cine", "bar ", "fiesta", "concierto", "juego", "videojuego", "trago", "cerveza", "salida", "parche", "boleta", "discoteca", "steam", "gym", "gimnasio", "royal films", "cinemark", "procinal"]),
        (.comida, ["almuerzo", "comida", "cena", "desayuno", "cafe", "restaurante", "pizza", "hamburguesa", "mercado", "supermercado", "snack", "empanada", "jugo", "gaseosa", "domicilio", "rappi", "onces", "pan ", "arepa", "helado", "postre"]),
    ]

    /// Adivina la categoría por palabras de la nota («almuerzo» → Comida, «uber» → Transporte). Si no sabe, «Otros».
    public static func guess(_ text: String) -> ExpenseCategory {
        let t = " " + text.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: nil) + " "
        // Comercios que el banco muestra con el icono del plato (comida) y que por su nombre no se adivinan.
        if t == " armenia " || t.contains(" bold sa") { return .comida }
        for (cat, words) in keywords where words.contains(where: { t.contains($0) }) { return cat }
        return .otros
    }
}

public struct Gasto: Codable, Identifiable, Hashable {
    public var id: UUID
    public var fecha: Date
    public var monto: Int            // pesos enteros
    public var categoria: String     // ExpenseCategory.rawValue (texto, para que un archivo editado a mano no rompa nada)
    public var nota: String
    public var fuente: String?       // «Tarjeta»: de dónde viene (nil = anotado a mano). Un archivo viejo sin este campo sigue leyéndose igual.
    /// Día REAL de la compra, solo si Diego lo corrigió («la 1, 2 y 3 son del 19»). nil = el de `fecha`. `fecha` (cuándo se anotó) no se
    /// toca nunca: lo disponible la usa para saber qué se gastó después de actualizar las cajitas.
    public var dia: Date?

    public init(id: UUID = UUID(), fecha: Date, monto: Int, categoria: String, nota: String, fuente: String? = nil, dia: Date? = nil) {
        self.id = id; self.fecha = fecha; self.monto = monto; self.categoria = categoria; self.nota = nota; self.fuente = fuente; self.dia = dia
    }

    /// El día al que pertenece la compra (para totales por día y listas): el corregido, o el de la fecha.
    public var diaReal: Date { dia ?? fecha }
}

/// Plata que ENTRÓ («me dieron 36.000»). Va aparte de los gastos para no mezclarse con sus totales, gráficas ni categorías:
/// solo suma a lo disponible de la cajita «Mes» (ver `Presupuesto.calcular`).
public struct Ingreso: Codable, Identifiable, Hashable {
    public var id: UUID
    public var fecha: Date           // cuándo se anotó (lo disponible cuenta los posteriores a la última actualización de las cajitas)
    public var monto: Int            // pesos enteros
    public var nota: String

    public init(id: UUID = UUID(), fecha: Date, monto: Int, nota: String) {
        self.id = id; self.fecha = fecha; self.monto = monto; self.nota = nota
    }
}

/// Lo que se guarda en `gastos.json` (privado, fuera de git).
public struct GastoBook: Codable, Equatable {
    public var presupuesto: Int?     // tope mensual; nil = todavía no lo definiste
    public var gastos: [Gasto]
    /// Un archivo viejo sin este campo se sigue leyendo igual (queda vacío).
    public var ingresos: [Ingreso]

    public init(presupuesto: Int? = nil, gastos: [Gasto] = [], ingresos: [Ingreso] = []) {
        self.presupuesto = presupuesto; self.gastos = gastos; self.ingresos = ingresos
    }

    private enum CodingKeys: String, CodingKey { case presupuesto, gastos, ingresos }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        presupuesto = try c.decodeIfPresent(Int.self, forKey: .presupuesto)
        gastos = try c.decode([Gasto].self, forKey: .gastos)
        ingresos = try c.decodeIfPresent([Ingreso].self, forKey: .ingresos) ?? []
    }

    public static func decode(_ data: Data) -> GastoBook? {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .iso8601
        return try? d.decode(GastoBook.self, from: data)
    }

    public func encoded() -> Data? {
        let e = JSONEncoder()
        e.dateEncodingStrategy = .iso8601
        e.outputFormatting = [.prettyPrinted, .sortedKeys]
        return try? e.encode(self)
    }
}

// MARK: - Entender la frase

public struct ExpenseDraft: Equatable, Hashable {
    public var amount: Int
    public var category: ExpenseCategory
    public var note: String
    public var date: Date
    public var source: String?

    public init(amount: Int, category: ExpenseCategory, note: String, date: Date, source: String? = nil) {
        self.amount = amount; self.category = category; self.note = note; self.date = date; self.source = source
    }
}

/// «me dieron 36.000» → lo que Jarvis entendió; se guarda como `Ingreso` SOLO con el clic de Diego en la tarjeta.
public struct IncomeDraft: Equatable, Hashable {
    public var amount: Int
    public var note: String
    public var date: Date

    public init(amount: Int, note: String, date: Date) {
        self.amount = amount; self.note = note; self.date = date
    }
}

/// Cómo se ve la nota de un gasto en pantalla. Las notas viejas guardaron las palabras de la orden
/// («Jarvis en comida», «Necesito que registres de de en comida»): aquí se limpian SOLO para mostrarlas; `gastos.json` no se toca.
public enum ExpenseNote {
    public static func display(_ note: String, category: String) -> String {
        func rx(_ p: String) -> NSRegularExpression { try! NSRegularExpression(pattern: p, options: [.caseInsensitive]) }
        func apply(_ p: String, _ s: String, _ with: String) -> String { rx(p).stringByReplacingMatches(in: s, range: NSRange(s.startIndex..., in: s), withTemplate: with) }
        var n = note
        for p in [#"\b(necesito|necesitamos|quiero|quisiera|podr[ií]as|puedes|por\s+favor|favor|jarvis)\b"#,
                  #"\b(anota|an[oó]tame|registr|apunt|agreg|suma|a[ñn]ad)\w*\b"#] { n = apply(p, n, " ") }
        n = apply(#"^(\s*\b(en|de|por|para|a|el|la|los|las|un|una|unos|unas|que|me)\b)+"#, n, "")
        n = apply(#"(\s*\b(en|de|por|para|a|el|la|y)\b)+\s*$"#, n, "")
        n = n.replacingOccurrences(of: #"[\s,.;:]+"#, with: " ", options: .regularExpression).trimmingCharacters(in: .whitespacesAndNewlines)
        if n.isEmpty { n = category.lowercased() }
        return n.prefix(1).uppercased() + n.dropFirst()
    }
}

public enum ExpenseTalk {
    private static func rx(_ p: String) -> NSRegularExpression { try! NSRegularExpression(pattern: p, options: [.caseInsensitive]) }

    private static let verb = rx(#"\b(g[aá]st[eé]|pagu[eé]|compr[eé]|cost[oó]|cobraron|gasto)\b"#)
    private static let amountRx = rx(#"(?<![\w.,])(\d{1,3}(?:[.,]\d{3})+|\d+(?:[.,]\d+)?)\s*(millones|mill[oó]n|mil|k|lucas?)?(?![\w])"#)
    private static let budgetRx = rx(#"\bpresupuesto\b"#)
    private static let numberWords: [(String, Int)] = [
        ("un", 1), ("uno", 1), ("dos", 2), ("tres", 3), ("cuatro", 4), ("cinco", 5), ("seis", 6), ("siete", 7), ("ocho", 8), ("nueve", 9),
        ("diez", 10), ("once", 11), ("doce", 12), ("quince", 15), ("veinte", 20), ("treinta", 30), ("cuarenta", 40), ("cincuenta", 50),
        ("sesenta", 60), ("setenta", 70), ("ochenta", 80), ("noventa", 90), ("cien", 100),
    ]

    /// «veinte mil» → «20 mil» (el dictado a veces escribe los números con letras).
    private static func digitsForWords(_ text: String) -> String {
        var t = text
        for (w, n) in numberWords {
            t = rx(#"\b"# + w + #"\s+(mil|millones?|mill[oó]n)\b"#).stringByReplacingMatches(
                in: t, range: NSRange(t.startIndex..., in: t), withTemplate: "\(n) $1")
        }
        return t
    }

    /// El primer monto razonable de la frase (ignora «2 cafés», «19 de noviembre»: menos de 500 pesos sin «mil»).
    static func firstAmount(in text: String) -> (value: Int, range: NSRange)? {
        let ns = text as NSString
        for m in amountRx.matches(in: text, range: NSRange(location: 0, length: ns.length)) {
            let raw = ns.substring(with: m.range(at: 1))
            let unit = m.range(at: 2).location == NSNotFound ? "" : ns.substring(with: m.range(at: 2)).lowercased()
            var number: Double
            if raw.range(of: #"^\d{1,3}([.,]\d{3})+$"#, options: .regularExpression) != nil {
                number = Double(raw.replacingOccurrences(of: ".", with: "").replacingOccurrences(of: ",", with: "")) ?? 0
            } else {
                number = Double(raw.replacingOccurrences(of: ",", with: ".")) ?? 0
            }
            if unit == "mil" || unit == "k" || unit.hasPrefix("luca") { number *= 1000 }
            else if unit.hasPrefix("mill") { number *= 1_000_000 }
            if number >= 500 && number < 1_000_000_000 { return (Int(number.rounded()), m.range) }
        }
        return nil
    }

    /// «gasté 38 mil en almuerzo» → 38.000 · Comida · «almuerzo». Nil si no es un gasto con monto (una pregunta tampoco lo es).
    public static func parse(_ text: String, now: Date = Date(), calendar: Calendar = .current) -> ExpenseDraft? {
        let q = digitsForWords(text.trimmingCharacters(in: .whitespacesAndNewlines))
        if q.hasPrefix("¿") || q.hasSuffix("?") { return nil }
        let whole = NSRange(q.startIndex..., in: q)
        guard verb.firstMatch(in: q, range: whole) != nil, budgetRx.firstMatch(in: q, range: whole) == nil,
              let (amount, range) = firstAmount(in: q) else { return nil }

        var daysAgo = 0
        let lower = q.lowercased()
        if lower.contains("anteayer") || lower.contains("antier") { daysAgo = 2 } else if lower.contains("ayer") { daysAgo = 1 }

        var note = (q as NSString).replacingCharacters(in: range, with: " ")
        let cleanups = [
            #"\b(me\s+)?(g[aá]st[eé]|pagu[eé]|compr[eé]|cost[oó]|cobraron)\b"#,
            #"\b(anota|an[oó]tame|registr|apunt|agreg|suma|a[ñn]ad)\w*\b"#,        // también «registres», «anotes», «apuntes»…
            #"\b(necesito|necesitamos|quiero|quisiera|podr[ií]as|puedes|por\s+favor|favor|jarvis)\b"#,      // «necesito que registres…» y «jarvis, gasté…»: no son parte de la nota
            #"\b(un\s+)?gasto\b"#, #"\b(anteayer|antier|ayer|hoy)\b"#, #"\bpesos\b"#, #"\$"#,
        ]
        for p in cleanups { note = rx(p).stringByReplacingMatches(in: note, range: NSRange(note.startIndex..., in: note), withTemplate: " ") }
        note = rx(#"^(\s*\b(en|de|por|para|a|el|la|los|las|un|una|unos|unas|que|me)\b)+"#).stringByReplacingMatches(in: note, range: NSRange(note.startIndex..., in: note), withTemplate: "")
        note = rx(#"(\s*\b(en|de|por|para|a|el|la|y)\b)+\s*$"#).stringByReplacingMatches(in: note, range: NSRange(note.startIndex..., in: note), withTemplate: "")
        note = note.replacingOccurrences(of: #"[\s,.;:]+"#, with: " ", options: .regularExpression).trimmingCharacters(in: .whitespacesAndNewlines)

        let date = calendar.date(byAdding: .day, value: -daysAgo, to: now) ?? now
        return ExpenseDraft(amount: amount, category: ExpenseCategory.guess(note.isEmpty ? q : note), note: note, date: date)
    }

    // Plata que ENTRÓ: «me dieron…», «me pagaron…», «recibí…», «gané…», o «agrega un ingreso de…». Los tiempos del PASADO: «me pagan el 28»
    // (presente) es la fecha de cobro y lo atiende `MoneyTalk`; «ingreso» solo, sin verbo de anotar, puede ser un dato («mi ingreso es…»).
    private static let receivedRx = rx(#"\b(me\s+(dieron|pagaron|llegaron|entraron|consignaron|depositaron|transfirieron|abonaron|giraron|enviaron|mandaron|regalaron|ingresaron)|me\s+(lleg[oó]|entr[oó]|consign[oó]|deposit[oó]|abon[oó]|cay[oó]|ingres[oó])|recib[ií]|gan[eé]|cobr[eé])\b"#)
    private static let addIncomeRx = rx(#"\b(agr[eé]g|anot|an[oó]t|registr|apunt|suma|a[ñn]ad|pon|mete|sub[ií])\w*\b.*\bingres[oa]s?\b|\bingres[oa]s?\b.*\b(agr[eé]g|anot|registr|apunt|suma|a[ñn]ad)\w*"#)

    /// «me dieron 36.000 pesos» · «oe agregue un ingreso de 36.000» → 36.000 · «Ingreso». Nil si no es plata que entró con monto
    /// (una pregunta, un gasto o el presupuesto tampoco lo son).
    public static func parseIncome(_ text: String, now: Date = Date(), calendar: Calendar = .current) -> IncomeDraft? {
        let q = digitsForWords(text.trimmingCharacters(in: .whitespacesAndNewlines))
        if q.hasPrefix("¿") || q.hasSuffix("?") { return nil }
        let whole = NSRange(q.startIndex..., in: q)
        guard budgetRx.firstMatch(in: q, range: whole) == nil, verb.firstMatch(in: q, range: whole) == nil,
              receivedRx.firstMatch(in: q, range: whole) != nil || addIncomeRx.firstMatch(in: q, range: whole) != nil,
              let (amount, range) = firstAmount(in: q) else { return nil }

        var daysAgo = 0
        let lower = q.lowercased()
        if lower.contains("anteayer") || lower.contains("antier") { daysAgo = 2 } else if lower.contains("ayer") { daysAgo = 1 }

        var note = (q as NSString).replacingCharacters(in: range, with: " ")
        let cleanups = [
            receivedRx.pattern,
            #"\b(agr[eé]g|anot|an[oó]t|registr|apunt|suma|a[ñn]ad|pon|mete|sub[ií])\w*\b"#,
            #"\b(necesito|necesitamos|quiero|quisiera|podr[ií]as|puedes|por\s+favor|favor|jarvis|oe|oye|hey|ey)\b"#,
            #"\b(un\s+|el\s+)?ingres[oa]s?\b"#, #"\b(anteayer|antier|ayer|hoy)\b"#, #"\bpesos\b"#, #"\$"#,
        ]
        for p in cleanups { note = rx(p).stringByReplacingMatches(in: note, range: NSRange(note.startIndex..., in: note), withTemplate: " ") }
        note = rx(#"^(\s*\b(en|de|por|para|a|el|la|los|las|un|una|unos|unas|que|me|mi|y)\b)+"#).stringByReplacingMatches(in: note, range: NSRange(note.startIndex..., in: note), withTemplate: "")
        note = rx(#"(\s*\b(en|de|por|para|a|el|la|y)\b)+\s*$"#).stringByReplacingMatches(in: note, range: NSRange(note.startIndex..., in: note), withTemplate: "")
        note = note.replacingOccurrences(of: #"[\s,.;:]+"#, with: " ", options: .regularExpression).trimmingCharacters(in: .whitespacesAndNewlines)
        if note.isEmpty { note = "Ingreso" } else { note = note.prefix(1).uppercased() + note.dropFirst() }

        let date = calendar.date(byAdding: .day, value: -daysAgo, to: now) ?? now
        return IncomeDraft(amount: amount, note: note, date: date)
    }

    /// «mi presupuesto es 1.800.000», «ponle presupuesto de 2 millones» → 1.800.000
    public static func parseBudget(_ text: String) -> Int? {
        let q = digitsForWords(text.trimmingCharacters(in: .whitespacesAndNewlines))
        if q.hasSuffix("?") || q.hasPrefix("¿") { return nil }
        guard budgetRx.firstMatch(in: q, range: NSRange(q.startIndex..., in: q)) != nil else { return nil }
        return firstAmount(in: q)?.value
    }
}

// MARK: - Sumas y análisis

public struct MonthStats: Equatable {
    public var total = 0
    public var today = 0
    public var dayOfMonth = 1
    public var daysInMonth = 30
    /// Gasto de cada día del 1 hasta hoy.
    public var daily: [Int] = []
    public var cumulative: [Int] = []
    /// El mes pasado completo, acumulado día a día (para compararlo).
    public var prevCumulative: [Int] = []
    public var prevToDate = 0
    public var categories: [(name: String, total: Int)] = []
    public var count = 0

    public static func == (a: MonthStats, b: MonthStats) -> Bool {
        a.total == b.total && a.today == b.today && a.daily == b.daily && a.count == b.count
    }

    public var average: Int { dayOfMonth > 0 ? total / dayOfMonth : 0 }
    /// Cómo cerraría el mes si sigues a este ritmo.
    public var projection: Int { average * daysInMonth }
    /// +0,17 = 17 % más que el mes pasado a esta misma altura. Nil si no hay con qué comparar.
    public var changeVsPrev: Double? { prevToDate > 0 ? Double(total - prevToDate) / Double(prevToDate) : nil }
    public var peak: (day: Int, amount: Int)? {
        guard let m = daily.max(), m > 0, let i = daily.firstIndex(of: m) else { return nil }
        return (i + 1, m)
    }

    /// Lo máximo que puedes gastar por día lo que queda del mes sin pasarte del presupuesto. Nil si no hay presupuesto o ya terminó.
    public func dailyCap(budget: Int?) -> Int? {
        guard let budget, budget > 0, daysInMonth - dayOfMonth > 0 else { return nil }
        return max(0, budget - total) / (daysInMonth - dayOfMonth)
    }
}

public enum ExpenseStats {
    public static func month(_ gastos: [Gasto], now: Date, calendar: Calendar = .current) -> MonthStats {
        var s = MonthStats()
        let day = calendar.component(.day, from: now)
        s.dayOfMonth = day
        s.daysInMonth = calendar.range(of: .day, in: .month, for: now)?.count ?? 30
        s.daily = Array(repeating: 0, count: day)
        var cats: [String: Int] = [:]
        let prevRef = calendar.date(byAdding: .month, value: -1, to: now) ?? now
        let prevDays = calendar.range(of: .day, in: .month, for: prevRef)?.count ?? 30
        var prevDaily = Array(repeating: 0, count: prevDays)
        for g in gastos {
            if calendar.isDate(g.diaReal, equalTo: now, toGranularity: .month) {
                let d = calendar.component(.day, from: g.diaReal)
                guard d <= day else { continue }     // un gasto «del futuro» no cuenta todavía
                s.daily[d - 1] += g.monto
                s.total += g.monto; s.count += 1
                cats[g.categoria, default: 0] += g.monto
            } else if calendar.isDate(g.diaReal, equalTo: prevRef, toGranularity: .month) {
                prevDaily[calendar.component(.day, from: g.diaReal) - 1] += g.monto
            }
        }
        s.today = s.daily.last ?? 0
        var acc = 0; s.cumulative = s.daily.map { acc += $0; return acc }
        acc = 0; s.prevCumulative = prevDaily.map { acc += $0; return acc }
        s.prevToDate = s.prevCumulative.isEmpty ? 0 : s.prevCumulative[min(day, prevDays) - 1]
        s.categories = cats.map { (name: $0.key, total: $0.value) }.sorted { $0.total != $1.total ? $0.total > $1.total : $0.name < $1.name }
        return s
    }

    /// El gasto de cada uno de los últimos `n` días (el último es hoy), aunque crucen de mes.
    public static func lastDays(_ n: Int, _ gastos: [Gasto], now: Date, calendar: Calendar = .current) -> [Int] {
        (0..<n).reversed().map { back in
            guard let d = calendar.date(byAdding: .day, value: -back, to: now) else { return 0 }
            return gastos.filter { calendar.isDate($0.diaReal, inSameDayAs: d) }.reduce(0) { $0 + $1.monto }
        }
    }
}

// MARK: - Lo que Jarvis nota (tarjeta «Jarvis dice» del inicio)

public enum ExpenseInsights {
    /// Hasta tres frases cortas con lo que se nota en tus gastos. Todas salen de lo anotado: nada inventado.
    public static func lines(book: GastoBook, now: Date, calendar: Calendar = .current) -> [String] {
        if book.gastos.isEmpty { return ["Anote su primer gasto, señor: «gasté 38 mil en almuerzo»."] }
        let s = ExpenseStats.month(book.gastos, now: now, calendar: calendar)
        var out: [String] = []
        if let b = book.presupuesto, b > 0 {
            if s.total > b {
                out.append("Se pasó \(Pesos.format(s.total - b)) de su presupuesto.")
            } else if s.projection > b {
                out.append("A este ritmo cerraría en \(Pesos.format(s.projection)), \(Pesos.format(s.projection - b)) sobre su presupuesto.")
                if let cap = s.dailyCap(budget: b) { out.append("Su tope diario desde mañana: \(Pesos.format(cap)). Hoy promedia \(Pesos.format(s.average)).") }
            } else {
                out.append("Va dentro de su presupuesto: cerraría en \(Pesos.format(s.projection)) de \(Pesos.format(b)).")
            }
        } else if s.dayOfMonth >= 3 {
            out.append("A este ritmo cerraría el mes en \(Pesos.format(s.projection)). Defina un tope: «mi presupuesto es 1.800.000».")
        }
        if let ch = s.changeVsPrev, abs(ch) >= 0.05 {
            out.append("Va \(Int((abs(ch) * 100).rounded())) % \(ch > 0 ? "por encima" : "por debajo") del mes pasado a esta altura.")
        }
        if let top = s.categories.first, s.total > 0 {
            out.append("\(top.name) es lo que más pesa: \(Pesos.format(top.total)) (\(Int((Double(top.total) / Double(s.total) * 100).rounded())) % del mes).")
        }
        return Array(out.prefix(3))
    }
}

// MARK: - Preguntas directas (las contesta el código con lo anotado, sin modelo)

public enum ExpenseAnswers {
    private static func has(_ t: String, _ w: [String]) -> Bool { w.contains { t.contains($0) } }

    public static func answer(_ q: String, book: GastoBook, now: Date, calendar: Calendar = .current) -> String? {
        let plain = q.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: nil).lowercased()
            .replacingOccurrences(of: #"[¿?¡!,.;:]"#, with: " ", options: .regularExpression)
        let t = " " + plain + " "
        let asks = has(t, [" cuanto he gastado", " cuanto gaste", " cuanto llevo gastado", " cuanto llevo", " en que gaste", " en que he gastado",
                           " en que gasto mas", " como van mis gastos", " mis gastos", " cuanto me queda", " como voy con el presupuesto"])
        // «¿qué gasté ayer?», «¿ya anotaste los gastos de ayer?»: de UN día, con lo que de verdad está anotado (antes contestaba el total del mes).
        // Con las compras NUMERADAS: así puede decir «la 1, 2 y 3 son del 19» si alguna quedó con el día equivocado (ver `ExpenseDateFix`).
        let askedDay = ExpenseDateFix.askedDay(q, now: now, calendar: calendar)
        guard asks || askedDay != nil else { return nil }
        let s = ExpenseStats.month(book.gastos, now: now, calendar: calendar)
        if book.gastos.isEmpty { return "Todavía no me ha anotado ningún gasto, señor. Dígame, por ejemplo: «gasté 38 mil en almuerzo»." }
        if let day = askedDay { return ExpenseDateFix.listing(book: book, day: day, now: now, calendar: calendar).text }
        if has(t, [" hoy"]) { return s.today == 0 ? "Hoy no ha gastado nada, señor." : "Hoy lleva \(Pesos.format(s.today))." }
        if has(t, [" en que "]), let top = s.categories.first {
            return "Lo que más pesa este mes es \(top.name): \(Pesos.format(top.total)) de \(Pesos.format(s.total))."
        }
        var out = "Este mes lleva \(Pesos.format(s.total))."
        if let b = book.presupuesto, b > 0 {
            out += b >= s.total ? " Le quedan \(Pesos.format(b - s.total)) de su presupuesto de \(Pesos.format(b))."
                                : " Se pasó \(Pesos.format(s.total - b)) de su presupuesto de \(Pesos.format(b))."
            if s.projection > b { out += " A este ritmo cerraría en \(Pesos.format(s.projection))." }
            if let cap = s.dailyCap(budget: b) { out += " Su tope diario desde mañana: \(Pesos.format(cap))." }
        } else if s.dayOfMonth > 3 {
            out += " A este ritmo cerraría el mes en \(Pesos.format(s.projection))."
        }
        return out
    }
}
