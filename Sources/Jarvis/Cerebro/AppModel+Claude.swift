import Foundation
import JarvisCore

/// Jarvis como jefe de Claude Code: «dile a Claude que haga un testeo del módulo CDT» → Claude lo hace en tu proyecto, en
/// segundo plano; cuando termina, Jarvis te cuenta (chat y, si estás hablando con él, voz) y tú le dices «sí, haz eso» o lo
/// que quieras: Jarvis se lo pasa a la MISMA conversación de Claude. Ver `ClaudeRunner` y `ClaudeCode` para la seguridad.
extension AppModel {
    /// Cuánto tiempo, después de que Claude te cuenta algo, tu siguiente frase se le pasa a Claude.
    private static let replyWindow: TimeInterval = 30 * 60

    /// El proyecto del encargo: el que nombraste, o el último que abriste, o el único que hay.
    private func claudeProject(_ named: Proyecto?) -> Proyecto? {
        guard let book = ProjectsFile.load() else { return nil }
        let last = UserDefaults.standard.string(forKey: Self.lastProjectKey)
        return named
            ?? book.proyectos.first { $0.nombre == last }
            ?? (book.proyectos.count == 1 ? book.proyectos.first : nil)
    }

    /// Le encarga algo a Claude (`reply` = es tu respuesta a lo que Claude contó) y devuelve lo que Jarvis dice ahora.
    /// `force` = ya autorizaste seguir aunque haya cambios sin guardar.
    func tellClaude(_ named: Proyecto?, instruction: String, reply: Bool = false, byVoice: Bool = false, force: Bool = false) -> String {
        guard ProjectsFile.load() != nil else { return Self.unreadable }
        guard let project = claudeProject(named) else {
            return "¿En qué proyecto, señor? Dígame, por ejemplo: «dile a Claude en Fingest que \(instruction.prefix(40))…»."
        }
        let runner = ClaudeRunner.shared
        guard let clean = ProjectTalk.cleanPrompt(instruction) else { return "No entendí qué le digo a Claude, señor." }
        // Si Claude ya está trabajando, el encargo NO se pierde: queda en fila y se le pasa en cuanto termine.
        if runner.isRunning(project.nombre) {
            claudeQueue[project.nombre, default: []].append(clean)
            return "Claude sigue trabajando en «\(project.nombre)», señor (lleva \(runner.minutes(project.nombre)) min). Anoté su encargo y se lo paso en cuanto termine; hay \(claudeQueue[project.nombre]!.count) en espera."
        }
        // Un encargo NUEVO sobre un proyecto con cambios sin guardar: Claude podría pisarlos. Se pregunta UNA vez; con tu sí sigue solo.
        // Las respuestas dentro de una conversación ya abierta pasan directo: esos cambios son los que Claude acaba de hacer.
        if !reply, !force, let folders = ProjectLauncher.claudeFolders(of: project) {
            let dirty = ClaudeRunner.dirtyFolders([folders.work] + folders.extra)
            if !dirty.isEmpty {
                return ask(.claudeDirty(project: project.nombre, instruction: instruction), question: ActionTalk.askClaudeDirty(project: project.nombre, folders: dirty))
            }
        }
        let prompt = reply ? ClaudeCode.replyPrompt(clean) : ClaudeCode.firstPrompt(project: project.nombre, request: clean)
        return startClaude(project, prompt: prompt, shown: clean, grants: [], byVoice: byVoice)
    }

