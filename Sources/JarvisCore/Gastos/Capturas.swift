import Foundation

// MARK: - Leer capturas de la app del banco (el texto ya leído por el OCR del Mac; aquí solo se entiende, sin tocar nada)
//
// Tres pantallas: las compras de la tarjeta (nombre a la izquierda, monto a la derecha, fecha en el encabezado), las cajitas
// de ahorro y el resumen de la tarjeta (deuda, corte, cupo). Se reconocen por su posición en pantalla, no por adivinar.
// Puro: solo Foundation.

/// Un pedazo de texto leído de la imagen. `x` e `y` van de 0 a 1 (y = 0 es arriba).
public struct OCRLine: Equatable, Sendable {
    public let text: String
    public let x: Double
    public let y: Double
    public init(_ text: String, x: Double, y: Double) { self.text = text; self.x = x; self.y = y }
}

/// Una compra de la tarjeta tal como se ve en la pantalla.
public struct CardPurchase: Equatable, Hashable, Sendable {
    public var merchant: String
    public var amount: Int
    public var minutes: Int?          // hora del día, en minutos desde la medianoche
    public var day: Date?             // nil: la pantalla empezaba después del encabezado de la fecha
    public var pending: Bool          // «En proceso»: todavía no es una compra de verdad
}

public struct Cajita: Codable, Equatable, Hashable, Sendable {
    public var name: String
    public var saldo: Double
    public init(name: String, saldo: Double) { self.name = name; self.saldo = saldo }
}

public struct CardSummary: Codable, Equatable, Hashable, Sendable {
    public var name: String
    public var deuda: Double
    public var cupo: Double?
    public var corteDia: Int?
    public var corteMes: Int?
    public init(name: String = "Tarjeta de crédito", deuda: Double, cupo: Double? = nil, corteDia: Int? = nil, corteMes: Int? = nil) {
        self.name = name; self.deuda = deuda; self.cupo = cupo; self.corteDia = corteDia; self.corteMes = corteMes
    }
}

public enum CaptureScan: Equatable, Sendable {
    case purchases([CardPurchase])
    /// Las cajitas y el total que dice la pantalla (para comprobar que la suma cuadra).
    case cajitas([Cajita], total: Double?)
    case card(CardSummary)
    case unknown
}

public enum CaptureReader {
    private static let months = ["ene": 1, "feb": 2, "mar": 3, "abr": 4, "may": 5, "jun": 6, "jul": 7, "ago": 8, "sep": 9, "oct": 10, "nov": 11, "dic": 12]
    private static let weekdays = ["domingo": 1, "lunes": 2, "martes": 3, "miercoles": 4, "jueves": 5, "viernes": 6, "sabado": 7]

