import Foundation

/// Las horas como las dice una persona: «7 de la mañana», «3 y media de la tarde», «8 menos cuarto de la noche»,
/// no «siete cero cero» ni «tres treinta». Se aplica justo antes de hablar (el chat conserva las horas claras, «15:30»).
/// Puro: solo Foundation.
public enum SpokenTime {
    // MARK: Una hora

    /// Cómo se dice una hora (24 h): el número con los minutos, y la parte del día aparte («de la tarde»).
    struct Phrase: Equatable {
        let core: String          // «3 y media», «8 menos cuarto», «12», «medianoche»
        let period: String        // «de la tarde» (vacío para «medianoche»)
    }

    static func hourWord(_ h24: Int) -> String {
        let h12 = h24 % 12 == 0 ? 12 : h24 % 12
        return h12 == 1 ? "una" : "\(h12)"
    }

    static func period(_ h24: Int, minute: Int) -> String {
        switch h24 {
        case 0: return minute == 0 ? "" : "de la madrugada"
        case 1...4: return "de la madrugada"
        case 5...11: return "de la mañana"
        case 12: return minute == 0 ? "del mediodía" : "de la tarde"
        case 13...18: return "de la tarde"
        default: return "de la noche"
        }
    }

    static func phrase(hour24 h: Int, minute m: Int) -> Phrase {
        if h == 0, m == 0 { return Phrase(core: "medianoche", period: "") }
        let core: String
        switch m {
        case 0: core = hourWord(h)
        case 15: core = hourWord(h) + " y cuarto"
        case 30: core = hourWord(h) + " y media"
        case 45: core = hourWord((h + 1) % 24) + " menos cuarto"
        default: core = hourWord(h) + " y \(m)"
        }
        return Phrase(core: core, period: period(h, minute: m))
    }

    /// «3 y media de la tarde» (sin la preposición).
    public static func say(hour24: Int, minute: Int) -> String {
        let p = phrase(hour24: hour24, minute: minute)
        return p.period.isEmpty ? p.core : p.core + " " + p.period
    }

    /// «12 a 3 y media de la tarde» (sin el «de» del principio): para clases y huecos. Minutos desde la medianoche.
    public static func say(rangeFrom a: Int, to b: Int) -> String {
        let s = phrase(hour24: (a / 60) % 24, minute: a % 60), e = phrase(hour24: (b / 60) % 24, minute: b % 60)
        return range(s, e)
    }

    private static func range(_ s: Phrase, _ e: Phrase) -> String {
        let endText = e.period.isEmpty ? e.core : e.core + " " + e.period
        // Misma parte del día (o empieza al mediodía y acaba por la tarde): se dice una sola vez, al final.
        let same = s.period == e.period || s.period.isEmpty || (s.period == "del mediodía" && e.period == "de la tarde")
            || (s.period == "de la mañana" && e.period == "del mediodía")
        let startText = same ? s.core : (s.period.isEmpty ? s.core : s.core + " " + s.period)
        return "\(startText) a \(endText)"
    }

    // MARK: Un texto entero

    private static let side = #"(\d{1,2})(?::([0-5]\d))?(?:\s?(a\.m\.|p\.m\.|am\b|pm\b))?"#
    private static let rangeRegex = try? NSRegularExpression(
        pattern: #"(?<![\d:.])(?:(de|desde)\s+)?"# + side + #"\s*(?:[–—-]|\b(?:a|hasta)\b)\s*"# + side + #"(?![\d:])"#,
        options: [.caseInsensitive])
    private static let singleRegex = try? NSRegularExpression(
        pattern: #"(?<![\d:.])(a las |a la )?"# + side + #"(?![\d:])"#,
        options: [.caseInsensitive])

    /// Una hora leída del texto: nil si no es una hora (un número suelto como «19 de noviembre»).
    private static func clock(_ h: String?, _ m: String?, _ suffix: String?) -> (h24: Int, m: Int, suffix: String?)? {
        guard let h, let hour = Int(h) else { return nil }
        let minute = m.flatMap { Int($0) }
        let sfx = suffix.map { $0.lowercased().hasPrefix("p") ? "pm" : "am" }
        guard minute != nil || sfx != nil else { return nil }              // un número solo no es una hora
        if let sfx {
            guard (1...12).contains(hour) else { return nil }
            let h24 = sfx == "pm" ? (hour == 12 ? 12 : hour + 12) : (hour == 12 ? 0 : hour)
            return (h24, minute ?? 0, sfx)
        }
        guard (0...23).contains(hour) else { return nil }
        return (hour, minute ?? 0, nil)
    }

    private static func group(_ m: NSTextCheckingResult, _ i: Int, in s: String) -> String? {
        let r = m.range(at: i)
        return r.location == NSNotFound ? nil : Range(r, in: s).map { String(s[$0]) }
    }

    /// Cambia todas las horas del texto por su forma hablada. Lo que no es una hora no se toca.
    public static func naturalize(_ text: String) -> String {
        var s = text
        // 1) Rangos («06:45–07:00», «de 5:30 a 7:30 pm»): la parte del día se dice una sola vez.
        if let re = rangeRegex {
            for m in re.matches(in: s, range: NSRange(s.startIndex..., in: s)).reversed() {
                guard var a = clock(group(m, 2, in: s), group(m, 3, in: s), group(m, 4, in: s)),
                      let b = clock(group(m, 5, in: s), group(m, 6, in: s), group(m, 7, in: s)),
                      let whole = Range(m.range, in: s) else { continue }
                // «5:30 a 7:30 pm»: el comienzo hereda am/pm del final (salvo que así quedara después del final).
                if a.suffix == nil, let sfx = b.suffix, let h = group(m, 2, in: s).flatMap({ Int($0) }), (1...12).contains(h) {
                    func h24(_ sfx: String) -> Int { sfx == "pm" ? (h == 12 ? 12 : h + 12) : (h == 12 ? 0 : h) }
                    var cand = h24(sfx) * 60 + a.m
                    if cand > b.h24 * 60 + b.m { cand = h24(sfx == "pm" ? "am" : "pm") * 60 + a.m }
                    a = (cand / 60, cand % 60, sfx)
                }
                let lead = group(m, 1, in: s) ?? "de"
                let pa = phrase(hour24: a.h24, minute: a.m), pb = phrase(hour24: b.h24, minute: b.m)
                s.replaceSubrange(whole, with: "\(lead) \(range(pa, pb))")
            }
        }
        // 2) Horas sueltas («15:30», «7am», «a las 07:00»).
        if let re = singleRegex {
            for m in re.matches(in: s, range: NSRange(s.startIndex..., in: s)).reversed() {
                guard let c = clock(group(m, 2, in: s), group(m, 3, in: s), group(m, 4, in: s)),
                      let whole = Range(m.range, in: s) else { continue }
                var lead = group(m, 1, in: s) ?? ""
                let said = say(hour24: c.h24, minute: c.m)
                if lead == "a las ", said.hasPrefix("una") { lead = "a la " }
                s.replaceSubrange(whole, with: lead + said)
            }
        }
        // 3) La una es femenina: «a las 1 de la tarde» → «a la una de la tarde».
        s = s.replacingOccurrences(of: #"\b[Aa] las (?:1|una)(?![\d:])"#, with: "a la una", options: .regularExpression)
        s = s.replacingOccurrences(of: #"\b([Aa]) las medianoche"#, with: "$1 medianoche", options: .regularExpression)
        return s
    }
}