    /// «Dile a Claude que…» (lo normal): abre Claude Code en una pestaña de Warp YA con tu encargo, a la vista. Tú lo ves trabajar y le escribes
    /// ahí mismo cuando quieras; los permisos los das tú en esa pestaña. Dice en qué carpeta(s) lo abrió. Con «en segundo plano» corre sin
    /// abrir nada (ver `tellClaude`). Si no hay Warp, cae al modo en segundo plano.
    func tellClaudeVisible(_ named: Proyecto?, instruction: String, said: String, byVoice: Bool) -> String {
        guard ProjectsFile.load() != nil else { return Self.unreadable }
        guard let project = claudeProject(named) else {
            return "¿En qué proyecto, señor? Dígame, por ejemplo: «dile a Claude en Fingest que \(instruction.prefix(40))…»."
        }
        guard let clean = ProjectTalk.cleanPrompt(instruction) else { return "No entendí qué le digo a Claude, señor." }
        // ¿En qué carpeta(s)? La que nombraste («el front», «softure_fingest»), «los dos»/«ambos», o donde Claude ya trabaja en el proyecto.
        func existing(_ ts: [Terminal]) -> [Terminal] {
            var seen = Set<String>()
            return ts.filter { t in
                guard case .folder = ProjectLauncher.inspect(t.carpeta) else { return false }
                return seen.insert(t.carpeta).inserted
            }
        }
        var targets = existing(ProjectTalk.mentionedTerminals(said, in: project))
        if targets.isEmpty, ProjectTalk.mentionsBoth(said) { targets = existing(project.terminales) }
        if targets.isEmpty, let t = ProjectLauncher.claudeTerminal(of: project) { targets = [t] }
        let commands: [(Terminal, String)] = targets.compactMap { t in
            ClaudeCode.interactiveCommand(project: project.nombre, request: clean).map { (t, $0) }
        }
        guard !commands.isEmpty else { return tellClaude(named, instruction: instruction, byVoice: byVoice) }
        UserDefaults.standard.set(project.nombre, forKey: Self.lastProjectKey)

        // Primera pestaña ya; las demás espaciadas (Warp abre una por vez).
        var firstOK = false
        for (i, item) in commands.enumerated() where i == 0 {
            let tab = "jarvis_claude_\(ClaudeLog.slug(project.nombre))_\(ClaudeLog.slug((item.0.carpeta as NSString).lastPathComponent))"
            firstOK = ProjectLauncher.openAdHocTerminal(command: item.1, folder: item.0.carpeta, name: tab, maxLength: ClaudeCode.maxInteractiveCommand)
        }
        guard firstOK else {
            return "No pude abrir Warp, señor; lo hago en segundo plano. " + tellClaude(named, instruction: instruction, byVoice: byVoice)
        }
        if commands.count > 1 {
            let rest = Array(commands.dropFirst())
            Task { @MainActor in
                for item in rest {
                    try? await Task.sleep(nanoseconds: 1_200_000_000)
                    let tab = "jarvis_claude_\(ClaudeLog.slug(project.nombre))_\(ClaudeLog.slug((item.0.carpeta as NSString).lastPathComponent))"
                    _ = ProjectLauncher.openAdHocTerminal(command: item.1, folder: item.0.carpeta, name: tab, maxLength: ClaudeCode.maxInteractiveCommand)
                }
            }
        }
        let where_ = commands.map { (ProjectProtocol.role(of: $0.0) + " (\(($0.0.carpeta as NSString).lastPathComponent))") }.joined(separator: " y ")
        return "Listo, señor. Abrí Claude Code en Warp en \(where_) con su encargo: «\(String(clean.prefix(120)))». Ahí lo ve trabajar y puede escribirle directamente; los permisos se los da usted en esa pestaña. Si prefiere que lo haga sin abrir nada, dígame «… en segundo plano»."
    }

    /// Arranca a Claude (con los comandos que autorizaste, si los hay) y cuenta cómo salió el arranque.
    private func startClaude(_ project: Proyecto, prompt: String, shown: String, grants: [String], byVoice: Bool) -> String {
        let runner = ClaudeRunner.shared
        runner.awaitingReply = nil
        beginClaudeLive(project.nombre, shown: shown, prompt: prompt)
        let name = project.nombre
        let started = runner.start(project: project, prompt: prompt, grants: grants, onEvent: { [weak self] event in
            self?.claudeEvent(name, event)
        }, done: { [weak self] result, stopped in
            self?.claudeFinished(name, result, stopped: stopped, byVoice: byVoice)
        })
        if started != .started { endClaudeLive(name, remove: true) }
        switch started {
        case .started:
            UserDefaults.standard.set(project.nombre, forKey: Self.lastProjectKey)
            return "Enseguida, señor. Claude ya está trabajando en «\(project.nombre)»; puede tardar unos minutos. Le cuento cuando termine, o pregúnteme «¿cómo va Claude?»."
        case .alreadyRunning:
            return "Claude sigue trabajando en «\(project.nombre)», señor."
        case .notInstalled:
            return "No encuentro Claude Code instalado en este Mac, señor."
        case .noFolder:
            return "El proyecto «\(project.nombre)» no tiene una carpeta que exista, señor. Enséñemela, por ejemplo: «mi front está en /Users/…»."
        case .failed:
            return "No pude arrancar a Claude, señor. Inténtelo de nuevo."
        }
    }

    /// Autorizaste los comandos que a Claude se le negaron: sigue en la MISMA conversación con ESOS comandos exactos (y ningún otro).
    func authorizeClaude(_ name: String, commands: [String]) -> String {
        guard let project = ProjectsFile.load()?.proyectos.first(where: { $0.nombre == name }) else { return "No encuentro el proyecto «\(name)», señor." }
        if ClaudeRunner.shared.isRunning(name) { return "Claude sigue trabajando en «\(name)», señor." }
        return "Autorizado, señor. " + startClaude(project, prompt: ClaudeCode.grantPrompt(commands), shown: "Autorizo estos comandos: \(commands.joined(separator: "; "))", grants: commands, byVoice: voice.active)
    }

