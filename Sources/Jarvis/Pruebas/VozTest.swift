import AVFoundation
import Foundation
import Speech
import JarvisCore

/// JARVIS_SELFTEST=voz: prueba REAL de todo el audio, con sonido de verdad por los altavoces.
///  1. Reconocimiento: audios con frases de la rutina pasan por el dictado del sistema y por el guion (sin micrófono).
///  2. Reproducción: frases fijas, texto con la voz local y secuencias mezcladas; se mide qué voz habló cada cosa,
///     cuánto tardó en sonar y el volumen real que llegó al orbe.
@MainActor
enum VozTest {
    static var bad = 0

    static func check(_ ok: Bool, _ text: String) {
        if !ok { bad += 1 }
        print("  \(ok ? "ok " : "MAL") \(text)")
    }

    static func run() async {
        let voice = VoiceService()
        print("== Estado de las voces ==")
        print("  frases de Ultron con audio: \(Phrases.all.count - PhraseAudio.missing.count)/\(Phrases.all.count)")
        print("  XTTS instalado: \(VoiceService.xttsAvailable) | Piper instalado: \(VoiceService.piperAvailable)")
        let t0 = Date()
        voice.startXTTS()
        let ready = await voice.waitForXTTS(seconds: 90)
        check(ready, String(format: "la voz local (XTTS) está lista (tardó %.1f s en estarlo)", Date().timeIntervalSince(t0)))

        await reconocimiento(voice)
        await reproduccion(voice)

        print(bad == 0 ? "\nTODO BIEN: el audio funciona de punta a punta" : "\nMAL: \(bad) comprobación(es) fallaron")
    }

    // MARK: 1. Lo que entiende

    static func reconocimiento(_ voice: VoiceService) async {
        print("\n== 1. Reconocimiento con audio real (dictado del sistema → guion de la rutina) ==")
        // Pedir el permiso abre una ventana que alguien tiene que pulsar: con la pantalla bloqueada la prueba se
        // quedaría esperando para siempre. Si está pendiente, se anota y se sigue con el resto.
        var auth = SFSpeechRecognizer.authorizationStatus()
        if auth == .notDetermined, ProcessInfo.processInfo.environment["JARVIS_VOZ_PEDIR_PERMISO"] != nil {
            auth = await voice.requestSpeechAuthorization()
        }
        guard auth == .authorized else {
            print("  --  permiso de dictado: \(auth.rawValue) (3 = concedido). Reconocimiento OMITIDO: concédelo con la pantalla desbloqueada (JARVIS_VOZ_PEDIR_PERMISO=1).")
            return
        }
        check(true, "permiso de dictado concedido")
        guard let tool = PhraseAudio.edgeTTS else { return }

        // Cada caso: lo que se «dice», y lo que el guion debe entender.
        struct Caso { let dicho: String; let ok: (String) -> Bool; let espera: String }
        let casos: [Caso] = [
            Caso(dicho: "Jarvis, ¿estás ahí?", ok: { VoiceService.parseWake($0).called && MorningRoutine.isPresence(VoiceService.parseWake($0).command) }, espera: "llamada + presencia"),
            Caso(dicho: "Jarvis, marca como hecha la tarea de inglés", ok: { VoiceService.parseWake($0).called && Intent.isCommand(VoiceService.parseWake($0).command) }, espera: "llamada + orden"),
            Caso(dicho: "Sí", ok: { MorningRoutine.yesNo($0) == .yes }, espera: "sí"),
            Caso(dicho: "Sí, comencemos", ok: { MorningRoutine.yesNo($0) == .yes }, espera: "sí"),
            Caso(dicho: "No", ok: { MorningRoutine.yesNo($0) == .no }, espera: "no"),
            Caso(dicho: "Trabajo", ok: { MorningRoutine.choice($0) == .work }, espera: "trabajo"),
            Caso(dicho: "Páginas", ok: { MorningRoutine.choice($0) == .pages }, espera: "páginas"),
            Caso(dicho: "No más por hoy", ok: { MorningRoutine.isCancel($0) }, espera: "cancelar"),
        ]
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("jarvis-voz-test-\(UUID().uuidString)")
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        for (i, c) in casos.enumerated() {
            let f = dir.appendingPathComponent("caso\(i).mp3")
            let p = Process()
            p.executableURL = tool
            p.arguments = ["--voice", Phrases.voiceName, "--text", c.dicho, "--write-media", f.path]
            p.standardOutput = FileHandle.nullDevice; p.standardError = FileHandle.nullDevice
            try? p.run(); p.waitUntilExit()
            let oido = await voice.transcribe(file: f) ?? ""
            check(c.ok(oido), "dije «\(c.dicho)» → oyó «\(oido)» → debe entender: \(c.espera)")
        }
    }

    // MARK: 2. Lo que dice

    /// Dice algo de verdad y mide: cuándo empezó a sonar, cuánto duró y el volumen que llegó al orbe.
    static func decir(_ voice: VoiceService, _ items: [Spoken]) async -> (first: Double, total: Double, peak: Double, engines: [String]) {
        voice.engineLog = []
        let t0 = Date()
        var first = -1.0, peak = 0.0
        voice.say(items)
        while Date().timeIntervalSince(t0) < 120 {
            let lv = voice.meter.level
            if lv > 0.05, first < 0 { first = Date().timeIntervalSince(t0) }
            peak = max(peak, lv)
            if !voice.speaking, Date().timeIntervalSince(t0) > 0.3 { break }
            try? await Task.sleep(nanoseconds: 40_000_000)
        }
        let total = Date().timeIntervalSince(t0)
        try? await Task.sleep(nanoseconds: 400_000_000)
        return (first, total, peak, voice.engineLog)
    }

    static func reproduccion(_ voice: VoiceService) async {
        print("\n== 2. Reproducción real (esto suena por los altavoces) ==")

        let a = await decir(voice, [.phrase(Phrases.ackCommand[0])])
        check(a.engines == ["ultron:ack-orden-1"], "frase fija «Enseguida, señor.» sonó con: \(a.engines)")
        check(a.first >= 0 && a.first < 0.8, String(format: "empezó a sonar en %.2f s (debe ser casi instantáneo)", a.first))
        check(a.peak > 0.15, String(format: "el orbe recibió volumen real (pico %.2f)", a.peak))

        let b = await decir(voice, [.text("Buenos días, señor. Tiene tres tareas pendientes y una vencida.")])
        check(!b.engines.isEmpty && b.engines.allSatisfy { $0 == "xtts" }, "texto con datos sonó con: \(b.engines) (todo debe ser xtts)")
        check(b.first >= 0, String(format: "empezó a sonar en %.2f s", b.first))
        check(b.peak > 0.15, String(format: "el orbe recibió volumen real (pico %.2f)", b.peak))

        let c = await decir(voice, [.phrase(Phrases.greetings[1]), .text("Tiene tres tareas pendientes. Lo más urgente: el informe."), .phrase(Phrases.musicPrompt)])
        check(c.engines.first == "ultron:saludo-2" && c.engines.last == "ultron:musica" && c.engines.contains("xtts"),
              "rutina (saludo + resumen + pregunta) sonó en orden con: \(c.engines)")
        check(!c.engines.contains("piper"), "ninguna parte salió con Piper (la voz aguda de respaldo)")
        print(String(format: "  duración total de la secuencia: %.1f s", c.total))
    }
}
