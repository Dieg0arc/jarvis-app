import Foundation
import JarvisCore

/// Proyectos que Jarvis aprende hablando: «tengo un proyecto que se llama Fingest, mi front está en /Users/…, mi back en
/// /Users/…, el local es http://localhost:5173» → «¿lo guardo?» → «sí». Después «voy a trabajar en Fingest» abre sus
/// enlaces, una pestaña de Warp por terminal (Claude Code en el front, los servidores), sus archivos y, cuando el servidor
/// responde, la dirección local. Nada de lo que digas se convierte en un comando: ver `ProjectLauncher`.
extension AppModel {
    static let unreadable =
        "No puedo leer proyectos.json, señor, y no quiero sobrescribirlo. Revíselo en openjarvis-local y vuelva a intentarlo."

    /// Entendió que le enseñas un proyecto: pregunta antes de guardar (la respuesta «sí/no» la toma `sendMessage`).
    func askToSaveProject(_ draft: ProjectDraft) -> String {
        guard let book = ProjectsFile.load() else { return Self.unreadable }
        guard ProjectBook.isValidName(draft.name) else { return "No entendí el nombre del proyecto, señor." }
        if book.additions(for: draft).isEmpty { return ProjectTalk.nothingNew(draft) }
        pendingProject = draft
        return ProjectTalk.confirmQuestion(draft, book: book)
    }

    /// Lo pediste explícito («guarda esto como…»): se guarda ya, sin volver a preguntar, y se cuenta qué quedó.
    func saveProjectNow(_ draft: ProjectDraft) -> String {
        guard let book = ProjectsFile.load() else { return Self.unreadable }
        guard ProjectBook.isValidName(draft.name) else { return "No entendí el nombre del proyecto, señor." }
        if book.additions(for: draft).isEmpty { return ProjectTalk.nothingNew(draft) }
        let missing = draft.notFound.isEmpty ? "" : " No encontré: \(draft.notFound.joined(separator: "; "))."
        return saveProject(draft) + missing
    }

    /// Dijiste «sí»: se guarda (o se suma lo nuevo). Nunca borra ni reemplaza lo que ya había.
    func saveProject(_ draft: ProjectDraft) -> String {
        guard var book = ProjectsFile.load() else { return Self.unreadable }
        let result = book.learn(draft)
        switch result {
        case .created, .updated:
            guard ProjectsFile.save(book) else { return "No pude guardar el proyecto, señor." }
        case .unchanged, .full:
            break
        }
        return ProjectTalk.saved(draft, result: result)
    }

    static let lastProjectKey = "lastProject"

    /// «Voy a trabajar en Fingest»: abre todo lo del proyecto y cuenta qué abrió.
    func openProject(_ project: Proyecto, mentionedLocal: Bool = false, goal: String = "") -> String {
        UserDefaults.standard.set(project.nombre, forKey: Self.lastProjectKey)
        let config = RoutineConfig.load()
        let links = config.openLinks(project.enlaces)
        // Si pides lo mismo dos veces seguidas no se duplican las terminales (dos servidores en el mismo puerto se estorban).
        let alreadyOpen = !ProjectLauncher.simulated && ProjectLauncher.terminalsOpenedRecently(project.nombre)
        let terminals = alreadyOpen ? 0 : ProjectLauncher.openTerminals(of: project)
        if terminals > 0 { ProjectLauncher.markTerminalsOpened(project.nombre) }
        let files = ProjectLauncher.openFiles(project.archivos)
        if (!alreadyOpen && terminals < project.terminales.count) || files < project.archivos.count || links < project.enlaces.count {
            voice.flash("No pude abrir todo lo de «\(project.nombre)»: revise que las carpetas existan y que Warp esté instalado.")
        }

        var waiting: String?
        var guessedNote = ""
        let startsServer = (terminals > 0 || alreadyOpen) && project.terminales.contains { $0.comandos.contains { $0 != "claude" } }
        if let (local, guessed) = localAddress(project, startsServer: startsServer) {
            if guessed { guessedNote = " " + ProjectTalk.localGuessed(local) }
            // Si hay un servidor que arrancar, se espera a que responda para abrir la página; si no, se abre ya.
            if startsServer && !ProjectLauncher.simulated {
                waiting = local
                Task { @MainActor [weak self] in
                    let up = await ProjectLauncher.waitForServer(local)
                    if up { _ = config.openLocal(local) }
                    self?.chat.append(ChatMessage(role: .assistant, text: ProjectTalk.serverReady(local, ok: up)))
                }
            } else {
                _ = config.openLocal(local)
            }
        }
        var reply = ProjectTalk.opened(project, links: links, terminals: terminals, files: files, waitingLocal: waiting) + guessedNote
        if alreadyOpen { reply += " " + ProjectTalk.terminalsAlreadyOpen }
        if mentionedLocal, project.local == nil, guessedNote.isEmpty { reply += " " + ProjectTalk.localMissing(project) }

        // Como un mayordomo: ya abrió lo del trabajo, ahora pregunta (una a la vez) por la playlist, la agenda y las tareas de hoy.
        // En clase NO pregunta (la clase se avisa por chat y no se ofrece música).
        let inClass = liveLife?.currentClass(now: Clock.now) != nil
        let chain = FollowUp.isStart(goal) ? FollowUp.chain(after: goal) : []     // solo si dijiste «empecemos / voy a trabajar en…»
        if links + terminals + files > 0, !inClass, let first = chain.first {
            followUps = chain
            reply += " " + first.question
        } else {
            followUps = []
        }
        return reply
    }

