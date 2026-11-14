import SwiftUI

// MARK: - Utilidades de texto

func greetingText(_ d: Date) -> String {
    let h = Calendar.current.component(.hour, from: d)
    if h < 12 { return "Buenos días" }
    if h < 19 { return "Buenas tardes" }
    return "Buenas noches"
}

func spanishDate(_ d: Date) -> String {
    let f = DateFormatter()
    f.locale = Locale(identifier: "es_ES")
    f.dateFormat = "EEEE, d 'de' MMMM"
    let s = f.string(from: d)
    return s.prefix(1).uppercased() + s.dropFirst()
}

func clockText(_ d: Date) -> String {
    let f = DateFormatter()
    f.dateFormat = "HH:mm"
    return f.string(from: d)
}

func shortDay(_ d: Date) -> String {
    let f = DateFormatter()
    f.locale = Locale(identifier: "es_ES")
    f.dateFormat = "d MMM"
    return f.string(from: d)
}

func markdown(_ s: String) -> AttributedString {
    let opts = AttributedString.MarkdownParsingOptions(interpretedSyntax: .inlineOnlyPreservingWhitespace)
    return (try? AttributedString(markdown: s, options: opts)) ?? AttributedString(s)
}

// MARK: - Pantalla principal

struct ContentView: View {
    @StateObject private var tasks = TaskStore()
    @StateObject private var jarvis = JarvisClient()
    @StateObject private var calendar = CalendarStore()
    @StateObject private var voice = VoiceService()
    @State private var briefing = false
    @State private var chat: [ChatMessage] = []
    @State private var input = ""
    @State private var useData = true
    @State private var seeded = false
    @State private var module: Module = Module(rawValue: ProcessInfo.processInfo.environment["JARVIS_MODULE"] ?? "") ?? .home

