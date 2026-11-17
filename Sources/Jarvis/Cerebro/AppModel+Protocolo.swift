import Foundation
import JarvisCore

/// Lo que espera tu permiso: el protocolo se detuvo porque sincronizar podía pisar tu trabajo.
struct PendingProtocol {
    let project: Proyecto
    let reports: [RepoReport]
}

/// «Vamos a empezar con Fingest» cuando el proyecto tiene protocolo de inicio (ver `ProjectProtocol`).
/// Orden fijo: Claude Code en cada carpeta → GitHub (solo avance rápido seguro; si algo puede perder trabajo, se detiene y pregunta)
/// → servidores → página local (solo cuando el servidor responde) → informe honesto. Todo en segundo plano: el chat sigue libre.
extension AppModel {
    func startProtocol(_ project: Proyecto, goal: String) -> String {
        UserDefaults.standard.set(project.nombre, forKey: Self.lastProjectKey)
        guard !protocolRunning else { return "Ya estoy empezando «\(project.nombre)», señor. Le cuento en cuanto termine." }
        let targets = ProjectProtocol.repoTargets(of: project).filter {
            if case .folder = ProjectLauncher.inspect($0.folder) { return true } else { return false }
        }
        guard !targets.isEmpty else { return openProject(project, goal: goal) }      // sin carpetas no hay nada que sincronizar
        protocolRunning = true

        // 1) Claude Code en cada carpeta (una instancia independiente por carpeta) + enlaces y archivos del proyecto.
        let config = RoutineConfig.load()
        _ = config.openLinks(project.enlaces)
        _ = ProjectLauncher.openFiles(project.archivos)
        let alreadyOpen = !ProjectLauncher.simulated && ProjectLauncher.terminalsOpenedRecently(project.nombre)
        var warnings: [String] = []
        if alreadyOpen {
            warnings.append(ProjectTalk.terminalsAlreadyOpen)
        } else {
            let claudeTabs = project.terminales.filter { $0.comandos.allSatisfy { $0 == "claude" } }
            let opened = ProjectLauncher.openTerminals(of: Proyecto(nombre: project.nombre, terminales: claudeTabs))
            if opened < claudeTabs.count { warnings.append("Solo pude abrir \(opened) de \(claudeTabs.count) terminales de Claude Code: revise que Warp esté instalado.") }
        }

        // 2) GitHub, en segundo plano.
        Task { @MainActor [weak self] in
            guard let self else { return }
            let reports: [RepoReport] = await Task.detached {
                targets.map { t -> RepoReport in
                    let r = GitSync.inspect(folder: t.folder, label: t.label)
                    return ProjectProtocol.decide(r) == .pull ? GitSync.fastForward(r) : r      // lo seguro se integra YA
                }
            }.value
            let blocked = reports.filter { if case .blocked = ProjectProtocol.decide($0) { return true } else { return false } }
            // Un avance rápido ya hecho deja `behind` en 0 y decide() en «al día»; los que fallaron o se detuvieron se cuentan aparte.
            if !blocked.isEmpty || reports.contains(where: \.pullFailed) {
                self.pendingProtocol = PendingProtocol(project: project, reports: reports)
                self.protocolRunning = false
                self.chat.append(ChatMessage(role: .assistant, text: ProjectProtocol.blockedText(project, reports: reports)))
                return
            }
            await self.finishProtocol(project, reports: reports, warnings: warnings)
        }
        return ProjectProtocol.startText(project, repoCount: targets.count)
    }

    /// «Haz git pull en el front y el back» / «sincroniza con GitHub»: lo hace Jarvis con git (solo avance rápido: nunca mezcla ni pisa
    /// tus cambios; si chocan, git se niega y se cuenta). Pedirlo ES la orden: no pregunta de nuevo.
    func syncRepos(_ named: Proyecto?, only: String?) -> String {
        guard let book = ProjectsFile.load() else { return Self.unreadable }
        let last = UserDefaults.standard.string(forKey: Self.lastProjectKey)
        guard let project = named ?? book.proyectos.first(where: { $0.nombre == last }) ?? (book.proyectos.count == 1 ? book.proyectos.first : nil) else {
            return "¿En qué proyecto, señor? Dígame, por ejemplo: «haz git pull en Fingest»."
        }
        UserDefaults.standard.set(project.nombre, forKey: Self.lastProjectKey)
        let targets = ProjectProtocol.repoTargets(of: project).filter { t in
            guard case .folder = ProjectLauncher.inspect(t.folder) else { return false }
            return only.map { t.label.hasPrefix($0) } ?? true
        }
        guard !targets.isEmpty else { return "«\(project.nombre)» no tiene carpetas\(only.map { " de \($0.lowercased())" } ?? "") que sincronizar, señor." }
        Task { @MainActor [weak self] in
            let reports: [RepoReport] = await Task.detached {
                targets.map { t -> RepoReport in
                    let r = GitSync.inspect(folder: t.folder, label: t.label)
                    return ProjectProtocol.decide(r, explicit: true) == .pull ? GitSync.fastForward(r, explicit: true) : r
                }
            }.value
            guard let self else { return }
            let text = "Listo, señor. Así quedó el git pull de «\(project.nombre)»:\n" + reports.map { "• " + ProjectProtocol.syncLine($0) }.joined(separator: "\n")
            self.chat.append(ChatMessage(role: .assistant, text: text))
            if self.voice.active {
                self.voice.replyByVoice = false
                let bad = reports.contains { if case .blocked = ProjectProtocol.decide($0, explicit: true) { return true } else { return $0.pullFailed } }
                self.voice.say([.text(bad ? "Señor, el pull terminó con avisos; el detalle está en pantalla." : "Listo, señor. Los repositorios quedaron al día.")])
            }
        }
        return "Enseguida, señor. Hago el git pull en \(targets.count == 1 ? "1 repositorio" : "\(targets.count) repositorios") de «\(project.nombre)» (solo avance rápido: no piso sus cambios)."
    }

