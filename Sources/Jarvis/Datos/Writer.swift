import Foundation
import SwiftUI
import JarvisCore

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

    /// Un proceso que no responde no puede dejar la app esperando para siempre: pasado el límite se corta.
    /// Si se corta, no se sabe si el cambio llegó a aplicarse; el aviso lo dice con franqueza.
    nonisolated static func run(_ command: [String: Any], timeout: TimeInterval = 45) async -> WriteResult {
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
                p.standardError = FileHandle.nullDevice   // nadie lo lee: si se llenara, el proceso se quedaría trabado
                do {
                    try p.run()
                } catch {
                    failure("No pude ejecutar el escritor de Recordatorios.")
                    return
                }
                let timedOut = TimeoutFlag()
                let killer = DispatchWorkItem { if p.isRunning { timedOut.set(); p.terminate() } }
                DispatchQueue.global().asyncAfter(deadline: .now() + timeout, execute: killer)

                // write(contentsOf:) avisa con un error; el write(_:) antiguo hundía la app si el proceso ya había muerto.
                if let data = try? JSONSerialization.data(withJSONObject: command) {
                    try? inPipe.fileHandleForWriting.write(contentsOf: data)
                }
                try? inPipe.fileHandleForWriting.close()
                let out = outPipe.fileHandleForReading.readDataToEndOfFile()
                p.waitUntilExit()
                killer.cancel()
                if timedOut.isSet {
                    failure("Recordatorios no respondió en \(Int(timeout)) segundos y corté la espera. No sé si el cambio llegó a aplicarse: actualiza la lista y revísalo.")
                    return
                }
                guard let obj = try? JSONSerialization.jsonObject(with: out) as? [String: Any] else {
                    failure("Respuesta inesperada del escritor de Recordatorios.")
                    return
                }
                cont.resume(returning: WriteResult(
                    ok: (obj["ok"] as? Bool) ?? false,
                    error: (obj["error"] as? String).map(ErrorText.friendly),
                    warning: obj["warning"] as? String,
                    raw: obj
                ))
            }
        }
    }
}

/// Una banderita que se puede levantar desde otro hilo sin carreras.
final class TimeoutFlag: @unchecked Sendable {
    private let lock = NSLock()
    private var value = false
    func set() { lock.lock(); value = true; lock.unlock() }
    var isSet: Bool { lock.lock(); defer { lock.unlock() }; return value }
}
