import SwiftUI

@main
struct JarvisApp: App {
    init() {
        // Solo para pruebas: JARVIS_SELFTEST=1 ejecuta la autoprueba de escritura y sale.
        // JARVIS_SELFTEST=chat prueba la comprensión de órdenes (sin escribir nada).
        let mode = ProcessInfo.processInfo.environment["JARVIS_SELFTEST"]
        if mode == "1" || mode == "chat" || mode == "briefing" || mode == "calendar" || mode == "voice" || mode == "listen" {
            setvbuf(stdout, nil, _IONBF, 0)   // que la salida de las pruebas se vea al instante
            Task { @MainActor in
                switch mode {
                case "chat": await ChatTest.run()
                case "briefing": await ChatTest.briefing()
                case "calendar": await ChatTest.calendarCheck()
                case "voice": await ChatTest.voiceCheck()
                case "listen": await ChatTest.listenLive()
                default: await SelfTest.run()
                }
                fflush(stdout)
                exit(0)
            }
        }
    }

    var body: some Scene {
        WindowGroup("Jarvis") {
            ContentView()
                .frame(minWidth: 1040, minHeight: 700)
        }
        .windowStyle(.hiddenTitleBar)
        .defaultSize(width: 1280, height: 860)
    }
}

/// Solo para pruebas: JARVIS_SNAPSHOT=/ruta/captura.png guarda una imagen de la ventana y cierra la app.
@MainActor
enum Snapshot {
    static func scheduleIfRequested() {
        guard let path = ProcessInfo.processInfo.environment["JARVIS_SNAPSHOT"] else { return }
        Task { @MainActor in
            func mainWindow() -> NSWindow? {
                NSApp.windows.first(where: { $0.contentView != nil && $0.frame.width > 300 })
            }
            var leftFullScreen = false
            if let raw = ProcessInfo.processInfo.environment["JARVIS_SNAPSHOT_SIZE"] {
                let wh = raw.split(separator: "x").compactMap { Double($0) }
                try? await Task.sleep(nanoseconds: 4_000_000_000)
                if wh.count == 2, let win = mainWindow() {
                    // En pantalla completa no se puede cambiar el tamaño: se sale un momento y se vuelve al final.
                    if win.styleMask.contains(.fullScreen) {
                        leftFullScreen = true
                        win.toggleFullScreen(nil)
                        try? await Task.sleep(nanoseconds: 2_500_000_000)
                    }
                    var f = win.frame
                    let extra = f.height - win.contentLayoutRect.height   // barra de título, si la hay
                    f.origin.y += f.height - (wh[1] + extra)
                    f.size = NSSize(width: wh[0], height: wh[1] + extra)
                    win.setFrame(f, display: true, animate: false)
                }
            }
            try? await Task.sleep(nanoseconds: 16_000_000_000)
            if let win = mainWindow(),
               let view = win.contentView?.superview ?? win.contentView,
               let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) {
                view.cacheDisplay(in: view.bounds, to: rep)
                try? rep.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: path))
                print("captura guardada: \(Int(view.bounds.width))x\(Int(view.bounds.height))")
            } else {
                print("no se pudo capturar")
            }
            if leftFullScreen, let win = mainWindow() {
                win.toggleFullScreen(nil)
                try? await Task.sleep(nanoseconds: 2_500_000_000)
            }
            fflush(stdout)
            exit(0)
        }
    }
}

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