    /// «Corre / despliega el proyecto»: abre Warp con una pestaña por carpeta y escribe el comando que cada una necesita hoy
    /// (`npm run dev`, `pnpm dev`, `npm start`…). Sin Claude y sin abrir enlaces ni archivos. Nunca publica nada: es local.
    func runProject(_ named: Proyecto?, mentionedLocal: Bool = false) -> String {
        guard let book = ProjectsFile.load() else { return Self.unreadable }
        let last = UserDefaults.standard.string(forKey: Self.lastProjectKey)
        guard let project = named ?? book.proyectos.first(where: { $0.nombre == last }) ?? (book.proyectos.count == 1 ? book.proyectos.first : nil) else {
            return ProjectTalk.noProjectToRun(known: book.proyectos.map(\.nombre))
        }
        UserDefaults.standard.set(project.nombre, forKey: Self.lastProjectKey)
        let servers = ProjectLauncher.serverTerminals(of: project)
        guard !servers.isEmpty else { return ProjectTalk.running(project, started: [], waitingLocal: nil) }
        let alreadyOpen = !ProjectLauncher.simulated && ProjectLauncher.terminalsOpenedRecently(project.nombre)
        let opened = alreadyOpen ? servers.count : ProjectLauncher.openTerminals(of: Proyecto(nombre: project.nombre, terminales: servers))
        if !alreadyOpen && opened > 0 { ProjectLauncher.markTerminalsOpened(project.nombre) }
        guard opened > 0 else { return "No pude abrir Warp, señor. Revise que esté instalado y que las carpetas de «\(project.nombre)» existan." }
        if opened < servers.count { voice.flash("Solo pude abrir \(opened) de \(servers.count) terminales de «\(project.nombre)».") }

        var waiting: String?
        var guessedNote = ""
        if let (local, guessed) = localAddress(project, startsServer: true) {
            if guessed { guessedNote = " " + ProjectTalk.localGuessed(local) }
            let config = RoutineConfig.load()
            if ProjectLauncher.simulated {
                _ = config.openLocal(local)
            } else {
                waiting = local
                Task { @MainActor [weak self] in
                    let up = await ProjectLauncher.waitForServer(local)
                    if up { _ = config.openLocal(local) }
                    self?.chat.append(ChatMessage(role: .assistant, text: ProjectTalk.serverReady(local, ok: up)))
                }
            }
        }
        var reply = ProjectTalk.running(project, started: servers.prefix(opened).map { ($0.nombre, $0.comandos[0]) }, waitingLocal: waiting) + guessedNote
        if alreadyOpen { reply += " " + ProjectTalk.terminalsAlreadyOpen }
        if mentionedLocal, project.local == nil, guessedNote.isEmpty { reply += " " + ProjectTalk.localMissing(project) }
        return reply
    }

    /// La página local del proyecto: la guardada o, si no hay, la que se deduce de su servidor (Vite → 5173…).
    /// Solo se deduce si hay un servidor que arrancar; lo deducido NO se guarda: se pregunta antes (`teachProject`).
    func localAddress(_ project: Proyecto, startsServer: Bool) -> (url: String, guessed: Bool)? {
        if let l = project.local, ProjectBook.isValidLocal(l) { return (l, false) }
        guard startsServer, let g = ProjectLauncher.guessLocal(for: project), ProjectBook.isValidLocal(g) else { return nil }
        return (g, true)
    }

    /// «Sí», «no», «sí, ponla», «no gracias»: una respuesta es corta. Así una orden nueva («vamos a trabajar en Fingest»)
    /// no se confunde con un «sí» solo porque trae la palabra «vamos».
    func yesNoAnswer(_ q: String) -> MorningRoutine.YesNo? {
        ProjectTalk.isPlainAnswer(q) ? MorningRoutine.yesNo(q) : nil
    }

    /// Respuesta a «¿quiere su playlist?» → «¿su agenda?» → «¿sus tareas de hoy?». `true` si la tomó. Otra cosa que no sea
    /// sí o no: la pregunta se olvida y la frase sigue su camino normal.
    func handleProjectFollowUp(_ q: String, byVoice: Bool, say: (String) -> Void) -> Bool {
        guard let step = followUps.first else { return false }
        guard let answer = yesNoAnswer(q) else { followUps = []; return false }
        followUps.removeFirst()
        let now = Clock.now
        var reply: String
        switch (step, answer) {
        case (.playlist, .yes):
            reply = RoutineConfig.load().open(.playlist) ? ProjectTalk.playlistOn : ProjectTalk.playlistFailed
        case (.agenda, .yes):
            reply = DayBrief.spokenAgenda(now: now, events: calendar.events, calendar: calendar.access, slots: freeSlots(now))
        case (.tasks, .yes):
            let pending = tasks.tasks.filter { !$0.done }
            let slots = freeSlots(now)
            reply = DayBrief.spokenTasks(now: now, tasks: pending, suggestion: DayBrief.suggestion(now: now, tasks: pending, slots: slots))
        case (_, .no):
            reply = followUps.isEmpty ? "Entendido, señor. A la orden." : "Listo, señor."
        }
        if let next = followUps.first { reply += " " + next.question }
        say(reply)
        return true
    }
}
