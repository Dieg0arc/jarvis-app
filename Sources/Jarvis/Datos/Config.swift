import Foundation
import SwiftUI
import JarvisCore

// MARK: - Configuración

enum Config {
    static let projectDir = FileManager.default.homeDirectoryForCurrentUser
        .appendingPathComponent("Projects/openjarvis-local")
    static var vaultFile: URL { projectDir.appendingPathComponent("vault/recordatorios.md") }
    static var exportScript: URL { projectDir.appendingPathComponent("export_reminders.sh") }
    /// Modelo de lenguaje de Ollama. Cámbialo aquí (y con `ollama pull`) si algún día se elige otro (ADR-004).
    static let defaultModel = "qwen3.5:4b-q4_K_M"
}
