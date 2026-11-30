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

    /// Suma un ingreso (plata que entró). Va aparte de los gastos y deja una copia de seguridad antes de escribir.
    func addIncome(_ d: IncomeDraft) -> (ok: Bool, text: String) {
        var next = book
        next.ingresos.append(Ingreso(fecha: d.date, monto: d.amount, nota: d.note))
        if FileManager.default.fileExists(atPath: file.path) {
            let backup = file.appendingPathExtension("bak")
            try? FileManager.default.removeItem(at: backup)
            try? FileManager.default.copyItem(at: file, to: backup)
            try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: backup.path)
        }
        guard save(next) else { return (false, "No pude guardar el ingreso. Revise que exista la carpeta openjarvis-local.") }
        book = next
        return (true, "Anotado: +\(Pesos.format(d.amount)) en la cajita Mes")
    }

    /// ¿Ya está anotado? Mismo monto, mismo comercio y casi la misma hora.
    func isDuplicate(_ d: ExpenseDraft) -> Bool {
        func key(_ note: String) -> String { note.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: nil).lowercased() }
        return book.gastos.contains { $0.monto == d.amount && key($0.nota) == key(d.note) && abs($0.fecha.timeIntervalSince(d.date)) < 120 }
    }

    /// Suma muchos gastos de una vez (las compras de la tarjeta leídas de capturas). NO repite los que ya están (mismo monto, mismo
    /// comercio y casi la misma hora: pasa si arrastras dos veces la misma captura) y deja una copia de seguridad antes de escribir.
    func addMany(_ drafts: [ExpenseDraft]) -> (ok: Bool, text: String) {
        func key(_ note: String) -> String { note.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: nil).lowercased() }
        var next = book
        var added = 0, repeated = 0
        for d in drafts {
            let dup = next.gastos.contains { $0.monto == d.amount && key($0.nota) == key(d.note) && abs($0.fecha.timeIntervalSince(d.date)) < 120 }
            if dup { repeated += 1; continue }
            next.gastos.append(Gasto(fecha: d.date, monto: d.amount, categoria: d.category.rawValue, nota: d.note, fuente: d.source))
            added += 1
        }
        if added == 0 { return (true, "Ya estaban anotadas las \(repeated) compras: no repetí ninguna") }
        if FileManager.default.fileExists(atPath: file.path) {
            let backup = file.appendingPathExtension("bak")
            try? FileManager.default.removeItem(at: backup)
            try? FileManager.default.copyItem(at: file, to: backup)
            try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: backup.path)
        }
        guard save(next) else { return (false, "No pude guardar las compras. Revise que exista la carpeta openjarvis-local.") }
        book = next
        let total = drafts.reduce(0) { $0 + $1.amount }
        return (true, "Anotadas \(added) compras (\(Pesos.format(total)))" + (repeated > 0 ? " · \(repeated) ya estaban" : ""))
    }

    /// «La 1, 2 y 3 son del 19»: cambia el DÍA de esas compras (`dia`); la hora en que se anotaron (`fecha`) no se toca, así lo disponible
    /// sigue restando bien. Solo se llama con tu clic en la tarjeta. No borra nada y deja una copia de seguridad antes de escribir.
    func moveDays(_ moves: [ExpenseMove]) -> (ok: Bool, text: String) {
        var next = book
        var moved = 0
        for m in moves {
            guard let i = next.gastos.firstIndex(where: { $0.id == m.id }) else { continue }
            next.gastos[i].dia = m.to
            moved += 1
        }
        guard moved > 0 else { return (false, "No encontré esas compras: ya no están anotadas.") }
        if FileManager.default.fileExists(atPath: file.path) {
            let backup = file.appendingPathExtension("bak")
            try? FileManager.default.removeItem(at: backup)
            try? FileManager.default.copyItem(at: file, to: backup)
            try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: backup.path)
        }
        guard save(next) else { return (false, "No pude guardar el cambio de día. Revise que exista la carpeta openjarvis-local.") }
        book = next
        let f = DateFormatter()
        f.locale = Locale(identifier: "es_ES")
        f.dateFormat = "d 'de' MMMM"
        let day = moves.first.map { f.string(from: $0.to) } ?? ""
        return (true, moved == 1 ? "Listo: 1 compra pasó al \(day)" : "Listo: \(moved) compras pasaron al \(day)")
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