    private var orbState: OrbState {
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

    private var orbCaption: String {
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
    private var orbHint: String {
        if voice.active {
            if voice.hearing && !voice.transcript.isEmpty { return "«\(voice.transcript)»" }
            if let ignored = voice.ignoredLine { return ignored }
            return voice.awake ? "Te escucho, dime la orden." : "Empieza con «Jarvis». Toca el cerebro para apagar el micrófono."
        }
        return jarvis.online ? "Toca el cerebro para hablarle." : ""
    }

    // MARK: Inicio (lo esencial: el cerebro, lo último que dijo Jarvis y tres accesos)

    private var orbBlock: some View {
        VStack(spacing: 6) {
            OrbView(state: orbState)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .frame(minHeight: 150)
                .contentShape(Rectangle())
                .onTapGesture { toggleVoice() }
                .onHover { inside in
                    if inside { NSCursor.pointingHand.push() } else { NSCursor.pop() }
                }
                .help(voice.active ? "Apagar el micrófono" : "Tocar para hablarle a Jarvis")
                .accessibilityLabel("Cerebro de Jarvis")
                .accessibilityHint(voice.active ? "Apaga el micrófono" : "Enciende el micrófono para hablarle")
                .accessibilityAddTraits(.isButton)
            HStack(spacing: 8) {
                if voice.active {
                    Image(systemName: "mic.fill")
                        .jfont(11)
                        .symbolEffect(.pulse, isActive: voice.hearing)
                }
                Text(orbCaption)
                    .jfont(12, .semibold)
                    .tracking(3)
            }
            .foregroundStyle(jarvis.online ? Theme.cyan.opacity(0.85) : Theme.red.opacity(0.85))
            Text(orbHint)
                .jfont(12)
                .foregroundStyle(voice.ignoredLine != nil && !voice.hearing ? Theme.amber : Theme.textDim)
                .lineLimit(2)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 520, minHeight: 32, alignment: .top)
        }
    }

    /// Lo último que dijo Jarvis, corto. La conversación completa está en «Charla».
    @ViewBuilder
    private var homeReply: some View {
        if let last = chat.last, last.role == .assistant {
            if last.proposal != nil {
                ProposalCard(message: last, onConfirm: confirm, onCancel: cancel)
            } else {
                HStack(alignment: .top, spacing: 12) {
                    Text(markdown(last.text.components(separatedBy: "\n\n").first ?? last.text))
                        .jfont(15)
                        .foregroundStyle(Theme.text)
                        .lineLimit(3)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    if last.text.count > 170 || last.text.contains("\n\n") {
                        Button("Ver todo") { withAnimation { module = .chat } }
                            .buttonStyle(.plain)
                            .jfont(13, .medium)
                            .foregroundStyle(Theme.cyan)
                    }
                }
                .padding(14)
                .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color.white.opacity(0.06)))
            }
        } else if jarvis.thinking {
            Text("Pensando…")
                .jfont(14)
                .foregroundStyle(Theme.cyan)
                .padding(12)
        }
    }

    private var homeInput: some View {
        HStack(spacing: 10) {
            TextField(jarvis.online ? "Pregunta o pide algo…" : "Jarvis está apagado", text: $input)
                .textFieldStyle(.plain)
                .jfont(16)
                .foregroundStyle(Theme.text)
                .padding(14)
                .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.white.opacity(0.07)))
                .disabled(!jarvis.online)
                .onSubmit(send)
            Button(action: send) {
                Image(systemName: "arrow.up.circle.fill").jfont(32)
            }
            .buttonStyle(.plain)
            .foregroundStyle(Theme.cyan)
            .disabled(!jarvis.online || jarvis.thinking || input.trimmingCharacters(in: .whitespaces).isEmpty)
        }
    }

    private var homeCards: some View {
        TimelineView(.periodic(from: .now, by: 60)) { _ in
            let t = HomeSummary.tasks(tasks.tasks)
            let a = HomeSummary.agenda(calendar)
            let talk = chat.filter { $0.role == .user }.count
            HStack(spacing: 14) {
                ModuleCard(module: .tasks, tint: t.tint, headline: t.headline, detail: t.detail) { withAnimation { module = .tasks } }
                ModuleCard(module: .agenda, tint: Theme.violet, headline: a.headline, detail: a.detail) { withAnimation { module = .agenda } }
                ModuleCard(module: .chat, tint: Theme.green, headline: "Charla con Jarvis",
                           detail: talk == 0 ? "Aún no hay mensajes" : (talk == 1 ? "1 mensaje tuyo" : "\(talk) mensajes tuyos")) { withAnimation { module = .chat } }
            }
        }
    }

    private var homeView: some View {
        VStack(spacing: 14) {
            TopBar(jarvis: jarvis)
            orbBlock
            VStack(spacing: 10) {
                homeReply
                homeInput
            }
            .frame(maxWidth: 680)
            homeCards
                .frame(maxWidth: 1000)
        }
    }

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

            HStack(spacing: 0) {
                SideRail(module: $module, online: jarvis.online, overdue: HomeSummary.overdueCount(tasks.tasks))
                Group {
                    switch module {
                    case .home:
                        homeView
                    case .tasks:
                        moduleBody { TasksPanel(store: tasks) }
                    case .agenda:
                        moduleBody { AgendaPanel(calendar: calendar, tasks: tasks.tasks) }
                    case .chat:
                        moduleBody {
                            ChatPanel(jarvis: jarvis, voice: voice, chat: $chat, input: $input, useData: $useData, send: send,
                                      onConfirm: confirm, onCancel: cancel,
                                      onBriefing: { Task { await runBriefing(waitForTasks: false) } },
                                      orbState: orbState, onToggleVoice: toggleVoice)
                        }
                    }
                }
                .padding(.horizontal, 32)
                .padding(.top, 22)
                .padding(.bottom, 24)
                .transition(.opacity)
            }
        }
        .environment(\.uiScale, s)
        }
        .preferredColorScheme(.dark)
        .onChange(of: chat.last?.id) { speakLatest() }
        .onAppear {
            // En la autoprueba no se relee ni se enciende nada: solo se prueba la escritura.
            if ProcessInfo.processInfo.environment["JARVIS_SELFTEST"] != nil { return }
            voice.startXTTS()
            voice.onFinal = { text in
                input = text
                sendMessage(byVoice: true)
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
            Snapshot.scheduleIfRequested()
        }
    }

    private func dayKey(_ d: Date) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd"
        return f.string(from: d)
    }

    /// La primera vez que abres la app cada día: resumen completo. Las demás veces, un saludo corto.
    private func morning() async {
        guard !seeded else { return }
        seeded = true
        let key = "lastBriefingDay"
        let today = dayKey(Date())
        let forShot = ProcessInfo.processInfo.environment["JARVIS_SNAPSHOT"] != nil
        if !forShot && UserDefaults.standard.string(forKey: key) == today {
            seedGreeting()
            return
        }
        if !forShot { UserDefaults.standard.set(today, forKey: key) }
        await runBriefing(waitForTasks: true)
    }

    /// Agenda + tareas al instante (sin modelo) y, aparte, el plan que redacta el modelo.
    private func runBriefing(waitForTasks: Bool) async {
        guard !briefing else { return }
        briefing = true
        defer { briefing = false }

        let wait = ChatMessage(role: .assistant, text: "Preparando tu resumen del día…")
        chat.append(wait)
        if waitForTasks {
            for _ in 0..<1200 where tasks.loading { try? await Task.sleep(nanoseconds: 100_000_000) }
        }
        await calendar.load()
        let now = Clock.now
        let slots = FreeSlots.compute(events: calendar.events, day: now, now: now)
        let pending = tasks.tasks.filter { !$0.done }
        chat.removeAll { $0.id == wait.id }
        var text = Briefing.facts(now: now, tasks: pending, events: calendar.events,
                                  slots: slots, calendar: calendar.access)
        let plan = Briefing.plan(now: now, tasks: pending, slots: slots, calendarKnown: calendar.access == .granted)
        if !plan.text.isEmpty { text += "\n**Plan sugerido**\n" + plan.text }
        chat.append(ChatMessage(role: .assistant, text: text))
    }

    private func seedGreeting() {
        let n = tasks.tasks.filter { !$0.done }.count
        let extra = n == 0 ? "No tiene tareas pendientes." : (n == 1 ? "Tiene 1 tarea pendiente." : "Tiene \(n) tareas pendientes.")
        chat.append(ChatMessage(role: .assistant, text: "\(greetingText(Date())), señor. \(extra) ¿En qué le ayudo?"))
    }

    /// Instrucciones para el modelo. Con "Usar mis tareas" incluye la lista actual
    /// (siempre al día, tal como se ve en pantalla) en lugar de buscar en una base.
    private func systemPrompt(useTasks: Bool) -> String {
        let now = Date()
        var s = "Eres Jarvis, el asistente personal del usuario. Responde siempre en español, con calidez y calma, en una o dos frases cortas (se te escucha en voz alta). Si no sabes algo, dilo sin inventar.\n"
        s += "Si el usuario quiere crear, completar o cambiar una tarea, NO digas que no puedes ni le pidas un formato especial: la aplicación sí puede hacerlo; pídele solo el dato que falte (el nombre de la tarea o la hora).\n"
        s += "Fecha y hora actual: \(spanishDate(now)), \(clockText(now)).\n"
        guard useTasks else { return s }
        let pending = tasks.tasks.filter { !$0.done }
        if pending.isEmpty { return s + "El usuario no tiene tareas pendientes." }
        s += "Tareas pendientes del usuario (usa SOLO esta información; no inventes tareas, fechas ni prioridades):\n"
        for (i, t) in pending.enumerated() {
            var line = "\(i + 1). \(t.title)"
            if !t.list.isEmpty { line += " [lista: \(t.list)]" }
            if t.high { line += " [prioridad alta]" }
            if let d = t.due { line += " [vence: \(shortDay(d)) \(clockText(d))]" }
            if let n = t.notes, !n.isEmpty { line += " — notas: \(n)" }
            s += line + "\n"
        }
        let timed = calendar.events.filter { !$0.allDay }
        if calendar.access == .granted {
            s += "Agenda de hoy: " + (timed.isEmpty ? "sin eventos." : timed.map { "\(clockText($0.start))–\(clockText($0.end)) \($0.title)" }.joined(separator: "; ") + ".") + "\n"
        }
        s += "Si te piden priorizar, razona con la prioridad, las fechas de vencimiento y las notas, y justifícalo en una frase."
        return s
    }

    /// Aplica la propuesta SOLO cuando el usuario pulsa Confirmar.
    private func confirm(_ m: ChatMessage) {
        guard let i = chat.firstIndex(where: { $0.id == m.id }),
              let p = chat[i].proposal, p.status == .pending else { return }
        chat[i].proposal?.status = .working
        let id = m.id
        let finish: (Bool, String) -> Void = { ok, text in
            if let j = chat.firstIndex(where: { $0.id == id }) {
                chat[j].proposal?.status = ok ? .done(text) : .failed(text)
            }
        }
        let gone = "Esa tarea ya no está en la lista. Actualiza e inténtalo de nuevo."
        switch p.kind {
        case .create:
            tasks.perform(p.command, success: "Tarea creada", onDone: finish)
        case .complete:
            if let t = tasks.tasks.first(where: { $0.rid == p.rid }) {
                tasks.complete(t, onDone: finish)
            } else { finish(false, gone) }
        case .update:
            if let t = tasks.tasks.first(where: { $0.rid == p.rid }) {
                tasks.edit(t, command: p.command, onDone: finish)
            } else { finish(false, gone) }
        }
    }

    private func cancel(_ m: ChatMessage) {
        guard let i = chat.firstIndex(where: { $0.id == m.id }),
              chat[i].proposal?.status == .pending else { return }
        chat[i].proposal?.status = .cancelled
    }

    private func send() { sendMessage(byVoice: false) }

    private func toggleVoice() {
        guard jarvis.online else {
            voice.flash("Jarvis está apagado. Espera a que despierte para hablarle.")
            return
        }
        voice.toggle()
    }

    /// Si Jarvis te contestó una orden por voz, habla la respuesta; si escribiste, solo la escribe.
    private func speakLatest() {
        // Si te contesta (o necesita tu confirmación) mientras estás en otro módulo, te lleva al inicio.
        if let m = chat.last, m.role == .assistant, module == .tasks || module == .agenda,
           m.proposal != nil || voice.replyByVoice {
            withAnimation { module = .home }
        }
        guard voice.replyByVoice, voice.voiceReplies, let m = chat.last, m.role == .assistant else { return }
        if let p = m.proposal {
            voice.speak("Te propongo: \(p.headline). Confírmalo en pantalla.")
        } else if !m.text.hasPrefix("Preparando") {
            voice.speak(m.text)
        }
    }

    private func sendMessage(byVoice: Bool) {
        let q = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty, jarvis.online, !jarvis.thinking else { return }
        voice.replyByVoice = byVoice
        voice.stopSpeaking()
        input = ""
        chat.append(ChatMessage(role: .user, text: q))

        if Intent.isBriefing(q) {
            Task { await runBriefing(waitForTasks: false) }
            return
        }

        // Borrar nunca se hace: se responde directo, sin consultar al modelo.
        if Intent.isDelete(q) {
            chat.append(ChatMessage(role: .assistant, text: "No puedo borrar tareas. Sí puedo marcarlas como completadas, o puedes borrarlas tú en Recordatorios."))
            return
        }

        // Órdenes (crear, completar, editar): el modelo solo traduce la frase a una propuesta,
        // y nada se escribe hasta que confirmes la tarjeta.
        // La última tarea creada o cambiada (hace menos de 15 min): a ella se refiere "márcalo", "ponle…".
        let numbered = tasks.tasks.filter { !$0.done }
        var focus: (number: Int, title: String)? = nil
        if let rid = tasks.lastTouchedRid, let at = tasks.lastTouchedAt,
           Date().timeIntervalSince(at) < 900,
           let i = numbered.firstIndex(where: { $0.rid == rid }) {
            focus = (i + 1, numbered[i].title)
        }

        let heuristic = Intent.isCommand(q, hasRecentContext: focus != nil)
        let history = chat
        Task {
            let started = Date()
            // Si las palabras no lo delatan, el modelo decide si es una orden o solo charla:
            // así no hace falta hablar «en formato».
            var isOrder = heuristic
            if !isOrder && !Intent.isQuestion(q) {
                if let r = try? await jarvis.chat(q, history: [], system: RouterPrompt.system, json: true) {
                    isOrder = RouterPrompt.isOrder(r)
                }
                Perf.log("decidir-orden-o-charla", started)
            }
            if isOrder {
                await runOrder(q, numbered: numbered, focus: focus)
            } else {
                await runChat(q, history: history)
            }
            Perf.log("respuesta-completa", started, "orden=\(isOrder)")
        }
    }

    /// Orden (crear, completar, editar): el modelo solo traduce la frase a una propuesta,
    /// y nada se escribe hasta que confirmes la tarjeta.
    private func runOrder(_ q: String, numbered: [TaskItem], focus: (number: Int, title: String)?) async {
        guard !tasks.writable.isEmpty else {
            chat.append(ChatMessage(role: .assistant, text: "No hay ninguna lista habilitada para modificar tareas."))
            return
        }
        let writable = tasks.writable
        let system = ActionPrompt.build(now: Date(), tasks: numbered, writable: writable, focus: focus)
        let only = [ChatMessage(role: .user, text: q)]
        do {
            let reply = try await jarvis.chat(q, history: only, system: system, json: true)
            switch ActionParser.interpret(reply: reply, numbered: numbered, writable: writable,
                                          relativeDue: Intent.relativeDue(q, now: Date())) {
            case .proposal(let p):
                chat.append(ChatMessage(role: .assistant, text: "", proposal: p))
            case .text(let t):
                chat.append(ChatMessage(role: .assistant, text: t))
            }
        } catch {
            chat.append(ChatMessage(role: .assistant, text: "No pude responder: \(error.localizedDescription)"))
        }
    }

    private func runChat(_ q: String, history: [ChatMessage]) async {
        let system = systemPrompt(useTasks: useData)
        do {
            let reply = try await jarvis.chat(q, history: history, system: system)
            if Intent.claimsAction(reply) {
                // En charla libre no se escribe nada: no dejamos pasar un «ya lo hice» falso.
                chat.append(ChatMessage(role: .assistant, text: "No cambié nada. Dime qué tarea y qué quieres cambiar, y te muestro una tarjeta para confirmar."))
            } else {
                chat.append(ChatMessage(role: .assistant, text: reply))
            }
        } catch {
            chat.append(ChatMessage(role: .assistant, text: "No pude responder: \(error.localizedDescription)"))
        }
    }
}

