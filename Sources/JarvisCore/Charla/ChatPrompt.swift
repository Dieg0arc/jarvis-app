import Foundation

/// Instrucciones para el modelo en la charla libre. Es una cuenta pura: recibe lo que sabe la app
/// (tareas y agenda) y devuelve el texto; no toca ni la pantalla ni el modelo.
/// Con «Usar mis tareas» incluye la lista actual, tal como se ve en pantalla, en lugar de buscar en una base.
public enum ChatPrompt {
    public static func system(useTasks: Bool, tasks: [TaskItem], events: [CalEvent], calendarGranted: Bool, now: Date = Date(),
                       slots: [FreeSlots.Slot] = []) -> String {
        var s = "Eres Jarvis, el mayordomo personal del usuario: formal, cálido, atento y proactivo; lo llamas «señor». Responde siempre en español, en una o dos frases cortas (se te escucha en voz alta), sin listas ni símbolos. Si no sabes algo, dilo sin inventar.\n"
        s += "Cuando hables de sus tareas o de su día, sé concreto, usa SOLO los datos que se te dan y, si procede, cierra con una pregunta corta sobre qué quiere hacer ahora (por ejemplo, con cuál tarea empezar).\n"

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
        let g = Briefing.group(pending, now: now)
        s += "Resumen: \(g.overdue.count) vencidas, \(g.today.count) para hoy, \(g.undated.count) sin fecha.\n"
        let timed = events.filter { !$0.allDay }
        if calendarGranted {
            s += "Agenda de hoy: " + (timed.isEmpty ? "sin eventos." : timed.map { "\(clockText($0.start))–\(clockText($0.end)) \($0.title)" }.joined(separator: "; ") + ".") + "\n"
            if let big = slots.max(by: { $0.minutes < $1.minutes }), big.minutes >= 45 {
                s += "Mayor hueco libre hoy: \(clockText(big.start))–\(clockText(big.end)).\n"
            }
        }
        s += "Si te piden priorizar, razona con la prioridad, las fechas de vencimiento y las notas, y justifícalo en una frase."
        return s
    }
}
