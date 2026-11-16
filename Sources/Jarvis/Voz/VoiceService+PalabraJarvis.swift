import AppKit
import AVFoundation
import Foundation
import Speech
import JarvisCore

extension VoiceService {
    // MARK: Palabra «Jarvis»

    static func fold(_ s: String) -> String {
        s.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "es"))
            .lowercased()
            .filter { $0.isLetter || $0.isNumber }
    }

    static func distance(_ a: [Character], _ b: [Character]) -> Int {
        var prev = Array(0...b.count)
        for i in 1...max(a.count, 1) where !a.isEmpty {
            var cur = [i] + Array(repeating: 0, count: b.count)
            for j in 1...max(b.count, 1) where !b.isEmpty {
                cur[j] = min(prev[j] + 1, cur[j - 1] + 1, prev[j - 1] + (a[i - 1] == b[j - 1] ? 0 : 1))
            }
            prev = cur
        }
        return prev[b.count]
    }

    /// El dictado a veces escribe «Yarvis», «Harvis»… Se aceptan las que se parecen.
    static func isJarvis(_ token: String) -> Bool {
        let t = fold(token)
        guard (4...8).contains(t.count) else { return false }
        let aliases: Set<String> = ["jarvis", "yarvis", "harvis", "jarbis", "yarbis", "charvis", "jarvi", "jarvez", "jarviz", "jervis", "yervis", "garvis", "harbis"]
        if aliases.contains(t) { return true }
        return distance(Array(t), Array("jarvis")) <= 1
    }

    /// ¿La frase empieza llamando a Jarvis (en las primeras 3 palabras)? Devuelve lo que viene después.
    /// «Jarvis, quiero un café» → orden «quiero un café». «ay qué rico un café» → no es para él.
    static func parseWake(_ raw: String) -> (called: Bool, command: String) {
        let words = raw.split(whereSeparator: { $0.isWhitespace }).map(String.init)
        for (i, w) in words.prefix(3).enumerated() where isJarvis(w) {
            // También sirve «Jarvis,» con coma pegada a la palabra siguiente.
            let rest = words.dropFirst(i + 1).joined(separator: " ")
                .trimmingCharacters(in: CharacterSet(charactersIn: " ,.:;¡!¿?"))
            return (true, rest)
        }
        return (false, "")
    }
}
