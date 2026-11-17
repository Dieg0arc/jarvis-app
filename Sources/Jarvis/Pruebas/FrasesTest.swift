import AVFoundation
import Foundation
import JarvisCore

/// JARVIS_SELFTEST=frases: genera el audio que falte de las frases fijas (voz de Ultron) y revisa que cada archivo
/// sea audio de verdad (que dure y que no esté en silencio). Es la única vez que se necesita internet.
@MainActor
enum FrasesTest {
    static func run() async {
        let total = Phrases.all.count
        print("origen de la voz de las frases: \(PhraseAudio.source.rawValue)")
        if PhraseAudio.source == .clon {
            let voice = VoiceService()
            voice.startXTTS()
            print(await voice.waitForXTTS(seconds: 120) ? "servidor de voz local listo" : "MAL: el servidor de voz local no arrancó")
        }
        print("frases fijas: \(total) | con audio guardado: \(total - PhraseAudio.missing.count) | faltan: \(PhraseAudio.missing.count)")
        print("carpeta: \(PhraseAudio.dir.path)")
        if !PhraseAudio.missing.isEmpty {
            let started = Date()
            let r = await PhraseAudio.generateMissing()
            for g in r.generated { print(String(format: "  generada %@ en %.2f s", g.id, g.seconds)) }
            for f in r.failed { print("  FALLÓ: \(f)") }
            print(String(format: "generadas %d, fallidas %d, total %.1f s", r.generated.count, r.failed.count, Date().timeIntervalSince(started)))
        }
        // Revisión de cada archivo: duración y volumen medio (un archivo mudo o cortado se nota aquí).
        var bad = 0
        for p in Phrases.all {
            guard let url = PhraseAudio.url(for: p), let (dur, rms) = measure(url) else {
                print("  FALTA o ilegible: \(p.id)"); bad += 1; continue
            }
            let ok = dur > 0.6 && rms > 0.01
            if !ok { bad += 1 }
            print(String(format: "  %@ %-18@ %5.2f s  volumen %.3f  «%@»", ok ? "ok " : "MAL", p.id as NSString, dur, rms, String(p.text.prefix(46)) as NSString))
        }
        print(bad == 0 ? "todas las frases tienen audio válido" : "MAL: \(bad) frase(s) sin audio válido")
    }

    /// JARVIS_SELFTEST=dia: muestra lo que Jarvis te diría AHORA con tus tareas y tu agenda reales (solo lectura, sin voz).
    static func dia() async {
        let tasks = TaskStore()
        tasks.load()
        let cal = CalendarStore()
        await cal.load()
        let now = Clock.now
        let pending = tasks.tasks.filter { !$0.done }
        let slots = cal.access == .granted ? FreeSlots.compute(events: cal.events, day: now, now: now) : []
        print("calendario: \(cal.access) | eventos hoy: \(cal.events.count) | tareas pendientes: \(pending.count)\n")
        print("== Lo que dice al encender el micrófono (corto, sin resumen) ==")
        print(Phrases.ready.map { "  «\($0.text)»" }.joined(separator: "\n"))
        print("\n== Después de hacer lo que pidas, pregunta una a la vez ==")
        for f in FollowUp.chain(after: "voy a empezar con Fingest") { print("  \(f.question)") }
        print("\n== Si dices «sí» a las tareas ==")
        print("  " + DayBrief.spokenTasks(now: now, tasks: pending, suggestion: DayBrief.suggestion(now: now, tasks: pending, slots: slots)))
        print("\n== Si dices «sí» a la agenda ==")
        print("  " + DayBrief.spokenAgenda(now: now, events: cal.events, calendar: cal.access, slots: slots))
        print("\n== Respuestas directas, sin modelo ==")
        for q in ["¿qué hora es?", "¿cuál es mi tarea más urgente?", "¿tengo algo vencido?", "¿cuántas tareas tengo?", "¿qué reuniones tengo?", "¿cuándo estoy libre?"] {
            print("  «\(q)» → \(QuickAnswers.answer(q, now: now, tasks: tasks.tasks, events: cal.events, calendar: cal.access, slots: slots) ?? "(modelo)")")
        }
    }

    /// (duración en segundos, volumen RMS) leyendo el archivo; sin reproducir nada.
    static func measure(_ url: URL) -> (Double, Double)? {
        guard let f = try? AVAudioFile(forReading: url) else { return nil }
        let frames = AVAudioFrameCount(f.length)
        guard frames > 0, let buf = AVAudioPCMBuffer(pcmFormat: f.processingFormat, frameCapacity: frames),
              (try? f.read(into: buf)) != nil, let ch = buf.floatChannelData?[0] else { return nil }
        var sum: Float = 0
        for i in 0..<Int(buf.frameLength) { sum += ch[i] * ch[i] }
        let rms = (sum / Float(max(1, buf.frameLength))).squareRoot()
        return (Double(f.length) / f.processingFormat.sampleRate, Double(rms))
    }
}