// MARK: - Barra superior

struct TopBar: View {
    @ObservedObject var jarvis: JarvisClient

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { _ in
            let now = Clock.now
            HStack(alignment: .center, spacing: 0) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("\(greetingText(now)), señor")
                        .jfont(26, .semibold)
                        .foregroundStyle(Theme.text)
                    Text(spanishDate(now))
                        .jfont(14)
                        .foregroundStyle(Theme.textDim)
                }
                Spacer(minLength: 20)
                StatusPill(jarvis: jarvis)
                Text(clockText(now))
                    .jfont(48, .thin)
                    .monospacedDigit()
                    .foregroundStyle(Theme.text)
                    .padding(.leading, 22)
            }
        }
        .frame(height: 58)
    }
}

/// Estado de Jarvis en una sola línea.
struct StatusPill: View {
    @ObservedObject var jarvis: JarvisClient

    private var dot: Color {
        if jarvis.online { return Theme.green }
        return jarvis.starting ? Theme.amber : Theme.red
    }

    private var text: String {
        if jarvis.online {
            return jarvis.model.isEmpty ? "Jarvis en línea · 100 % local" : "Jarvis en línea · \(jarvis.model) · 100 % local"
        }
        return jarvis.starting ? "Encendiendo… puede tardar un par de minutos" : "Jarvis apagado"
    }

