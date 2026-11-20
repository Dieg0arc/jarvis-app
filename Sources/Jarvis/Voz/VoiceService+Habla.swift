import AppKit
import AVFoundation
import Foundation
import Speech
import JarvisCore

extension VoiceService {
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

    /// Prepara el terreno para hablar: corta lo que sonaba y calla el micrófono (para que no se escuche a sí mismo).
    /// Devuelve la ficha de esta locución: si llega otra después, la ficha vieja deja de valer y la vieja se calla.
    func beginSpeaking() -> Int {
        synth.stopSpeaking(at: .immediate)
        player?.stop()
        endPlayback()
        piperProcess?.terminate()
        if active {
            muted = true
            shared.set(muted: true)
            endSegment()
            resetUtterance()
            hearing = false
        }
        speakToken += 1
        speaking = true
        return speakToken
    }

    /// Dice un texto con la voz local de Jarvis. Respeta «Respuestas en voz» salvo que se fuerce.
    func speak(_ raw: String, force: Bool = false) {
        let text = Self.speakable(raw)
        guard (voiceReplies || force), !text.isEmpty else { return }
        say([.text(text)])
    }

    /// Dice varias cosas seguidas y vuelve a escuchar al final:
    ///  · una frase fija suena con la voz de Ultron, desde su audio guardado (al instante, sin internet);
    ///    si ese audio aún no existe, se dice con la voz local;
    ///  · un texto suena con la voz elegida: por defecto Álvaro (el texto viaja a Microsoft) o la voz local si `voz.txt` dice `local`
///    o no hay internet (ver `VoiceService+Alvaro`).
    func say(_ items: [Spoken]) {
        let token = beginSpeaking()
        Task { [weak self] in
            guard let self else { return }
            for item in items {
                guard token == self.speakToken else { return }
                switch item {
                case .phrase(let p):
                    if let url = PhraseAudio.url(for: p) { self.engineLog.append("ultron:\(p.id)"); await self.play(url, keepFile: true) }
                    else if await !self.speakLocal(p.text, token: token) { return }
                case .text(let t):
                    guard !t.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { continue }
                    // Las horas se dicen como una persona («7 de la mañana», «3 y media»), no «siete cero cero». El chat las deja claras.
                    // El dinero en pesos y en palabras («$500.000» → «quinientos mil pesos»): la voz leía el «$» como dólares.
                    if await !self.speakLocal(SpokenTime.naturalize(SpokenMoney.naturalize(t)), token: token) { return }
                case .summary:
                    continue          // quien lo pidió debe sustituirlo por el texto real antes de hablar
                }
            }
            if token == self.speakToken {
                self.speaking = false
                self.resumeListening()
            }
        }
    }

    /// Texto con la voz local, en pedazos cortos (se oye el primero mientras se prepara el siguiente).
    /// Devuelve falso si lo cortaron o si hubo que recurrir a la voz del sistema (que termina por su cuenta).
    private func speakLocal(_ text: String, token: Int) async -> Bool {
        let parts = Self.chunks(text)
        var next: Task<URL?, Never>? = Task { await self.synthesize(parts[0]) }
        for i in parts.indices {
            let url = await next?.value
            if i + 1 < parts.count {
                let t = parts[i + 1]
                next = Task { await self.synthesize(t) }
            } else { next = nil }
            guard token == speakToken else { return false }
            guard let url else {
                // Plan B: la voz del sistema con lo que falta.
                let u = AVSpeechUtterance(string: parts[i...].joined(separator: " "))
                u.voice = Self.bestVoice()
                u.rate = 0.5
                u.pitchMultiplier = 0.95
                synth.speak(u)
                return false
            }
            await play(url)
        }
        return token == speakToken
    }

    /// Deja el micrófono abierto para una respuesta sin necesidad de decir «Jarvis» otra vez.
    func expectAnswer(seconds: Double = 15) {
        awake = true
        awakeUntil = Date().addingTimeInterval(seconds)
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
    func resumeListening() {
        guard active, muted else { return }
        resumeTask?.cancel()
        resumeTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 600_000_000)
            guard !Task.isCancelled, let self, self.active, !self.synth.isSpeaking, self.player == nil, !self.speaking else { return }
            self.muted = false
            self.shared.set(muted: false)
            if self.awake { self.awakeUntil = Date().addingTimeInterval(Wake.conversationWindow) }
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
}
