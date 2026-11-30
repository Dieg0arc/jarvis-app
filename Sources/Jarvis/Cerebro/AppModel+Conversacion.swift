import Foundation
import JarvisCore

extension AppModel {
    /// Aplica la propuesta SOLO cuando el usuario pulsa Confirmar.
    func confirm(_ m: ChatMessage) {
        guard let i = chat.firstIndex(where: { $0.id == m.id }),
              let p = chat[i].proposal, p.status == .pending else { return }
        chat[i].proposal?.status = .working
        let id = m.id
        let finish: (Bool, String) -> Void = { [weak self] ok, text in
            guard let self, let j = self.chat.firstIndex(where: { $0.id == id }) else { return }
            self.chat[j].proposal?.status = ok ? .done(text) : .failed(text)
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
        case .expense, .income, .budget, .importExpenses, .savings, .card, .moveExpenses:
            let r = confirmExpense(p)       // gastos.json / dinero.json: solo se escriben aquí, con tu clic
            finish(r.ok, r.text)
        case .event:
            confirmEvent(p, done: finish)   // Calendario: solo agrega un evento nuevo, y solo aquí, con tu clic
        case .removeEvent:
            confirmRemoval(p, done: finish) // Calendario: quita UNA ocurrencia (solo ese día), y solo aquí, con tu clic
        }
    }

    func cancel(_ m: ChatMessage) {
        guard let i = chat.firstIndex(where: { $0.id == m.id }),
              chat[i].proposal?.status == .pending else { return }
        chat[i].proposal?.status = .cancelled
    }

    func send() { sendMessage(byVoice: false) }

    /// Lo que se dice después de pensar: nunca se muestra JSON crudo.
    private static func humanized(_ t: String) -> String {
        t.trimmingCharacters(in: .whitespacesAndNewlines).hasPrefix("{") ? "No supe cómo ayudarle con eso, señor." : t
    }

    func sendMessage(byVoice: Bool) {
        let q = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return }
        // La rutina de la mañana no usa el modelo (responde con frases guardadas), así que va primero.
        if routineHandles(q) { input = ""; return }

        voice.replyByVoice = byVoice
        input = ""
        let now = Clock.now
        let numbered = tasks.tasks.filter { !$0.done }
        // La última tarea creada o cambiada (hace menos de 15 min): a ella se refiere «márcalo», «ponle…».
        var focus: (number: Int, title: String)? = nil
        if let rid = tasks.lastTouchedRid, let at = tasks.lastTouchedAt,
           Date().timeIntervalSince(at) < 900,
           let i = numbered.firstIndex(where: { $0.rid == rid }) {
            focus = (i + 1, numbered[i].title)
        }

        // QUÉ hacer con la frase lo deciden reglas en código (Router), no el modelo: una tarea solo se crea si lo pides.
        let route = Router.decide(q, hasRecentContext: focus != nil, projects: ProjectsFile.load() ?? ProjectBook(),
                                  lastProject: UserDefaults.standard.string(forKey: Self.lastProjectKey),
                                  inspect: ProjectLauncher.inspect, now: now)
        func say(_ text: String) { chat.append(ChatMessage(role: .assistant, text: text)) }

        // Pomodoro («empieza un pomodoro con…», «para el pomodoro», «cuánto falta»): lo hace el código, no el modelo, y nunca crea una tarea.
        // Si Jarvis acaba de preguntar «¿cuánto tiempo tiene?», lo que contestes es el tiempo (o «no», y se cancela).
        if let pending = pomodoro.pendingTask {
            pomodoro.pendingTask = nil
            if let minutes = PomodoroTalk.minutes(in: q, bareIsMinutes: true) {
                let task = pending.isEmpty ? nil : pending
                pomodoro.start(task: pending, taskID: numbered.first { $0.title == pending }?.id, minutes: minutes)
                say(PomodoroTalk.started(task: task, minutes: minutes, now: Date()))
                return
            }
            if PomodoroTalk.isCancel(q) { say(PomodoroTalk.cancelled); return }
        }
        if let cmd = PomodoroTalk.parse(q, among: numbered.map(\.title)) {
            switch cmd {
            case .start(let task, let minutes):
                if let minutes {
                    pomodoro.start(task: task ?? "", taskID: numbered.first { $0.title == task }?.id, minutes: minutes)
                    say(PomodoroTalk.started(task: task, minutes: minutes, now: Date()))
                } else {
                    pomodoro.pendingTask = task ?? ""
                    say(PomodoroTalk.askTime(task: task))
                }
            case .stop:
                if pomodoro.session == nil { say(PomodoroTalk.none) } else { pomodoro.stop(); say(PomodoroTalk.stopped) }
            case .status:
                say(PomodoroTalk.status(pomodoro.session, now: Date()))
            }
            return
        }

