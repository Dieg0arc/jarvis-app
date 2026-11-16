import Foundation

/// Instrucciones para el modelo en la charla libre. Es una cuenta pura: recibe lo que sabe la app
/// (tareas y agenda) y devuelve el texto; no toca ni la pantalla ni el modelo.
/// Con «Usar mis tareas» incluye la lista actual, tal como se ve en pantalla, en lugar de buscar en una base.
public enum ChatPrompt {
    public static func system(useTasks: Bool, tasks: [TaskItem], events: [CalEvent], calendarGranted: Bool, now: Date = Date()) -> String {
        var s = "Eres Jarvis, el asistente personal del usuario. Responde siempre en español, con calidez y calma, en una o dos frases cortas (se te escucha en voz alta). Si no sabes algo, dilo sin inventar.\n"
        s += "Si el usuario quiere crear, completar o cambiar una tarea, NO digas que no puedes ni le pidas un formato especial: la aplicación sí puede hacerlo; pídele solo el dato que falte (el nombre de la tarea o la hora).\n"
        s += "Fecha y hora actual: \(spanishDate(now)), \(clockText(now)).\n"
        guard useTasks else { return s }
        let pending = tasks.filter { !$0.done }
        if pending.isEmpty { return s + "El usuario no tiene tareas pendientes." }
        s += "Tareas pendientes del usuario (usa SOLO esta información; no inventes tareas, fechas ni prioridades):\n"
        for (i, t) in pending.enumerated() {
            var line = "\(i + 1). \(t.title)"
            if !t.list.isEmpty { line += " [lista: \(t.list)]" }
            if t.high { line += " [prioridad alta]" }
            if let d = t.due { line += " [vence: \(shortDay(d)) \(clockText(d))]" }
            if let n = t.notes, !n.isEmpty { line += " — notas: \(n)" }
            s += line + "\n"
        }
        let timed = events.filter { !$0.allDay }
        if calendarGranted {
            s += "Agenda de hoy: " + (timed.isEmpty ? "sin eventos." : timed.map { "\(clockText($0.start))–\(clockText($0.end)) \($0.title)" }.joined(separator: "; ") + ".") + "\n"
        }
        s += "Si te piden priorizar, razona con la prioridad, las fechas de vencimiento y las notas, y justifícalo en una frase."
        return s
    }
}
