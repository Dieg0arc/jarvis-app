import Foundation

/// Los únicos sitios que la rutina puede abrir. Es una lista cerrada: la rutina nunca abre nada que no esté aquí.
/// Las direcciones reales viven en el archivo de configuración de la app, no en el código.
public enum RoutineLink: String, Equatable, Sendable, CaseIterable {
    case playlist, github, moodle, q10

    /// «Ejecuta universidad»: Moodle, Q10 (notas) y GitHub.
    public static let university: [RoutineLink] = [.moodle, .q10, .github]
}

/// Lo que la rutina necesita saber del día para proponer algo útil (lo calcula quien la usa, con datos reales).
public struct RoutineContext: Equatable, Sendable {
    public var suggestion: DayBrief.Suggestion?
    public init(suggestion: DayBrief.Suggestion? = nil) { self.suggestion = suggestion }
}

/// La rutina de la mañana por voz, como una conversación con pasos:
///   «Jarvis, ¿estás ahí?» → «¿Comenzamos?» → saludo + resumen real del día → «¿su playlist?» →
///   «¿Con qué comenzamos hoy? Le sugiero X…» → (la tarea sugerida / universidad / lo que usted diga).
///   Si dices «no» o no contestas: «¿quiere las novedades de IA o del gym?» (IA / gym / no).
/// Es una máquina de estados pura: recibe lo que oyó y devuelve qué hacer. No habla, no abre nada, no escribe en tus
/// tareas: solo decide. Quien la usa ejecuta las acciones (y por eso solo puede hacer lo que está en `Action`).
public struct MorningRoutine: Equatable {
    public enum Step: Equatable { case idle, confirmStart, askMusic, askNews, askStart }

    public enum Action: Equatable, Sendable {
        case say([Spoken])
        case open([RoutineLink])
        /// Traer y decir las novedades de IA o de gym (quien usa la rutina las busca y luego hace la pregunta de «¿con qué comenzamos?»).
        case news(NewsKind)
        /// Empezar con esta tarea: queda como «la tarea de ahora» (a ella se refiere «ya terminé», «ponle…»).
        case focus(rid: String)
        /// Lo que se dijo no era para la rutina: que lo trate el chat normal (órdenes, preguntas…).
        case handOver(String)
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

    /// Empieza la rutina (alguien dijo «¿estás ahí?»).
    public mutating func start() -> [Action] {
        guard step == .idle else { return [] }
        step = .confirmStart
        misses = 0
        return [.say([.phrase(Phrases.presence)]), .expectAnswer]
    }

    /// Empieza directamente por el saludo y el resumen (la primera vez que se abre la app en el día).
    public mutating func beginDay(greeting: Phrase = Phrases.randomGreeting()) -> [Action] {
        guard step == .idle else { return [] }
        step = .askMusic
        misses = 0
        return [.say([.phrase(greeting), .summary, .phrase(Phrases.musicPrompt)]), .expectAnswer]
    }

    /// Lo que se oyó mientras la rutina espera una respuesta.
    public mutating func hear(_ text: String, greeting: Phrase = Phrases.randomGreeting(),
                              context: RoutineContext = RoutineContext()) -> [Action] {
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
                return miss(repeating: .phrase(Phrases.confirmRepeat)) { $0.stop(saying: []) }
            }

        case .askMusic:
            switch Self.yesNo(text) {
            case .yes?: return askStart(first: [.open([.playlist])], context)
            case .no?: return askStart(first: [], context)
            case nil: return miss(repeating: .phrase(Phrases.musicRepeat)) { $0.askStart(first: [], context) }
            }

        case .askNews:
            // «IA» o «gym» → las novedades y se acabó; «no» → se queda a la orden; lo demás se repite una vez.
            if let kind = News.choice(text) {
                step = .idle
                misses = 0
                return [.news(kind), .finish]
            }
            if Self.yesNo(text) == .no { return stop(saying: [.phrase(Phrases.stayHere)]) }
            return miss(repeating: .text(News.retry)) { $0.stop(saying: []) }

        case .askStart:
            // 1) La universidad: Moodle, Q10 y GitHub.
            if Self.choice(text) == .university { return stop(open: RoutineLink.university) }
            // 2) «Sí / esa / empecemos» → con la tarea sugerida.
            if Self.yesNo(text) == .yes, let s = context.suggestion {
                step = .idle
                misses = 0
                return [.focus(rid: s.rid),
                        .say([.text("Perfecto, señor. Comenzamos con \(s.title). Cuando termine, dígame «ya terminé» y la marco.")]),
                        .finish]
            }
            // 3) «No / nada» → entonces se le ofrecen las novedades de IA o de gym.
            if Self.yesNo(text) == .no { return askNews(first: [], context) }
            // 4) Una frase de verdad («quiero avanzar el proyecto de inglés»): la entiende el chat normal.
            if Self.words(text).count >= 3 {
                step = .idle
                misses = 0
                return [.handOver(text), .finish]
            }
            // 5) Una palabra suelta que no se entendió: se repite una vez.
            return miss(repeating: DayBrief.retryQuestion) { $0.askNews(first: [], context) }
        }
    }

    /// Nadie contestó a tiempo.
    public mutating func silence(context: RoutineContext = RoutineContext()) -> [Action] {
        switch step {
        case .idle: return []
        case .confirmStart: return miss(repeating: .phrase(Phrases.confirmRepeat)) { $0.stop(saying: []) }
        case .askMusic: return miss(repeating: .phrase(Phrases.musicRepeat)) { $0.askStart(first: [], context) }
        case .askStart: return miss(repeating: DayBrief.retryQuestion) { $0.askNews(first: [], context) }
        case .askNews: return miss(repeating: .text(News.retry)) { $0.stop(saying: []) }
        }
    }

    // MARK: Piezas internas

    private mutating func askNews(first: [Action], _ context: RoutineContext) -> [Action] {
        step = .askNews
        misses = 0
        return first + [.say([.text(News.question)]), .expectAnswer]
    }

    private mutating func askStart(first: [Action], _ context: RoutineContext) -> [Action] {
        step = .askStart
        misses = 0
        return first + [.say([DayBrief.startQuestion(context.suggestion)]), .expectAnswer]
    }

    /// Una respuesta que no se entendió: se repite la pregunta una vez; a la segunda se da por vencido.
    private mutating func miss(repeating phrase: Spoken, giveUp: (inout MorningRoutine) -> [Action]) -> [Action] {
        misses += 1
        if misses >= 2 { return giveUp(&self) }
        return [.say([phrase]), .expectAnswer]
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
