import Foundation

// MARK: - «Estas tres compras son del 19, las del 20 son estas dos»
//
// Cuando una compra se anota con el día equivocado (de madrugada, «hoy» era en realidad ayer…), Jarvis la lista NUMERADA y tú dices
// «la 1, 2 y 3 son del 19». Sale una tarjeta con antes → después y SOLO con tu clic se cambia el día.
// Lo que cambia es el «día real» de la compra (`Gasto.dia`); la hora en que la anotaste (`Gasto.fecha`) no se toca, así lo disponible
// sigue restando bien. Puro: solo Foundation.

/// Una compra que cambia de día (lo que muestra la tarjeta y lo que se guarda al confirmar).
public struct ExpenseMove: Hashable, Sendable {
    public var id: UUID
    public var label: String
    public var amount: Int
    public var from: Date
    public var to: Date
    public init(id: UUID, label: String, amount: Int, from: Date, to: Date) {
        self.id = id; self.label = label; self.amount = amount; self.from = from; self.to = to
    }
}

public enum ExpenseDateFix {
    private static func fold(_ s: String) -> [String] { ProjectBook.words(s) }

    private static func noon(_ d: Date, _ cal: Calendar) -> Date { cal.date(bySettingHour: 12, minute: 0, second: 0, of: d) ?? d }

    /// «ayer», «anteayer», «del 19», «el 19», «al 19», «día 19»: qué día es (a mediodía) y qué palabra numérica se gastó en decirlo.
    /// Un número mayor que el día de hoy se entiende del mes pasado; un día que no existe en ese mes no vale.
    private static func dayRef(_ w: [String], now: Date, calendar cal: Calendar) -> (day: Date, nameIndex: Int?)? {
        if w.contains("anteayer") || w.contains("antier") { return (noon(cal.date(byAdding: .day, value: -2, to: now) ?? now, cal), nil) }
        if w.contains("ayer") { return (noon(cal.date(byAdding: .day, value: -1, to: now) ?? now, cal), nil) }
        for i in 0..<w.count where ["del", "el", "al", "dia"].contains(w[i]) && i + 1 < w.count {
            guard let n = Int(w[i + 1]), (1...31).contains(n) else { continue }
            let today = cal.component(.day, from: now)
            let base = n <= today ? now : (cal.date(byAdding: .month, value: -1, to: now) ?? now)
            var c = cal.dateComponents([.year, .month], from: base)
            guard n <= (cal.range(of: .day, in: .month, for: base)?.count ?? 28) else { continue }
            c.day = n; c.hour = 12
            if let d = cal.date(from: c) { return (d, i + 1) }
        }
        return nil
    }

    /// «¿qué compras tengo del 20?», «¿qué gasté ayer?», «mis gastos de anteayer»: de qué día pregunta (nil si no pregunta por un día).
    public static func askedDay(_ text: String, now: Date, calendar cal: Calendar = .current) -> Date? {
        let w = fold(text)
        let t = " " + w.joined(separator: " ") + " "
        guard [" compras", " gastos", " gaste", " gasto ", " gastado", " anotad", " anotaste", " compre"].contains(where: { t.contains($0) }) else { return nil }
        if let r = dayRef(w, now: now, calendar: cal) { return r.day }
        // «hoy» solo para listar («¿qué compras tengo de hoy?»): «¿cuánto gasté hoy?» ya tiene su respuesta con el total.
        if w.contains("hoy"), !w.contains("cuanto"), t.contains(" compras") || t.contains(" gastos") { return noon(now, cal) }
        return nil
    }

    private static func label(_ day: Date, now: Date, _ f: DateFormatter, _ cal: Calendar) -> (name: String, long: String) {
        let long = f.string(from: day)
        if cal.isDate(day, inSameDayAs: now) { return ("hoy", long) }
        if let y = cal.date(byAdding: .day, value: -1, to: now), cal.isDate(day, inSameDayAs: y) { return ("ayer", long) }
        if let a = cal.date(byAdding: .day, value: -2, to: now), cal.isDate(day, inSameDayAs: a) { return ("anteayer", long) }
        return ("el \(cal.component(.day, from: day))", long)
    }

