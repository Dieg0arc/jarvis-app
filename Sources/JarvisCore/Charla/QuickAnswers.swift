import Foundation

/// Respuestas a preguntas directas sobre tu día, calculadas por código con tus datos reales.
/// Un modelo pequeño se inventa tareas o se equivoca contando; el código no. Y contesta al instante.
/// Devuelve nil si la frase no es una de estas preguntas: entonces sigue el camino normal (el modelo).
public enum QuickAnswers {
    private static func words(_ s: String) -> String { " " + MorningRoutine.words(s).joined(separator: " ") + " " }

    private static func has(_ t: String, _ any: [String]) -> Bool { any.contains { t.contains($0) } }

    private static func time(_ d: Date) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "HH:mm"
        return f.string(from: d)
    }

    public static func answer(_ text: String, now: Date, tasks: [TaskItem], events: [CalEvent],
                              calendar: CalendarAccess, slots: [FreeSlots.Slot] = []) -> String? {
        // Las órdenes («marca…», «crea…») NO son preguntas: van al camino de órdenes.
        if Intent.isCommand(text) || Intent.isDelete(text) { return nil }
        let t = words(text)
        let pending = tasks.filter { !$0.done }
        let g = Briefing.group(pending, now: now)

        // La hora y el día
        if has(t, [" que hora es", " dime la hora"]) {
            return "Son las \(time(now)), señor."
        }
        if has(t, [" que dia es hoy", " que fecha es hoy", " en que dia estamos"]) {
            return "Hoy es \(spanishDate(now).lowercased()), señor."
        }

        // Con qué empezar / lo más urgente
        if has(t, ["mas urgente", "mas importante", "debo hacer primero", "con que empiezo", "con que comienzo",
                   "que hago ahora", " que sigue", "por donde empiezo", "por donde comienzo", "que me recomiendas"]) {
            guard let s = DayBrief.suggestion(now: now, tasks: pending, slots: slots) else {
                return "No tiene tareas pendientes, señor. Tiene el día libre."
            }
            return "Le sugiero \(s.title): \(s.reason)."
        }

        // Vencidas
        if has(t, ["vencidas", "vencido", "atrasadas", "atrasado", "se me paso"]) {
            if g.overdue.isEmpty { return "No tiene nada vencido, señor." }
            return (g.overdue.count == 1 ? "Tiene una tarea vencida: " : "Tiene \(g.overdue.count) tareas vencidas: ")
                + DayBrief.list(g.overdue.map { $0.title }, max: 4) + "."
        }

        // Cuántas / cuáles tareas
        if has(t, ["cuantas tareas", "que tareas tengo", "mis tareas", "tareas pendientes", "que tengo pendiente",
                   "que me falta", "que tengo que hacer"]) {
            if pending.isEmpty { return "No tiene tareas pendientes, señor." }
            var s = pending.count == 1 ? "Tiene una tarea pendiente" : "Tiene \(pending.count) tareas pendientes"
            let top = DayBrief.prioritized(pending, now: now).prefix(3).map { $0.title }
            s += ". Las primeras: " + DayBrief.list(Array(top)) + "."
            return s
        }

        // Agenda y huecos
        if has(t, ["reuniones", "mi agenda", " eventos", "que tengo en el calendario", "tengo citas", "que tengo en la agenda"]) {
            switch calendar {
            case .denied, .unknown: return "Todavía no puedo leer su calendario, señor. Revise el permiso en Ajustes del Sistema."
            case .granted:
                let upcoming = events.filter { !$0.allDay && $0.end > now }.sorted { $0.start < $1.start }
                if upcoming.isEmpty { return "No le quedan eventos hoy, señor." }
                return (upcoming.count == 1 ? "Le queda un evento: " : "Le quedan \(upcoming.count) eventos: ")
                    + DayBrief.list(upcoming.prefix(4).map { "\($0.title) a las \(time($0.start))" }, max: 4) + "."
            }
        }
        if has(t, ["cuando estoy libre", "tengo tiempo libre", "huecos libres", "hueco libre", "cuando puedo"]) {
            guard calendar == .granted else { return "Todavía no puedo leer su calendario, señor." }
            if slots.isEmpty { return "No le queda ningún hueco libre de 30 minutos o más hoy, señor." }
            return "Está libre " + DayBrief.list(slots.prefix(3).map { "de \(time($0.start)) a \(time($0.end))" }) + "."
        }
        return nil
    }
}
