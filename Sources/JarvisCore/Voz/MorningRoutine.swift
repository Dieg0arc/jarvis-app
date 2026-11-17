import Foundation

/// Los únicos sitios que la rutina puede abrir. Es una lista cerrada: la rutina nunca abre nada que no esté aquí.
/// Las direcciones reales viven en el archivo de configuración de la app, no en el código.
public enum RoutineLink: String, Equatable, Sendable, CaseIterable {
    case playlist, github, moodle, q10

    /// «Ejecuta universidad»: Moodle, Q10 (notas) y GitHub.
    public static let university: [RoutineLink] = [.moodle, .q10, .github]
}

/// Lo que pasa cuando enciendes el micrófono, como una conversación corta:
///   «Ya estoy encendido, señor. ¿Qué quiere hacer?» → tú dices lo que quieres → Jarvis lo hace →
///   y DESPUÉS, una pregunta a la vez: ¿su playlist? ¿su agenda? ¿sus tareas de hoy? (ver `FollowUp`).
/// Nada de resumen largo ni de preguntas antes de que digas qué quieres: abrir el micrófono ya es decir que vas a trabajar.
/// Es una máquina de estados pura: recibe lo que oyó y devuelve qué hacer. No habla, no abre nada, no escribe en tus
/// tareas: solo decide. Quien la usa ejecuta las acciones (y por eso solo puede hacer lo que está en `Action`).
public struct MorningRoutine: Equatable {
    public enum Step: Equatable { case idle, askGoal }

    public enum Action: Equatable, Sendable {
        case say([Spoken])
        case open([RoutineLink])
        /// Lo que dijiste es la orden del día: que la trate el chat normal (proyectos, tareas, música…).
        case handOver(String)
        /// Cuando lo anterior termine, las preguntas de siempre (playlist, agenda, tareas), menos lo que ya pediste.
        case offerFollowUps(after: String)
        /// Dejar el micrófono abierto para la respuesta, sin necesidad de decir «Jarvis» otra vez.
        case expectAnswer
        case finish
    }

    public private(set) var step: Step = .idle
    private var misses = 0

    public init() {}

    public var isActive: Bool { step != .idle }

    // MARK: Entender lo que se dijo

    public static func words(_ text: String) -> [String] {
        let folded = Intent.fold(text).lowercased()
        let clean = folded.map { $0.isLetter || $0.isNumber ? $0 : " " }
        return String(clean).split(separator: " ").map(String.init)
    }

    /// «¿Estás ahí?»
    public static func isPresence(_ text: String) -> Bool {
        let w = words(text)
        return w.contains("estas") && (w.contains("ahi") || w.contains("aqui"))
    }

    /// «No más por hoy»: corta la rutina en cualquier paso.
    public static func isCancel(_ text: String) -> Bool {
        let w = words(text)
        return w.contains("no") && w.contains("mas") && w.contains("hoy")
    }

    public enum YesNo { case yes, no }

    public static func yesNo(_ text: String) -> YesNo? {
        let w = Set(words(text))
        let yes = !w.isDisjoint(with: ["si", "claro", "dale", "adelante", "vamos", "comencemos", "ok", "okay", "esa", "esta", "sugerida", "perfecto"])
        let no = !w.isDisjoint(with: ["no", "nada", "luego"])
        if yes && !no { return .yes }
        if no && !yes { return .no }
        return nil
    }

    public enum Choice { case university }

    public static func choice(_ text: String) -> Choice? {
        let w = words(text)
        return w.contains { $0.hasPrefix("universidad") || $0 == "uni" || $0 == "moodle" || $0 == "q10" } ? .university : nil
    }

    // MARK: El guion

    /// «Jarvis, ¿estás ahí?»: contesta corto y pregunta qué quiere hacer.
    public mutating func start() -> [Action] {
        guard step == .idle else { return [] }
        step = .askGoal
        misses = 0
        return [.say([.phrase(Phrases.presence)]), .expectAnswer]
    }

    /// Al encender el micrófono por primera vez desde que abriste la app: «Ya estoy encendido, señor. ¿Qué quiere hacer?».
    public mutating func beginDay(opening: Phrase = Phrases.randomReady()) -> [Action] {
        guard step == .idle else { return [] }
        step = .askGoal
        misses = 0
        return [.say([.phrase(opening)]), .expectAnswer]
    }

    /// Lo que se oyó mientras la rutina espera qué quieres hacer.
    public mutating func hear(_ text: String) -> [Action] {
        guard isActive else { return [] }
        if Self.isCancel(text) { return stop(saying: [.phrase(Phrases.cancel)]) }

        // 1) La universidad: Moodle, Q10 y GitHub.
        if Self.choice(text) == .university {
            step = .idle
            misses = 0
            return [.open(RoutineLink.university), .say([.text("Listo, señor. Abro su universidad.")]), .offerFollowUps(after: text)]
        }
        // 2) Un «no / nada»: no quiere nada ahora. Un «sí» a secas no dice qué: se le pregunta de nuevo.
        if ProjectTalk.isPlainAnswer(text) {
            switch Self.yesNo(text) {
            case .no?: return stop(saying: [.phrase(Phrases.stayHere)])
            case .yes?: return miss()
            case nil: break
            }
        }
        // 3) Cualquier otra cosa es lo que quiere hacer hoy: la hace el chat normal y después vienen las preguntas.
        guard !Self.words(text).isEmpty else { return miss() }
        step = .idle
        misses = 0
        return [.handOver(text), .offerFollowUps(after: text)]
    }

    /// Nadie contestó a tiempo.
    public mutating func silence() -> [Action] {
        guard isActive else { return [] }
        return miss()
    }

    // MARK: Piezas internas

    /// Una respuesta que no se entendió: se repite la pregunta una vez; a la segunda se da por vencido.
    private mutating func miss() -> [Action] {
        misses += 1
        if misses >= 2 { return stop(saying: []) }
        return [.say([.phrase(Phrases.goalRepeat)]), .expectAnswer]
    }

    private mutating func stop(saying: [Spoken]) -> [Action] {
        step = .idle
        misses = 0
        return (saying.isEmpty ? [] : [.say(saying)]) + [.finish]
    }
}
