import AppKit
import AVFoundation
import Foundation
import JarvisCore

extension VoiceService {
    // MARK: La voz de Ultron (Álvaro) para TODO lo que Jarvis dice
    //
    // Por defecto Jarvis habla con la voz de Ultron, también lo que lleva tus datos (resumen del día, tareas, agenda).
    // Eso significa que ese TEXTO viaja a Microsoft para convertirse en audio (edge-tts, un servicio no oficial).
    // Para que todo se quede en el Mac: escribir «local» en ~/Projects/openjarvis-local/voice/voz.txt.
    // Si no hay internet (o el servicio falla), Jarvis habla con la voz local mientras tanto.

    enum VoiceMode: String { case ultron, local }

    static var voiceMode: VoiceMode {
        let f = Config.projectDir.appendingPathComponent("voice/voz.txt")
        let word = (try? String(contentsOf: f, encoding: .utf8))?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return word.flatMap(VoiceMode.init(rawValue:)) ?? .ultron
    }

    /// Convierte un texto en audio con Álvaro. Devuelve nil si no se pudo (sin internet, tiempo agotado…).
    func alvaroSynthesize(_ text: String) async -> URL? {
        guard let tool = PhraseAudio.edgeTTS else { return nil }
        if ProcessInfo.processInfo.environment["JARVIS_SIN_INTERNET"] != nil { return nil }   // para probar el respaldo
        let started = Date()
        let out = FileManager.default.temporaryDirectory.appendingPathComponent("jarvis-alvaro-\(UUID().uuidString).mp3")
        let ok: Bool = await withCheckedContinuation { (cont: CheckedContinuation<Bool, Never>) in
            DispatchQueue.global().async {
                let p = Process()
                p.executableURL = tool
                // Lista de argumentos (no una terminal): el texto nunca se interpreta como comando.
                p.arguments = ["--voice", Phrases.voiceName, "--text", text, "--write-media", out.path]
                p.standardOutput = FileHandle.nullDevice
                p.standardError = FileHandle.nullDevice
                do { try p.run() } catch { cont.resume(returning: false); return }
                let flag = TimeoutFlag()
                let killer = DispatchWorkItem { if p.isRunning { flag.set(); p.terminate() } }
                DispatchQueue.global().asyncAfter(deadline: .now() + 15, execute: killer)
                p.waitUntilExit()
                killer.cancel()
                let size = (try? FileManager.default.attributesOfItem(atPath: out.path)[.size] as? Int) ?? 0
                cont.resume(returning: !flag.isSet && p.terminationStatus == 0 && size > 1000)
            }
        }
        guard ok else { try? FileManager.default.removeItem(at: out); return nil }
        Perf.log("voz-alvaro", started, "letras=\(text.count)")
        return out
    }
}