        // Controlar a Jarvis: no queda escrito en el chat.
        if case .control(let c) = route {
            switch c {
            case .silence: voice.stopSpeaking()
            case .micOff:
                if voice.active { voice.toggle() }
                voice.stopSpeaking()
                chat.append(ChatMessage(role: .user, text: q))
                say("Micrófono apagado, señor.")
            }
            return
        }
        voice.stopSpeaking()
        chat.append(ChatMessage(role: .user, text: q))

        // Si Jarvis te pidió autorización (abrir una app, correr un comando, seguir con Claude…), tu «sí» o «no» es la respuesta.
        if handleAuthorization(q, say: say) { return }

        // Tu plata escrita: «compras de la tarjeta: …; mis cajitas: …; mi tarjeta: deuda …» → tarjetas para confirmar (como las capturas).
        if handleTextImport(q) { return }

        // Si el protocolo se detuvo y preguntó «¿levanto igual?», tu «sí» o «no» es la respuesta. Otra cosa: la pregunta se olvida.
        if let pending = pendingProtocol {
            pendingProtocol = nil
            switch yesNoAnswer(q) {
            case .yes?:
                say("Entendido, señor. Levanto sin descargar nada de lo que se detuvo.")
                continueProtocol(pending)
                return
            case .no?:
                say(ProjectProtocol.blockedNo)
                return
            case nil:
                break
            }
        }

        // Si acabo de preguntar «¿Guardo el proyecto…?», tu «sí» o «no» es la respuesta. Otra cosa: se olvida la propuesta.
        if let draft = pendingProject {
            pendingProject = nil
            // «no, llámalo Fingest»: es corregir el nombre, no un «no». Se vuelve a preguntar con el nombre nuevo.
            if let newName = ProjectTalk.explicitName(q) {
                var renamed = draft
                renamed.name = newName
                say(askToSaveProject(renamed))
                return
            }
            switch yesNoAnswer(q) {
            case .yes?:
                say(saveProject(draft))
                return
            case .no?:
                say("Entendido, señor. No lo guardo.")
                return
            case nil:
                break
            }
        }

        // Después de abrir un proyecto: «¿quiere su playlist?» y luego «¿novedades de IA?».
        if handleProjectFollowUp(q, byVoice: byVoice, say: say) { return }

        // «Quiero iniciar con el módulo de inversiones»: escogió con qué tarea suya empieza. Jarvis lo confirma (solo eso) y, si en la
        // misma frase pidió otra cosa («y pon mi playlist»), eso sigue su camino. Si no pidió nada más, no se lo pasa al modelo (inventaba).
        if let pick = StartPick.task(in: q, among: numbered.map(\.title)) {
            say(StartPick.confirmation(pick))
            if route == .chat { return }
        }

        // Si acabo de preguntar «¿de IA o del gym?», lo que contestes se toma como la respuesta.
        if awaitingNewsKind {
            awaitingNewsKind = false
            if let kind = News.choice(q) {
                if byVoice { ackByVoice(command: false) }
                Task { await deliverNews(kind, byVoice: byVoice) }
                return
            }
            switch MorningRoutine.yesNo(q) {
            case .no?:
                chat.append(ChatMessage(role: .assistant, text: "Entendido, señor."))
                return
            case .yes?:                       // «sí» a secas: falta decir de cuál
                awaitingNewsKind = true
                chat.append(ChatMessage(role: .assistant, text: News.whichOne))
                return
            case nil: break                   // otra cosa: sigue el camino normal
            }
        }

