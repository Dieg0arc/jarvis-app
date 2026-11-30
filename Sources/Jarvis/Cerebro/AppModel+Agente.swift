import AppKit
import Foundation
import JarvisCore

/// El agente de Jarvis: lo que las reglas locales no resuelven con certeza (charla, órdenes inusuales, «abre youtube», una lista de
/// exámenes…) lo RAZONA Claude con tu contexto, y devuelve un plan de acciones tipadas que `Agente` valida. Aquí se ejecutan:
/// abrir páginas (en tu navegador predeterminado) y apps instaladas pasa directo, como ya lo habías autorizado; todo lo que escribe
/// en tus datos (tareas, eventos, gastos, ingresos) sale como tarjeta y SOLO se guarda con tu clic. Tu plata no se le manda a
/// Claude: sus preguntas de dinero las contesta el código local. Si Claude no está disponible, se usa el camino de antes.
extension AppModel {
    static var agentBusy = false

    /// ¿Esta ruta es de las que se le dejan al agente? Las que ya entiende el código con certeza (eventos completos, proyectos,
    /// apps, páginas conocidas, novedades…) siguen siendo instantáneas y gratis.
    static func agentOwns(_ route: Router.Route, text: String) -> Bool {
        switch route {
        case .chat, .smallTalk, .cantDo, .askToNote, .createTask, .taskOrder, .askEvent: return true
        // «Reproduce mi playlist» (corto y exacto) sigue siendo instantáneo; una frase larga («ponme música relajante en youtube»)
        // la razona Claude en vez de caer en la regla de la playlist.
        case .ultron: return text.split(separator: " ").count > 4
        default: return false
        }
    }

    var agentAvailable: Bool { ClaudeRunner.binary != nil && ProcessInfo.processInfo.environment["JARVIS_SIN_AGENTE"] == nil }

    /// La app que abre las páginas web por defecto (nil si no se sabe).
    static var defaultBrowserName: String? {
        guard let url = NSWorkspace.shared.urlForApplication(toOpen: URL(string: "https://example.com")!) else { return nil }
        return FileManager.default.displayName(atPath: url.path).replacingOccurrences(of: ".app", with: "")
    }

    static func installedAppNames() -> [String] {
        var names = Set<String>()
        for dir in AppFinder.folders {
            for e in (try? FileManager.default.contentsOfDirectory(atPath: dir)) ?? [] where e.hasSuffix(".app") {
                names.insert(String(e.dropLast(4)))
            }
        }
        return names.sorted()
    }

    /// Consulta a Claude y ejecuta el plan. `fallback` se llama si Claude no está disponible o no contesta algo legible.
    func runAgent(_ q: String, fallback: @escaping () -> Void) {
        guard !Self.agentBusy else { chat.append(ChatMessage(role: .assistant, text: "Un momento, señor, todavía estoy pensando.")); return }
        Self.agentBusy = true
        let now = Clock.now
        let apps = Self.installedAppNames()
        let recent = chat.filter { !$0.text.isEmpty && $0.proposal == nil && !$0.silent && Agente.safeToShare($0.text) }
            .suffix(8).map { (fromUser: $0.role == .user, text: $0.text) }
        let placeholder = ChatMessage(role: .assistant, text: "Pensando…", silent: true)
        chat.append(placeholder)
        Task { @MainActor in
            defer { Self.agentBusy = false }
            await calendar.load()
            let context = AgentContext(
                now: now, defaultBrowser: Self.defaultBrowserName, apps: apps,
                tasks: tasks.tasks.filter { !$0.done }.map { ($0.title, $0.due) },
                events: calendar.week.filter { !$0.allDay }.map { ($0.title, $0.start, $0.end) },
                recent: Array(recent))
            let started = Date()
            let reply = await InterpreteClaude.ask(Agente.prompt(text: q, context: context), model: "haiku")
            Perf.log("agente", started, reply == nil ? "sin-respuesta" : "ok")
            chat.removeAll { $0.id == placeholder.id }
            guard let reply, let plan = Agente.parse(reply, now: now, apps: apps) else { fallback(); return }
            await execute(plan, original: q, now: now)
        }
    }

    private func execute(_ plan: AgentPlan, original q: String, now: Date) async {
        func say(_ t: String) { chat.append(ChatMessage(role: .assistant, text: t)) }
        if !plan.say.isEmpty { say(plan.say) }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX"); formatter.dateFormat = "yyyy-MM-dd HH:mm"
        for action in plan.actions {
            switch action {
            case .openURL(let url):
                if ProjectLauncher.simulated { RoutineConfig.abiertoEnPruebas.append("url:\(url.absoluteString)") }
                else if !NSWorkspace.shared.open(url) { say("No pude abrir \(url.host ?? "esa página"), señor.") }
            case .openApp(let name):
                if ProjectLauncher.simulated { RoutineConfig.abiertoEnPruebas.append("app:\(name)") }
                else if let app = AppFinder.find(name, strict: true) { if !ProjectLauncher.run("/usr/bin/open", ["-a", app.path]) { say("No pude abrir \(name), señor.") } }
                else { say("No encuentro la app «\(name)», señor.") }
            case .createTask(let title, let due):
                guard let list = ListChoice.choose(requested: nil, writable: tasks.writable) else { say("No hay ninguna lista habilitada para crear tareas, señor."); continue }
                chat.append(ChatMessage(role: .assistant, text: "", proposal: .newTask(list: list, title: title, due: due.map(formatter.string))))
            case .createEvent(let draft):
                chat.append(ChatMessage(role: .assistant, text: "", proposal: proposeEvent(draft)))
            case .expense(let amount, let note, let date):
                chat.append(ChatMessage(role: .assistant, text: "", proposal: .expense(ExpenseDraft(amount: amount, category: ExpenseCategory.guess(note), note: note, date: date ?? now))))
            case .income(let amount, let note):
                chat.append(ChatMessage(role: .assistant, text: "", proposal: .income(IncomeDraft(amount: amount, note: note, date: now))))
            case .pomodoro(let task, let minutes):
                let match = task.flatMap { t in tasks.tasks.first { !$0.done && Intent.fold($0.title).lowercased() == Intent.fold(t).lowercased() } }
                pomodoro.start(task: match?.title ?? task ?? "", taskID: match?.id, minutes: minutes)
            case .money(let question):
                // Tu plata la contesta el código local con tus datos reales; Claude nunca la vio.
                if !handleExpenses(question, say: say, plainChat: true) { say("No pude sacar esa cuenta, señor. Pregúnteme por ejemplo «¿cuánto puedo gastar hoy?».") }
            }
        }
    }
}
