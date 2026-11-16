import Foundation

// MARK: - Días con nombre ("mañana", "el lunes"): los calcula el código, no el modelo
//
// Un modelo pequeño se equivoca contando días de la semana (ejemplo real: «el lunes» → martes).
// Por eso, cuando la frase nombra UN solo día, el código corrige la fecha que propuso el modelo.
// Solo corrige cuando el modelo ya puso una fecha: nunca inventa una.

extension Intent {
    private static let weekdayNumbers: [String: Int] = [   // Calendar: 1 = domingo … 7 = sábado
        "domingo": 1, "lunes": 2, "martes": 3, "miercoles": 4, "jueves": 5, "viernes": 6, "sabado": 7,
    ]

    /// Las frases que hablan de la parte del día («de la mañana») no nombran el día de mañana.
    private static func withoutMorningPhrases(_ t: String) -> String {
        var s = t
        for p in ["de la manana", "en la manana", "por la manana", "esta manana", "la manana", "de manana temprano"] {
            s = s.replacingOccurrences(of: p, with: " ")
        }
        return s
    }

    /// El día que nombra la frase, o nil si no nombra ninguno o nombra varios (ambiguo).
    /// Un día de la semana es su próxima vez: si hoy es lunes, «el lunes» es el de la semana que viene.
    public static func namedDay(_ text: String, now: Date) -> Date? {
        var t = " " + withoutMorningPhrases(fold(text).lowercased()) + " "
        t = t.replacingOccurrences(of: "pasado manana", with: " pasadomanana ")
        let pattern = #"\b(hoy|pasadomanana|manana|lunes|martes|miercoles|jueves|viernes|sabado|domingo)\b"#
        guard let re = try? NSRegularExpression(pattern: pattern) else { return nil }
        let found = Set(re.matches(in: t, range: NSRange(t.startIndex..., in: t)).compactMap { m -> String? in
            Range(m.range(at: 1), in: t).map { String(t[$0]) }
        })
        guard found.count == 1, let word = found.first else { return nil }

        let cal = Calendar.current
        let today = cal.startOfDay(for: now)
        switch word {
        case "hoy": return today
        case "manana": return cal.date(byAdding: .day, value: 1, to: today)
        case "pasadomanana": return cal.date(byAdding: .day, value: 2, to: today)
        default:
            guard let target = weekdayNumbers[word] else { return nil }
            let current = cal.component(.weekday, from: today)
            var delta = (target - current + 7) % 7
            if delta == 0 { delta = 7 }
            return cal.date(byAdding: .day, value: delta, to: today)
        }
    }

    /// La hora, solo cuando la frase la deja clara: con la parte del día («5 de la tarde», «8 pm»)
    /// o en formato de 24 horas («17:30»). Sin eso, se respeta la hora que puso el modelo.
    public static func clearTime(_ text: String) -> (hour: Int, minute: Int)? {
        let t = fold(text).lowercased()
        let words = #"[a-z0-9]+(?: y [a-z]+)?"#
        let pattern = #"\ba las\s+("# + words + #")(?::(\d{2}))?\s*(am|pm|a\.?\s?m\.?|p\.?\s?m\.?|de la manana|de la tarde|de la noche|del mediodia)?"#
        guard let re = try? NSRegularExpression(pattern: pattern),
              let m = re.firstMatch(in: t, range: NSRange(t.startIndex..., in: t)),
              let r1 = Range(m.range(at: 1), in: t), var hour = number(String(t[r1])) else { return nil }
        var minute = 0
        if let r2 = Range(m.range(at: 2), in: t), let mm = Int(t[r2]) { minute = mm }
        var period = ""
        if let r3 = Range(m.range(at: 3), in: t) {
            period = String(t[r3]).replacingOccurrences(of: ".", with: "").replacingOccurrences(of: " ", with: "")
        }
        guard (0...23).contains(hour), (0...59).contains(minute) else { return nil }
        switch period {
        case "pm", "detarde", "delatarde":
            if hour < 12 { hour += 12 }
        case "denoche", "delanoche":
            if hour < 12 { hour += 12 }
            if hour == 24 { hour = 0 }
        case "am", "demanana", "delamanana":
            if hour == 12 { hour = 0 }
        case "delmediodia":
            hour = 12
        case "":
            guard hour >= 13 else { return nil }        // «a las 5» sin más: ambiguo, manda el modelo
        default:
            return nil
        }
        return (hour, minute)
    }

    /// La fecha final: la del modelo, con el día (y la hora, si es clara) corregidos por las palabras del usuario.
    /// Devuelve nil si no hay nada que corregir.
    public static func dueFromWords(_ text: String, now: Date, modelDue: String?) -> String? {
        guard let modelDue, let base = DueFormat.parse(modelDue), let day = namedDay(text, now: now) else { return nil }
        let cal = Calendar.current
        let timeParts = cal.dateComponents([.hour, .minute], from: base)
        let time = clearTime(text) ?? (timeParts.hour ?? 9, timeParts.minute ?? 0)
        guard let fixed = cal.date(bySettingHour: time.0, minute: time.1, second: 0, of: day) else { return nil }
        let result = DueFormat.string(fixed)
        return result == modelDue ? nil : result
    }
}