    /// Claude terminó: se cuenta en el chat y, si estás hablando con Jarvis, por voz. Queda esperando tu respuesta.
    private func claudeFinished(_ project: String, _ result: ClaudeCode.Result?, stopped: Bool, byVoice: Bool) {
        endClaudeLive(project)
        if stopped { ClaudeLog.append("━━━━ DETENIDO POR USTED ━━━━", project: project); return }          // ya se dijo «lo detuve»
        guard let result else {
            ClaudeLog.append("━━━━ CLAUDE SE CORTÓ (sin respuesta) ━━━━", project: project)
            chat.append(ChatMessage(role: .assistant, text: "Claude no respondió en «\(project)», señor: se cortó o tardó demasiado."))
            return
        }
        chat.append(ChatMessage(role: .assistant, text: ClaudeCode.chatText(project: project, result)))
        let needsOK = !ClaudeCode.grantable(result).ok.isEmpty
        Notifier.shared.notifyNow(
            title: needsOK ? "Claude necesita su permiso en «\(project)»" : result.failed ? "Claude no pudo terminar en «\(project)»" : "Claude terminó en «\(project)»",
            body: needsOK ? "Hay un comando esperando su sí en el chat de Jarvis." : "Mire el chat de Jarvis para ver qué hizo.")
        // Comandos que a Claude se le negaron y que SÍ se pueden autorizar: se muestran exactos y con tu sí sigue solo.
        let grant = ClaudeCode.grantable(result).ok
        if !grant.isEmpty {
            chat.append(ChatMessage(role: .assistant, text: ask(.claudeGrant(project: project, commands: grant), question: ActionTalk.askClaudeGrant(project: project, commands: grant))))
        } else if let note = ClaudeCode.deniedNote(result) { chat.append(ChatMessage(role: .assistant, text: note)) }
        ClaudeRunner.shared.lastDenied = !result.denied.isEmpty
        if !result.failed {
            ClaudeRunner.shared.awaitingReply = project
            ClaudeRunner.shared.awaitingSince = Date()
        }
        if byVoice || voice.active {
            voice.replyByVoice = false
            voice.say([.text(grant.isEmpty ? ClaudeCode.spoken(project: project, result)
                                           : "Señor, Claude necesita su autorización para correr: \(grant.joined(separator: ", ")). ¿Se la doy?")])
        }
        // Un encargo que llegó mientras trabajaba: se sigue con él sin que tenga que repetirlo (salvo que espere tu autorización).
        if grant.isEmpty, !result.failed, var queue = claudeQueue[project], !queue.isEmpty {
            let next = queue.removeFirst()
            claudeQueue[project] = queue.isEmpty ? nil : queue
            chat.append(ChatMessage(role: .assistant, text: "Sigo con su siguiente encargo para Claude, señor."))
            chat.append(ChatMessage(role: .assistant, text: tellClaude(ProjectsFile.load()?.proyectos.first { $0.nombre == project }, instruction: next, reply: true, byVoice: byVoice)))
        }
    }

    /// Tu frase después de que Claude contó algo: «sí», «no», o lo que quieras decirle. `true` si la tomó.
    /// Solo se lo pasa a Claude si es una respuesta suya (un «sí/no» o una frase de conversación): una orden de Jarvis
    /// («qué tengo hoy», «abre moodle») sigue su camino normal.
    func handleClaudeReply(_ q: String, route: Router.Route, byVoice: Bool, say: (String) -> Void) -> Bool {
        let runner = ClaudeRunner.shared
        guard let name = runner.awaitingReply, let since = runner.awaitingSince else { return false }
        guard Date().timeIntervalSince(since) < Self.replyWindow else {
            runner.awaitingReply = nil
            return false
        }
        let project = ProjectsFile.load()?.proyectos.first { $0.nombre == name }
        // «Sí, autorizo» sin nada pendiente: los comandos que Claude necesita los pregunta Jarvis (uno por uno, exactos).
        if runner.lastDenied && ProjectTalk.grantsPermission(q) {
            say("No tengo nada pendiente por autorizar, señor. Si Claude necesita un comando fuera de su lista, se lo pregunto yo con el comando exacto.")
            return true
        }
        switch yesNoAnswer(q) {
        case .no?:
            runner.awaitingReply = nil
            say("Entendido, señor. No le digo nada a Claude.")
            return true
        case .yes?:
            say(tellClaude(project, instruction: "Sí, adelante con lo que propones.", reply: true, byVoice: byVoice))
            return true
        case nil:
            break
        }
        switch route {
        case .chat:
            say(tellClaude(project, instruction: q, reply: true, byVoice: byVoice))
            return true
        default:
            return false
        }
    }