    /// Las compras de ese día, numeradas, con su hora. `ids` va en el mismo orden que los números.
    public static func listing(book: GastoBook, day: Date, now: Date, calendar cal: Calendar = .current) -> (text: String, ids: [UUID]) {
        let f = DateFormatter(); f.locale = Locale(identifier: "es_ES"); f.dateFormat = "d 'de' MMMM"
        let h = DateFormatter(); h.locale = Locale(identifier: "es_ES"); h.dateFormat = "h:mm a"
        let (name, long) = label(day, now: now, f, cal)
        let rows = book.gastos.filter { cal.isDate($0.diaReal, inSameDayAs: day) }.sorted { $0.fecha < $1.fecha }
        guard !rows.isEmpty else {
            return ("Del \(long) (\(name)) no tengo ningún gasto anotado, señor. Si gastó algo, dígame «gasté 38 mil en almuerzo \(name)» o arrástreme la captura de la tarjeta y lo anoto.", [])
        }
        let total = rows.reduce(0) { $0 + $1.monto }
        var lines = ["Del \(long) (\(name)) tengo \(rows.count == 1 ? "1 compra" : "\(rows.count) compras"), en total \(Pesos.format(total)):"]
        for (i, r) in rows.enumerated() {
            let what = r.nota.trimmingCharacters(in: .whitespaces).isEmpty ? r.categoria.lowercased() : r.nota
            lines.append("\(i + 1)) \(what) \(Pesos.format(r.monto)) · \(h.string(from: r.fecha))")
        }
        return (lines.joined(separator: "\n"), rows.map(\.id))
    }

    /// «la 1, 2 y 3 son del 19», «la 2 es de ayer», «todas son del 19», «pásalas al 19»: qué números van a qué día.
    public struct Move: Equatable {
        public var numbers: [Int]
        public var all: Bool
        public var target: Date
    }

    private static let verbs: Set<String> = ["son", "eran", "fueron", "es", "era", "pasa", "pasalas", "pasalos", "pasalo", "pasala", "mueve", "muevelas",
                                             "muevelos", "cambia", "cambialas", "cambialos", "ponlas", "ponlos", "ponle", "ponles"]
    private static let ordinals: [String: Int] = ["primera": 1, "primero": 1, "segunda": 2, "segundo": 2, "tercera": 3, "tercero": 3,
                                                   "cuarta": 4, "cuarto": 4, "quinta": 5, "quinto": 5]

    /// «la uno», «la dos y la tres»: con palabras. Solo cuenta si va después de «la/las/el/los/y» (así «estas dos son del 19» no se toma como «la 2»).
    private static let cardinals: [String: Int] = ["uno": 1, "una": 1, "dos": 2, "tres": 3, "cuatro": 4, "cinco": 5, "seis": 6, "siete": 7,
                                                    "ocho": 8, "nueve": 9, "diez": 10]
    private static let beforeCardinal: Set<String> = ["la", "las", "el", "los", "y", "e", "numero", "compra"]

    /// ¿Parece «estas son de otro día» (un verbo y un día), aunque no diga cuáles? Sirve para preguntar «¿cuáles?» en vez de no entender.
    public static func looksLikeMove(_ text: String, now: Date, calendar cal: Calendar = .current) -> Bool {
        let w = fold(text)
        return w.contains(where: { verbs.contains($0) }) && dayRef(w, now: now, calendar: cal) != nil
    }

    public static func parseMove(_ text: String, now: Date, calendar cal: Calendar = .current) -> Move? {
        let w = fold(text)
        guard w.contains(where: { verbs.contains($0) }), let ref = dayRef(w, now: now, calendar: cal) else { return nil }
        var numbers: [Int] = []
        for (i, word) in w.enumerated() where i != ref.nameIndex {
            if let n = Int(word), (1...99).contains(n) { numbers.append(n) }
            else if let n = ordinals[word] { numbers.append(n) }
            else if let n = cardinals[word], i > 0, beforeCardinal.contains(w[i - 1]) { numbers.append(n) }
        }
        let all = w.contains("todas") || w.contains("todos")
        guard all || !numbers.isEmpty else { return nil }
        return Move(numbers: Array(Set(numbers)).sorted(), all: all, target: ref.day)
    }
}
