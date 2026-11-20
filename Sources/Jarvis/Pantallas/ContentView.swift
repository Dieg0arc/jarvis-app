import SwiftUI
import JarvisCore

// MARK: - Pantalla principal
//
// Solo arma la ventana: fondo, barra lateral y el módulo elegido. Lo que Jarvis sabe y hace vive en AppModel.

struct ContentView: View {
    @StateObject private var model = AppModel()
    @State private var module: Module = Module(rawValue: ProcessInfo.processInfo.environment["JARVIS_MODULE"] ?? "") ?? .home

    /// Un módulo ocupa toda la pantalla, centrado y con un ancho cómodo de leer.
    private func moduleBody<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        HStack {
            Spacer(minLength: 0)
            content().frame(maxWidth: 900)
            Spacer(minLength: 0)
        }
    }

    var body: some View {
        GeometryReader { geo in
        let s = min(max(geo.size.width / 1500, 1), 1.4)
        ZStack {
            LinearGradient(colors: [Theme.bgTop, Theme.bgBottom], startPoint: .top, endPoint: .bottom)
                .ignoresSafeArea()

            VStack(spacing: 0) {
                TopNav(module: $module, online: model.jarvis.online, overdue: HomeSummary.overdueCount(model.tasks.tasks),
                       micOn: model.voice.active, onMic: model.toggleVoice)
                Group {
                    switch module {
                    case .home:
                        HomeView(model: model, module: $module)
                    case .tasks:
                        moduleBody { TasksPanel(store: model.tasks) }
                    case .agenda:
                        moduleBody { AgendaPanel(calendar: model.calendar, tasks: model.tasks.tasks) }
                    case .chat:
                        moduleBody {
                            ChatPanel(jarvis: model.jarvis, voice: model.voice, chat: $model.chat, input: $model.input,
                                      useData: $model.useData, send: model.send,
                                      onConfirm: model.confirm, onCancel: model.cancel,
                                      onBriefing: { Task { await model.runBriefing(waitForTasks: false) } },
                                      orbState: model.orbState, onToggleVoice: model.toggleVoice)
                        }
                    case .gastos:
                        GastosPanel(model: model)
                    }
                }
                .padding(.horizontal, 32)
                .padding(.top, 14)
                .padding(.bottom, 24)
                .transition(.opacity)
            }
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
        }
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
