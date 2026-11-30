import SwiftUI
import JarvisCore

/// Resumen de una línea de cada módulo, para las tarjetas del inicio.
@MainActor
enum HomeSummary {
    static func overdueCount(_ all: [TaskItem]) -> Int {
        let cal = Calendar.current
        let today = cal.startOfDay(for: Clock.now)
        return all.filter { !$0.done }.filter { t in t.due.map { cal.startOfDay(for: $0) < today } ?? false }.count
    }

    static func tasks(_ all: [TaskItem]) -> (headline: String, detail: String, tint: Color) {
        let cal = Calendar.current
        let today = cal.startOfDay(for: Clock.now)
        let pending = all.filter { !$0.done }
        let overdue = pending.filter { t in t.due.map { cal.startOfDay(for: $0) < today } ?? false }.count
        let dueToday = pending.filter { t in t.due.map { cal.startOfDay(for: $0) == today } ?? false }.count
        let head = pending.count == 1 ? "1 tarea pendiente" : "\(pending.count) tareas pendientes"
        var parts: [String] = []
        if overdue > 0 { parts.append(overdue == 1 ? "1 vencida" : "\(overdue) vencidas") }
        if dueToday > 0 { parts.append(dueToday == 1 ? "1 para hoy" : "\(dueToday) para hoy") }
        return (head, parts.isEmpty ? "Todo al día" : parts.joined(separator: " · "), overdue > 0 ? Theme.red : Theme.cyan)
    }

    static func agenda(_ calendar: CalendarStore) -> (headline: String, detail: String) {
        let now = Clock.now
        if calendar.access == .denied { return ("Sin permiso", "Actívalo en Ajustes") }
        let timed = calendar.events.filter { !$0.allDay }.sorted { $0.start < $1.start }
        if let c = timed.first(where: { $0.start <= now && $0.end > now }) {
            return ("Ahora: \(c.title)", "hasta las \(clockText12(c.end))")
        }
        if let n = timed.first(where: { $0.start > now }) {
            let mins = max(1, Int(n.start.timeIntervalSince(now) / 60))
            let when = mins < 60 ? "en \(mins) min" : "en \(mins / 60) h" + (mins % 60 > 0 ? " \(mins % 60) min" : "")
            return ("Siguiente: \(n.title)", "\(clockText12(n.start)) · \(when)")
        }
        return ("Nada más hoy", calendar.access == .granted ? "Agenda despejada" : "Leyendo calendario…")
    }
}
