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
            .background(AppBackground())
            save(view, to: out.appendingPathComponent("\(name).png"))
            print(String(format: "orbe %-22@ actividad %.2f  ámbar %.2f", name as NSString, sim.activity, sim.amber))
        }

        // 2) Las pantallas reales, con los datos reales de este Mac (solo lectura).
        let model = AppModel()
        model.tasks.load()
        for module in [Module.home, .tasks, .chat, .gastos] {
            var mod = module
            let binding = Binding(get: { mod }, set: { mod = $0 })
            let content: AnyView
            switch module {
            case .home: content = AnyView(HomeView(model: model, module: binding))
            case .tasks: content = AnyView(TasksPanel(store: model.tasks, pomodoro: model.pomodoro))
            case .gastos: content = AnyView(GastosPanel(model: model))
            default:
                content = AnyView(ChatPanel(jarvis: model.jarvis, voice: model.voice, chat: .constant([]), input: .constant(""),
                                            useData: .constant(true), send: {}, onConfirm: { _ in }, onCancel: { _ in },
                                            onBriefing: {}, orbState: .idle, onToggleVoice: {}))
            }
            let framed = content
                .padding(32)
                .frame(width: 1100, height: 760)
                .background(AppBackground())
                .environment(\.uiScale, 1)
                .preferredColorScheme(.dark)
            save(framed, to: out.appendingPathComponent("pantalla-\(module.rawValue).png"))
            print("pantalla \(module.rawValue): dibujada")
        }
        // 2b) El Inicio con el tamaño REAL de la zona de contenido de una ventana normal (~1097×830 pt): no debe desbordarse.
        do {
            var mod = Module.home
            let binding = Binding(get: { mod }, set: { mod = $0 })
            let real = HomeView(model: model, module: binding)
                .frame(width: 1097, height: 830)
                .padding(16)
                .background(AppBackground())
                .environment(\.uiScale, 1)
                .preferredColorScheme(.dark)
            save(real, to: out.appendingPathComponent("pantalla-home-real.png"))
        }

        // 3) El pomodoro: la ventanita corriendo, en pausa y en descanso; el diálogo del tiempo y las filas de tarea.
        let pomo = model.pomodoro
        func floating() -> some View {
            PomodoroFloatView(pomodoro: pomo)
                .padding(40)
                .background(AppBackground())
                .environment(\.uiScale, 1)
                .preferredColorScheme(.dark)
        }
        func apartado() -> some View {
            PomodoroPanel(pomodoro: pomo, store: model.tasks, onGoTasks: {})
                .padding(32).frame(width: 1100, height: 760).background(AppBackground())
                .environment(\.uiScale, 1).preferredColorScheme(.dark)
        }
        save(apartado(), to: out.appendingPathComponent("pantalla-pomodoro-vacio.png"))
        pomo.start(task: "Trabajos investigación", minutes: 90)
        save(apartado(), to: out.appendingPathComponent("pantalla-pomodoro-corriendo.png"))
        save(floating(), to: out.appendingPathComponent("pomodoro-corriendo.png"))
        // La ventanita tiene que tener tamaño de verdad (si sale en cero, no se ve nada).
        let medida = NSHostingView(rootView: PomodoroFloatView(pomodoro: pomo))
        print("ventanita del pomodoro: tamaño \(Int(medida.fittingSize.width))x\(Int(medida.fittingSize.height))",
              medida.fittingSize.width > 200 && medida.fittingSize.height > 200 ? "ok" : "MAL (sin tamaño)")
        // Y la ventana real: se abre un instante, se mide y se cierra.
        let ventana = PomodoroWindow()
        ventana.show(pomo, force: true)
        let estado = ventana.debugState
        print("ventanita flotante abierta:", estado.map { "\(Int($0.size.width))x\(Int($0.size.height)), a la vista: \($0.visible)" } ?? "no se creó",
              (estado?.size.width ?? 0) > 200 && estado?.visible == true ? "ok" : "MAL")
        // Con la ventanita abierta, minimizar la encoge a la píldora sin moverla; agrandar la devuelve.
        ventana.setCompact(true)
        let chica = ventana.debugState?.size
        ventana.setCompact(false)
        print("ventanita minimizada:", chica.map { "\(Int($0.width))x\(Int($0.height))" } ?? "—",
              chica?.width == PomodoroSize.compact.width ? "ok" : "MAL")
        ventana.tuck()
        print("ventanita escondida (Jarvis al frente): a la vista = \(ventana.debugState?.visible == true)",
              ventana.debugState?.visible == false ? "ok" : "MAL")
        ventana.hide()
        // La misma tarjeta dentro de la app, grande y minimizada.
        func enApp() -> some View {
            PomodoroFloatView(pomodoro: pomo, inApp: true)
                .padding(40).background(AppBackground()).environment(\.uiScale, 1).preferredColorScheme(.dark)
        }
        save(enApp(), to: out.appendingPathComponent("pomodoro-en-app.png"))
        pomo.isCompact = true
        save(enApp(), to: out.appendingPathComponent("pomodoro-en-app-minimizado.png"))
        save(floating(), to: out.appendingPathComponent("pomodoro-minimizado.png"))
        pomo.isCompact = false
        pomo.pause()
        save(floating(), to: out.appendingPathComponent("pomodoro-pausa.png"))
        pomo.resume(); pomo.skip()
        save(floating(), to: out.appendingPathComponent("pomodoro-descanso.png"))
        pomo.stop()
        let demo = TaskItem(title: "Trabajos investigación", due: Date().addingTimeInterval(86_400), high: false, done: false, rid: "demo")
        save(PomodoroTimeSheet(task: demo, onStart: { _ in }).environment(\.uiScale, 1).preferredColorScheme(.dark),
             to: out.appendingPathComponent("pomodoro-dialogo.png"))
        let rows = VStack(spacing: 8) {
            TaskRow(item: demo, color: Theme.cyan, meta: "mañana", listName: nil, writable: true, onComplete: {}, onEdit: {},
                    pomodoroMarked: false, onToggleMark: {}, onStartPomodoro: {})
            TaskRow(item: demo, color: Theme.cyan, meta: "mañana", listName: nil, writable: true, onComplete: {}, onEdit: {},
                    pomodoroMarked: true, onToggleMark: {}, onStartPomodoro: {})
        }
        .padding(24).frame(width: 760).background(AppBackground()).environment(\.uiScale, 1).preferredColorScheme(.dark)
        save(rows, to: out.appendingPathComponent("tareas-filas.png"))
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
