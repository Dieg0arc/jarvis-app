import AppKit
import AVFoundation
import Foundation
import Speech
import JarvisCore

extension VoiceService {
    // MARK: Voz de Jarvis (XTTS v2: timbre de la película hablando español, local)

    nonisolated static let xttsPort = 5005
    static var xttsPython: URL { piperDir.appendingPathComponent("xtts/bin/python") }
    static var xttsScript: URL { piperDir.appendingPathComponent("xtts_server.py") }
    static var xttsAvailable: Bool {
        let fm = FileManager.default
        return fm.isExecutableFile(atPath: xttsPython.path) && fm.fileExists(atPath: xttsScript.path)
            && fm.fileExists(atPath: piperDir.appendingPathComponent("ref/jarvis_ref.wav").path)
    }

    static func xttsURL(_ path: String) -> URL { URL(string: "http://127.0.0.1:\(xttsPort)\(path)")! }

    func xttsHealthy() async -> Bool {
        var req = URLRequest(url: Self.xttsURL("/health"))
        req.timeoutInterval = 2
        guard let (_, resp) = try? await URLSession.shared.data(for: req) else { return false }
        return (resp as? HTTPURLResponse)?.statusCode == 200
    }

    /// Enciende el servidor de voz en segundo plano (tarda ~20 s en cargar; mientras tanto habla Piper).
    func startXTTS() {
        guard Self.xttsAvailable else { NSLog("Jarvis: XTTS no instalado"); return }
        Task { [weak self] in
            guard let self else { return }
            if await !self.xttsHealthy() {
                let proc = Process()
                proc.executableURL = Self.xttsPython
                proc.arguments = [Self.xttsScript.path, String(Self.xttsPort)]
                proc.currentDirectoryURL = Self.piperDir
                proc.standardOutput = FileHandle.nullDevice
                proc.standardError = FileHandle.nullDevice
                proc.qualityOfService = .utility
                do { try proc.run() } catch { NSLog("Jarvis: no pude encender la voz XTTS: \(error)"); return }
                self.xttsProcess = proc
                NotificationCenter.default.addObserver(forName: NSApplication.willTerminateNotification, object: nil, queue: .main) { [weak proc] _ in
                    proc?.terminate()
                }
            }
            for _ in 0..<120 {
                if await self.xttsHealthy() { self.xttsReady = true; return }
                try? await Task.sleep(nanoseconds: 2_000_000_000)
            }
        }
    }

    func xttsSynthesize(_ text: String) async -> URL? {
        guard xttsReady else { return nil }
        var req = URLRequest(url: Self.xttsURL("/say"))
        req.httpMethod = "POST"
        req.timeoutInterval = 60
        req.httpBody = try? JSONSerialization.data(withJSONObject: ["text": text])
        let started = Date()
        guard let (data, resp) = try? await URLSession.shared.data(for: req),
              (resp as? HTTPURLResponse)?.statusCode == 200, data.count > 1000 else {
            // Si el servidor de voz se cerró (por ejemplo por la red de seguridad de memoria), se vuelve a encender.
            if await !xttsHealthy() { xttsReady = false; startXTTS() }
            return nil
        }
        Perf.log("voz-xtts", started, "letras=\(text.count)")
        let out = FileManager.default.temporaryDirectory.appendingPathComponent("jarvis-voz-\(UUID().uuidString).wav")
        guard (try? data.write(to: out)) != nil else { return nil }
        return out
    }

    /// Espera a que el servidor de voz esté listo (arrancándolo si no está encendido). Devuelve si lo está.
    func waitForXTTS(seconds: Double) async -> Bool {
        if xttsReady { return true }
        if xttsProcess == nil || xttsProcess?.isRunning == false { startXTTS() }
        let deadline = Date().addingTimeInterval(seconds)
        var warned = false
        while Date() < deadline, !xttsReady {
            if !warned, Date().addingTimeInterval(seconds - 1.5) < deadline { warned = true; flash("Cargando mi voz, un momento…") }
            try? await Task.sleep(nanoseconds: 400_000_000)
        }
        return xttsReady
    }

