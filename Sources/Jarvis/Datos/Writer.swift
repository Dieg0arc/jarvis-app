import Foundation
import SwiftUI

// MARK: - Escritura en Recordatorios (a través de reminders_write.py)

struct WriteResult {
    var ok: Bool
    var error: String?
    var warning: String?
    var raw: [String: Any]
}

enum Writer {
    static var script: URL { Config.projectDir.appendingPathComponent("reminders_write.py") }
    static var writableFile: URL { Config.projectDir.appendingPathComponent("writable_lists.txt") }

    /// Listas donde se permite escribir (la barandilla real vive en el script; esto solo adapta la pantalla).
    static func writableLists() -> Set<String> {
        guard let text = try? String(contentsOf: writableFile, encoding: .utf8) else { return [] }
        return Set(
            text.split(separator: "\n")
                .map { $0.trimmingCharacters(in: .whitespaces) }
                .filter { !$0.isEmpty }
        )
    }

    static func parseDue(_ s: String) -> Date? {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd HH:mm"
        return f.date(from: s)
    }

    static func dueString(_ d: Date) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd HH:mm"
        return f.string(from: d)
    }

    nonisolated static func run(_ command: [String: Any]) async -> WriteResult {
        await withCheckedContinuation { (cont: CheckedContinuation<WriteResult, Never>) in
            DispatchQueue.global().async {
                let failure = { (msg: String) in
                    cont.resume(returning: WriteResult(ok: false, error: msg, warning: nil, raw: [:]))
                }
                let p = Process()
                p.executableURL = URL(fileURLWithPath: "/usr/bin/env")
                p.arguments = ["python3", Writer.script.path]
                var env = ProcessInfo.processInfo.environment
                env["PATH"] = "/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin:" + (env["PATH"] ?? "")
                p.environment = env
                let inPipe = Pipe()
                let outPipe = Pipe()
                p.standardInput = inPipe
                p.standardOutput = outPipe
                p.standardError = Pipe()
                do {
                    try p.run()
                } catch {
                    failure("No pude ejecutar el escritor de Recordatorios.")
                    return
                }
                if let data = try? JSONSerialization.data(withJSONObject: command) {
                    inPipe.fileHandleForWriting.write(data)
                }
                inPipe.fileHandleForWriting.closeFile()
                let out = outPipe.fileHandleForReading.readDataToEndOfFile()
                p.waitUntilExit()
                guard let obj = try? JSONSerialization.jsonObject(with: out) as? [String: Any] else {
                    failure("Respuesta inesperada del escritor de Recordatorios.")
                    return
                }
                cont.resume(returning: WriteResult(
                    ok: (obj["ok"] as? Bool) ?? false,
                    error: obj["error"] as? String,
                    warning: obj["warning"] as? String,
                    raw: obj
                ))
            }
        }
    }
}