    static func fold(_ s: String) -> String { s.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "es_ES")).lowercased() }

    /// «$15.800,00» → 15800 · «$ 920.770,40» → 920770,4 · «$473.670,00» → 473670. Puntos de miles y coma decimal (Colombia).
    public static func pesos(_ s: String) -> Double? {
        guard let re = try? NSRegularExpression(pattern: #"\$\s?(\d{1,3}(?:\.\d{3})*(?:,\d{1,2})?|\d+(?:,\d{1,2})?)"#),
              let m = re.firstMatch(in: s, range: NSRange(s.startIndex..., in: s)), let r = Range(m.range(at: 1), in: s) else { return nil }
        return Double(String(s[r]).replacingOccurrences(of: ".", with: "").replacingOccurrences(of: ",", with: "."))
    }

    private static func isAmountOnly(_ s: String) -> Bool {
        s.range(of: #"^\$\s?\d[\d.,]*$"#, options: .regularExpression) != nil
    }

    private static func timeOfDay(_ s: String) -> Int? {
        guard let re = try? NSRegularExpression(pattern: #"^(\d{1,2}):(\d{2})"#),
              let m = re.firstMatch(in: s, range: NSRange(s.startIndex..., in: s)),
              let h = Range(m.range(at: 1), in: s).flatMap({ Int(s[$0]) }), let mi = Range(m.range(at: 2), in: s).flatMap({ Int(s[$0]) }),
              (0...23).contains(h), (0...59).contains(mi) else { return nil }
        return h * 60 + mi
    }

    /// Un encabezado de fecha: «06 nov», «Ayer», «Hoy», «Martes». Devuelve el día (a las 00:00).
    /// `before`: un día de la semana («Jueves») es el último jueves ANTERIOR a este día. La lista va de lo más nuevo a lo más viejo, así
    /// que es el encabezado de arriba; si no hay, es hoy. (Un «Jueves» debajo de un «Sábado» es el jueves de antes de ese sábado.)
    public static func header(_ text: String, today: Date, before: Date? = nil, calendar cal: Calendar = .current) -> Date? {
        let f = fold(text).trimmingCharacters(in: .whitespaces)
        let start = cal.startOfDay(for: today)
        if f == "hoy" { return start }
        if f == "ayer" { return cal.date(byAdding: .day, value: -1, to: start) }
        if let wd = weekdays[f] {
            // El banco escribe «Hoy» y «Ayer» aparte: un día de la semana nunca es ninguno de los dos (un «Jueves» siendo viernes es el 12).
            let limit = before ?? cal.date(byAdding: .day, value: -1, to: start) ?? start
            var delta = (cal.component(.weekday, from: limit) - wd + 7) % 7
            if delta == 0 { delta = 7 }
            return cal.date(byAdding: .day, value: -delta, to: limit)
        }
        guard let re = try? NSRegularExpression(pattern: #"^(\d{1,2})\s+([a-z]{3})\.?$"#),
              let m = re.firstMatch(in: f, range: NSRange(f.startIndex..., in: f)),
              let d = Range(m.range(at: 1), in: f).flatMap({ Int(f[$0]) }),
              let mo = Range(m.range(at: 2), in: f).flatMap({ months[String(f[$0])] }) else { return nil }
        var comps = DateComponents(year: cal.component(.year, from: start), month: mo, day: d)
        guard var date = cal.date(from: comps) else { return nil }
        if date > start { comps.year = (comps.year ?? 0) - 1; date = cal.date(from: comps) ?? date }     // «30 dic» en enero es del año pasado
        return date
    }

    public static func read(_ input: [OCRLine], today: Date, calendar cal: Calendar = .current) -> CaptureScan {
        let lines = input.sorted { $0.y != $1.y ? $0.y < $1.y : $0.x < $1.x }
        let all = fold(lines.map(\.text).joined(separator: " "))
        if all.contains("deuda total") { return readCard(lines) }
        if all.contains("total agregado") || all.contains("cajitas") { return readCajitas(lines) }
        let amounts = lines.filter { $0.x > 0.6 && isAmountOnly($0.text) }
        if !amounts.isEmpty { return readPurchases(lines, today: today, calendar: cal) }
        return .unknown
    }

    // MARK: Resumen de la tarjeta

    private static func readCard(_ lines: [OCRLine]) -> CaptureScan {
        var deuda: Double?, cupo: Double?, dia: Int?, mes: Int?
        for (i, l) in lines.enumerated() {
            let f = fold(l.text)
            if f.contains("deuda total") {
                deuda = pesos(l.text) ?? lines.dropFirst(i + 1).prefix(3).lazy.compactMap { pesos($0.text) }.first
            }
            if f.contains("cupo disponible") { cupo = pesos(l.text) ?? lines.dropFirst(i + 1).prefix(2).lazy.compactMap { pesos($0.text) }.first }
            if let re = try? NSRegularExpression(pattern: #"corte\s+(\d{1,2})\s+([a-z]{3})"#),
               let m = re.firstMatch(in: f, range: NSRange(f.startIndex..., in: f)) {
                dia = Range(m.range(at: 1), in: f).flatMap { Int(f[$0]) }
                mes = Range(m.range(at: 2), in: f).flatMap { months[String(f[$0])] }
            }
        }
        guard let deuda else { return .unknown }
        return .card(CardSummary(deuda: deuda, cupo: cupo, corteDia: dia, corteMes: mes))
    }

    // MARK: Cajitas

    private static func readCajitas(_ lines: [OCRLine]) -> CaptureScan {
        var total: Double?
        if let i = lines.firstIndex(where: { fold($0.text).contains("total agregado") }) {
            total = lines.dropFirst(i + 1).prefix(2).lazy.compactMap { pesos($0.text) }.first
        }
        let from = lines.first { fold($0.text).contains("total agregado") }?.y ?? 0
        var out: [Cajita] = []
        var name: [String] = []
        for l in lines where l.y > from + 0.05 && l.x > 0.25 && l.x < 0.45 {
            let t = l.text.trimmingCharacters(in: .whitespaces)
            if t.hasPrefix("$") {
                // Solo cuenta como saldo si ya venía un nombre; el «↑ $ 103.712,32» de lo que ha crecido no lleva nombre antes.
                guard !name.isEmpty, let v = pesos(t) else { continue }
                out.append(Cajita(name: name.joined(separator: " "), saldo: v))
                name = []
            } else if pesos(t) != nil || t.contains("%") {
                continue                      // el aumento («T$ 103.712,32») o la tasa («9,35%»)
            } else if !t.isEmpty {
                name.append(t)
            }
        }
        return out.isEmpty ? .unknown : .cajitas(out, total: total)
    }

    // MARK: Compras

    private static func readPurchases(_ lines: [OCRLine], today: Date, calendar cal: Calendar) -> CaptureScan {
        // Los encabezados, de arriba abajo: cada uno es más viejo que el anterior (la lista va de lo más nuevo a lo más viejo).
        var headers: [(y: Double, day: Date)] = []
        var previous: Date?
        for l in lines where l.x < 0.12 {
            guard let d = header(l.text, today: today, before: previous, calendar: cal) else { continue }
            headers.append((l.y, d))
            previous = d
        }
        var out: [CardPurchase] = []
        for a in lines where a.x > 0.6 && isAmountOnly(a.text) {
            guard let value = pesos(a.text),
                  let merchant = lines.filter({ $0.x > 0.12 && $0.x < 0.4 && abs($0.y - a.y) <= 0.015 && timeOfDay($0.text) == nil })
                    .min(by: { abs($0.y - a.y) < abs($1.y - a.y) }) else { continue }
            let timeLine = lines.first { $0.x > 0.12 && $0.x < 0.4 && $0.y > merchant.y + 0.008 && $0.y < merchant.y + 0.05 && timeOfDay($0.text) != nil }
            let day = headers.last(where: { $0.y < a.y })?.day
            out.append(CardPurchase(merchant: merchant.text.trimmingCharacters(in: .whitespaces), amount: Int(value.rounded()),
                                    minutes: timeLine.flatMap { timeOfDay($0.text) }, day: day,
                                    pending: timeLine.map { fold($0.text).contains("proceso") } ?? false))
        }
        return out.isEmpty ? .unknown : .purchases(out)
    }
}

// MARK: - Juntar varias capturas (se repiten entre sí) y convertirlas en gastos

public struct ImportResult: Equatable {
    public var expenses: [ExpenseDraft]
    public var pending: Int         // «En proceso»: no se cuentan todavía
    public var undated: Int         // no se pudo saber su fecha
}

public enum CardImport {
    private static func key(_ p: CardPurchase) -> String { "\(CaptureReader.fold(p.merchant))|\(p.amount)|\(p.minutes ?? -1)" }

    /// Junta las compras de varias capturas. Una misma compra que sale en dos capturas cuenta una vez, y si en una de ellas se veía la
    /// fecha, esa fecha vale para la otra. Lo «En proceso» y lo que no tiene fecha NO se cuenta (se avisa).
    public static func merge(_ scans: [[CardPurchase]], source: String = "Tarjeta", calendar cal: Calendar = .current) -> ImportResult {
        var order: [String] = []
        var byKey: [String: CardPurchase] = [:]
        for list in scans {
            for p in list {
                let k = key(p)
                if let have = byKey[k] {
                    if have.day == nil, p.day != nil { byKey[k]?.day = p.day }
                    // La misma compra a la misma hora en DOS días distintos sí son dos compras (se distingue por la fecha).
                    else if let d1 = have.day, let d2 = p.day, d1 != d2 {
                        let k2 = k + "|" + String(d2.timeIntervalSince1970)
                        if byKey[k2] == nil { order.append(k2); byKey[k2] = p }
                    }
                } else { order.append(k); byKey[k] = p }
            }
        }
        var res = ImportResult(expenses: [], pending: 0, undated: 0)
        for k in order {
            guard let p = byKey[k] else { continue }
            if p.pending { res.pending += 1; continue }
            guard let day = p.day else { res.undated += 1; continue }
            let date = cal.date(byAdding: .minute, value: p.minutes ?? 12 * 60, to: day) ?? day
            res.expenses.append(ExpenseDraft(amount: p.amount, category: ExpenseCategory.guess(p.merchant), note: p.merchant, date: date, source: source))
        }
        res.expenses.sort { $0.date < $1.date }
        return res
    }
}
