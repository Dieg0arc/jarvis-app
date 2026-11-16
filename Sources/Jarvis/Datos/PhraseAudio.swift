import Foundation
import JarvisCore

/// El audio de las frases fijas («Dime, señor.», los saludos, las preguntas de la rutina…).
///
/// Cada frase se genera UNA vez y queda guardada como archivo: después suena al instante. Los textos de `Phrases` son
/// fijos y no llevan nada personal; lo que Jarvis te dice con tus datos nunca pasa por aquí.
enum PhraseAudio {
    /// De dónde sale la voz de las frases fijas. Se elige con una palabra en `voice/frases.txt`:
    ///  · clon      (por defecto) las dice el MISMO servidor local que todo lo demás, con el clon de Álvaro:
    ///              una sola voz en toda la app, sin internet y sin enviar nada a nadie.
    ///  · original  el audio real de Álvaro (generado con edge-tts, necesita internet UNA vez). Suena un poco distinto
    ///              al clon que usa el resto: medido con el codificador de voz de XTTS, 0,56 frente a 0,69 entre dos
    ///              frases reales de Álvaro.
    enum Source: String { case clon, original }

    static var source: Source {
        let f = Config.projectDir.appendingPathComponent("voice/frases.txt")
        let word = (try? String(contentsOf: f, encoding: .utf8))?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return word.flatMap(Source.init(rawValue:)) ?? .clon
    }

    static var dir: URL {
        Config.projectDir.appendingPathComponent(source == .clon ? "voice/ultron-clon" : "voice/ultron")
    }

    static func fileName(_ phrase: Phrase) -> String {
        source == .clon ? phrase.fileName.replacingOccurrences(of: ".mp3", with: ".wav") : phrase.fileName
    }

    /// El audio de esa frase, si ya está generado (y no está vacío o a medias).
    static func url(for phrase: Phrase) -> URL? {
        let u = dir.appendingPathComponent(fileName(phrase))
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
        if source == .clon { return await generateMissingWithClone() }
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

    /// Genera las frases con el servidor de voz local (el clon). Debe estar encendido y listo.
    private nonisolated static func generateMissingWithClone() async -> Report {
        var report = Report()
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        for phrase in missing {
            let started = Date()
            var req = URLRequest(url: URL(string: "http://127.0.0.1:\(VoiceService.xttsPort)/say")!)
            req.httpMethod = "POST"
            req.timeoutInterval = 90
            req.httpBody = try? JSONSerialization.data(withJSONObject: ["text": phrase.text])
            if let (data, resp) = try? await URLSession.shared.data(for: req),
               (resp as? HTTPURLResponse)?.statusCode == 200, data.count > 1000,
               (try? data.write(to: dir.appendingPathComponent(fileName(phrase)), options: .atomic)) != nil {
                report.generated.append((phrase.id, Date().timeIntervalSince(started)))
            } else {
                report.failed.append(phrase.id)
            }
        }
        return report
    }

    private nonisolated static func run(_ tool: URL, phrase: Phrase, timeout: TimeInterval = 40) async -> Bool {
        await withCheckedContinuation { (cont: CheckedContinuation<Bool, Never>) in
            DispatchQueue.global().async {
                let tmp = dir.appendingPathComponent(".\(fileName(phrase)).part")
                let final = dir.appendingPathComponent(fileName(phrase))
                let p = Process()
                p.executableURL = tool
                // Los argumentos van como lista (no por una terminal): el texto nunca se interpreta como comando.
                p.arguments = ["--voice", Phrases.voiceName, "--text", phrase.text, "--write-media", tmp.path]       // (el archivo temporal termina en .part)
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
