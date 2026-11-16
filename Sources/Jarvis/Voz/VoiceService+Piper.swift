import AppKit
import AVFoundation
import Foundation
import Speech
import JarvisCore

extension VoiceService {
    // MARK: Voz humana (Piper, corre en tu Mac)

    /// Carpeta con Piper y las voces: ~/Projects/openjarvis-local/voice
    static let piperDir = FileManager.default.homeDirectoryForCurrentUser
        .appendingPathComponent("Projects/openjarvis-local/voice")
    /// Voz en español de México, calidad alta, de hombre.
    static let piperModel = "es_MX-claude-high"

    static var piperPython: URL { piperDir.appendingPathComponent("venv/bin/python") }
    static var piperModelFile: URL { piperDir.appendingPathComponent("models/\(piperModel).onnx") }

    static var piperAvailable: Bool {
        let fm = FileManager.default
        return fm.isExecutableFile(atPath: piperPython.path) && fm.fileExists(atPath: piperModelFile.path)
            && fm.fileExists(atPath: piperModelFile.path + ".json")
    }

    /// Convierte el texto en un archivo de audio con la voz de Piper. Devuelve nil si algo falla.
    func piperSynthesize(_ text: String) async -> URL? {
        guard Self.piperAvailable else { return nil }
        let out = FileManager.default.temporaryDirectory.appendingPathComponent("jarvis-voz-\(UUID().uuidString).wav")
        let proc = Process()
        proc.executableURL = Self.piperPython
        proc.arguments = ["-m", "piper", "-m", Self.piperModelFile.path, "-c", Self.piperModelFile.path + ".json",
                          "-f", out.path, "--length-scale", "1.04"]
        let input = Pipe()
        proc.standardInput = input
        proc.standardOutput = FileHandle.nullDevice
        proc.standardError = FileHandle.nullDevice
        piperProcess = proc
        let ok: Bool = await withCheckedContinuation { cont in
            DispatchQueue.global(qos: .userInitiated).async {
                do {
                    try proc.run()
                    input.fileHandleForWriting.write(Data(text.utf8))
                    try? input.fileHandleForWriting.close()
                    proc.waitUntilExit()
                    cont.resume(returning: proc.terminationStatus == 0)
                } catch {
                    cont.resume(returning: false)
                }
            }
        }
        if piperProcess === proc { piperProcess = nil }
        guard ok, FileManager.default.fileExists(atPath: out.path) else { return nil }
        return out
    }
}
