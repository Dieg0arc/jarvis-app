import Foundation

/// La palabra «Jarvis»: cuándo le hablas a él, cuándo la conversación sigue abierta y cuándo termina.
/// Lógica pura (sin audio ni pantalla) para poder probarla sin hablarle al micrófono.
public enum Wake {
    // MARK: Tiempos de la conversación

    /// Después de una orden o de una respuesta suya, sigue atento este rato SIN pedirte «Jarvis» otra vez.
    public static let conversationWindow: TimeInterval = 20
    /// Mientras piensa y contesta, la conversación se mantiene abierta este rato (el modelo puede tardar).
    public static let thinkingGrace: TimeInterval = 30
    /// Con este silencio se da por terminada tu frase (antes eran 2,0 s: se sentía lento).
    public static let endOfSpeechSilence: TimeInterval = 1.5
    /// Con ruido de fondo (nadie calla del todo): sin palabras nuevas durante este rato también se da por terminada.
    public static let staleText: TimeInterval = 3.5

    // MARK: Reconocer «Jarvis»

    private static let aliases: Set<String> = [
        "jarvis", "yarvis", "harvis", "jarbis", "yarbis", "charvis", "jarvi", "jarvez",
        "jarviz", "jervis", "yervis", "garvis", "harbis",
    ]

    private static func letters(_ s: String) -> String {
        Intent.fold(s).lowercased().filter { $0.isLetter || $0.isNumber }
    }

    /// Cuántas letras hay que cambiar para pasar de una palabra a otra (sirve para «Fingest» ≈ «Finguest»).
    static func distance(_ a: [Character], _ b: [Character]) -> Int {
        if a.isEmpty { return b.count }
        if b.isEmpty { return a.count }
        var prev = Array(0...b.count)
        for i in 1...a.count {
            var cur = [i] + Array(repeating: 0, count: b.count)
            for j in 1...b.count {
                cur[j] = min(prev[j] + 1, cur[j - 1] + 1, prev[j - 1] + (a[i - 1] == b[j - 1] ? 0 : 1))
            }
            prev = cur
        }
        return prev[b.count]
    }

    /// El dictado a veces escribe «Yarvis», «Harvis»… Se aceptan las que se parecen.
    public static func isJarvis(_ token: String) -> Bool {
        let t = letters(token)
        guard (4...8).contains(t.count) else { return false }
        if aliases.contains(t) { return true }
        return distance(Array(t), Array("jarvis")) <= 1
    }

    private static func tidy(_ s: String) -> String {
        s.trimmingCharacters(in: CharacterSet(charactersIn: " ,.:;¡!¿?"))
    }

    /// ¿Le hablas a Jarvis? Vale al INICIO (primeras 3 palabras: «Oye Jarvis, qué tengo hoy») o al FINAL
    /// (últimas 2: «voy a trabajar en Fingest, Jarvis»). En medio de una frase NO cuenta
    /// («le puse Jarvis a mi asistente» no es una orden). Devuelve lo que pides, sin la palabra «Jarvis».
    public static func parse(_ raw: String) -> (called: Bool, command: String) {
        let words = raw.split(whereSeparator: { $0.isWhitespace }).map(String.init)
        for (i, w) in words.prefix(3).enumerated() where isJarvis(w) {
            return (true, tidy(words.dropFirst(i + 1).joined(separator: " ")))
        }
        // Al final: solo las dos últimas palabras (las 3 primeras ya se miraron arriba).
        for i in max(3, words.count - 2)..<max(words.count, 3) where i < words.count && isJarvis(words[i]) {
            return (true, tidy(words.prefix(i).joined(separator: " ")))
        }
        return (false, "")
    }

    // MARK: Cerrar la conversación

    private static let closings: Set<String> = [
        "eso es todo", "eso es todo gracias", "es todo", "es todo gracias", "eso seria todo",
        "eso seria todo gracias", "nada mas", "nada mas gracias", "ya esta", "ya esta gracias",
        "por ahora es todo", "por ahora nada mas", "por ahora eso es todo",
    ]

    /// «Eso es todo», «nada más»…: cierra la conversación sin pedirle nada (ni hacer nada con ello).
    public static func closesConversation(_ raw: String) -> Bool {
        let spaced = String(Intent.fold(raw).lowercased().map { $0.isLetter || $0.isNumber ? $0 : " " })
        let t = spaced.split(separator: " ").joined(separator: " ")
        return !t.isEmpty && closings.contains(t)
    }
}
