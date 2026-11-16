import Combine
import Foundation
import JarvisCore

/// Todo lo que «vive» mientras la app está abierta: las fuentes de datos (tareas, agenda, modelo, voz)
/// y la conversación. La pantalla solo lo muestra y le avisa de lo que toca el usuario; aquí se decide.
///
/// Se reparte en archivos por función:
///   AppModel.swift                 estado + arranque
///   AppModel+Conversacion.swift    enviar, interpretar órdenes, confirmar o cancelar tarjetas
///   AppModel+Resumen.swift         saludo y resumen del día
@MainActor
final class AppModel: ObservableObject {
    let tasks = TaskStore()
    let jarvis = JarvisClient()
    let calendar = CalendarStore()
    let voice = VoiceService()

    @Published var chat: [ChatMessage] = []
    @Published var input = ""
    @Published var useData = true
    /// Evitan repetir el resumen mientras uno está en marcha o ya se hizo.
    var briefing = false
    var seeded = false

    private var forwarding = Set<AnyCancellable>()

    init() {
        // Cuando cambia cualquiera de las fuentes, la pantalla se redibuja (igual que cuando eran parte de ella).
        let sources: [ObservableObjectPublisher] = [
            tasks.objectWillChange, jarvis.objectWillChange, calendar.objectWillChange, voice.objectWillChange,
        ]
        for s in sources {
            s.sink { [weak self] _ in self?.objectWillChange.send() }.store(in: &forwarding)
        }
    }

    // MARK: Estado del cerebro (lo que se muestra, calculado desde las fuentes)

    var orbState: OrbState {
        // Solo para pruebas visuales: JARVIS_ORB=thinking | offline | idle
        switch ProcessInfo.processInfo.environment["JARVIS_ORB"] {
        case "thinking": return .thinking
        case "offline": return .offline
        case "idle": return .idle
        default: break
        }
        if !jarvis.online { return .offline }
        return (jarvis.thinking || voice.hearing || voice.awake || voice.speaking) ? .thinking : .idle
    }

    var orbCaption: String {
        if !jarvis.online { return jarvis.starting ? "DESPERTANDO…" : "DESCONECTADO" }
        if voice.speaking { return "HABLANDO…" }
        if voice.active {
            if voice.hearing { return "TE ESCUCHO" }
            if voice.awake { return "DIME, SEÑOR" }
            if jarvis.thinking { return "PENSANDO…" }
            return "ESCUCHANDO · DI «JARVIS»"
        }
        return jarvis.thinking ? "PENSANDO…" : "EN REPOSO"
    }

    /// Línea pequeña bajo el cerebro: lo que va entendiendo, lo que ignoró, o cómo empezar.
    var orbHint: String {
        if voice.active {
            if voice.hearing && !voice.transcript.isEmpty { return "«\(voice.transcript)»" }
            if let ignored = voice.ignoredLine { return ignored }
            return voice.awake ? "Te escucho, dime la orden." : "Empieza con «Jarvis». Toca el cerebro para apagar el micrófono."
        }
        return jarvis.online ? "Toca el cerebro para hablarle." : ""
    }

    // MARK: Arranque

    /// Se llama una vez cuando aparece la pantalla: enciende la voz, lee tareas y agenda y saluda.
    func start() {
        voice.startXTTS()
        voice.onFinal = { [weak self] text in
            guard let self else { return }
            self.input = text
            self.sendMessage(byVoice: true)
        }
        tasks.load()
        tasks.refresh()
        tasks.startAutoRefresh()
        jarvis.startPolling()
        Task { await jarvis.autoStartIfNeeded() }
        Task { await morning() }
        Task {
            while !Task.isCancelled {
                await calendar.load()
                try? await Task.sleep(nanoseconds: 300_000_000_000)
            }
        }
    }

    /// Encender o apagar el micrófono (tocar el cerebro).
    func toggleVoice() {
        guard jarvis.online else {
            voice.flash("Jarvis está apagado. Espera a que despierte para hablarle.")
            return
        }
        voice.toggle()
    }
}
