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

    // Al encender el micrófono: corto, y pregunta qué quiere hacer. Lo demás (playlist, agenda, tareas) viene DESPUÉS de su orden.
    public static let presence = Phrase("presencia-2", "Aquí estoy, señor. ¿Qué quiere hacer?")
    public static let goalRepeat = Phrase("objetivo-repite", "¿Qué quiere hacer, señor?")
    public static let ready: [Phrase] = [
        Phrase("listo-1", "Ya estoy encendido, señor. ¿Qué quiere hacer?"),
        Phrase("listo-2", "Ya estoy funcionando, señor. ¿Qué quiere hacer hoy?"),
        Phrase("listo-3", "Encendido y listo, señor. ¿Qué vamos a hacer?"),
    ]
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
        [wake, presence, goalRepeat] + ready + [cancel, stayHere]
            + ackCommand + ackThinking
    }

    public static func randomReady() -> Phrase { ready.randomElement() ?? ready[0] }
    public static func randomAck(forCommand: Bool) -> Phrase {
        (forCommand ? ackCommand : ackThinking).randomElement() ?? ackCommand[0]
    }
}