    /// Dijiste «sí» a «¿levanto igual?»: se sigue SIN descargar nada de lo que se detuvo.
    func continueProtocol(_ pending: PendingProtocol) {
        protocolRunning = true
        Task { @MainActor [weak self] in
            await self?.finishProtocol(pending.project, reports: pending.reports,
                                       warnings: ["Seguí sin descargar lo que se detuvo, por su permiso."])
        }
    }

    /// 3) servidores, 4) página local, 5) informe.
    private func finishProtocol(_ project: Proyecto, reports: [RepoReport], warnings: [String]) async {
        defer { protocolRunning = false }
        var warnings = warnings
        let servers = ProjectLauncher.serverTerminals(of: project)
        let alreadyOpen = !ProjectLauncher.simulated && ProjectLauncher.terminalsOpenedRecently(project.nombre)
        if !alreadyOpen, !servers.isEmpty {
            let opened = ProjectLauncher.openTerminals(of: Proyecto(nombre: project.nombre, terminales: servers))
            if opened > 0 { ProjectLauncher.markTerminalsOpened(project.nombre) }
            if opened < servers.count { warnings.append("Solo pude abrir \(opened) de \(servers.count) terminales de servidores.") }
        }

        // La página local: se comprueba que el servidor del frontend responda ANTES de abrir el navegador.
        let config = RoutineConfig.load()
        var local: (url: String, guessed: Bool)?
        if let l = project.local, ProjectBook.isValidLocal(l) { local = (l, false) }
        else if let g = ProjectLauncher.guessLocal(for: project), ProjectBook.isValidLocal(g) { local = (g, true) }
        var frontStatus: (responding: Bool?, code: Int?) = (nil, nil)
        var opened: String?
        if let (url, guessed) = local {
            if guessed { warnings.append(ProjectTalk.localGuessed(url)) }
            if ProjectLauncher.simulated {
                _ = config.openLocal(url)
                opened = url
            } else {
                let up = await ProjectLauncher.waitForServer(url)
                frontStatus = (up, up ? await ProjectLauncher.httpStatus(url) : nil)
                if up, config.openLocal(url) { opened = url }
            }
        } else if servers.contains(where: { ProjectProtocol.role(of: $0) == "Frontend" }) {
            warnings.append(ProjectTalk.localMissing(project))
        }

        var serverReports: [ProjectProtocol.ServerReport] = []
        for t in servers {
            let isFront = ProjectProtocol.role(of: t) == "Frontend"
            let name = ProjectProtocol.label(for: t)
            serverReports.append(isFront
                ? .init(label: name, command: t.comandos.first, url: local?.url, responding: frontStatus.responding, status: frontStatus.code)
                : .init(label: name, command: t.comandos.first))
        }
        // Carpetas con repositorio pero sin comando de servidor (p. ej. un backend que no es de Node): se dice, no se inventa.
        for target in ProjectProtocol.repoTargets(of: project) where !servers.contains(where: { $0.carpeta == target.folder }) {
            serverReports.append(.init(label: target.label, command: nil))
        }

        var text = ProjectProtocol.finalReport(project, repos: reports, servers: serverReports, opened: opened, warnings: warnings)
        // Después del informe, las preguntas de siempre (playlist, agenda, tareas), salvo en clase.
        if liveLife?.currentClass(now: Clock.now) == nil, let first = FollowUp.chain(after: "").first {
            followUps = FollowUp.chain(after: "")
            text += "\n" + first.question
        }
        voice.replyByVoice = false                       // el informe es largo: se lee en pantalla; por voz va solo un resumen
        chat.append(ChatMessage(role: .assistant, text: text))
        if voice.active {
            let ok = opened != nil && !serverReports.isEmpty && serverReports.allSatisfy { $0.responding == true }
            voice.say([.text(ok ? "Listo, señor. «\(project.nombre)» está arriba; el detalle está en pantalla."
                                : "Señor, «\(project.nombre)» quedó con avisos; revise el detalle en pantalla.")])
        }
    }
}