    // MARK: Claude en vivo (chat + pestaña de Warp)

    /// Cuando Claude arranca: en el chat aparece qué le dijo Jarvis y, debajo, sus pasos en vivo; en el registro queda TODO (el mensaje
    /// completo y cada respuesta), y se abre una pestaña de Warp que lo muestra. Solo se escribe: nunca se lee en voz alta.
    func beginClaudeLive(_ project: String, shown: String, prompt: String) {
        ClaudeLog.append(ClaudeCode.logHeader(project: project, prompt: prompt), project: project)
        _ = ClaudeLog.openLive(project: project)
        let msg = ChatMessage(role: .assistant, text: ClaudeCode.liveText(project: project, said: shown, lines: [], finished: false), silent: true)
        chat.append(msg)
        claudeLive[project] = (msg.id, shown, [])
    }

    /// «Muéstrame lo que hace Claude»: abre la pestaña de Warp con la conversación en vivo.
    func showClaude(_ named: Proyecto?) -> String {
        let runner = ClaudeRunner.shared
        guard let book = ProjectsFile.load() else { return Self.unreadable }
        let last = UserDefaults.standard.string(forKey: Self.lastProjectKey)
        let name = named?.nombre ?? runner.runningNames.first ?? runner.awaitingReply ?? last ?? (book.proyectos.count == 1 ? book.proyectos[0].nombre : nil)
        guard let name else { return "¿De qué proyecto, señor? Dígame, por ejemplo: «muéstrame lo que hace Claude en Fingest»." }
        guard ClaudeLog.openLive(project: name, force: true) else { return "No pude abrir Warp, señor. Revise que esté instalado." }
        return "Listo, señor. Abrí en Warp lo que Claude hace en «\(name)»: ahí ve en vivo cada cosa que Jarvis le dice y cada respuesta suya. Para intervenir, dígame «para a Claude» o «dile a Claude que…»."
    }

    /// Un paso de Claude: va al registro completo y al mensaje en vivo del chat.
    func claudeEvent(_ project: String, _ event: ClaudeCode.StreamEvent) {
        if let line = ClaudeCode.logLine(event) { ClaudeLog.append(line, project: project) }
        guard var live = claudeLive[project], let line = ClaudeCode.liveLine(event) else { return }
        live.lines.append(line)
        claudeLive[project] = live
        if let i = chat.firstIndex(where: { $0.id == live.id }) {
            chat[i].text = ClaudeCode.liveText(project: project, said: live.said, lines: live.lines, finished: false)
        }
    }

    /// Claude terminó (o no arrancó): el mensaje en vivo queda como registro de lo que hizo.
    func endClaudeLive(_ project: String, remove: Bool = false) {
        guard let live = claudeLive.removeValue(forKey: project) else { return }
        guard let i = chat.firstIndex(where: { $0.id == live.id }) else { return }
        if remove { chat.remove(at: i); return }
        chat[i].text = ClaudeCode.liveText(project: project, said: live.said, lines: live.lines, finished: true)
    }

    /// «¿Cómo va el proyecto?» mientras Claude trabaja: se contesta con el estado real, no con una improvisación del modelo.
    func claudeProgressAsked(_ q: String, route: Router.Route) -> Bool {
        guard case .chat = route, !ClaudeRunner.shared.runningNames.isEmpty else { return false }
        return ProjectTalk.asksProgress(q)
    }

    func claudeStatus() -> String {
        let runner = ClaudeRunner.shared
        if let name = runner.runningNames.first {
            return "Claude sigue trabajando en «\(name)», señor; lleva \(runner.minutes(name)) min."
        }
        if let name = runner.awaitingReply {
            return "Claude ya terminó en «\(name)», señor, y espera lo que usted quiera decirle."
        }
        return "Claude no está trabajando en nada ahora, señor."
    }

    func claudeStop() -> String {
        let stopped = ClaudeRunner.shared.stopAll()
        ClaudeRunner.shared.awaitingReply = nil
        return stopped.isEmpty ? "Claude no está trabajando en nada, señor."
            : "Listo, señor. Detuve a Claude en «\(stopped.joined(separator: "», «"))». Si ya había cambiado archivos, esos cambios quedan."
    }
}
