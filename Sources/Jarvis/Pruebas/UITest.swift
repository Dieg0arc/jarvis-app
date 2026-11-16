import AppKit
import JarvisCore
import SwiftUI

/// JARVIS_SELFTEST=ui JARVIS_UI_OUT=/carpeta: dibuja las pantallas SIN abrir ventana y las guarda como PNG.
/// Sirve para ver la interfaz con la pantalla bloqueada y para comprobar que ninguna pantalla se cae al dibujarse.
@MainActor
enum UITest {
    static func run() async {
        let out = URL(fileURLWithPath: ProcessInfo.processInfo.environment["JARVIS_UI_OUT"] ?? NSTemporaryDirectory(), isDirectory: true)
        try? FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)

        // 1) El orbe en cada estado. Se deja correr la animación un rato para que llegue al estado de verdad.
        let states: [(String, OrbState, Double)] = [
            ("orbe-reposo", .idle, 0), ("orbe-escuchando", .listening, 0), ("orbe-pensando", .thinking, 0),
            ("orbe-hablando-bajo", .speaking, 0.15), ("orbe-hablando-fuerte", .speaking, 0.95), ("orbe-apagado", .offline, 0),
        ]
        for (name, state, level) in states {
            let sim = OrbSim()
            let t0 = Date(timeIntervalSinceReferenceDate: 1000)
            for i in 0..<240 { sim.advance(to: t0.addingTimeInterval(Double(i) * 0.016), state: state, level: level) }
            let view = Canvas { ctx, size in
                var c = ctx
                OrbView.render(&c, size: size, sim: sim, time: 1004)
            }
            .frame(width: 520, height: 520)
            .background(LinearGradient(colors: [Theme.bgTop, Theme.bgBottom], startPoint: .top, endPoint: .bottom))
            save(view, to: out.appendingPathComponent("\(name).png"))
            print(String(format: "orbe %-22@ actividad %.2f  ámbar %.2f", name as NSString, sim.activity, sim.amber))
        }

        // 2) Las pantallas reales, con los datos reales de este Mac (solo lectura).
        let model = AppModel()
        model.tasks.load()
        for module in [Module.home, .tasks, .chat] {
            var mod = module
            let binding = Binding(get: { mod }, set: { mod = $0 })
            let content: AnyView
            switch module {
            case .home: content = AnyView(HomeView(model: model, module: binding))
            case .tasks: content = AnyView(TasksPanel(store: model.tasks))
            default:
                content = AnyView(ChatPanel(jarvis: model.jarvis, voice: model.voice, chat: .constant([]), input: .constant(""),
                                            useData: .constant(true), send: {}, onConfirm: { _ in }, onCancel: { _ in },
                                            onBriefing: {}, orbState: .idle, onToggleVoice: {}))
            }
            let framed = content
                .padding(32)
                .frame(width: 1100, height: 760)
                .background(LinearGradient(colors: [Theme.bgTop, Theme.bgBottom], startPoint: .top, endPoint: .bottom))
                .environment(\.uiScale, 1)
                .preferredColorScheme(.dark)
            save(framed, to: out.appendingPathComponent("pantalla-\(module.rawValue).png"))
            print("pantalla \(module.rawValue): dibujada")
        }
        print("imágenes en \(out.path)")
    }

    private static func save<V: View>(_ view: V, to url: URL) {
        let r = ImageRenderer(content: view)
        r.scale = 1
        guard let img = r.nsImage, let tiff = img.tiffRepresentation, let rep = NSBitmapImageRep(data: tiff),
              let png = rep.representation(using: .png, properties: [:]) else {
            print("MAL: no se pudo dibujar \(url.lastPathComponent)"); return
        }
        try? png.write(to: url)
    }
}
