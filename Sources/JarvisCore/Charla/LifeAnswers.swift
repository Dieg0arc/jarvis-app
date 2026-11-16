import Foundation

/// Respuestas sobre tu libreta (suscripciones, clases, gimnasio), calculadas por código con tus datos reales.
/// Igual que `QuickAnswers`: devuelve nil si la frase no es de estas preguntas, y entonces sigue el camino normal.
public enum LifeAnswers {
    private static func words(_ s: String) -> String { " " + MorningRoutine.words(s).joined(separator: " ") + " " }
    private static func has(_ t: String, _ any: [String]) -> Bool { any.contains { t.contains($0) } }

    public static func answer(_ text: String, now: Date, book: LifeBook, calendar: Calendar = .current) -> String? {
        let t = words(text)

        // Cobros (va primero: «cuándo pago SmartFit» es de cobros, no de gimnasio)
        if has(t, [" suscripcion", " suscripciones", " cobros ", " cobran ", " cobra ", " cuando pago", " cuando las pago",
                   " cuanto pago", " cuanto gasto", " cuanto me cobran"]) {
            return book.chargesText(now: now, calendar: calendar)
        }

        // «¿Estoy en clase?» y «¿cuál es mi próxima clase?»: un sí o un no, no la lista del día.
        if has(t, [" estoy en clase", " tengo clase ahora", " tengo clase ya", " en clase ahora", " en clase ya", " proxima clase",
                   " siguiente clase", " que clase sigue", " cual clase sigue", " mi proxima materia"]) {
            return inClass(now: now, book: book, calendar: calendar)
        }

        let wantsClasses = has(t, [" materias", " materia ", " clases", " clase ", " horario"])
        let wantsGym = has(t, [" gym ", " gimnasio", " entreno", " entrenar", " rutina de ejercicio"])
        guard wantsClasses || wantsGym else { return nil }
        // Dos asuntos a la vez: se contestan los dos.
        var parts: [String] = []
        if wantsClasses { parts.append(schedule("clase", book.classes, t: t, now: now, calendar: calendar)) }
        if wantsGym { parts.append(schedule("gimnasio", book.gym, t: t, now: now, calendar: calendar)) }
        return parts.joined(separator: "\n")
    }

    private static func inClass(now: Date, book: LifeBook, calendar: Calendar) -> String {
        let m = calendar.component(.hour, from: now) * 60 + calendar.component(.minute, from: now)
        if let c = book.currentClass(now: now, calendar: calendar) {
            if m < (c.startMinutes ?? 0) { return "Todavía no, señor, pero su clase «\(c.name)» empieza a las \(LifeBook.at(c.startMinutes ?? 0))." }
            return "Sí, señor: está en clase de «\(c.name)» (\(LifeBook.range(c))). Dígame «ejecuta universidad» para abrir Moodle, Q10 y GitHub."
        }
        guard let n = book.nextClass(after: now, calendar: calendar) else { return "No, señor, y no veo más clases en los próximos 7 días." }
        let at = LifeBook.at(n.slot.startMinutes ?? 0)
        let hour = at.hasPrefix("1 ") || at.hasPrefix("1:") ? "a la \(at)" : "a las \(at)"
        return "No, señor. Su próxima clase es «\(n.slot.name)»: \(label(n.day, now: now, calendar: calendar).lowercased()) \(hour)."
    }

    /// De qué día se habla: hoy (por defecto), mañana, un día con nombre o toda la semana.
    private static func days(_ t: String, now: Date, calendar: Calendar) -> (days: [Date], week: Bool) {
        let today = calendar.startOfDay(for: now)
        func plus(_ n: Int) -> Date { calendar.date(byAdding: .day, value: n, to: today) ?? today }
        if has(t, [" semana", " cada dia"]) { return ((0..<7).map(plus), true) }
        if has(t, [" pasado manana"]) { return ([plus(2)], false) }
        if has(t, [" manana"]) { return ([plus(1)], false) }
        for (code, wd) in LifeBook.weekdays {
            let name = Intent.fold(LifeBook.dayNames[wd])
            if t.contains(" \(name) ") || t.contains(" \(code) ") {
                // La próxima vez que cae ese día (hoy cuenta).
                let todayWd = calendar.component(.weekday, from: today)
                return ([plus((wd - todayWd + 7) % 7)], false)
            }
        }
        return ([today], false)
    }

    private static func label(_ day: Date, now: Date, calendar: Calendar) -> String {
        let diff = calendar.dateComponents([.day], from: calendar.startOfDay(for: now), to: day).day ?? 0
        if diff == 0 { return "Hoy" }
        if diff == 1 { return "Mañana" }
        return "El " + LifeBook.dayNames[calendar.component(.weekday, from: day)]
    }

    private static func schedule(_ what: String, _ list: [LifeBook.Slot], t: String, now: Date, calendar: Calendar) -> String {
        let (ds, week) = days(t, now: now, calendar: calendar)
        let isClass = what == "clase"
        let book = LifeBook(classes: isClass ? list : [], gym: isClass ? [] : list)
        func slots(_ d: Date) -> [LifeBook.Slot] { isClass ? book.classes(on: d, calendar: calendar) : book.gym(on: d, calendar: calendar) }

        if week {
            let rows = ds.compactMap { d -> String? in
                let s = slots(d)
                return s.isEmpty ? nil : "• \(label(d, now: now, calendar: calendar)): \(LifeBook.describe(s))"
            }
            if rows.isEmpty { return isClass ? "No tiene clases anotadas esta semana, señor." : "No tiene gimnasio anotado esta semana, señor." }
            return (isClass ? "Sus clases de esta semana, señor:\n" : "Su gimnasio de esta semana, señor:\n") + rows.joined(separator: "\n")
        }
        let d = ds[0]
        let s = slots(d)
        let l = label(d, now: now, calendar: calendar)
        if s.isEmpty { return isClass ? "\(l) no tiene clases, señor." : "\(l) no tiene gimnasio, señor." }
        return isClass ? "\(l) tiene: \(LifeBook.describe(s)), señor." : "\(l) le toca: \(LifeBook.describe(s)), señor."
    }
}
