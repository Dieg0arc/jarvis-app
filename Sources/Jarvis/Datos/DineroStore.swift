import Combine
import Foundation
import JarvisCore

/// Tu plata «ahora mismo»: la tarjeta (deuda, cupo, corte) y tus cajitas. Vive en `dinero.json` en openjarvis-local (fuera de git,
/// permiso 600). Solo se escribe cuando confirmas una tarjeta de Jarvis; nada se borra, solo se reemplaza con lo más reciente.
@MainActor
final class DineroStore: ObservableObject {
    @Published private(set) var book = DineroBook()
    private let file: URL

    /// Solo para pruebas: JARVIS_DINERO_FILE=/ruta/de-prueba.json (así nunca se toca tu archivo real).
    nonisolated static var defaultFile: URL {
        if let p = ProcessInfo.processInfo.environment["JARVIS_DINERO_FILE"] { return URL(fileURLWithPath: p) }
        return Config.projectDir.appendingPathComponent("dinero.json")
    }

    init(file: URL = DineroStore.defaultFile) {
        self.file = file
        load()
    }

    func load() {
        guard let data = try? Data(contentsOf: file), let b = DineroBook.decode(data) else { return }
        book = b
    }

    /// Reemplaza las cajitas por lo que acabas de confirmar (lo más reciente manda).
    func setCajitas(_ cajitas: [Cajita], now: Date = Date()) -> (ok: Bool, text: String) {
        var next = book
        next.cajitas = cajitas
        next.actualizado = now
        next.cajitasAl = now
        guard save(next) else { return (false, "No pude guardar sus cajitas. Revise que exista la carpeta openjarvis-local.") }
        book = next
        return (true, "Anotado: \(Pesos.format(Int(next.ahorrado.rounded()))) ahorrados en \(cajitas.count) cajitas")
    }

    /// «Me pagan el 28»: el día del mes en que cobras (hasta ahí te tiene que alcanzar la cajita de gastar). Se guarda al decirlo.
    func setCobro(dia: Int) -> (ok: Bool, text: String) {
        var next = book
        next.cobroDia = dia
        guard save(next) else { return (false, "No pude guardar su fecha de cobro. Revise que exista la carpeta openjarvis-local.") }
        book = next
        return (true, "Cobro el \(dia) de cada mes")
    }

    /// «En la cajita de mes tengo 720 mil»: cambia el saldo de esa cajita (o la crea si no estaba). Se guarda al decirlo.
    func setCajita(role: CajitaRole, saldo: Double, now: Date = Date()) -> (ok: Bool, text: String) {
        var next = book
        let canonical = [CajitaRole.mes: "Mes", .ahorro: "Ahorro metas", .emergencia: "Fondo de emergencia - NO TOCAR"][role] ?? "Mes"
        if let i = next.cajitas.firstIndex(where: { Presupuesto.role(of: $0) == role }) {
            next.cajitas[i].saldo = saldo
        } else {
            next.cajitas.append(Cajita(name: canonical, saldo: saldo))
        }
        next.actualizado = now
        next.cajitasAl = now
        guard save(next) else { return (false, "No pude guardar la cajita. Revise que exista la carpeta openjarvis-local.") }
        book = next
        return (true, "Anotado: \(Pesos.format(Int(saldo.rounded())))")
    }

    /// «Mi tarjeta corta el 28 de cada mes; avísame 2 días antes»: se guarda al decirlo (es una orden tuya, no una captura).
    func setCorte(dia: Int, avisoDias: Int, now: Date = Date()) -> (ok: Bool, text: String) {
        var next = book
        next.corte = CorteRecordatorio(dia: dia, avisoDias: avisoDias)
        next.actualizado = next.actualizado ?? now
        guard save(next) else { return (false, "No pude guardar el recordatorio. Revise que exista la carpeta openjarvis-local.") }
        book = next
        return (true, "Corte el \(dia) de cada mes, aviso \(avisoDias) días antes")
    }

    func setTarjeta(_ card: CardSummary, now: Date = Date()) -> (ok: Bool, text: String) {
        var next = book
        next.tarjeta = card
        next.actualizado = now
        next.tarjetaAl = now
        guard save(next) else { return (false, "No pude guardar su tarjeta. Revise que exista la carpeta openjarvis-local.") }
        book = next
        return (true, "Anotado: debe \(Pesos.format(Int(card.deuda.rounded()))) en la tarjeta")
    }

    /// Escritura atómica (o se guarda entero o no se toca) y solo legible por ti.
    private func save(_ b: DineroBook) -> Bool {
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
