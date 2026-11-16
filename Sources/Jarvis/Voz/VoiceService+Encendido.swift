import AppKit
import AVFoundation
import Foundation
import Speech
import JarvisCore

extension VoiceService {
    // MARK: Encender y apagar

    func toggle() {
        if active { stopMode() } else { Task { await startMode() } }
    }

    func authorize() async -> Bool {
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

    func installTapAndStart() -> Bool {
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
    func engineChanged() {
        guard active else { return }
        engine.stop()
        if installTapAndStart() {
            if !muted { restartSegment() }
        } else {
            stopMode()
        }
    }
}
