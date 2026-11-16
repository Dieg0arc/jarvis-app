import AppKit
import AVFoundation
import Foundation
import Speech
import JarvisCore

extension VoiceService {
    // MARK: Elección de idioma y voz

    /// Español con dictado local disponible; primero el de tu región.
    static func makeRecognizer() -> SFSpeechRecognizer? {
        var ids: [String] = []
        let current = Locale.current.identifier.replacingOccurrences(of: "_", with: "-")
        if current.hasPrefix("es") { ids.append(current) }
        ids += ["es-CO", "es-MX", "es-US", "es-ES"]
        for id in ids {
            if let r = SFSpeechRecognizer(locale: Locale(identifier: id)), r.supportsOnDeviceRecognition { return r }
        }
        return SFSpeechRecognizer(locale: Locale(identifier: ids.first ?? "es-ES"))
    }

    /// Una voz de hombre en español (Jarvis es un mayordomo): primero las de mejor calidad que haya
    /// instaladas, luego Eddy / Reed / Rocko; si no hay, la mejor que exista.
    static func bestVoice() -> AVSpeechSynthesisVoice? {
        let spanish = AVSpeechSynthesisVoice.speechVoices().filter { $0.language.hasPrefix("es") }
        let maleNames = ["jorge", "diego", "juan", "carlos", "eddy", "reed", "rocko", "grandpa"]
        func score(_ v: AVSpeechSynthesisVoice) -> Int {
            var s = 0
            switch v.quality {
            case .premium: s += 30
            case .enhanced: s += 20
            default: break
            }
            let name = v.name.lowercased()
            if let i = maleNames.firstIndex(where: { name.hasPrefix($0) }) { s += 18 - i }
            if v.gender == .male { s += 6 }
            if ["es-CO", "es-MX", "es-US", "es-419"].contains(v.language) { s += 5 }
            return s
        }
        return spanish.max { score($0) < score($1) } ?? AVSpeechSynthesisVoice(language: "es-ES")
    }
}