    var body: some View {
        HStack(spacing: 10) {
            Circle()
                .fill(dot)
                .frame(width: 9, height: 9)
                .shadow(color: dot.opacity(0.8), radius: 5)
            Text(text)
                .jfont(13)
                .foregroundStyle(Theme.text.opacity(0.85))
                .lineLimit(1)
            if !jarvis.online {
                Button {
                    jarvis.start()
                } label: {
                    if jarvis.starting {
                        ProgressView().controlSize(.small)
                    } else {
                        Text("Encender").jfont(13, .semibold)
                    }
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.small)
                .tint(Theme.cyan.opacity(0.9))
                .disabled(jarvis.starting)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 9)
        .background(Capsule().fill(Theme.card))
        .overlay(Capsule().stroke(Theme.stroke, lineWidth: 1))
    }
}

// MARK: - Líneas de luz entre el cerebro y los paneles

struct FramesKey: PreferenceKey {
    static var defaultValue: [String: CGRect] = [:]
    static func reduce(value: inout [String: CGRect], nextValue: () -> [String: CGRect]) {
        value.merge(nextValue()) { $1 }
    }
}

extension View {
    /// Anota dónde está esta vista (en el espacio "dash") para dibujar las líneas del cerebro.
    func trackFrame(_ name: String) -> some View {
        background(GeometryReader { g in
            Color.clear.preference(key: FramesKey.self, value: [name: g.frame(in: .named("dash"))])
        })
    }
}

/// Hilos de luz que salen del cerebro hacia las tareas y la agenda, como si pensara con ellas.
struct NeuralLinks: View {
    let frames: [String: CGRect]
    let thinking: Bool
    let online: Bool

