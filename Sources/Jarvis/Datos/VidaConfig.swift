import Foundation
import JarvisCore

/// Tu libreta personal (cobros, clases, gimnasio): vive en `vida.json` en openjarvis-local, fuera de git y con permiso 600.
/// Solo se LEE: Jarvis nunca la modifica. Si el archivo no existe o está mal escrito, simplemente no hay libreta.
enum LifeFile {
    static var file: URL { Config.projectDir.appendingPathComponent("vida.json") }

    static func load() -> LifeBook? {
        guard let data = try? Data(contentsOf: file) else { return nil }
        return LifeBook.decode(data)
    }
}
