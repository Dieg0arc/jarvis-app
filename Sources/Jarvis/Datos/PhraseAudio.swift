import Foundation
import JarvisCore

/// El audio de las frases fijas con la voz de Ultron (Álvaro).
///
/// Cada frase se genera UNA vez (necesita internet esa sola vez) y queda guardada como archivo.
/// Desde entonces suena al instante y sin conexión. Solo se envían a Microsoft los textos de `Phrases`,
/// que son fijos y no llevan nada tuyo; lo que Jarvis te dice con datos personales nunca pasa por aquí.
enum PhraseAudio {
    static var dir: URL { Config.projectDir.appendingPathComponent("voice/ultron") }

    /// El audio de esa frase, si ya está generado (y no está vacío o a medias).
    static func url(for phrase: Phrase) -> URL? {
        let u = dir.appendingPathComponent(phrase.fileName)
        let size = (try? FileManager.default.attributesOfItem(atPath: u.path)[.size] as? Int) ?? 0
        return size > 1000 ? u : nil
    }

    static var missing: [Phrase] { Phrases.all.filter { url(for: $0) == nil } }

    /// Dónde está `edge-tts`: primero un entorno propio de Jarvis; si no, el de Ultron mientras exista.
    static var edgeTTS: URL? {
        let home = FileManager.default.homeDirectoryForCurrentUser
        let candidates = [
            Config.projectDir.appendingPathComponent("voice/edge/bin/edge-tts"),
            home.appendingPathComponent("jarvis/venv/bin/edge-tts"),
        ]
        return candidates.first { FileManager.default.isExecutableFile(atPath: $0.path) }
    }

    struct Report {
        var generated: [(id: String, seconds: Double)] = []
        var failed: [String] = []
    }

    /// Genera lo que falte. Cada frase tiene un tiempo límite; un fallo no detiene a las demás.
    nonisolated static func generateMissing() async -> Report {
        var report = Report()
        guard let tool = edgeTTS else {
            report.failed = ["No encontré edge-tts (ni en voice/edge ni en ~/jarvis/venv)."]
            return report
        }
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        for phrase in missing {
            let started = Date()
            let ok = await run(tool, phrase: phrase)
            if ok { report.generated.append((phrase.id, Date().timeIntervalSince(started))) }
            else { report.failed.append(phrase.id) }
        }
        return report
    }

    private nonisolated static func run(_ tool: URL, phrase: Phrase, timeout: TimeInterval = 40) async -> Bool {
        await withCheckedContinuation { (cont: CheckedContinuation<Bool, Never>) in
            DispatchQueue.global().async {
                let tmp = dir.appendingPathComponent(".\(phrase.fileName).part")
                let final = dir.appendingPathComponent(phrase.fileName)
                let p = Process()
                p.executableURL = tool
                // Los argumentos van como lista (no por una terminal): el texto nunca se interpreta como comando.
                p.arguments = ["--voice", Phrases.voiceName, "--text", phrase.text, "--write-media", tmp.path]
                p.standardOutput = FileHandle.nullDevice
                p.standardError = FileHandle.nullDevice
                do { try p.run() } catch { cont.resume(returning: false); return }
                let flag = TimeoutFlag()
                let killer = DispatchWorkItem { if p.isRunning { flag.set(); p.terminate() } }
                DispatchQueue.global().asyncAfter(deadline: .now() + timeout, execute: killer)
                p.waitUntilExit()
                killer.cancel()
                let size = (try? FileManager.default.attributesOfItem(atPath: tmp.path)[.size] as? Int) ?? 0
                guard !flag.isSet, p.terminationStatus == 0, size > 1000 else {
                    try? FileManager.default.removeItem(at: tmp)
                    cont.resume(returning: false)
                    return
                }
                try? FileManager.default.removeItem(at: final)
                cont.resume(returning: (try? FileManager.default.moveItem(at: tmp, to: final)) != nil)
            }
        }
    }
}