    var body: some View {
        TimelineView(.animation) { tl in
            Canvas { ctx, _ in
                guard online, let orb = frames["orb"], let tasks = frames["tasks"], let agenda = frames["agenda"] else { return }
                let t = tl.date.timeIntervalSinceReferenceDate
                let c = CGPoint(x: orb.midX, y: orb.midY)
                let r = min(orb.width, orb.height) * 0.36
                let speed = thinking ? 70.0 : 18.0
                let alpha = thinking ? 0.7 : 0.4
                let color = Theme.cyan

                func link(from a: CGPoint, to b: CGPoint) {
                    var path = Path()
                    path.move(to: a)
                    let dx = (b.x - a.x) * 0.55
                    path.addCurve(to: b, control1: CGPoint(x: a.x + dx, y: a.y), control2: CGPoint(x: b.x - dx, y: b.y))
                    ctx.stroke(path, with: .color(color.opacity(alpha)),
                               style: StrokeStyle(lineWidth: 1.4, lineCap: .round, dash: [3, 7],
                                                  dashPhase: CGFloat(t * speed * (a.x < b.x ? 1 : -1))))
                    ctx.fill(Path(ellipseIn: CGRect(x: b.x - 3.5, y: b.y - 3.5, width: 7, height: 7)),
                             with: .color(color.opacity(alpha + 0.2)))
                }
                for dy in [-0.32, 0.0, 0.32] {
                    link(from: CGPoint(x: c.x - r, y: c.y + dy * r),
                         to: CGPoint(x: tasks.maxX, y: tasks.minY + tasks.height * (0.28 + dy * 0.7)))
                    link(from: CGPoint(x: c.x + r, y: c.y + dy * r),
                         to: CGPoint(x: agenda.minX, y: agenda.minY + agenda.height * (0.28 + dy * 0.7)))
                }
            }
        }
        .allowsHitTesting(false)
    }
}

// MARK: - Tareas

struct TasksPanel: View {
    @ObservedObject var store: TaskStore
    @State private var editing: TaskItem?
    @State private var creating = false

    private var cal: Calendar { Calendar.current }
    private var today: Date { cal.startOfDay(for: Date()) }
    private var pending: [TaskItem] { store.tasks.filter { !$0.done } }

    private var overdue: [TaskItem] {
        pending.filter { t in t.due.map { cal.startOfDay(for: $0) < today } ?? false }
            .sorted { ($0.due ?? .distantFuture) < ($1.due ?? .distantFuture) }
    }
    private var dueToday: [TaskItem] {
        pending.filter { t in t.due.map { cal.startOfDay(for: $0) == today } ?? false }
            .sorted { ($0.due ?? .distantFuture) < ($1.due ?? .distantFuture) }
    }
    private var upcoming: [TaskItem] {
        pending.filter { t in t.due.map { cal.startOfDay(for: $0) > today } ?? false }
            .sorted { ($0.due ?? .distantFuture) < ($1.due ?? .distantFuture) }
    }
    private var undated: [TaskItem] { pending.filter { $0.due == nil } }
    private var showLists: Bool { Set(pending.map { $0.list }).count > 1 }

