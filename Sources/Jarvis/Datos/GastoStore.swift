import Combine
import Foundation
import JarvisCore

/// Tus gastos: viven en `gastos.json` en openjarvis-local (fuera de git, permiso 600; el `.gitignore` de ese repo lo excluye).
/// Solo se escribe cuando confirmas una tarjeta de Jarvis; nada se borra desde aquí.
@MainActor
final class GastoStore: ObservableObject {
    @Published private(set) var book = GastoBook()
    private let file: URL

    /// Solo para pruebas: JARVIS_GASTOS_FILE=/ruta/de-prueba.json (así nunca se toca tu archivo real).
    nonisolated static var defaultFile: URL {
        if let p = ProcessInfo.processInfo.environment["JARVIS_GASTOS_FILE"] { return URL(fileURLWithPath: p) }
        return Config.projectDir.appendingPathComponent("gastos.json")
    }

    init(file: URL = GastoStore.defaultFile) {
        self.file = file
        load()
    }

    /// Lee el archivo. Si no existe todavía (aún no anotaste nada) o está mal escrito, empieza vacío y NO lo toca.
    func load() {
        guard let data = try? Data(contentsOf: file), let b = GastoBook.decode(data) else { return }
        book = b
    }

    /// Suma un gasto. Devuelve el texto para la tarjeta («Anotado…» o el motivo del fallo).
    func add(_ d: ExpenseDraft) -> (ok: Bool, text: String) {
        var next = book
        next.gastos.append(Gasto(fecha: d.date, monto: d.amount, categoria: d.category.rawValue, nota: d.note))
        guard save(next) else { return (false, "No pude guardar el gasto. Revise que exista la carpeta openjarvis-local.") }
        book = next
        return (true, "Anotado: \(Pesos.format(d.amount)) en \(d.category.rawValue)")
    }

    func setBudget(_ amount: Int) -> (ok: Bool, text: String) {
        var next = book
        next.presupuesto = amount
        guard save(next) else { return (false, "No pude guardar el presupuesto.") }
        book = next
        return (true, "Presupuesto mensual: \(Pesos.format(amount))")
    }

    /// Escritura atómica (o se guarda entero o no se toca) y solo legible por ti.
    private func save(_ b: GastoBook) -> Bool {
        guard let data = b.encoded() else { return false }
        do {
            try data.write(to: file, options: .atomic)
            try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: file.path)
            return true
        } catch {
            return false
        }
    }
}
