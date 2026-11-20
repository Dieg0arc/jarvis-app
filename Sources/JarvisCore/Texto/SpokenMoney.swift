import Foundation

/// El dinero como se dice en Colombia: «$500.000» → «quinientos mil pesos», «$200.500» → «doscientos mil quinientos pesos».
/// La voz leía el «$» como dólares; aquí se cambia por pesos y el número en palabras justo antes de hablar (el chat conserva el «$»).
/// Puro: solo Foundation.
public enum SpokenMoney {
    private static let units = ["cero", "uno", "dos", "tres", "cuatro", "cinco", "seis", "siete", "ocho", "nueve", "diez", "once", "doce", "trece", "catorce",
                                "quince", "dieciséis", "diecisiete", "dieciocho", "diecinueve", "veinte", "veintiuno", "veintidós", "veintitrés", "veinticuatro",
                                "veinticinco", "veintiséis", "veintisiete", "veintiocho", "veintinueve"]
    private static let tens = ["", "", "", "treinta", "cuarenta", "cincuenta", "sesenta", "setenta", "ochenta", "noventa"]
    private static let hundreds = ["", "ciento", "doscientos", "trescientos", "cuatrocientos", "quinientos", "seiscientos", "setecientos", "ochocientos", "novecientos"]

    /// «uno» → «un» y «veintiuno» → «veintiún» cuando va antes de «mil», «millones» o «pesos».
    private static func unit(_ n: Int) -> String {
        switch n {
        case 1: return "un"
        case 21: return "veintiún"
        default: return units[n]
        }
    }

    private static func below1000(_ n: Int) -> String {
        if n == 100 { return "cien" }
        var parts: [String] = []
        if n >= 100 { parts.append(hundreds[n / 100]) }
        let r = n % 100
        if r > 0 {
            if r < 30 { parts.append(unit(r)) }
            else { parts.append(tens[r / 10] + (r % 10 > 0 ? " y " + unit(r % 10) : "")) }
        }
        return parts.joined(separator: " ")
    }

    /// 473670 → «cuatrocientos setenta y tres mil seiscientos setenta». Hasta 999.999.999.
    public static func words(_ n: Int) -> String? {
        guard n >= 0, n < 1_000_000_000 else { return nil }
        if n == 0 { return "cero" }
        var parts: [String] = []
        let millions = n / 1_000_000, thousands = (n / 1000) % 1000, rest = n % 1000
        if millions > 0 { parts.append(millions == 1 ? "un millón" : below1000(millions) + " millones") }
        if thousands > 0 { parts.append(thousands == 1 ? "mil" : below1000(thousands) + " mil") }
        if rest > 0 { parts.append(below1000(rest)) }
        return parts.joined(separator: " ")
    }

    /// 500000 → «quinientos mil pesos» · 1 → «un peso» · 2000000 → «dos millones de pesos».
    public static func pesos(_ n: Int) -> String? {
        guard let w = words(n) else { return nil }
        if n == 1 { return "un peso" }
        if n >= 1_000_000 && n % 1_000_000 == 0 { return w + " de pesos" }
        return w + " pesos"
    }

    private static let regex = try? NSRegularExpression(pattern: #"\$\s?(\d{1,3}(?:\.\d{3})+|\d+)(?:,(\d{1,2}))?"#)

    /// Cambia cada «$…» del texto por su forma hablada en pesos. Los centavos no se dicen (el banco los muestra, pero nadie los lee).
    public static func naturalize(_ text: String) -> String {
        guard let re = regex else { return text }
        var s = text
        for m in re.matches(in: s, range: NSRange(s.startIndex..., in: s)).reversed() {
            guard let whole = Range(m.range, in: s), let r = Range(m.range(at: 1), in: s) else { continue }
            let digits = s[r].replacingOccurrences(of: ".", with: "")
            var value = Double(digits) ?? -1
            if let c = Range(m.range(at: 2), in: s), let cents = Double("0." + s[c].padding(toLength: 2, withPad: "0", startingAt: 0)), cents >= 0.5 { value += 1 }
            guard value >= 0, let spoken = pesos(Int(value)) else { continue }
            s.replaceSubrange(whole, with: spoken)
        }
        return s
    }
}