    private var updatedText: String {
        if store.writing { return "Guardando…" }
        if store.loading { return "Actualizando…" }
        guard let d = store.lastUpdated else { return "Sin datos todavía" }
        return "Actualizado \(clockText(d))"
    }

    var body: some View {
        GlassCard {
            VStack(alignment: .leading, spacing: 0) {
                PanelHeader(icon: "checklist", tint: Theme.cyan, title: "Tareas", subtitle: updatedText) {
                    HStack(spacing: 8) {
                        if !store.writable.isEmpty {
                            Button {
                                creating = true
                            } label: {
                                Image(systemName: "plus")
                                    .jfont(14, .bold)
                                    .frame(width: 32, height: 32)
                                    .background(Circle().fill(Theme.cyan.opacity(0.2)))
                            }
                            .buttonStyle(.plain)
                            .foregroundStyle(Theme.cyan)
                            .help("Nueva tarea")
                        }
                        if store.undoCount > 0 {
                            Button {
                                store.undo()
                            } label: {
                                Image(systemName: "arrow.uturn.backward")
                                    .jfont(13, .semibold)
                                    .frame(width: 32, height: 32)
                                    .background(Circle().fill(Color.white.opacity(0.07)))
                            }
                            .buttonStyle(.plain)
                            .foregroundStyle(Theme.text)
                            .disabled(store.writing)
                            .help("Deshacer el último cambio")
                        }
                        Button {
                            store.refresh()
                        } label: {
                            Image(systemName: "arrow.clockwise")
                                .jfont(13, .semibold)
                                .rotationEffect(.degrees(store.loading ? 180 : 0))
                                .animation(.easeInOut(duration: 0.4), value: store.loading)
                                .frame(width: 32, height: 32)
                                .background(Circle().fill(Color.white.opacity(0.07)))
                        }
                        .buttonStyle(.plain)
                        .foregroundStyle(Theme.text)
                        .disabled(store.loading)
                        .help("Releer tus Recordatorios")
                    }
                }
                .padding(.horizontal, 20)
                .padding(.top, 18)
                .padding(.bottom, 12)

                if let err = store.error {
                    Label(err, systemImage: "exclamationmark.triangle.fill")
                        .jfont(12)
                        .foregroundStyle(Theme.amber)
                        .padding(.horizontal, 26)
                        .padding(.bottom, 8)
                }

                if pending.isEmpty {
                    VStack(spacing: 10) {
                        Image(systemName: "checkmark.seal.fill")
                            .jfont(44, .light)
                            .foregroundStyle(Theme.green)
                        Text("Todo al día")
                            .jfont(20, .semibold)
                            .foregroundStyle(Theme.text)
                        Text("No tiene tareas pendientes.")
                            .jfont(14)
                            .foregroundStyle(Theme.textDim)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    ScrollView {
                        VStack(alignment: .leading, spacing: 18) {
                            section("Vencidas", Theme.red, overdue) { t in t.due.map { "venció el " + shortDay($0) } }
                            section("Para hoy", Theme.amber, dueToday) { t in t.due.map { "a las " + clockText($0) } }
                            section("Próximas", Theme.cyan, upcoming) { t in t.due.map { shortDay($0) } }
                            section("Sin fecha", Theme.violet, undated) { _ in nil }
                        }
                        .padding(.horizontal, 18)
                        .padding(.bottom, 18)
                        .padding(.top, 2)
                    }
                }
            }
        }
        .overlay(alignment: .bottom) { toast }
        .sheet(item: $editing) { t in EditTaskSheet(task: t, store: store) }
        .sheet(isPresented: $creating) { NewTaskSheet(store: store) }
        .frame(maxHeight: .infinity)
    }

    @ViewBuilder
    private func section(_ title: String, _ color: Color, _ items: [TaskItem],
                         _ meta: @escaping (TaskItem) -> String?) -> some View {
        if !items.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 8) {
                    Circle().fill(color).frame(width: 7, height: 7)
                    Text(title.uppercased())
                        .jfont(12, .semibold)
                        .tracking(1.6)
                        .foregroundStyle(color)
                    Text("\(items.count)")
                        .jfont(12, .medium)
                        .foregroundStyle(Theme.textDim)
                }
                .padding(.leading, 4)
                ForEach(items) { item in
                    TaskRow(
                        item: item, color: color, meta: meta(item),
                        listName: showLists ? item.list : nil,
                        writable: store.isWritable(item),
                        onComplete: { store.complete(item) },
                        onEdit: { editing = item }
                    )
                }
            }
        }
    }
}

