import Foundation

/// Lo que Jarvis le cuenta del día y cómo le propone empezar. Todo lo calcula el código con tus datos reales:
/// el modelo no inventa tareas, horas ni huecos.
public enum DayBrief {
    /// Con qué tarea conviene empezar, y por qué.
    public struct Suggestion: Equatable, Sendable {
        public let title: String
        public let reason: String
        public let rid: String
        public init(title: String, reason: String, rid: String) {
            self.title = title; self.reason = reason; self.rid = rid
        }
    }

    // MARK: Piezas

    private static func time(_ d: Date) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "HH:mm"
        return f.string(from: d)
    }

    /// «21 de noviembre»: para decirse en voz alta (la abreviatura «21 nov» se leería mal).
    private static func longDay(_ d: Date) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "es_ES")
        f.dateFormat = "d 'de' MMMM"
        return f.string(from: d)
    }

    /// Una hora «de verdad»: una tarea de hoy sin hora aparece a las 00:00 y eso no se dice.
    private static func hasRealTime(_ d: Date) -> Bool {
        let c = Calendar.current.dateComponents([.hour, .minute], from: d)
        return (c.hour ?? 0) != 0 || (c.minute ?? 0) != 0
    }

    /// «A, B y C» / «A, B, C y 2 más».
    static func list(_ names: [String], max: Int = 3) -> String {
        let shown = Array(names.prefix(max))
        let extra = names.count - shown.count
        var parts = shown
        if extra > 0 { parts.append("\(extra) más") }
        guard parts.count > 1 else { return parts.first ?? "" }
        return parts.dropLast().joined(separator: ", ") + " y " + parts.last!
    }

    private static func describe(_ t: TaskItem, now: Date) -> String {
        guard let d = t.due, Calendar.current.isDate(d, inSameDayAs: now), hasRealTime(d) else { return t.title }
        return "\(t.title) a las \(time(d))"
    }

    // MARK: Con qué empezar

    /// Orden para trabajar: vencidas, de hoy, sin fecha (primero las de prioridad alta) y, detrás, las de fecha futura
    /// por orden de vencimiento. (`Briefing.ordered` solo trae lo urgente: con todo a futuro quedaba vacío.)
    public static func prioritized(_ tasks: [TaskItem], now: Date) -> [TaskItem] {
        let pending = tasks.filter { !$0.done }
        let g = Briefing.group(pending, now: now)
        let later = g.later.sorted { ($0.due ?? .distantFuture) < ($1.due ?? .distantFuture) }
        var seen = Set<String>()
        return (Briefing.ordered(pending, now: now) + later).filter { seen.insert($0.id).inserted }
    }

    public static func suggestion(now: Date, tasks: [TaskItem], slots: [FreeSlots.Slot] = []) -> Suggestion? {
        let pending = tasks.filter { !$0.done }
        guard let first = prioritized(pending, now: now).first else { return nil }
        let g = Briefing.group(pending, now: now)
        var reason: String
        if g.overdue.contains(where: { $0.id == first.id }) {
            reason = first.due.map { "venció el \(longDay($0))" } ?? "está vencida"
        } else if g.today.contains(where: { $0.id == first.id }) {
            reason = first.due.map { hasRealTime($0) ? "es para hoy a las \(time($0))" : "es para hoy" } ?? "es para hoy"
        } else if first.high {
            reason = "tiene prioridad alta"
        } else if g.later.contains(where: { $0.id == first.id }), let d = first.due {
            reason = "es la que vence primero, el \(longDay(d))"
        } else {
            reason = "es la primera de su lista"
        }
        if let block = Briefing.schedule(now: now, tasks: [first], slots: slots).blocks.first {
            reason += ", y tiene un hueco libre de \(time(block.start)) a \(time(block.end))"
        }
        return Suggestion(title: first.title, reason: reason, rid: first.rid)
    }

    // MARK: El día, contado en voz alta

    public static func spoken(now: Date, tasks: [TaskItem], events: [CalEvent], calendar: CalendarAccess,
                              slots: [FreeSlots.Slot] = []) -> String {
        (["Hoy es \(spanishDate(now).lowercased())."]
            + tasksParts(now: now, tasks: tasks)
            + agendaParts(now: now, events: events, calendar: calendar, slots: slots)).joined(separator: " ")
    }

    /// Solo las tareas, para cuando Diego contesta «sí» a «¿quiere que le diga sus tareas de hoy?».
    public static func spokenTasks(now: Date, tasks: [TaskItem], suggestion: Suggestion? = nil) -> String {
        var parts = tasksParts(now: now, tasks: tasks)
        if let s = suggestion { parts.append("Le sugiero empezar con \(s.title): \(s.reason).") }
        return parts.joined(separator: " ")
    }

    /// Solo la agenda, para «¿quiere que le diga lo que tiene hoy en su agenda?». Si no se pudo leer, lo dice.
    public static func spokenAgenda(now: Date, events: [CalEvent], calendar: CalendarAccess, slots: [FreeSlots.Slot] = []) -> String {
        let parts = agendaParts(now: now, events: events, calendar: calendar, slots: slots)
        return parts.isEmpty ? "No pude leer su agenda, señor." : parts.joined(separator: " ")
    }

    private static func tasksParts(now: Date, tasks: [TaskItem]) -> [String] {
        let g = Briefing.group(tasks, now: now)
        var parts: [String] = []
        let pending = g.overdue.count + g.today.count + g.undated.count + g.later.count
        if pending == 0 {
            parts.append("No tiene tareas pendientes.")
        } else {
            parts.append(pending == 1 ? "Tiene una tarea pendiente." : "Tiene \(pending) tareas pendientes.")
            if !g.overdue.isEmpty {
                parts.append((g.overdue.count == 1 ? "Una vencida: " : "Vencidas: ") + list(g.overdue.map { $0.title }) + ".")
            }
            if !g.today.isEmpty {
                parts.append("Para hoy: " + list(g.today.map { describe($0, now: now) }) + ".")
            }
            if g.overdue.isEmpty && g.today.isEmpty {
                parts.append("Ninguna es urgente.")
                if let next = prioritized(tasks, now: now).first, let d = next.due {
                    parts.append("La próxima en vencer es \(next.title), el \(longDay(d)).")
                }
            }
        }
        return parts
    }

    private static func agendaParts(now: Date, events: [CalEvent], calendar: CalendarAccess, slots: [FreeSlots.Slot]) -> [String] {
        var parts: [String] = []
        switch calendar {
        case .granted:
            let upcoming = events.filter { !$0.allDay && $0.end > now }.sorted { $0.start < $1.start }
            if events.filter({ !$0.allDay }).isEmpty {
                parts.append("No tiene eventos en su agenda hoy.")
            } else if upcoming.isEmpty {
                parts.append("Ya no le quedan eventos hoy.")
            } else {
                let items = upcoming.prefix(3).map { "\($0.title) a las \(time($0.start))" }
                parts.append((upcoming.count == 1 ? "Le queda un evento: " : "Le quedan \(upcoming.count) eventos: ")
                             + list(Array(items)) + ".")
            }
            if let big = slots.max(by: { $0.minutes < $1.minutes }), big.minutes >= 45 {
                parts.append("Su mayor hueco libre es de \(time(big.start)) a \(time(big.end)).")
            }
        case .denied, .unknown:
            break      // no se inventa nada de una agenda que no se pudo leer
        }
        return parts
    }

    // MARK: La pregunta de «¿con qué comenzamos?»

    public static func startQuestion(_ s: Suggestion?) -> Spoken {
        guard let s else { return .text("Bueno, ¿con qué comenzamos hoy?") }
        return .text("¿Con qué comenzamos hoy? Le sugiero \(s.title): \(s.reason). "
                     + "Si prefiere, puedo abrir su universidad, o dígame qué quiere hacer.")
    }

    /// Cuando no se entendió la respuesta a la pregunta anterior.
    public static let retryQuestion: Spoken = .text("Perdone, no le entendí. ¿Con qué comenzamos hoy?")
}
