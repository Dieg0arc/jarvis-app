import AppKit
import AVFoundation
import Foundation
import Speech
import JarvisCore

extension VoiceService {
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