struct TaskRow: View {
    let item: TaskItem
    let color: Color
    let meta: String?
    let listName: String?
    let writable: Bool
    let onComplete: () -> Void
    let onEdit: () -> Void
    @State private var hover = false

    /// Una sola línea con prioridad, fecha y (si cabe) lista, para que no se parta ni se corte.
    private func metaLine(_ includeList: Bool) -> Text {
        var parts: [Text] = []
        if item.high {
            parts.append((Text(Image(systemName: "flag.fill")) + Text(" Alta")).foregroundColor(Theme.red))
        }
        if let meta { parts.append(Text(meta).foregroundColor(color)) }
        if includeList, let listName, !listName.isEmpty { parts.append(Text(listName).foregroundColor(Theme.textDim)) }
        guard var line = parts.first else { return Text("") }
        for p in parts.dropFirst() { line = line + Text("  ·  ").foregroundColor(Theme.textDim) + p }
        return line
    }

    private var hasMeta: Bool { item.high || meta != nil || !(listName ?? "").isEmpty }

    var body: some View {
        HStack(spacing: 12) {
            if writable {
                Button(action: onComplete) {
                    Image(systemName: hover ? "checkmark.circle" : "circle")
                        .jfont(22, .light)
                        .foregroundStyle(color)
                }
                .buttonStyle(.plain)
                .help("Marcar como completada")
            } else {
                Image(systemName: "lock.fill")
                    .jfont(15)
                    .foregroundStyle(Theme.textDim.opacity(0.7))
                    .frame(width: 22)
                    .help("Lista protegida: solo lectura")
            }
            VStack(alignment: .leading, spacing: 3) {
                Text(item.title)
                    .jfont(15, .medium)
                    .foregroundStyle(Theme.text)
                    .lineLimit(2)
                if hasMeta {
                    ViewThatFits(in: .horizontal) {
                        metaLine(true).fixedSize()
                        metaLine(false).fixedSize()
                    }
                    .jfont(12, .medium)
                }
                if let notes = item.notes, !notes.isEmpty {
                    Text(notes)
                        .jfont(12)
                        .foregroundStyle(Theme.textDim)
                        .lineLimit(1)
                }
            }
            Spacer(minLength: 6)
            if writable {
                Button(action: onEdit) {
                    Image(systemName: "pencil")
                        .jfont(13, .semibold)
                        .frame(width: 30, height: 30)
                        .background(Circle().fill(Color.white.opacity(0.08)))
                }
                .buttonStyle(.plain)
                .foregroundStyle(Theme.text)
                .opacity(hover ? 1 : 0.35)
                .help("Editar tarea")
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .onHover { hover = $0 }
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.white.opacity(hover ? 0.07 : 0.03)))
    }
}

// MARK: - Chat

struct ChatPanel: View {
    @ObservedObject var jarvis: JarvisClient
    @ObservedObject var voice: VoiceService
    @Binding var chat: [ChatMessage]
    @Binding var input: String
    @Binding var useData: Bool
    let send: () -> Void
    let onConfirm: (ChatMessage) -> Void
    let onCancel: (ChatMessage) -> Void
    let onBriefing: () -> Void
    var orbState: OrbState = .idle
    var onToggleVoice: () -> Void = {}

