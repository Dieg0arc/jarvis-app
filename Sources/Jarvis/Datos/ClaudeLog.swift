import Foundation
import JarvisCore

/// El registro en vivo de lo que Jarvis le dice a Claude y lo que Claude hace y responde. Vive en `~/Library/Logs/Jarvis/` (privado:
/// carpeta 700, archivo 600, fuera de git) y una pestaña de Warp lo muestra con `tail -F`. Es SOLO para mirar: escribirle a ese archivo
/// no hace nada (para intervenir se le habla a Jarvis: «para a Claude», «dile a Claude que…»).
enum ClaudeLog {
    static var dir: URL {
        // Las autopruebas escriben en su propia carpeta (JARVIS_LOGS_DIR), nunca en tu registro de verdad.
        if let d = ProcessInfo.processInfo.environment["JARVIS_LOGS_DIR"], !d.isEmpty { return URL(fileURLWithPath: d, isDirectory: true) }
        return FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Logs/Jarvis", isDirectory: true)
    }
    private static let maxBytes = 1_000_000

    static func slug(_ project: String) -> String {
        let folded = project.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "es")).lowercased()
        let mapped = folded.map { $0.isASCII && ($0.isLetter || $0.isNumber) ? $0 : "_" }
        let s = String(mapped).split(separator: "_").joined(separator: "_")
        return s.isEmpty ? "proyecto" : s
    }

    static func file(for project: String) -> URL { dir.appendingPathComponent("claude-\(slug(project)).log") }

    /// Crea la carpeta y el archivo (privados) si no existen.
    @discardableResult
    static func ensure(_ project: String) -> URL? {
        let fm = FileManager.default
        guard (try? fm.createDirectory(at: dir, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])) != nil else { return nil }
        let f = file(for: project)
        if !fm.fileExists(atPath: f.path) {
            guard fm.createFile(atPath: f.path, contents: Data(), attributes: [.posixPermissions: 0o600]) else { return nil }
        }
        return f
    }

    /// Agrega una línea al registro. Si pasa de 1 MB se empieza de nuevo (conserva el final).
    static func append(_ text: String, project: String) {
        guard let f = ensure(project), let data = (text + "\n").data(using: .utf8) else { return }
        if let size = (try? FileManager.default.attributesOfItem(atPath: f.path)[.size] as? Int), size > maxBytes,
           let old = try? Data(contentsOf: f) {
            try? Data(old.suffix(maxBytes / 4)).write(to: f)
        }
        guard let h = try? FileHandle(forWritingTo: f) else { return }
        defer { try? h.close() }
        _ = try? h.seekToEnd()
        try? h.write(contentsOf: data)
    }

    nonisolated(unsafe) private static var openedAt: [String: Date] = [:]

    /// Abre una pestaña de Warp que muestra el registro en vivo (`tail -F`). Una vez cada 20 minutos por proyecto, salvo `force`.
    /// El comando es fijo (no lleva nada de lo que dices) y la ruta es la del registro de Jarvis.
    @discardableResult
    static func openLive(project: String, force: Bool = false) -> Bool {
        guard let f = ensure(project) else { return false }
        if !force, let at = openedAt[project], Date().timeIntervalSince(at) < 20 * 60 { return true }
        let ok = ProjectLauncher.openAdHocTerminal(command: "tail -n 300 -F \(f.path)", folder: ProjectLauncher.home, name: "jarvis_claude_en_vivo_\(slug(project))")
        if ok { openedAt[project] = Date() }
        return ok
    }
}
