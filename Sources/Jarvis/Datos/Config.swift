import Foundation
import SwiftUI
import JarvisCore

// MARK: - Configuración

enum Config {
    static let projectDir = FileManager.default.homeDirectoryForCurrentUser
        .appendingPathComponent("Projects/openjarvis-local")
    static var vaultFile: URL { projectDir.appendingPathComponent("vault/recordatorios.md") }
    static var exportScript: URL { projectDir.appendingPathComponent("export_reminders.sh") }
    static var startScript: URL { projectDir.appendingPathComponent("start_jarvis.sh") }
    static let baseURL = URL(string: "http://127.0.0.1:8000")!

    /// La clave se lee de .env cada vez que se necesita. No se guarda dentro de la app.
    static func apiKey() -> String {
        let env = projectDir.appendingPathComponent(".env")
        guard let text = try? String(contentsOf: env, encoding: .utf8) else { return "" }
        let prefix = "OPENJARVIS_API_KEY="
        for line in text.split(separator: "\n") where line.hasPrefix(prefix) {
            return String(line.dropFirst(prefix.count)).trimmingCharacters(in: .whitespaces)
        }
        return ""
    }
}
