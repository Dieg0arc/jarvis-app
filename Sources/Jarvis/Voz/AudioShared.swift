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
