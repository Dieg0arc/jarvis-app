import Foundation
import UserNotifications
import JarvisCore

/// Entrega al Mac los avisos de `NotificationPlan` (clase, tarjeta, cobros, tareas) y los de «Claude terminó».
/// Los avisos de reloj quedan programados EN el Mac: salen aunque Jarvis esté cerrado. Cada minuto se recalcula la lista y,
/// solo si cambió (una clase nueva, una tarea movida…), se reemplaza la programada. No lee ni escribe tus datos.
///
/// En pruebas (JARVIS_SIN_ABRIR) y fuera de un .app (`swift run`) no hace nada: el Mac solo da notificaciones a apps empaquetadas.
@MainActor
final class Notifier: NSObject, UNUserNotificationCenterDelegate {
    static let shared = Notifier()

    private static let planPrefix = "jarvis.plan."
    private var lastSignature = ""

    private var enabled: Bool {
        Bundle.main.bundleIdentifier != nil && ProcessInfo.processInfo.environment["JARVIS_SIN_ABRIR"] == nil
    }

    /// Pide permiso (la primera vez el Mac pregunta a Diego) y deja que los avisos salgan también con Jarvis en primer plano.
    func start() {
        guard enabled else { return }
        let center = UNUserNotificationCenter.current()
        center.delegate = self
        Task { _ = try? await center.requestAuthorization(options: [.alert, .sound]) }
    }

    /// Reemplaza los avisos programados por los de `plan`. No hace nada si la lista es igual a la última entregada.
    func sync(_ plan: [PlannedNotice]) {
        guard enabled else { return }
        let signature = plan.map { "\($0.id)@\(Int($0.fire.timeIntervalSince1970))|\($0.title)|\($0.body)" }.joined(separator: "\n")
        guard signature != lastSignature else { return }
        lastSignature = signature
        let center = UNUserNotificationCenter.current()
        Task {
            let old = await center.pendingNotificationRequests().map(\.identifier).filter { $0.hasPrefix(Self.planPrefix) }
            center.removePendingNotificationRequests(withIdentifiers: old)
            for n in plan {
                let content = UNMutableNotificationContent()
                content.title = n.title
                content.body = n.body
                content.sound = .default
                let parts = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute, .second], from: n.fire)
                let trigger = UNCalendarNotificationTrigger(dateMatching: parts, repeats: false)
                try? await center.add(UNNotificationRequest(identifier: Self.planPrefix + n.id, content: content, trigger: trigger))
            }
        }
    }

    /// Un aviso inmediato («Claude terminó en…»).
    func notifyNow(title: String, body: String) {
        guard enabled else { return }
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = .default
        let request = UNNotificationRequest(identifier: "jarvis.now.\(UUID().uuidString)", content: content,
                                            trigger: UNTimeIntervalNotificationTrigger(timeInterval: 1, repeats: false))
        Task { try? await UNUserNotificationCenter.current().add(request) }
    }

    /// Un aviso a una hora exacta con un id propio (programarlo otra vez con el mismo id lo reemplaza): el fin de una fase del pomodoro.
    func schedule(id: String, title: String, body: String, at date: Date) {
        guard enabled else { return }
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = .default
        let request = UNNotificationRequest(identifier: id, content: content,
                                            trigger: UNTimeIntervalNotificationTrigger(timeInterval: max(1, date.timeIntervalSinceNow), repeats: false))
        Task { try? await UNUserNotificationCenter.current().add(request) }
    }

    /// Quita un aviso programado con `schedule` (y el que ya salió).
    func cancel(id: String) {
        guard enabled else { return }
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [id])
        UNUserNotificationCenter.current().removeDeliveredNotifications(withIdentifiers: [id])
    }

    // Con Jarvis abierto y al frente el Mac no muestra avisos si no se le pide: aquí se le pide.
    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification) async -> UNNotificationPresentationOptions {
        [.banner, .sound]
    }
}
