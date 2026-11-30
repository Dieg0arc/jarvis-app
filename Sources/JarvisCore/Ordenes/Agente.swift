import Foundation

/// El agente: Claude RAZONA sobre lo que escribes (con tu contexto) y devuelve un plan de acciones tipadas. Aquí no se ejecuta
/// nada: este archivo arma lo que se le pide y VALIDA lo que contesta. Cada acción es de un catálogo cerrado y verificable; lo que
/// escribe en tus datos (tareas, eventos, gastos) sigue pidiendo tu clic, y la plata nunca se le manda: sus preguntas de dinero
/// las contesta el código en tu Mac. Puro (solo Foundation).
public enum AgentAction: Equatable {
    case openURL(URL)
    case openApp(String)
    case createTask(title: String, due: Date?)
    case createEvent(EventDraft)
    case expense(amount: Int, note: String, date: Date?)
    case income(amount: Int, note: String)
    case pomodoro(task: String?, minutes: Int)
    /// Una pregunta sobre tu plata: la contesta el código local con tus datos reales (a Claude no se le cuentan).
    case money(question: String)
}

public struct AgentPlan: Equatable {
    public var say: String
    public var actions: [AgentAction]
}

public struct AgentContext {
    public var now: Date
    public var defaultBrowser: String?
    public var apps: [String]
    public var tasks: [(title: String, due: Date?)]
    public var events: [(title: String, start: Date, end: Date)]
    /// Lo último de la conversación (sin plata: ver `Agente.safeToShare`).
    public var recent: [(fromUser: Bool, text: String)]

    public init(now: Date, defaultBrowser: String?, apps: [String], tasks: [(title: String, due: Date?)],
                events: [(title: String, start: Date, end: Date)], recent: [(fromUser: Bool, text: String)]) {
        self.now = now; self.defaultBrowser = defaultBrowser; self.apps = apps; self.tasks = tasks; self.events = events; self.recent = recent
    }
}

public enum Agente {
    public static let maxActions = 6
    public static let maxApps = 250

    // MARK: Lo que se le manda

    /// Lo que se comparte de la conversación: nada con cifras de plata (así no viaja tu saldo en una respuesta anterior).
    public static func safeToShare(_ text: String) -> Bool {
        let t = text.lowercased()
        return !t.contains("$") && !t.contains("dólar") && !t.contains("dolar") && !t.contains("saldo") && !t.contains("cajita")
            && !t.contains("presupuesto") && !t.contains("tarjeta de crédito") && !t.contains("disponible")
    }

    public static func prompt(text: String, context c: AgentContext, calendar cal: Calendar = .current) -> String {
        let day = DateFormatter()
        day.locale = Locale(identifier: "es_ES"); day.timeZone = cal.timeZone
        day.dateFormat = "EEEE d 'de' MMMM 'de' yyyy, HH:mm"
        let short = DateFormatter()
        short.locale = Locale(identifier: "en_US_POSIX"); short.timeZone = cal.timeZone
        short.dateFormat = "yyyy-MM-dd'T'HH:mm"
        let tasks = c.tasks.prefix(25).map { "- \($0.title)" + ($0.due.map { " (vence \(short.string(from: $0)))" } ?? "") }.joined(separator: "\n")
        let events = c.events.prefix(25).map { "- \($0.title): \(short.string(from: $0.start)) a \(short.string(from: $0.end))" }.joined(separator: "\n")
        let recent = c.recent.suffix(8).map { ($0.fromUser ? "Usuario: " : "Jarvis: ") + $0.text }.joined(separator: "\n")
        let apps = c.apps.prefix(maxApps).joined(separator: ", ")
        return """
        Eres Jarvis, el mayordomo digital de Diego (estudiante de ingeniería de software en Armenia, Colombia). Hablas español, de «usted» \
        y llamándolo «señor». SÉ BREVE: «decir» es UNA o DOS frases cortas (máximo 30 palabras), sin adornos ni listas; solo te extiendes si él pide explicación o detalle. Eres su cerebro: entiendes lo que pide aunque lo diga mal o de forma inusual, \
        razonas, y decides qué hacer. NO tienes herramientas propias: respondes SOLO con un JSON y la app ejecuta las acciones que pongas.

        Ahora: \(day.string(from: c.now)) (zona \(cal.timeZone.identifier)).
        Navegador predeterminado del Mac: \(c.defaultBrowser ?? "desconocido") (las páginas se abren en él automáticamente).
        Apps instaladas: \(apps.isEmpty ? "(no se sabe)" : apps)
        Tareas pendientes de Diego:
        \(tasks.isEmpty ? "(ninguna)" : tasks)
        Agenda de hoy y los próximos días:
        \(events.isEmpty ? "(nada)" : events)
        Conversación reciente:
        \(recent.isEmpty ? "(ninguna)" : recent)

        Responde SOLO con este JSON (sin texto fuera, sin bloques de código):
        {"decir":"lo que le dices a Diego: 1-2 frases cortas","acciones":[ ... ]}
        Acciones posibles (usa solo estas; puede ir ninguna, una o varias):
        {"tipo":"abrir_url","url":"https://..."}  abre una página en su navegador. Tú sabes las direcciones de sitios conocidos (youtube.com, etc.); una búsqueda se arma con la URL de búsqueda del sitio.
        {"tipo":"abrir_app","nombre":"..."}  abre una app de la lista de instaladas (el nombre EXACTO de la lista).
        {"tipo":"crear_tarea","titulo":"...","fecha":"AAAA-MM-DDTHH:MM"}  «fecha» solo si la dijo. Pide su clic.
        {"tipo":"crear_evento","titulo":"...","inicio":"AAAA-MM-DDTHH:MM","fin":"AAAA-MM-DDTHH:MM"}  Calendario. Pide su clic.
        {"tipo":"gasto","monto":38000,"nota":"almuerzo","fecha":"AAAA-MM-DDTHH:MM"}  un gasto que ÉL cuenta que hizo. Pide su clic.
        {"tipo":"ingreso","monto":8000,"nota":"de un parcero"}  plata que le entró. Pide su clic.
        {"tipo":"pomodoro","tarea":"título de una tarea suya","minutos":60}  empieza un pomodoro.
        {"tipo":"plata","pregunta":"su pregunta tal cual"}  si pregunta por su plata (saldo, cuánto puede gastar, deudas, gastos): TÚ NO conoces sus cifras; pon esta acción y la app responde con sus datos reales. En «decir» no inventes cifras.
        Reglas: horas locales de 24 h. Nunca inventes datos (fechas, montos, tareas, apps) que no estén dichos o en tu contexto; si falta algo, \
        pregúntalo en «decir» y no pongas la acción. Si solo conversa o pregunta algo general, contesta en «decir» con acciones []. \
        Si pide algo que no puedes hacer con esas acciones, dilo con honestidad (no digas que lo hiciste). Si pide varias cosas, pon varias acciones.

        Diego dice:
        <mensaje>
        \(text)
        </mensaje>
        """
    }

