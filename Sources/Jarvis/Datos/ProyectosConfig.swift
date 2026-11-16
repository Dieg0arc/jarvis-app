import Foundation
import JarvisCore

/// Tus proyectos: viven en `proyectos.json` en openjarvis-local, fuera de git y con permiso 600.
/// A diferencia de `vida.json` (que Jarvis solo lee), este archivo SÍ lo escribe Jarvis, pero únicamente cuando
/// le enseñas un proyecto y contestas «sí» a «¿lo guardo?». Nunca borra nada: solo crea proyectos o suma enlaces.
enum ProjectsFile {
    /// Solo para pruebas: `JARVIS_PROYECTOS_DIR` manda el archivo a otra carpeta, para no tocar tus proyectos de verdad.
    static var file: URL {
        if let dir = ProcessInfo.processInfo.environment["JARVIS_PROYECTOS_DIR"], !dir.isEmpty {
            return URL(fileURLWithPath: dir).appendingPathComponent("proyectos.json")
        }
        return Config.projectDir.appendingPathComponent("proyectos.json")
    }

    /// Si el archivo no existe: libro vacío. Si existe pero no se puede leer (lo editaste a mano y quedó mal):
    /// `nil`, y entonces NO se sobrescribe, para no perder lo que hay.
    static func load() -> ProjectBook? {
        guard FileManager.default.fileExists(atPath: file.path) else { return ProjectBook() }
        guard let data = try? Data(contentsOf: file), let book = ProjectBook.decode(data) else { return nil }
        return book
    }

    @discardableResult
    static func save(_ book: ProjectBook) -> Bool {
        guard let data = book.encoded() else { return false }
        let fm = FileManager.default
        if !fm.fileExists(atPath: file.path) {
            // Se crea ya con permiso 600: nadie más lo puede leer ni un instante.
            return fm.createFile(atPath: file.path, contents: data, attributes: [.posixPermissions: 0o600])
        }
        do {
            try data.write(to: file, options: .atomic)
            try fm.setAttributes([.posixPermissions: 0o600], ofItemAtPath: file.path)
            return true
        } catch {
            return false
        }
    }
}
