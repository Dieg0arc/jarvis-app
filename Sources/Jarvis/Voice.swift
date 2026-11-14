import AppKit
import AVFoundation
import Foundation
import Speech

/// Lo que llega del micrófono, compartido entre el hilo de audio y la app.
/// Aquí se mide también cuánto ruido hay para saber cuándo dejaste de hablar.
final class AudioShared: @unchecked Sendable {
    private let lock = NSLock()
    private var request: SFSpeechAudioBufferRecognitionRequest?
    private var lastVoiceAt = Date.distantPast
    private var noiseFloor: Float = 0.004
    private var muted = false

    func set(request: SFSpeechAudioBufferRecognitionRequest?) {
        lock.lock(); defer { lock.unlock() }
        self.request = request
    }

    func set(muted: Bool) {
        lock.lock(); defer { lock.unlock() }
        self.muted = muted
        if muted { request = nil }
    }

    var lastVoice: Date {
        lock.lock(); defer { lock.unlock() }
        return lastVoiceAt
    }

    func markVoice() {
        lock.lock(); defer { lock.unlock() }
        lastVoiceAt = Date()
    }

    func feed(_ buffer: AVAudioPCMBuffer) {
        var rms: Float = 0
        if let ch = buffer.floatChannelData?[0] {
            let n = Int(buffer.frameLength)
            var sum: Float = 0
            for i in 0..<n { sum += ch[i] * ch[i] }
            rms = (sum / Float(max(n, 1))).squareRoot()
        }
        lock.lock(); defer { lock.unlock() }
        if muted { return }
        // "Hay voz" cuando el sonido supera claramente el ruido de fondo.
        if rms > max(0.012, noiseFloor * 3) {
            lastVoiceAt = Date()
        } else {
            noiseFloor = min(0.03, noiseFloor * 0.98 + rms * 0.02)
        }
        request?.append(buffer)
    }
}

/// Voz de Jarvis. Tocas el cerebro y se queda escuchando; solo atiende lo que empieza con «Jarvis».
/// Todo ocurre dentro del Mac: el dictado es el del sistema en modo local y la voz es la del sistema.
/// Si el dictado local en español no está instalado, no se usa el de Apple en internet: se avisa.
@MainActor
final class VoiceService: NSObject, ObservableObject, AVSpeechSynthesizerDelegate, AVAudioPlayerDelegate {
    /// Modo conversación encendido (el cerebro fue tocado).
    @Published var active = false
    /// Estás hablando ahora mismo (se oye voz).
    @Published var hearing = false
    /// Dijiste «Jarvis» solo: la próxima frase ya es la orden.
    @Published var awake = false
    @Published var speaking = false
    /// Lo que va entendiendo mientras hablas.
    @Published var transcript = ""
    /// Última frase que no fue para Jarvis (se muestra un momento y se olvida).
    @Published var ignoredLine: String?
    @Published var notice: String?
    @Published var voiceReplies: Bool = UserDefaults.standard.object(forKey: "voiceReplies") as? Bool ?? true {
        didSet {
            UserDefaults.standard.set(voiceReplies, forKey: "voiceReplies")
            if !voiceReplies { stopSpeaking() }
        }
    }

    /// Se llama con la orden (sin la palabra «Jarvis») cuando terminas de hablar.
    var onFinal: ((String) -> Void)?
    /// Solo para pruebas: cuenta lo que pasó ("orden: …", "ignorado: …", "despierto").
    var onEvent: ((String) -> Void)?
    /// La última orden fue por voz: entonces Jarvis también contesta hablando.
    var replyByVoice = false

    private let engine = AVAudioEngine()
    private let shared = AudioShared()
    private var task: SFSpeechRecognitionTask?
    private var segmentID = 0
    private var segmentStart = Date()
    private var committed = ""      // frases que el dictado ya cerró dentro de esta orden
    private var current = ""        // frase que se está escuchando
    private var lastChange = Date()
    private var awakeUntil = Date.distantPast
    private var watcher: Task<Void, Never>?
    private var noticeTask: Task<Void, Never>?
    private var ignoredTask: Task<Void, Never>?
    private var resumeTask: Task<Void, Never>?
    private var muted = false
    private let debug = ProcessInfo.processInfo.environment["JARVIS_VOICE_DEBUG"] != nil
    private let synth = AVSpeechSynthesizer()
    private var player: AVAudioPlayer?
    private var speakToken = 0
    private var piperProcess: Process?
    private var xttsProcess: Process?
    private var playCont: CheckedContinuation<Void, Never>?
    /// La voz de Jarvis (timbre de la película, en español) ya cargó y puede hablar.
    @Published var xttsReady = false
    private lazy var recognizer: SFSpeechRecognizer? = Self.makeRecognizer()