    /// Siempre con LA MISMA voz. Si el servidor de voz está cargando o se reinició, se espera (hasta ~50 s) en vez de
    /// cambiar a otra voz: antes, esos momentos los decía Piper (una voz mucho más aguda) y una misma respuesta
    /// podía salir con dos voces. Piper queda solo para cuando XTTS no está instalado o no logra arrancar.
    func synthesize(_ text: String) async -> URL? {
        // La voz de Ultron para todo. Si falla (sin internet), 90 s con la voz local antes de volver a intentarlo.
        if Self.voiceMode == .ultron, Date() >= alvaroDownUntil {
            if let u = await alvaroSynthesize(text) { engineLog.append("alvaro"); return u }
            alvaroDownUntil = Date().addingTimeInterval(90)
            flash("No pude usar la voz de Ultron (¿sin internet?). Uso mi voz local un rato.")
        }
        if Self.xttsAvailable {
            for _ in 0..<2 {
                if await waitForXTTS(seconds: 50), let u = await xttsSynthesize(text) { engineLog.append("xtts"); return u }
            }
        }
        Perf.log("voz-piper-RESPALDO", Date(), "letras=\(text.count)")      // queda anotado: es una voz distinta
        engineLog.append("piper")
        return await piperSynthesize(text)
    }

    /// Parte el texto en frases para empezar a hablar con la primera mientras se prepara la siguiente.
    static func chunks(_ text: String) -> [String] {
        var out: [String] = []
        var cur = ""
        for ch in text {
            cur.append(ch)
            // Pedazos cortos: el primero se oye antes y cada uno se prepara más rápido.
            if (".?!:;".contains(ch) && cur.count >= 25) || (ch == "," && cur.count >= 45) || (ch == " " && cur.count >= 90) {
                out.append(cur.trimmingCharacters(in: .whitespaces)); cur = ""
            }
        }
        let rest = cur.trimmingCharacters(in: .whitespaces)
        if !rest.isEmpty {
            if rest.count < 25, let last = out.popLast() { out.append(last + " " + rest) } else { out.append(rest) }
        }
        return out.isEmpty ? [text] : out
    }

    /// Reproduce un archivo y espera a que termine (o a que lo cortes).
    /// Por defecto borra el archivo al terminar (son temporales); las frases guardadas piden `keepFile`.
    func play(_ url: URL, keepFile: Bool = false) async {
        guard let p = try? AVAudioPlayer(contentsOf: url) else { return }
        p.delegate = self
        p.isMeteringEnabled = true
        player = p
        await withCheckedContinuation { (cont: CheckedContinuation<Void, Never>) in
            playCont = cont
            if p.play() { startMeter(p) } else { playCont = nil; cont.resume() }
        }
        meterTask?.cancel()
        meter.level = 0
        if !keepFile { try? FileManager.default.removeItem(at: url) }
    }

    /// Mide el volumen real de lo que suena, 25 veces por segundo, para que el orbe lata con la voz.
    func startMeter(_ p: AVAudioPlayer) {
        meterTask?.cancel()
        meterTask = Task { [weak self, weak p] in
            while !Task.isCancelled {
                guard let self, let p, p.isPlaying else { break }
                p.updateMeters()
                let db = Double(p.averagePower(forChannel: 0))          // de -160 (silencio) a 0 (máximo)
                let x = max(0, (db + 48) / 40)                          // -48 dB ≈ silencio … -8 dB ≈ fuerte
                self.meter.level = min(1, pow(x, 0.8))
                try? await Task.sleep(nanoseconds: 40_000_000)
            }
            self?.meter.level = 0
        }
    }

    func endPlayback() {
        player = nil
        meter.level = 0
        let c = playCont
        playCont = nil
        c?.resume()
    }
}