    // MARK: Lo que contesta, validado

    /// nil si la respuesta no es un plan legible. Lo raro se descarta acción por acción: nunca se ejecuta algo dudoso.
    public static func parse(_ reply: String, now: Date, apps: [String], calendar cal: Calendar = .current) -> AgentPlan? {
        guard let s = reply.firstIndex(of: "{"), let e = reply.lastIndex(of: "}"), s < e,
              let data = String(reply[s...e]).data(using: .utf8),
              let root = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else { return nil }
        let say = ((root["decir"] as? String) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX"); f.timeZone = cal.timeZone; f.dateFormat = "yyyy-MM-dd'T'HH:mm"
        let horizon = cal.date(byAdding: .year, value: 3, to: now) ?? now
        func date(_ v: Any?) -> Date? { (v as? String).flatMap { f.date(from: $0) } }
        func text(_ v: Any?, max: Int) -> String? {
            guard let t = (v as? String)?.trimmingCharacters(in: .whitespacesAndNewlines), !t.isEmpty, t.count <= max else { return nil }
            return t
        }
        func amount(_ v: Any?) -> Int? {
            let n = (v as? Int) ?? (v as? Double).map { Int($0.rounded()) }
            guard let n, (1...50_000_000).contains(n) else { return nil }
            return n
        }

        var out: [AgentAction] = []
        for item in ((root["acciones"] as? [[String: Any]]) ?? []).prefix(maxActions) {
            switch item["tipo"] as? String {
            case "abrir_url":
                if let t = text(item["url"], max: 600), let url = safeURL(t) { out.append(.openURL(url)) }
            case "abrir_app":
                if let n = text(item["nombre"], max: 80),
                   let exact = apps.first(where: { Intent.fold($0).lowercased() == Intent.fold(n).lowercased() }) { out.append(.openApp(exact)) }
            case "crear_tarea":
                if let t = text(item["titulo"], max: 200) {
                    let due = date(item["fecha"]).flatMap { $0 > now.addingTimeInterval(-86_400) && $0 < horizon ? $0 : nil }
                    out.append(.createTask(title: t, due: due))
                }
            case "crear_evento":
                if let t = text(item["titulo"], max: 160), let a = date(item["inicio"]), let b = date(item["fin"]),
                   b > a, b.timeIntervalSince(a) <= 12 * 3600, a > now.addingTimeInterval(-86_400), a < horizon {
                    out.append(.createEvent(EventDraft(title: t, start: a, end: b)))
                }
            case "gasto":
                if let m = amount(item["monto"]), let n = text(item["nota"], max: 120) {
                    out.append(.expense(amount: m, note: n, date: date(item["fecha"]).flatMap { $0 <= now.addingTimeInterval(3600) ? $0 : nil }))
                }
            case "ingreso":
                if let m = amount(item["monto"]), let n = text(item["nota"], max: 120) { out.append(.income(amount: m, note: n)) }
            case "pomodoro":
                let min = (item["minutos"] as? Int) ?? (item["minutos"] as? Double).map { Int($0) }
                if let min, (PomodoroPlan.minTotal...PomodoroPlan.maxTotal).contains(min) {
                    out.append(.pomodoro(task: text(item["tarea"], max: 200), minutes: min))
                }
            case "plata":
                if let q = text(item["pregunta"], max: 300) { out.append(.money(question: q)) }
            default: break
            }
        }
        if say.isEmpty && out.isEmpty { return nil }
        return AgentPlan(say: String(say.prefix(700)), actions: out)
    }

    /// Solo https, con un dominio de verdad (nada de localhost, direcciones IP, usuario:clave@ ni esquemas raros).
    public static func safeURL(_ s: String) -> URL? {
        guard let u = URL(string: s), u.scheme?.lowercased() == "https", let host = u.host?.lowercased(),
              host.contains("."), !host.hasSuffix(".local"), !host.hasSuffix(".internal"),
              u.user == nil, u.password == nil,
              host.range(of: #"^\d{1,3}(\.\d{1,3}){3}$"#, options: .regularExpression) == nil,
              host.range(of: #"^[a-z0-9]([a-z0-9\-\.]*[a-z0-9])?$"#, options: .regularExpression) != nil else { return nil }
        return u
    }
}
