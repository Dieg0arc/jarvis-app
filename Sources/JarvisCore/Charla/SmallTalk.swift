import Foundation

/// Cortesía y conversación corta que contesta el código: saludos, «cómo estás», gracias, adiós, «qué puedes hacer».
/// Es instantáneo, no divaga y no vuelca tus tareas. Si hay algo vencido o para hoy, lo menciona en UNA línea
/// («por cierto…»), que es lo que haría un buen asistente.
public enum SmallTalk {
    public enum Kind: Equatable, Sendable { case greeting, howAreYou, thanks, goodbye, whoAreYou, capabilities }

    public static func kind(_ text: String) -> Kind? {
        let t = Router.spaced(text)
        let n = MorningRoutine.words(text).count
        guard n <= 8 else { return nil }          // una frase larga ya es conversación de verdad
        if Router.has(t, ["que puedes hacer", "que sabes hacer", "para que sirves", "como me ayudas", "como puedes ayudarme", "en que me ayudas", "que haces"])
            || (Router.has(t, ["ayuda"]) && n <= 2) { return .capabilities }
        if Router.has(t, ["quien eres", "como te llamas", "que eres", "tu nombre"]) { return .whoAreYou }
        if Router.has(t, ["como estas", "como te va", "como andas", "que tal estas", "como te encuentras", "todo bien"]) { return .howAreYou }
        if Router.has(t, ["gracias", "muchas gracias", "te lo agradezco", "mil gracias"]) { return .thanks }
        if Router.has(t, ["adios", "hasta luego", "nos vemos", "chao", "hasta manana", "me voy"]) { return .goodbye }
        if Router.has(t, ["hola", "buenas", "buenos dias", "buenas tardes", "buenas noches", "que tal", "hey", "saludos"]) { return .greeting }
        return nil
    }

    /// Una línea con lo más importante que merece su atención, o nada si no hay nada urgente.
    public static func nudge(now: Date, tasks: [TaskItem]) -> String {
        let g = Briefing.group(tasks.filter { !$0.done }, now: now)
        if !g.overdue.isEmpty {
            let names = DayBrief.list(g.overdue.map { $0.title })
            return g.overdue.count == 1 ? "Por cierto, tiene una tarea vencida: \(names)." : "Por cierto, tiene \(g.overdue.count) tareas vencidas: \(names)."
        }
        if !g.today.isEmpty {
            return "Por cierto, para hoy tiene: \(DayBrief.list(g.today.map { $0.title }))."
        }
        return ""
    }

    public static let capabilitiesText =
        "Puedo manejar sus tareas: anotarlas cuando me lo pida, marcarlas como hechas y cambiarlas, siempre con su clic. "
        + "Le cuento su día y su agenda, le digo cuál es su tarea más urgente, reproduzco su playlist y abro su universidad: Moodle, Q10 y GitHub. "
        + "También le recuerdo sus cobros y le cuento sus clases y su gimnasio."

    public static func answer(_ text: String, now: Date, tasks: [TaskItem]) -> String? {
        guard let k = kind(text) else { return nil }
        let nudge = nudge(now: now, tasks: tasks)
        let extra = nudge.isEmpty ? "" : " " + nudge
        switch k {
        case .greeting: return "\(greetingText(now)), señor.\(extra)" + (nudge.isEmpty ? " ¿En qué le ayudo?" : " ¿Quiere que empecemos por ahí?")
        case .howAreYou: return "Muy bien, señor, gracias por preguntar. Listo para ayudarle.\(extra)" + (nudge.isEmpty ? " ¿Cómo va su día?" : "")
        case .thanks: return "Para eso estoy, señor."
        case .goodbye: return "Hasta luego, señor. Aquí estaré cuando me necesite."
        case .whoAreYou: return "Soy Jarvis, su asistente personal, señor. " + capabilitiesText
        case .capabilities: return capabilitiesText
        }
    }
}
