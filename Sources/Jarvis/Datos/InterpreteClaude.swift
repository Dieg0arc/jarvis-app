import Foundation
import JarvisCore

/// Le pregunta a Claude (el programa `claude` ya instalado, con tu suscripción: no hace falta una llave de API) qué quisiste decir.
/// Seguridad: SIN herramientas (`--tools ""`: no puede leer, escribir ni ejecutar nada), sin guardar sesión, desde una carpeta
/// temporal vacía (no ve tus proyectos), y solo se le manda el texto que acabas de escribir. Devuelve texto; quien lo usa lo valida.
enum InterpreteClaude {
    static let timeout: TimeInterval = 90

    /// nil si no hay `claude`, falla o tarda demasiado.
    @MainActor
    static func ask(_ prompt: String, model: String = "haiku") async -> String? {
        guard let binary = ClaudeRunner.binary else { return nil }
        return await withCheckedContinuation { cont in
            DispatchQueue.global(qos: .userInitiated).async {
                let dir = FileManager.default.temporaryDirectory.appendingPathComponent("jarvis-interprete", isDirectory: true)
                try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
                let p = Process()
                p.executableURL = binary
                p.currentDirectoryURL = dir
                // Prompt propio y sin ajustes, MCP ni comandos: Claude Code mete ~29.000 tokens de instrucciones propias en cada llamada; así
                // bajan a ~600 (y la respuesta llega en ~1 s). Solo se gastan los tokens de tu mensaje y tu contexto.
                p.arguments = ["-p", "--model", model, "--tools", "", "--no-session-persistence", "--output-format", "json",
                               "--system-prompt", "Eres el cerebro de un asistente personal. Sigues al pie de la letra el formato que se te pide y respondes lo más corto posible.",
                               "--setting-sources", "", "--strict-mcp-config", "--disable-slash-commands", prompt]
                let out = Pipe()
                p.standardOutput = out
                p.standardError = FileHandle.nullDevice
                p.standardInput = FileHandle.nullDevice
                let done = DispatchSemaphore(value: 0)
                p.terminationHandler = { _ in done.signal() }
                guard (try? p.run()) != nil else { cont.resume(returning: nil); return }
                if done.wait(timeout: .now() + timeout) == .timedOut { p.terminate(); cont.resume(returning: nil); return }
                let data = out.fileHandleForReading.readDataToEndOfFile()
                guard p.terminationStatus == 0,
                      let obj = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
                      (obj["is_error"] as? Bool) != true,
                      let result = obj["result"] as? String else { cont.resume(returning: nil); return }
                cont.resume(returning: result)
            }
        }
    }
}
