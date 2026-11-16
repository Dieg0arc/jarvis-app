import Foundation

extension Briefing {
    /// El resumen del día pensado para decirse en voz alta: pocas frases, sin listas ni símbolos.
    /// Lo arma el código con los datos reales; el modelo no interviene (y por eso es instantáneo).
    public static func spoken(now: Date, tasks: [TaskItem], events: [CalEvent], calendar: CalendarAccess) -> String {
        let g = group(tasks, now: now)
        var parts: [String] = []

        // Tareas
        let pending = g.overdue.count + g.today.count + g.undated.count + g.later.count
        if pending == 0 {
            parts.append("No tiene tareas pendientes.")
        } else {
            var t = pending == 1 ? "Tiene una tarea pendiente" : "Tiene \(pending) tareas pendientes"
            var extras: [String] = []
            if !g.overdue.isEmpty { extras.append(g.overdue.count == 1 ? "una vencida" : "\(g.overdue.count) vencidas") }
            if !g.today.isEmpty { extras.append(g.today.count == 1 ? "una para hoy" : "\(g.today.count) para hoy") }
            if !extras.isEmpty { t += ", " + extras.joined(separator: " y ") }
            parts.append(t + ".")
            let urgent = (g.overdue + g.today).first { $0.high } ?? g.overdue.first ?? g.today.first
            if let u = urgent { parts.append("Lo más urgente: \(u.title).") }
        }

        // Agenda
        switch calendar {
        case .granted:
            let timed = events.filter { !$0.allDay }.sorted { $0.start < $1.start }
            if timed.isEmpty {
                parts.append("No tiene eventos hoy.")
            } else {
                let next = timed.first { $0.end > now } ?? timed[0]
                let f = DateFormatter()
                f.locale = Locale(identifier: "en_US_POSIX")
                f.dateFormat = "HH:mm"
                let cuenta = timed.count == 1 ? "un evento" : "\(timed.count) eventos"
                parts.append("Hoy tiene \(cuenta). El próximo: \(next.title), a las \(f.string(from: next.start)).")
            }
        case .denied, .unknown:
            break      // no se inventa nada de una agenda que no se pudo leer
        }
        return parts.joined(separator: " ")
    }
}
