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
    func resumeListening() {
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
}
