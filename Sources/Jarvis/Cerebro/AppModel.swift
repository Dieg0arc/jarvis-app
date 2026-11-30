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
///   AppModel+Rutina.swift          rutina de la mañana por voz y respuesta instantánea
@MainActor
final class AppModel: ObservableObject {
    let tasks = TaskStore()
    let pomodoro = PomodoroStore()
    let jarvis = JarvisClient()
    let calendar = CalendarStore()
    let voice = VoiceService()
    /// Tus gastos (gastos.json); solo se escriben al confirmar una tarjeta.
    let gastos = GastoStore()
    /// Tu plata ahora mismo (dinero.json): tarjeta y cajitas; solo se escribe al confirmar una tarjeta.
    let dinero = DineroStore()
    /// Jarvis acaba de preguntar «¿qué día corta su tarjeta?»: tu próxima frase («el 28») es la respuesta.
    var awaitingCutDay = false
    /// Jarvis acaba de pedir «dígame qué día cobra»: tu próxima frase («el 28») es la respuesta.
    var awaitingPayday = false
    /// Las compras de un día que Jarvis acaba de listar numeradas: tu próxima frase («la 1, 2 y 3 son del 19») dice cuáles cambian de día.
    var dateFixIds: [UUID] = []
    /// ¿Lo último que Jarvis contestó fue de tu plata? Entonces «sé puntual» pide la cifra sola.
    var moneyFollowUp = false

    @Published var chat: [ChatMessage] = []
    @Published var input = ""
    @Published var useData = true
    /// Evitan repetir el resumen mientras uno está en marcha o ya se hizo.
    var briefing = false
    var seeded = false
    /// La rutina de la mañana por voz (ver AppModel+Rutina.swift).
    var routine = MorningRoutine()
    var routineToken = 0
    /// Jarvis preguntó «¿novedades de IA o del gym?» y espera que le contestes en el chat.
    var awaitingNewsKind = false
    /// Jarvis entendió que le enseñas un proyecto y preguntó «¿lo guardo?»: espera tu «sí» o «no» (ver AppModel+Proyectos.swift).
    var pendingProject: ProjectDraft?
    /// Después de hacer lo que pediste Jarvis pregunta, una a la vez: «¿su playlist?», «¿su agenda?», «¿sus tareas de hoy?».
    /// Aquí quedan las que faltan; la primera es la que espera tu «sí» o «no».
    var followUps: [FollowUp] = []
    /// El protocolo de inicio de un proyecto está en marcha (Claude Code → GitHub → servidores → página) o espera tu permiso.
    var protocolRunning = false
    var pendingProtocol: PendingProtocol?
    /// Una app o un comando esperando tu «sí» (ver AppModel+Autorizacion.swift).
    var pendingAuth: PendingAuthorization?
    /// Encargos para Claude que llegaron mientras trabajaba: se le pasan uno por uno cuando termina (no se pierden).
    var claudeQueue: [String: [String]] = [:]
    /// El mensaje del chat con el avance de Claude en vivo (uno por proyecto) y sus pasos.
    var claudeLive: [String: (id: UUID, said: String, lines: [String])] = [:]
    /// La rutina hablada (tu día, «¿con qué comenzamos?», novedades) ya se hizo desde que abriste la app.
    var spokenDayDone = false
    /// Tu libreta personal: cobros, clases, gimnasio (ver AppModel+Vida.swift). Nil si no hay vida.json.
    var life: LifeBook?

    private var forwarding = Set<AnyCancellable>()

    init() {
        // Cuando cambia cualquiera de las fuentes, la pantalla se redibuja (igual que cuando eran parte de ella).
        let sources: [ObservableObjectPublisher] = [
            tasks.objectWillChange, jarvis.objectWillChange, calendar.objectWillChange, voice.objectWillChange, gastos.objectWillChange, dinero.objectWillChange,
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
        if voice.speaking { return .speaking }                       // habla: late con su volumen real
        if jarvis.thinking { return .thinking }                      // el modelo piensa: ámbar
        if voice.active || voice.hearing || voice.awake { return .listening }   // te escucha: azul vivo
        return .idle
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
            return voice.awake ? "Te escucho, dime la orden." : "Empieza con «Jarvis». Toca la neurona para apagar el micrófono."
        }
        return jarvis.online ? "Toca la neurona para hablarle." : ""
    }

    // MARK: Arranque

    /// Se llama una vez cuando aparece la pantalla: enciende la voz, lee tareas y agenda y saluda.
    func start() {
        // La voz local pesa ~3,4 GB: solo se enciende al abrir la app si es la que se va a usar; si no, cuando haga falta de respaldo.
        if VoiceService.voiceMode == .local { voice.startXTTS() }
        voice.onFinal = { [weak self] text in
            guard let self else { return }
            self.input = text
            self.sendMessage(byVoice: true)
        }
        life = LifeFile.load()
        tasks.life = life
        Notifier.shared.start()
        pomodoro.onCompleted = { [weak self] id, title in self?.finishPomodoroTask(id: id, title: title) }
        Task { await watchClasses() }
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
        let wasOn = voice.active
        voice.toggle()
        if !wasOn { Task { await startSpokenDayWhenListening() } }
    }
}
