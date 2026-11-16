import Foundation

/// Una frase fija con la voz de Ultron (Álvaro). Se genera UNA vez como audio y se guarda:
/// después suena al instante y sin internet. Nada de lo que diga lleva datos personales.
public struct Phrase: Hashable, Sendable {
    public let id: String
    public let text: String

    public init(_ id: String, _ text: String) {
        self.id = id
        self.text = text
    }

    /// Si cambias el texto, cambia el nombre del archivo: el audio viejo se ignora y se genera el nuevo.
    public var fileName: String { "\(id)-\(Phrase.stableHash(text)).mp3" }

    /// Hash estable entre ejecuciones (el de Swift cambia en cada arranque, por eso no se usa).
    static func stableHash(_ s: String) -> String {
        var h: UInt64 = 0xcbf29ce484222325
        for b in s.utf8 { h = (h ^ UInt64(b)) &* 0x100000001b3 }
        return String(String(h, radix: 16).suffix(8))
    }
}

/// Lo que se dice en voz alta: una frase fija con su audio guardado, un texto cualquiera
/// (con la voz local, porque puede llevar datos tuyos) o el resumen del día, que se arma al momento.
public enum Spoken: Equatable, Sendable {
    case phrase(Phrase)
    case text(String)
    case summary
}

public enum Phrases {
    /// La voz de las frases fijas. Es la de Ultron.
    public static let voiceName = "es-ES-AlvaroNeural"

    // Al despertarlo
    public static let wake = Phrase("dime", "Dime, señor.")

    // Rutina de la mañana
    public static let presence = Phrase("presencia", "Claro que sí, señor. ¿Comenzamos?")
    public static let confirmRepeat = Phrase("confirmar-repite", "¿Comenzamos? Dígame sí o no.")
    public static let greetings: [Phrase] = [
        Phrase("saludo-1", "Hola, señor. Vamos a cumplir las metas del día, le espera un gran día."),
        Phrase("saludo-2", "Buenos días, señor. ¿Cómo está? Espero que hoy esté muy bien."),
        Phrase("saludo-3", "Hola, señor. Espero que haya descansado bien, hoy nos espera un gran día."),
        Phrase("saludo-4", "Señor, es un placer. Vamos por las metas de hoy, será un gran día."),
        Phrase("saludo-5", "Buenos días, señor. Que tenga un excelente día, vamos a darlo todo."),
        Phrase("saludo-6", "Hola, señor. Listo para arrancar, espero que tenga un día muy productivo."),
    ]
    public static let musicPrompt = Phrase("musica", "Señor, ¿quiere que reproduzca su playlist?")
    public static let musicRepeat = Phrase("musica-repite", "¿Reproduzco la playlist? Dígame sí o no.")
    public static let question = Phrase("pregunta", "Bueno, ¿con qué comenzamos hoy: con trabajo, o quiere hacer páginas?")
    public static let questionRepeat = Phrase("pregunta-repite", "Perdone, no le entendí. ¿Trabajo, o páginas?")
    public static let cancel = Phrase("cancelar", "Okay, señor.")
    public static let stayHere = Phrase("aqui-estare", "Entendido, señor. Aquí estaré cuando me necesite.")

    // Para contestar al instante mientras el modelo piensa (la voz de Jarvis responde después)
    public static let ackCommand: [Phrase] = [
        Phrase("ack-orden-1", "Enseguida, señor."),
        Phrase("ack-orden-2", "Entendido, señor."),
    ]
    public static let ackThinking: [Phrase] = [
        Phrase("ack-piensa-1", "Un momento, señor."),
        Phrase("ack-piensa-2", "Déjeme ver, señor."),
    ]

    public static var all: [Phrase] {
        [wake, presence, confirmRepeat] + greetings + [musicPrompt, musicRepeat, question, questionRepeat, cancel, stayHere]
            + ackCommand + ackThinking
    }

    public static func randomGreeting() -> Phrase { greetings.randomElement() ?? greetings[0] }
    public static func randomAck(forCommand: Bool) -> Phrase {
        (forCommand ? ackCommand : ackThinking).randomElement() ?? ackCommand[0]
    }
}