        // Borrar nunca se hace: se responde directo.
        // (Salvo «quita el gym de mañana»: quitar UN evento de UN día es lo único que se puede, con tarjeta y tu clic.)
        var removingEvent = false
        if case .removeEvent = route { removingEvent = true }
        if Intent.isDelete(q), !removingEvent {
            say("No puedo borrar tareas, señor. Sí puedo marcarlas como completadas, o puede borrarlas usted en Recordatorios.")
            return
        }
        if Intent.isBriefing(q) {
            if byVoice { ackByVoice(command: false) }
            Task { await runBriefing(waitForTasks: false) }
            return
        }
        // «¿Qué tengo mañana?»: «Señor, para mañana tiene: …» (agenda de mañana y tareas que vencen mañana).
        // Solo si es una pregunta suelta (route .chat): «el evento que tengo mañana de gym, bórralo» es otra orden, no «¿qué tengo mañana?».
        if route == .chat, Intent.isTomorrowBriefing(q) {
            Task { @MainActor in
                await calendar.load()
                say(Briefing.tomorrow(now: now, tasks: tasks.tasks, events: calendar.week, calendar: calendar.access))
            }
            return
        }
        // Gastos («gasté 38 mil en almuerzo», «mi presupuesto es…», «¿cuánto he gastado?»): tarjeta con tu clic o respuesta directa.
        // Va antes de la libreta, que también habla de «cuánto gasto» (pero de tus cobros fijos).
        var spendingRoute = false
        switch route {
        case .teachProject, .openProject, .askProject, .askProjectName, .projectsInfo, .openApp, .openWeb, .dropped, .createEvent, .askEvent, .removeEvent, .runCommand, .syncRepos, .showClaude, .gluedPaths, .tellClaude, .claudeStatus, .claudeStop, .ultron, .news, .newsAsk: spendingRoute = true
        default: break
        }
        if !spendingRoute, handleExpenses(q, say: say, plainChat: route == .chat) { return }

        // Tu libreta (suscripciones, clases, gimnasio): también la contesta el código. «Ejecuta universidad» no es una pregunta.
        var opensSomething = false
        if case .ultron = route { opensSomething = true }
        if case .news = route { opensSomething = true }
        if case .newsAsk = route { opensSomething = true }      // «novedades del gym» no es «¿qué me toca en el gym?»
        switch route {                                          // tus proyectos tampoco son preguntas de la libreta
        case .teachProject, .openProject, .askProject, .askProjectName, .projectsInfo, .openApp, .openWeb, .dropped, .createEvent, .askEvent, .removeEvent, .runCommand, .syncRepos, .showClaude, .gluedPaths, .tellClaude, .claudeStatus, .claudeStop: opensSomething = true
        default: break
        }
        if !opensSomething, let book = liveLife, let a = LifeAnswers.answer(q, now: now, book: book) {
            say(a)
            return
        }
        // Preguntas directas sobre tu día: las contesta el código con tus datos reales, al instante y sin inventar.
        let slots = calendar.access == .granted ? FreeSlots.compute(events: calendar.events, day: now, now: now) : []
        // (no cuando es una orden de proyectos, novedades o universidad: «…relacionada con Fingest» no pregunta por tu agenda)
        if !opensSomething, let a = QuickAnswers.answer(q, now: now, tasks: tasks.tasks, events: calendar.events, calendar: calendar.access, slots: slots) {
            say(a)
            return
        }

        // Si Claude acaba de contarte algo, tu «sí», «no» o lo que le quieras decir se lo paso a Claude. Va DESPUÉS de las
        // respuestas directas de arriba: «¿qué hora es?» o «¿qué tengo hoy?» las contesta Jarvis, no Claude.
        if claudeProgressAsked(q, route: route) { say(claudeStatus()); return }
        if handleClaudeReply(q, route: route, byVoice: byVoice, say: say) { return }

        // El agente: lo que el código no entiende con certeza (charla, órdenes inusuales, «abre youtube»…) lo razona Claude con tu
        // contexto. Si Claude no está disponible o no contesta algo legible, sigue el camino de antes (modelo local y frases).
        if Self.agentOwns(route, text: q), agentAvailable {
            let isOrder = route != .chat
            let allow: Set<Proposal.Kind> = route == .taskOrder ? [.complete, .update] : [.create]
            let history = chat.filter { !$0.text.isEmpty }
            runAgent(q) { [self] in
                guard jarvis.online, !jarvis.thinking else { say(Interprete.unavailable); return }
                Task {
                    if isOrder { await runOrder(q, numbered: numbered, focus: focus, allow: allow) }
                    else { await runChat(q, history: history) }
                }
            }
            return
        }

