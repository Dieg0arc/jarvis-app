import SwiftUI
import JarvisCore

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
