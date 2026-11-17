import Foundation

/// Palabras que el dictado debe reconocer bien aunque no existan en un diccionario: «Jarvis», tus proyectos y sus alias, tus
/// materias y las apps que usas. Se le pasan a `SFSpeechAudioBufferRecognitionRequest.contextualStrings` (el dictado sigue siendo
/// local; esto solo le da pistas). Lógica pura: la app le entrega los nombres.
public enum DictationVocabulary {
    /// Apps y servicios que Diego nombra en voz alta.
    public static let apps = ["Warp", "Brave", "Spotify", "Moodle", "Q10", "GitHub", "Claude", "Ollama", "Recordatorios",
                               "Claude Code", "git pull", "git status", "npm run dev", "backend", "frontend", "localhost"]
    /// Apple recomienda pocas frases; más de esto no ayuda.
    public static let maxPhrases = 100
    public static let maxLength = 60

    /// «Jarvis» siempre primero; después proyectos y alias, materias y apps, sin repetidos (sin importar mayúsculas) ni vacíos.
    public static func contextual(projects: [String] = [], aliases: [String] = [], subjects: [String] = [], apps: [String] = DictationVocabulary.apps) -> [String] {
        var seen = Set<String>()
        var out: [String] = []
        for raw in ["Jarvis"] + projects + aliases + subjects + apps {
            let s = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !s.isEmpty, s.count <= maxLength, seen.insert(s.lowercased()).inserted else { continue }
            out.append(s)
            if out.count == maxPhrases { break }
        }
        return out
    }
}