    override init() {
        super.init()
        synth.delegate = self
        NotificationCenter.default.addObserver(forName: .AVAudioEngineConfigurationChange, object: engine, queue: .main) { [weak self] _ in
            Task { @MainActor in self?.engineChanged() }
        }
    }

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

    // MARK: Palabra «Jarvis»

    private static func fold(_ s: String) -> String {
        s.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "es"))
            .lowercased()
            .filter { $0.isLetter || $0.isNumber }
    }

    private static func distance(_ a: [Character], _ b: [Character]) -> Int {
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

    // MARK: Avisos

    func flash(_ text: String) {
        notice = text
        noticeTask?.cancel()
        noticeTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 9_000_000_000)
            guard !Task.isCancelled else { return }
            self?.notice = nil
        }
    }

    private func showIgnored(_ text: String) {
        ignoredLine = text
        ignoredTask?.cancel()
        ignoredTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 4_000_000_000)
            guard !Task.isCancelled else { return }
            self?.ignoredLine = nil
        }
    }

    // MARK: Encender y apagar

    func toggle() {
        if active { stopMode() } else { Task { await startMode() } }
    }

    private func authorize() async -> Bool {
        let speech = await requestSpeechAuthorization()
        guard speech == .authorized else {
            flash("Falta el permiso de reconocimiento de voz: Ajustes del Sistema → Privacidad y seguridad → Reconocimiento de voz.")
            return false
        }
        let mic = await AVCaptureDevice.requestAccess(for: .audio)
        guard mic else {
            flash("Falta el permiso del micrófono: Ajustes del Sistema → Privacidad y seguridad → Micrófono.")
            return false
        }
        return true
    }

    func startMode() async {
        guard !active else { return }
        stopSpeaking()
        guard let rec = recognizer, rec.isAvailable else {
            flash("El reconocimiento de voz no está disponible ahora mismo.")
            return
        }
        // Privacidad: solo se usa el dictado que corre en tu Mac, nunca el de internet.
        guard rec.supportsOnDeviceRecognition else {
            flash("Falta instalar el dictado en español: Ajustes del Sistema → Teclado → Dictado. Jarvis no manda tu voz a internet.")
            return
        }
        guard await authorize() else { return }
        guard installTapAndStart() else { return }

        notice = nil
        active = true
        muted = false
        resetUtterance()
        awake = false
        startSegment()
        watcher?.cancel()
        watcher = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 150_000_000)
                self?.tick()
            }
        }
    }

    func stopMode() {
        guard active else { return }
        active = false
        watcher?.cancel()
        watcher = nil
        resumeTask?.cancel()
        endSegment()
        shared.set(muted: true)
        engine.stop()
        engine.inputNode.removeTap(onBus: 0)
        resetUtterance()
        hearing = false
        awake = false
        muted = false
    }

    private func installTapAndStart() -> Bool {
        let input = engine.inputNode
        input.removeTap(onBus: 0)
        let format = input.outputFormat(forBus: 0)
        let box = shared
        input.installTap(onBus: 0, bufferSize: 1024, format: format) { buffer, _ in
            box.feed(buffer)
        }
        engine.prepare()
        do {
            try engine.start()
            shared.set(muted: false)
            return true
        } catch {
            input.removeTap(onBus: 0)
            flash("No pude abrir el micrófono: \(error.localizedDescription)")
            return false
        }
    }

    /// Cambió el micrófono (por ejemplo, conectaste unos audífonos): se vuelve a abrir.
    private func engineChanged() {
        guard active else { return }
        engine.stop()
        if installTapAndStart() {
            if !muted { restartSegment() }
        } else {
            stopMode()
        }
    }

    // MARK: Escuchar

    private func resetUtterance() {
        committed = ""
        current = ""
        transcript = ""
    }

    private func startSegment() {
        guard active, !muted, let rec = recognizer else { return }
        let req = SFSpeechAudioBufferRecognitionRequest()
        req.shouldReportPartialResults = true
        req.requiresOnDeviceRecognition = true
        req.contextualStrings = ["Jarvis"]
        segmentID += 1
        let id = segmentID
        segmentStart = Date()
        shared.set(request: req)
        task = rec.recognitionTask(with: req) { [weak self] result, error in
            let text = result?.bestTranscription.formattedString
            let final = result?.isFinal ?? false
            let failed = error != nil
            Task { @MainActor in self?.handle(id: id, text: text, isFinal: final, failed: failed) }
        }
    }

    private func endSegment() {
        segmentID += 1            // lo que llegue de la sesión vieja se ignora
        shared.set(request: nil)
        task?.cancel()
        task = nil
    }

    private func restartSegment(after seconds: Double = 0) {
        endSegment()
        guard active else { return }
        if seconds <= 0 { startSegment(); return }
        resumeTask?.cancel()
        resumeTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000))
            guard !Task.isCancelled else { return }
            self?.startSegment()
        }
    }

    private func handle(id: Int, text: String?, isFinal: Bool, failed: Bool) {
        guard active, !muted, id == segmentID else { return }
        if debug { onEvent?("  [seg \(id)] texto=«\(text ?? "")» final=\(isFinal) error=\(failed)") }
        if let text, !text.isEmpty {
            if text != current { lastChange = Date() }
            current = text
            transcript = join(committed, current)
        }
        if isFinal || failed {
            // El dictado cerró una frase por una pausa; la orden sigue abierta hasta que haya silencio de verdad.
            if !current.isEmpty {
                committed = join(committed, current)
                current = ""
            }
            let quick = Date().timeIntervalSince(segmentStart) < 1
            restartSegment(after: failed && quick ? 1 : 0)
        }
    }

    private func join(_ a: String, _ b: String) -> String {
        [a, b].filter { !$0.isEmpty }.joined(separator: " ")
    }

    /// Cada 0,15 s: ¿terminaste de hablar?
    private func tick() {
        guard active, !muted else { return }
        if awake, Date() > awakeUntil { awake = false }
        let text = join(committed, current).trimmingCharacters(in: .whitespacesAndNewlines)
        if text.isEmpty {
            hearing = false
            // El dictado se renueva cada rato para que no se quede pegado.
            if Date().timeIntervalSince(segmentStart) > 50 { restartSegment() }
            return
        }
        hearing = true
        let now = Date()
        let silent = now.timeIntervalSince(shared.lastVoice)
        let stale = now.timeIntervalSince(lastChange)
        // Terminaste si hay ~2 s de silencio (o, con ruido de fondo, 4 s sin palabras nuevas).
        if silent > 2.0 || stale > 4.0 { finishUtterance(text) }
    }

    private func finishUtterance(_ text: String) {
        resetUtterance()
        hearing = false
        endSegment()
        let wake = Self.parseWake(text)

        if wake.called && !wake.command.isEmpty {
            awake = false
            onEvent?("orden: \(wake.command)")
            deliver(wake.command)
        } else if wake.called {
            // Solo dijo «Jarvis»: contesta y espera la orden.
            awake = true
            awakeUntil = Date().addingTimeInterval(15)
            onEvent?("despierto")
            speak("Dime, señor.", force: true)
            if !speaking { restartSegment(after: 0.2) }
        } else if awake {
            awake = false
            onEvent?("orden: \(text)")
            deliver(text)
        } else {
            onEvent?("ignorado: \(text)")
            showIgnored("No era para mí: «\(text)». Empieza con «Jarvis».")
            restartSegment(after: 0.2)
        }
    }

    private func deliver(_ command: String) {
        restartSegment(after: 0.2)
        onFinal?(command)
    }

    // MARK: Voz humana (Piper, corre en tu Mac)

    /// Carpeta con Piper y las voces: ~/Projects/openjarvis-local/voice
    static let piperDir = FileManager.default.homeDirectoryForCurrentUser
        .appendingPathComponent("Projects/openjarvis-local/voice")
    /// Voz en español de México, calidad alta, de hombre.
    static let piperModel = "es_MX-claude-high"

    static var piperPython: URL { piperDir.appendingPathComponent("venv/bin/python") }
    static var piperModelFile: URL { piperDir.appendingPathComponent("models/\(piperModel).onnx") }

    static var piperAvailable: Bool {
        let fm = FileManager.default
        return fm.isExecutableFile(atPath: piperPython.path) && fm.fileExists(atPath: piperModelFile.path)
            && fm.fileExists(atPath: piperModelFile.path + ".json")
    }

    /// Convierte el texto en un archivo de audio con la voz de Piper. Devuelve nil si algo falla.
    func piperSynthesize(_ text: String) async -> URL? {
        guard Self.piperAvailable else { return nil }
        let out = FileManager.default.temporaryDirectory.appendingPathComponent("jarvis-voz-\(UUID().uuidString).wav")
        let proc = Process()
        proc.executableURL = Self.piperPython
        proc.arguments = ["-m", "piper", "-m", Self.piperModelFile.path, "-c", Self.piperModelFile.path + ".json",
                          "-f", out.path, "--length-scale", "1.04"]
        let input = Pipe()
        proc.standardInput = input
        proc.standardOutput = FileHandle.nullDevice
        proc.standardError = FileHandle.nullDevice
        piperProcess = proc
        let ok: Bool = await withCheckedContinuation { cont in
            DispatchQueue.global(qos: .userInitiated).async {
                do {
                    try proc.run()
                    input.fileHandleForWriting.write(Data(text.utf8))
                    try? input.fileHandleForWriting.close()
                    proc.waitUntilExit()
                    cont.resume(returning: proc.terminationStatus == 0)
                } catch {
                    cont.resume(returning: false)
                }
            }
        }
        if piperProcess === proc { piperProcess = nil }
        guard ok, FileManager.default.fileExists(atPath: out.path) else { return nil }
        return out
    }

    // MARK: Voz de Jarvis (XTTS v2: timbre de la película hablando español, local)

    static let xttsPort = 5005
    static var xttsPython: URL { piperDir.appendingPathComponent("xtts/bin/python") }
    static var xttsScript: URL { piperDir.appendingPathComponent("xtts_server.py") }
    static var xttsAvailable: Bool {
        let fm = FileManager.default
        return fm.isExecutableFile(atPath: xttsPython.path) && fm.fileExists(atPath: xttsScript.path)
            && fm.fileExists(atPath: piperDir.appendingPathComponent("ref/jarvis_ref.wav").path)
    }

    private static func xttsURL(_ path: String) -> URL { URL(string: "http://127.0.0.1:\(xttsPort)\(path)")! }

    private func xttsHealthy() async -> Bool {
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

    /// Voz de Jarvis si ya cargó; si no, Piper.
    func synthesize(_ text: String) async -> URL? {
        if let u = await xttsSynthesize(text) { return u }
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
    private func play(_ url: URL) async {
        guard let p = try? AVAudioPlayer(contentsOf: url) else { return }
        p.delegate = self
        player = p
        await withCheckedContinuation { (cont: CheckedContinuation<Void, Never>) in
            playCont = cont
            if !p.play() { playCont = nil; cont.resume() }
        }
        try? FileManager.default.removeItem(at: url)
    }

    private func endPlayback() {
        player = nil
        let c = playCont
        playCont = nil
        c?.resume()
    }

    // MARK: Hablar

    /// Quita el formato para que suene natural y recorta lo muy largo (primeras líneas, máximo ~450 letras).
    static func speakable(_ raw: String) -> String {
        var t = raw.replacingOccurrences(of: "**", with: "")
        t = t.replacingOccurrences(of: "•", with: "")
        t = t.replacingOccurrences(of: "«", with: "").replacingOccurrences(of: "»", with: "")
        t = t.replacingOccurrences(of: " — ", with: ", ").replacingOccurrences(of: "—", with: ", ")
        t = t.replacingOccurrences(of: "–", with: " a ")
        let lines = t.split(separator: "\n").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        var out = ""
        for line in lines {
            if out.count + line.count > 450 { break }
            let ends = line.hasSuffix(".") || line.hasSuffix("?") || line.hasSuffix("!") || line.hasSuffix(":")
            out += ends ? line + " " : line + ". "
        }
        if out.isEmpty { out = String(t.prefix(450)) }
        return out.trimmingCharacters(in: .whitespaces)
    }

    func speak(_ raw: String, force: Bool = false) {
        let text = Self.speakable(raw)
        guard (voiceReplies || force), !text.isEmpty else { return }
        synth.stopSpeaking(at: .immediate)
        player?.stop()
        endPlayback()
        piperProcess?.terminate()
        // Mientras Jarvis habla, el micrófono se queda quieto para que no se escuche a sí mismo.
        if active {
            muted = true
            shared.set(muted: true)
            endSegment()
            resetUtterance()
            hearing = false
        }
        speakToken += 1
        let token = speakToken
        speaking = true
        Task { [weak self] in
            guard let self else { return }
            let parts = Self.chunks(text)
            var next: Task<URL?, Never>? = Task { await self.synthesize(parts[0]) }
            for i in parts.indices {
                let url = await next?.value
                if i + 1 < parts.count {
                    let t = parts[i + 1]
                    next = Task { await self.synthesize(t) }
                } else { next = nil }
                guard token == self.speakToken else { return }
                guard let url else {
                    // Plan B: la voz del sistema con lo que falta.
                    let u = AVSpeechUtterance(string: parts[i...].joined(separator: " "))
                    u.voice = Self.bestVoice()
                    u.rate = 0.5
                    u.pitchMultiplier = 0.95
                    self.synth.speak(u)
                    return
                }
                await self.play(url)
            }
            if token == self.speakToken {
                self.speaking = false
                self.resumeListening()
            }
        }
    }

    func stopSpeaking() {
        speakToken += 1
        piperProcess?.terminate()
        piperProcess = nil
        player?.stop()
        endPlayback()
        synth.stopSpeaking(at: .immediate)
        speaking = false
        resumeListening()
    }

    nonisolated func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        Task { @MainActor in self.endPlayback() }
    }

    /// Termina de hablar: espera un instante (para no oír el eco) y vuelve a escuchar.
    private func resumeListening() {
        guard active, muted else { return }
        resumeTask?.cancel()
        resumeTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 600_000_000)
            guard !Task.isCancelled, let self, self.active, !self.synth.isSpeaking, self.player == nil, !self.speaking else { return }
            self.muted = false
            self.shared.set(muted: false)
            if self.awake { self.awakeUntil = Date().addingTimeInterval(15) }
            self.startSegment()
        }
    }

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        Task { @MainActor in
            self.speaking = self.synth.isSpeaking || self.player != nil
            if !self.speaking { self.resumeListening() }
        }
    }

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didCancel utterance: AVSpeechUtterance) {
        Task { @MainActor in self.speaking = self.synth.isSpeaking || self.player != nil }
    }

    // MARK: Pruebas

    /// Transcribe un archivo de audio con el dictado local (para probar sin hablarle al micrófono).
    func transcribe(file url: URL) async -> String? {
        guard let rec = recognizer else { return nil }
        let req = SFSpeechURLRecognitionRequest(url: url)
        req.requiresOnDeviceRecognition = rec.supportsOnDeviceRecognition
        req.shouldReportPartialResults = false
        return await withCheckedContinuation { (cont: CheckedContinuation<String?, Never>) in
            var finished = false
            let task = rec.recognitionTask(with: req) { result, error in
                if finished { return }
                if let r = result, r.isFinal {
                    finished = true
                    cont.resume(returning: r.bestTranscription.formattedString)
                } else if error != nil {
                    finished = true
                    cont.resume(returning: nil)
                }
            }
            // Si el dictado no contesta en 20 s, se rinde en lugar de quedarse colgado.
            DispatchQueue.main.asyncAfter(deadline: .now() + 20) {
                if !finished { finished = true; task.cancel(); cont.resume(returning: nil) }
            }
        }
    }

    func requestSpeechAuthorization() async -> SFSpeechRecognizerAuthorizationStatus {
        await withCheckedContinuation { (cont: CheckedContinuation<SFSpeechRecognizerAuthorizationStatus, Never>) in
            SFSpeechRecognizer.requestAuthorization { cont.resume(returning: $0) }
        }
    }
}
