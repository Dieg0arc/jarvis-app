import SwiftUI
import JarvisCore

/// Reloj de la app. Solo para pruebas: JARVIS_FAKE_NOW="08:12" simula esa hora de hoy.
enum Clock {
    static var now: Date {
        guard let raw = ProcessInfo.processInfo.environment["JARVIS_FAKE_NOW"] else { return Date() }
        let parts = raw.split(separator: ":").compactMap { Int($0) }
        guard parts.count == 2,
              let d = Calendar.current.date(bySettingHour: parts[0], minute: parts[1], second: 0, of: Date()) else { return Date() }
        return d
    }
}
