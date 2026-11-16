import Foundation
import JarvisCore

/// Registro de tiempos para saber en qué etapa se pierde la velocidad.
/// Guarda solo la etapa y los segundos (nunca lo que dices ni lo que responde Jarvis).
enum Perf {
    static let file = Config.projectDir.appendingPathComponent("latency.log")
    private static let queue = DispatchQueue(label: "jarvis.perf")

    static func log(_ stage: String, _ since: Date, _ extra: String = "") {
        let secs = Date().timeIntervalSince(since)
        let stamp = ISO8601DateFormatter().string(from: Date())
        let line = "\(stamp) \(stage) \(String(format: "%.2f", secs))s \(extra)\n"
        queue.async {
            guard let data = line.data(using: .utf8) else { return }
            if let h = try? FileHandle(forWritingTo: file) {
                _ = try? h.seekToEnd()
                try? h.write(contentsOf: data)
                try? h.close()
            } else {
                try? data.write(to: file)
            }
        }
    }
}