        switch route {
        case .control:
            return
        case .ultron(let links, let reply):
            // «Ya lo hago»: abre solo lo de la lista cerrada. No escribe nada en tus tareas, por eso no pide clic.
            let config = RoutineConfig.load()
            var failed = false
            for l in links where !config.open(l) {
                failed = true
                voice.flash("No pude abrir «\(l.rawValue)»: revisa routine.json en openjarvis-local.")
            }
            say(failed ? "No pude abrirlo, señor. Revise la configuración de su rutina en routine.json." : reply)
        case .news(let kind):
            // Novedades de IA o de gym: se leen páginas públicas y se dicen los titulares. No escribe nada tuyo.
            if byVoice { ackByVoice(command: false) }
            Task { await deliverNews(kind, byVoice: byVoice) }
        case .newsAsk:
            awaitingNewsKind = true
            say(News.whichOne)
        case .teachProject(let draft):
            // «Guarda esto como Fingest» es una orden: se guarda y se cuenta. Si solo le cuentas del proyecto, pregunta antes de escribir.
            say(ProjectTalk.explicitSave(q) ? saveProjectNow(draft) : askToSaveProject(draft))
        case .openProject(let project):
            // Con protocolo de inicio: Claude Code → GitHub → servidores → página → informe. Sin él, abre todo de una vez.
            say(project.protocolo == true ? startProtocol(project, goal: q)
                                          : openProject(project, mentionedLocal: ProjectTalk.mentionsLocal(q), goal: q))   // lo que tú le enseñaste
        case .askProject(let name):
            say(ProjectTalk.unknown(name))
        case .runProject(let project):
            say(runProject(project, mentionedLocal: ProjectTalk.mentionsLocal(q)))    // Warp + el comando de cada carpeta; nada de enlaces ni de Claude
        case .tellClaude(let project, let instruction):
            // Lo normal: Claude Code se abre en Warp a la vista (lo ves y le escribes). «En segundo plano»: corre sin abrir nada.
            say(ProjectTalk.wantsBackground(q) ? tellClaude(project, instruction: instruction, byVoice: byVoice)
                                               : tellClaudeVisible(project, instruction: instruction, said: q, byVoice: byVoice))
        case .claudeStatus:
            say(claudeStatus())
        case .claudeStop:
            say(claudeStop())
        case .askProjectName:
            say(ProjectTalk.askName)
        case .showClaude(let project):
            say(showClaude(project))
        case .syncRepos(let project, let only):
            say(syncRepos(project, only: only))
        case .openApp(let name):
            say(offerOpenApp(name))
        case .openWeb(let req):
            say(openWebNow(req))
        case .dropped:
            say(ActionTalk.declined)
        case .createEvent(let draft):
            // Tarjeta con el nombre, el día y la hora (y si se cruza con algo). Se crea SOLO con tu clic en Confirmar.
            Task { @MainActor in
                await calendar.load()                      // para avisar bien si se cruza con algo
                chat.append(ChatMessage(role: .assistant, text: "", proposal: proposeEvent(draft)))
            }
        case .askEvent(let ask):
            // Un mensaje largo (varios días y horas, como una lista de exámenes) no lo entienden las reglas locales: se lo lee Claude.
            // Solo INTERPRETA (sin herramientas, solo ve este texto) y devuelve tarjetas; cada evento se crea SOLO con tu clic.
            if Interprete.worthAsking(q) {
                say("Un momento, señor, lo leo con Claude…")
                Task { @MainActor in
                    let reply = await InterpreteClaude.ask(Interprete.eventsPrompt(text: q, now: now))
                    guard let reply else { say(Interprete.unavailable); return }
                    let drafts = Interprete.parseEvents(reply, now: now)
                    guard !drafts.isEmpty else { say(Interprete.couldNotRead); return }
                    await calendar.load()                      // para avisar bien si algo se cruza
                    say(Interprete.summary(drafts.count))
                    for d in drafts { chat.append(ChatMessage(role: .assistant, text: "", proposal: proposeEvent(d))) }
                }
            } else {
                say(ask)
            }
        case .removeEvent(let request):
            // «Mañana no voy al gym»: tarjeta «Quitar solo ese día». Se quita SOLO con tu clic, y solo ese día (los demás no se tocan).
            Task { @MainActor in
                let r = await removalReply(request)
                if let card = r.card { chat.append(ChatMessage(role: .assistant, text: "", proposal: card)) }
                else if let text = r.text { say(text) }
            }
        case .runCommand(let req):
            say(offerCommand(req))
        case .projectsInfo(let text):
            say(text)
        case .gluedPaths:
            say("Señor, las rutas llegaron pegadas en una sola línea y no puedo separarlas. Mándemelas una por línea, o una por mensaje, por ejemplo: «mi front está en /Users/…».")
        case .cantDo:
            say(Router.cantDoMessage)
        case .smallTalk:
            say(SmallTalk.answer(q, now: now, tasks: tasks.tasks) ?? Router.cantDoMessage)
        case .askToNote(let rest):
            say(rest.isEmpty ? "¿Quiere que lo anote como tarea, señor?" : "¿Lo anoto como tarea, señor? Dígame «anota \(rest)».")
        case .createTask(let hasTitle) where !hasTitle:
            say("¿Cómo se llama la tarea, señor? Dígame qué y a qué hora, por ejemplo: «anota reunión mañana a las 9».")
        case .createTask, .taskOrder, .chat:
            // Una sola palabra que es una app instalada («WhatsApp») se abre; antes el modelo contestaba «no puedo ejecutar aplicaciones».
            if route == .chat, let opened = bareAppReply(q) { say(opened); return }
            guard jarvis.online, !jarvis.thinking else {
                say(jarvis.online ? "Un momento, señor, todavía estoy pensando." : "Mi cerebro está apagado, señor. Espere a que despierte.")
                return
            }
            let isOrder = route != .chat
            // Por voz, contesta al instante con una frase guardada mientras el modelo piensa (~2,5 s).
            if byVoice { ackByVoice(command: isOrder) }
            let history = chat.filter { !$0.text.isEmpty }
            let allow: Set<Proposal.Kind> = route == .taskOrder ? [.complete, .update] : [.create]
            Task {
                let started = Date()
                if isOrder { await runOrder(q, numbered: numbered, focus: focus, allow: allow) }
                else { await runChat(q, history: history) }
                Perf.log("respuesta-completa", started, "ruta=\(isOrder ? "orden" : "charla")")
            }
        }
    }

    /// Orden sobre tareas: el modelo solo traduce la frase a una propuesta, y nada se escribe hasta que confirmes la tarjeta.
    func runOrder(_ q: String, numbered: [TaskItem], focus: (number: Int, title: String)?, allow: Set<Proposal.Kind>) async {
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
                                          relativeDue: Intent.relativeDue(q, now: Date()), userText: q, allow: allow) {
            case .proposal(let p):
                chat.append(ChatMessage(role: .assistant, text: "", proposal: p))
            case .text(let t):
                chat.append(ChatMessage(role: .assistant, text: Self.humanized(t)))
            }
        } catch {
            chat.append(ChatMessage(role: .assistant, text: "No pude responder: \(error.localizedDescription)"))
        }
    }

    func runChat(_ q: String, history: [ChatMessage]) async {
        let now = Clock.now
        let slots = calendar.access == .granted ? FreeSlots.compute(events: calendar.events, day: now, now: now) : []
        // Tus tareas solo se le cuentan al modelo si la frase habla de tu día; si no, no las vuelca sin que se lo pidas.
        let system = ChatPrompt.system(useTasks: useData && Router.needsDayContext(q), tasks: tasks.tasks, events: calendar.events,
                                       calendarGranted: calendar.access == .granted, now: now, slots: slots)
        do {
            let reply = try await jarvis.chat(q, history: history, system: system)
            if Intent.claimsAction(reply) {
                // En charla libre no se escribe nada: no dejamos pasar un «ya lo hice» falso.
                chat.append(ChatMessage(role: .assistant, text: "No hice nada con eso, señor, y no quiero que lo dé por hecho. Dígame la orden otra vez: un evento («crea un evento mañana de 9 a 10 que se llame aeropuerto»), una tarea («anota…»), un comando («ejecuta el comando…»), «haz git pull» o «abre Spotify»."))
            } else {
                chat.append(ChatMessage(role: .assistant, text: Self.humanized(reply)))
            }
        } catch {
            chat.append(ChatMessage(role: .assistant, text: "No pude responder: \(error.localizedDescription)"))
        }
    }
}
