import SwiftUI
import JarvisCore

// MARK: - Pantalla principal
//
// Solo arma la ventana: fondo, barra lateral y el módulo elegido. Lo que Jarvis sabe y hace vive en AppModel.

struct ContentView: View {
    @StateObject private var model = AppModel()
    @State private var module: Module = Module(rawValue: ProcessInfo.processInfo.environment["JARVIS_MODULE"] ?? "") ?? .home

    /// Un módulo ocupa todo el espacio a la derecha de la neurona.
    private func moduleBody<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        content().frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    var body: some View {
        GeometryReader { geo in
        let s = min(max(geo.size.width / 1500, 1), 1.4)
        ZStack {
            AppBackground()

            VStack(spacing: 0) {
                TopNav(module: $module, online: model.jarvis.online, overdue: HomeSummary.overdueCount(model.tasks.tasks),
                       micOn: model.voice.active, onMic: model.toggleVoice)
                // La neurona queda FIJA a la izquierda en todas las pantallas; solo cambia lo de la derecha, con una entrada suave.
                HStack(alignment: .top, spacing: 16) {
                    // En «Charla» la neurona flota arriba del chat (ChatStage): no lleva tarjeta lateral.
                    if module != .chat {
                        NeuronCard(model: model, module: $module)
                            .frame(width: 300 * s)
                            .frame(maxHeight: .infinity)
                            .transition(.opacity.combined(with: .move(edge: .leading)))
                    }
                    Group {
                        switch module {
                        case .home:
                            HomeView(model: model, module: $module)
                        case .tasks:
                            moduleBody { TasksPanel(store: model.tasks, pomodoro: model.pomodoro) }
                        case .agenda:
                            moduleBody { AgendaPanel(calendar: model.calendar, tasks: model.tasks.tasks) }
                        case .chat:
                            ChatStage(model: model)
                        case .gastos:
                            GastosPanel(model: model)
                        case .pomodoro:
                            moduleBody { PomodoroPanel(pomodoro: model.pomodoro, store: model.tasks, onGoTasks: { module = .tasks }) }
                        }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                    .id(module)
                    .transition(.rise)
                }
                .padding(.horizontal, 32)
                .padding(.top, 14)
                .padding(.bottom, 24)
            }
            .animation(.smooth(duration: 0.45), value: module)

            // El pomodoro DENTRO de la app (abajo a la derecha, en todas las pantallas) mientras Jarvis está al frente;
            // cuando Jarvis queda atrás, se ve la ventanita flotante.
            PomodoroOverlay(pomodoro: model.pomodoro, module: $module)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
        }
        .environment(\.uiScale, s)
        }
        .preferredColorScheme(.dark)
        .onChange(of: model.chat.last?.id) { speakLatest() }
        .onAppear {
            // En la autoprueba no se relee ni se enciende nada: solo se prueba la escritura.
            if ProcessInfo.processInfo.environment["JARVIS_SELFTEST"] != nil { return }
            model.start()
            Snapshot.scheduleIfRequested()
            // Siempre se abre en grande. (En las capturas de prueba no: ahí el tamaño lo pone la prueba.)
            if ProcessInfo.processInfo.environment["JARVIS_SNAPSHOT"] == nil {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { Self.fillScreen() }
            }
        }
    }

    /// Estira la ventana a toda el área útil de su pantalla (sin entrar en pantalla completa).
    private static func fillScreen() {
        guard let win = NSApp.windows.first(where: { $0.contentView != nil && $0.frame.width > 300 }),
              !win.styleMask.contains(.fullScreen), let screen = win.screen ?? NSScreen.main else { return }
        win.setFrame(screen.visibleFrame, display: true, animate: true)
    }

    /// Si Jarvis te contestó una orden por voz, habla la respuesta; si escribiste, solo la escribe.
    private func speakLatest() {
        let voice = model.voice
        // Si te contesta (o necesita tu confirmación) mientras estás en otro módulo, te lleva al inicio.
        if let m = model.chat.last, m.role == .assistant, module == .tasks || module == .agenda || module == .gastos,
           m.proposal != nil || voice.replyByVoice {
            withAnimation { module = .home }
        }
        guard voice.replyByVoice, voice.voiceReplies, let m = model.chat.last, m.role == .assistant, !m.silent else { return }
        if let p = m.proposal {
            voice.speak("Te propongo: \(p.headline). Confírmalo en pantalla.")
        } else if !m.text.hasPrefix("Preparando") {
            voice.speak(m.text)
        }
    }
}