    private func chip(_ text: String, _ icon: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(text, systemImage: icon)
                .jfont(12, .medium)
                .foregroundStyle(Theme.cyan)
                .padding(.horizontal, 12).padding(.vertical, 7)
                .background(Capsule().fill(Theme.cyan.opacity(0.12)))
                .overlay(Capsule().stroke(Theme.cyan.opacity(0.25), lineWidth: 1))
        }
        .buttonStyle(.plain)
        .disabled(jarvis.thinking)
    }

    private var placeholder: String {
        if !jarvis.online { return "Jarvis está apagado" }
        return "Pregunta o pide algo…"
    }

    /// Baja hasta el final con un pequeño retraso, para que el mensaje ya esté medido.
    private func scrollDown(_ proxy: ScrollViewProxy) {
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.08) {
            withAnimation(.easeOut(duration: 0.2)) {
                proxy.scrollTo("bottom", anchor: .bottom)
            }
        }
    }

    var body: some View {
        GlassCard {
            VStack(spacing: 0) {
                HStack(spacing: 12) {
                    OrbView(state: orbState, compact: true)
                        .frame(width: 46, height: 46)
                        .contentShape(Circle())
                        .onTapGesture { onToggleVoice() }
                        .help(voice.active ? "Apagar el micrófono" : "Tocar para hablarle a Jarvis")
                        .accessibilityLabel("Cerebro de Jarvis")
                        .accessibilityAddTraits(.isButton)
                    VStack(alignment: .leading, spacing: 1) {
                        Text("Charla")
                            .jfont(17, .semibold)
                            .foregroundStyle(Theme.text)
                            .lineLimit(1)
                        Text(voice.active ? (voice.hearing ? "Te escucho…" : "Escuchando · di «Jarvis»") : "Toca el cerebro para hablar")
                            .jfont(12)
                            .foregroundStyle(voice.active ? Theme.cyan : Theme.textDim)
                            .lineLimit(1)
                    }
                    .fixedSize()
                    Spacer(minLength: 8)
                    Button(action: onBriefing) {
                        ViewThatFits(in: .horizontal) {
                            Label("Resumen del día", systemImage: "sun.max").fixedSize()
                            Image(systemName: "sun.max")
                        }
                        .jfont(12, .medium)
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(Theme.cyan)
                    .help("Resumen del día: agenda, tareas y plan")
                    Button {
                        if voice.speaking { voice.stopSpeaking() } else { voice.voiceReplies.toggle() }
                    } label: {
                        Image(systemName: voice.speaking ? "stop.fill"
                              : (voice.voiceReplies ? "speaker.wave.2.fill" : "speaker.slash.fill"))
                            .jfont(13)
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(voice.voiceReplies ? Theme.cyan : Theme.textDim)
                    .help(voice.speaking ? "Callar a Jarvis"
                          : (voice.voiceReplies ? "Jarvis contesta en voz alta cuando le hablas (clic para silenciar)"
                             : "Voz silenciada (clic para activar)"))
                    Toggle(isOn: $useData) {
                        ViewThatFits(in: .horizontal) {
                            Text("Usar mis tareas").fixedSize()
                            Text("Mis tareas").fixedSize()
                            Image(systemName: "checklist")
                        }
                        .jfont(12)
                        .foregroundStyle(Theme.textDim)
                    }
                    .toggleStyle(.switch)
                    .controlSize(.small)
                    .tint(Theme.cyan)
                }
                .padding(.horizontal, 22)
                .padding(.top, 16)
                .padding(.bottom, 8)

                ScrollViewReader { proxy in
                    ScrollView {
                        LazyVStack(spacing: 10) {
                            ForEach(chat) { m in
                                Group {
                                    if m.proposal != nil {
                                        ProposalCard(message: m, onConfirm: onConfirm, onCancel: onCancel)
                                    } else {
                                        Bubble(message: m)
                                    }
                                }
                                .id(m.id)
                            }
                            if jarvis.thinking {
                                HStack {
                                    Text("Pensando…")
                                        .jfont(14)
                                        .foregroundStyle(Theme.cyan)
                                        .padding(12)
                                        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color.white.opacity(0.05)))
                                    Spacer()
                                }
                                .id("thinking")
                            }
                            Color.clear.frame(height: 1).id("bottom")
                        }
                        .padding(.horizontal, 20)
                        .padding(.vertical, 6)
                    }
                    .defaultScrollAnchor(.bottom)
                    .onChange(of: chat.count) { scrollDown(proxy) }
                    .onChange(of: jarvis.thinking) { scrollDown(proxy) }
                }

                if let notice = voice.notice {
                    Text(notice)
                        .jfont(12)
                        .foregroundStyle(Theme.amber)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.horizontal, 22)
                        .padding(.bottom, 2)
                }

                if input.isEmpty && jarvis.online {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            chip("¿Qué tengo hoy?", "sun.max") { input = "¿Qué tengo hoy?"; send() }
                            chip("¿Por dónde empiezo?", "arrow.right.circle") { input = "¿Por dónde empiezo?"; send() }
                            chip("Nueva tarea", "plus.circle") { input = "Agrégame una tarea que se llame " }
                        }
                        .padding(.horizontal, 18)
                    }
                    .padding(.top, 4)
                }

                HStack(spacing: 10) {
                    TextField(placeholder, text: $input)
                        .textFieldStyle(.plain)
                        .jfont(16)
                        .foregroundStyle(Theme.text)
                        .padding(14)
                        .frame(minWidth: 60, maxWidth: .infinity)
                        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.white.opacity(0.06)))
                        .disabled(!jarvis.online)
                        .onSubmit(send)
                    Button(action: send) {
                        Image(systemName: "arrow.up.circle.fill")
                            .jfont(32)
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(Theme.cyan)
                    .disabled(!jarvis.online || jarvis.thinking || input.trimmingCharacters(in: .whitespaces).isEmpty)
                }
                .padding(.horizontal, 18)
                .padding(.vertical, 14)
            }
        }
    }
}

struct Bubble: View {
    let message: ChatMessage

    var body: some View {
        let isUser = message.role == .user
        HStack {
            if isUser { Spacer(minLength: 70) }
            Text(markdown(message.text))
                .jfont(15)
                .foregroundStyle(Theme.text)
                .textSelection(.enabled)
                .padding(13)
                .background(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .fill(isUser ? Theme.cyan.opacity(0.18) : Color.white.opacity(0.06))
                )
            if !isUser { Spacer(minLength: 70) }
        }
    }
}
