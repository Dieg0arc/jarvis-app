import AppKit
import AVFoundation
import Foundation
import Speech
import JarvisCore

extension VoiceService {
    // MARK: Escuchar

    func resetUtterance() {
        committed = ""
        current = ""
        transcript = ""
    }

    func startSegment() {
        guard active, !muted, let rec = recognizer else { return }
        let req = SFSpeechAudioBufferRecognitionRequest()
        req.shouldReportPartialResults = true
        req.requiresOnDeviceRecognition = true
        // Pistas para el dictado local: «Jarvis», tus proyectos y alias, tus materias y tus apps (`DictationVocabulary`).
        let book = ProjectsFile.load()
        req.contextualStrings = DictationVocabulary.contextual(
            projects: book?.proyectos.map(\.nombre) ?? [],
            aliases: book?.proyectos.flatMap(\.alias) ?? [],
            subjects: LifeFile.load()?.subjects ?? [])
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

    func endSegment() {
        segmentID += 1            // lo que llegue de la sesión vieja se ignora
        shared.set(request: nil)
        task?.cancel()
        task = nil
    }

    func restartSegment(after seconds: Double = 0) {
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

    func handle(id: Int, text: String?, isFinal: Bool, failed: Bool) {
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

    func join(_ a: String, _ b: String) -> String {
        [a, b].filter { !$0.isEmpty }.joined(separator: " ")
    }

    /// Cada 0,15 s: ¿terminaste de hablar?
    func tick() {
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
        // Terminaste si hay un silencio corto (o, con ruido de fondo, un rato sin palabras nuevas). Tiempos en `Wake`.
        if silent > Wake.endOfSpeechSilence || stale > Wake.staleText { finishUtterance(text) }
    }

    func finishUtterance(_ text: String) {
        resetUtterance()
        hearing = false
        endSegment()
        let wake = Self.parseWake(text)
        // Lo que de verdad pediste (sin la palabra «Jarvis», si la dijiste).
        let said = wake.called ? wake.command : text

        if awake || wake.called, Wake.closesConversation(said) {
            // «Eso es todo»: se cierra la conversación sin hacer nada más.
            awake = false
            onEvent?("cierre")
            restartSegment(after: 0.2)
        } else if wake.called && !wake.command.isEmpty {
            onEvent?("orden: \(wake.command)")
            deliver(wake.command)
        } else if wake.called {
            // Solo dijo «Jarvis»: contesta y espera la orden.
            awake = true
            awakeUntil = Date().addingTimeInterval(Wake.conversationWindow)
            onEvent?("despierto")
            say([.phrase(Phrases.wake)])
            if !speaking { restartSegment(after: 0.2) }
        } else if awake {
            // La conversación sigue abierta: no hace falta decir «Jarvis» otra vez.
            onEvent?("orden: \(text)")
            deliver(text)
        } else {
            onEvent?("ignorado: \(text)")
            showIgnored("No era para mí: «\(text)». Di «Jarvis» al empezar o al terminar.")
            restartSegment(after: 0.2)
        }
    }

    func deliver(_ command: String) {
        // Conversación fluida: mientras Jarvis piensa y contesta sigues «despierto». Al terminar de hablar,
        // `resumeListening` renueva la ventana (`Wake.conversationWindow`); si calla, se cierra sola.
        awake = true
        awakeUntil = Date().addingTimeInterval(Wake.thinkingGrace)
        restartSegment(after: 0.2)
        onFinal?(command)
    }
}
