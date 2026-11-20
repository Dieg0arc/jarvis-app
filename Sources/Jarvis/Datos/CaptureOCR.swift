import AppKit
import Foundation
import JarvisCore
import Vision

/// Lee el texto de una captura con el OCR de Apple (Vision): todo pasa en tu Mac, sin internet. Devuelve cada pedazo de texto con
/// su posición (0 a 1, y = 0 arriba) para que `CaptureReader` (en JarvisCore) entienda qué es cada cosa. No guarda nada.
enum CaptureOCR {
    nonisolated static func lines(in url: URL) -> [OCRLine] {
        guard let image = NSImage(contentsOf: url), let cg = image.cgImage(forProposedRect: nil, context: nil, hints: nil) else { return [] }
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.recognitionLanguages = ["es-ES", "es-CO", "en-US"]
        request.usesLanguageCorrection = false          // los nombres de comercios y los montos no son palabras de diccionario
        guard (try? VNImageRequestHandler(cgImage: cg, options: [:]).perform([request])) != nil else { return [] }
        return (request.results ?? []).compactMap { o in
            guard let text = o.topCandidates(1).first?.string else { return nil }
            return OCRLine(text, x: Double(o.boundingBox.minX), y: Double(1 - o.boundingBox.midY))
        }
    }

    /// La fecha en que se tomó la captura (para entender «Ayer» o «Martes»): la de creación del archivo si es de los últimos 14 días; si no, hoy.
    nonisolated static func captureDay(of url: URL, now: Date) -> Date {
        let attrs = try? FileManager.default.attributesOfItem(atPath: url.path)
        if let created = attrs?[.creationDate] as? Date, created <= now, now.timeIntervalSince(created) < 14 * 86_400 { return created }
        return now
    }
}
