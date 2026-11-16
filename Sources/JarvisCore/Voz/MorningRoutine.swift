import Foundation

/// Los únicos sitios que la rutina puede abrir. Es una lista cerrada: la rutina nunca abre nada que no esté aquí.
/// Las direcciones reales viven en el archivo de configuración de la app, no en el código.
public enum RoutineLink: String, Equatable, Sendable, CaseIterable {
    case playlist, meet, webture, github
}

/// La rutina de la mañana por voz, como un guion con pasos:
///   «Jarvis, ¿estás ahí?» → «¿Comenzamos?» → saludo + resumen real del día → «¿su playlist?» → «¿trabajo o páginas?»
/// Es una máquina de estados pura: recibe lo que oyó y devuelve qué hacer. No habla, no abre nada, no escribe en tus
/// tareas: solo decide. Quien la usa ejecuta las acciones (y por eso solo puede hacer lo que está en `Action`).
public struct MorningRoutine: Equatable {
    public enum Step: Equatable { case idle, confirmStart, askMusic, askChoice }

    public enum Action: Equatable, Sendable {
        case say([Spoken])
        case open([RoutineLink])
        /// Dejar el micrófono abierto para la respuesta, sin necesidad de decir «Jarvis» otra vez.
        case expectAnswer
        case finish
    }

    public private(set) var step: Step = .idle
    private var misses = 0

    public init() {}

    public var isActive: Bool { step != .idle }

    // MARK: Entender lo que se dijo

    static func words(_ text: String) -> [String] {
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
        let yes = !w.isDisjoint(with: ["si", "claro", "dale", "adelante", "vamos", "comencemos", "ok", "okay"])
        let no = !w.isDisjoint(with: ["no", "nada", "luego"])
        if yes && !no { return .yes }
        if no && !yes { return .no }
        return nil
    }

    public enum Choice { case work, pages }

    public static func choice(_ text: String) -> Choice? {
        let w = words(text)
        let work = w.contains { $0.hasPrefix("trabaj") }
        let pages = w.contains { $0.hasPrefix("pagin") }
        if work && !pages { return .work }
        if pages && !work { return .pages }
        return nil
    }

    // MARK: El guion

    /// Empieza la rutina (alguien dijo «¿estás ahí?»).
    public mutating func start() -> [Action] {
        guard step == .idle else { return [] }
        step = .confirmStart
        misses = 0
        return [.say([.phrase(Phrases.presence)]), .expectAnswer]
    }

    /// Lo que se oyó mientras la rutina espera una respuesta.
    public mutating func hear(_ text: String, greeting: Phrase = Phrases.randomGreeting()) -> [Action] {
        guard isActive else { return [] }
        if Self.isCancel(text) { return stop(saying: [.phrase(Phrases.cancel)]) }

        switch step {
        case .idle:
            return []
        case .confirmStart:
            switch Self.yesNo(text) {
            case .yes?:
                step = .askMusic
                misses = 0
                return [.say([.phrase(greeting), .summary, .phrase(Phrases.musicPrompt)]), .expectAnswer]
            case .no?:
                return stop(saying: [.phrase(Phrases.cancel)])
            case nil:
                return miss(repeating: Phrases.confirmRepeat) { $0.stop(saying: []) }
            }
        case .askMusic:
            switch Self.yesNo(text) {
            case .yes?: return askChoice(first: [.open([.playlist])])
            case .no?: return askChoice(first: [])
            case nil: return miss(repeating: Phrases.musicRepeat) { $0.askChoice(first: []) }
            }
        case .askChoice:
            switch Self.choice(text) {
            case .work?: return stop(open: [.meet])
            case .pages?: return stop(open: [.webture, .github])
            case nil: return miss(repeating: Phrases.questionRepeat) { $0.stop(saying: []) }
            }
        }
    }

    /// Nadie contestó a tiempo.
    public mutating func silence() -> [Action] {
        switch step {
        case .idle: return []
        case .confirmStart: return miss(repeating: Phrases.confirmRepeat) { $0.stop(saying: []) }
        case .askMusic: return miss(repeating: Phrases.musicRepeat) { $0.askChoice(first: []) }
        case .askChoice: return miss(repeating: Phrases.questionRepeat) { $0.stop(saying: []) }
        }
    }

    // MARK: Piezas internas

    private mutating func askChoice(first: [Action]) -> [Action] {
        step = .askChoice
        misses = 0
        return first + [.say([.phrase(Phrases.question)]), .expectAnswer]
    }

    /// Una respuesta que no se entendió: se repite la pregunta una vez; a la segunda se da por vencido.
    private mutating func miss(repeating phrase: Phrase, giveUp: (inout MorningRoutine) -> [Action]) -> [Action] {
        misses += 1
        if misses >= 2 { return giveUp(&self) }
        return [.say([.phrase(phrase)]), .expectAnswer]
    }

    private mutating func stop(saying: [Spoken]) -> [Action] {
        step = .idle
        misses = 0
        return (saying.isEmpty ? [] : [.say(saying)]) + [.finish]
    }

    private mutating func stop(open links: [RoutineLink]) -> [Action] {
        step = .idle
        misses = 0
        return [.open(links), .finish]
    }
}
