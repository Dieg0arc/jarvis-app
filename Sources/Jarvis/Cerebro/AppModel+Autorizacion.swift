import Foundation
import JarvisCore

/// Lo que espera tu «sí» o «no» (con la hora, para que venza).
struct PendingAuthorization {
    let action: PendingAction
    let at: Date
}

/// Abrir apps y dar comandos, siempre con tu autorización. Jarvis te muestra exactamente qué va a hacer y espera tu «sí» (dicho o
/// escrito). Sin tu «sí» no pasa nada; con tu «sí» lo hace y sigue solo, sin pausas ni más preguntas. Si dices otra cosa, la
/// pregunta se olvida y esa frase es tu nueva orden. Una autorización vence a los 5 minutos.
extension AppModel {
    private static let authLifetime: TimeInterval = 5 * 60

    /// Deja la acción esperando tu sí y devuelve lo que Jarvis pregunta.
    func ask(_ action: PendingAction, question: String) -> String {
        pendingAuth = PendingAuthorization(action: action, at: Date())
        return question
    }

    // MARK: Entender la orden

    /// «Abre WhatsApp»: abrir una app se hace directo, sin preguntar (Diego, 19-nov-2026). Los comandos SÍ siguen pidiendo tu sí.
    func offerOpenApp(_ name: String) -> String {
        guard let app = AppFinder.find(name) else { return ActionTalk.appNotFound(name) }
        return openAppNow(name: app.name, path: app.path)
    }

    /// Una sola palabra que es el nombre exacto de una app instalada («WhatsApp», «Slack») la abre: antes pasaba al modelo, que
    /// contestaba «no puedo ejecutar aplicaciones». nil si no parece un nombre de app.
    func bareAppReply(_ q: String) -> String? {
        let words = q.split(separator: " ")
        guard (1...3).contains(words.count), !q.contains("?"), !Intent.isQuestion(q) else { return nil }
        guard let app = AppFinder.find(q, strict: true) else { return nil }
        return openAppNow(name: app.name, path: app.path)
    }

    private func openAppNow(name: String, path: String) -> String {
        if ProjectLauncher.simulated {
            RoutineConfig.abiertoEnPruebas.append("app:\(name)")
            return ActionTalk.openedApp(name)
        }
        return ProjectLauncher.run("/usr/bin/open", ["-a", path]) ? ActionTalk.openedApp(name) : ActionTalk.couldNotOpenApp(name)
    }

    /// «Abre Gmail»: una página https en el navegador de routine.json (Brave), directo y sin preguntar.
    func openWebNow(_ req: WebRequest) -> String {
        RoutineConfig.load().openLinks([req.url]) == 1 ? WebTalk.opened(req.label) : WebTalk.couldNotOpen(req.label)
    }

    func offerCommand(_ req: CommandRequest) -> String {
        if let why = ActionTalk.refusal(for: req.command) { return why }
        let last = UserDefaults.standard.string(forKey: Self.lastProjectKey)
        let book = ProjectsFile.load()
        let project = req.project ?? book?.proyectos.first { $0.nombre == last }
        var folder = ProjectLauncher.home
        if let p = project, let work = ProjectLauncher.claudeTerminal(of: p)?.carpeta { folder = work }
        let inWarp = req.inWarp && FileManager.default.fileExists(atPath: "/Applications/Warp.app") || ProjectLauncher.simulated && req.inWarp
        return ask(.runCommand(command: req.command, folder: folder, inWarp: inWarp),
                   question: ActionTalk.askRun(req.command, folder: folder, inWarp: inWarp))
    }

    // MARK: Tu respuesta

    /// Tu respuesta a lo que esperaba autorización. `true` si la tomó (sí o no); si dices otra cosa, se olvida y sigue tu frase.
    func handleAuthorization(_ q: String, say: @escaping (String) -> Void) -> Bool {
        guard let pending = pendingAuth else { return false }
        guard Date().timeIntervalSince(pending.at) < Self.authLifetime else {
            pendingAuth = nil
            if ActionTalk.answer(q) != nil { say(ActionTalk.expired); return true }
            return false
        }
        guard let answer = ActionTalk.answer(q) else {
            pendingAuth = nil
            return false
        }
        pendingAuth = nil
        guard answer == .yes else {
            say(ActionTalk.declined)
            return true
        }
        perform(pending.action, say: say)
        return true
    }

    /// Hace lo autorizado y sigue solo.
    private func perform(_ action: PendingAction, say: @escaping (String) -> Void) {
        switch action {
        case .openApp(let name, let path):
            say(openAppNow(name: name, path: path))

        case .runCommand(let command, let folder, let inWarp):
            if inWarp {
                say(ProjectLauncher.openAdHocTerminal(command: command, folder: folder) ? ActionTalk.warpOpened(command) : ActionTalk.warpFailed)
                return
            }
            say("Enseguida, señor. Ejecuto: \(command)")
            if ProjectLauncher.simulated && ProcessInfo.processInfo.environment["JARVIS_COMANDOS_REALES"] == nil {
                RoutineConfig.abiertoEnPruebas.append("comando:\(command)")
                chat.append(ChatMessage(role: .assistant, text: ActionTalk.commandResult(command, status: 0, output: "(simulado)", timedOut: false)))
                return
            }
            Task { @MainActor [weak self] in
                let r = await CommandRunner.run(command, folder: folder)
                guard let self else { return }
                self.chat.append(ChatMessage(role: .assistant, text: ActionTalk.commandResult(command, status: r.status, output: r.output, timedOut: r.timedOut)))
                if self.voice.active {
                    self.voice.replyByVoice = false
                    self.voice.say([.text(r.timedOut ? "El comando tardó demasiado y lo detuve, señor."
                                          : r.status == 0 ? "Listo, señor. El comando terminó bien." : "El comando terminó con error, señor. Mire el chat.")])
                }
            }

        case .claudeDirty(let project, let instruction):
            say(tellClaude(ProjectsFile.load()?.proyectos.first { $0.nombre == project }, instruction: instruction, force: true))

        case .claudeGrant(let project, let commands):
            say(authorizeClaude(project, commands: commands))
        }
    }
}
