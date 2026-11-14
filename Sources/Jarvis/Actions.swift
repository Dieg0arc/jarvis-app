import Foundation

// MARK: - Propuesta de cambio (lo que Jarvis entendió y espera que confirmes)

enum ProposalStatus: Hashable {
    case pending
    case working
    case done(String)
    case failed(String)
    case cancelled
}

struct Proposal: Hashable {
    enum Kind: String, Hashable { case create, complete, update }

    var kind: Kind
    var rid: String = ""          // identificador de la tarea (complete / update)
    var taskTitle: String = ""    // título actual, solo para mostrarlo
    var list: String = ""         // lista donde se crea (create)
    var title: String? = nil      // título nuevo (create / update)
    var due: String? = nil        // "yyyy-MM-dd HH:mm"
    var priority: String? = nil   // ninguna | baja | media | alta
    var notes: String? = nil
    var status: ProposalStatus = .pending

    /// La orden que entiende reminders_write.py. Solo la usa la app cuando confirmas.
    var command: [String: Any] {
        switch kind {
        case .create:
            var c: [String: Any] = ["action": "create", "list": list, "title": title ?? ""]
            if let due { c["due"] = due }
            if let priority { c["priority"] = priority }
            if let notes { c["notes"] = notes }
            return c
        case .complete:
            return ["action": "complete", "id": rid]
        case .update:
            var c: [String: Any] = ["action": "update", "id": rid]
            if let title { c["title"] = title }
            if let due { c["due"] = due }
            if let priority { c["priority"] = priority }
            if let notes { c["notes"] = notes }
            return c
        }
    }

    var headline: String {
        switch kind {
        case .create: return "Crear tarea nueva"
        case .complete: return "Marcar como completada"
        case .update: return "Editar tarea"
        }
    }

    /// Descripción en español, pensada para que verifiques fechas y nombres antes de confirmar.
    var lines: [String] {
        var out: [String] = []
        switch kind {
        case .create:
            out.append("«\(title ?? "")»")
            if let due { out.append("Vence: \(Proposal.pretty(due))") }
            if let priority { out.append("Prioridad: \(priority)") }
            if let notes { out.append("Notas: \(notes)") }
            out.append("Lista: \(list)")
        case .complete:
            out.append("«\(taskTitle)»")
        case .update:
            out.append("«\(taskTitle)»")
            if let title { out.append("Nuevo título: «\(title)»") }
            if let due { out.append("Nueva fecha: \(Proposal.pretty(due))") }
            if let priority { out.append("Nueva prioridad: \(priority)") }
            if let notes { out.append("Nuevas notas: \(notes)") }
        }
        return out
    }

    static func pretty(_ due: String) -> String {
        guard let d = Writer.parseDue(due) else { return due }
        let f = DateFormatter()
        f.locale = Locale(identifier: "es_ES")
        f.dateFormat = "EEEE d 'de' MMMM, HH:mm"
        let s = f.string(from: d)
        return s.prefix(1).uppercased() + s.dropFirst()
    }
}

// MARK: - Detección de intención (sin usar el modelo)

enum Intent {
    static func fold(_ s: String) -> String {
        s.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "es_ES"))
    }

    private static let deleteWords = [
        "borra", "borrar", "elimina", "eliminar", "suprime", "quita la tarea", "quitar la tarea",
    ]

    /// Verbos que piden un cambio por sí solos.
    private static let commandWords = [
        "recuerdame", "recuerda me", "recordarme", "creame", " crea ", " crear ", "agrega", "agregar",
        "anade", "anadir", "nueva tarea", "apunta", "anota", " marca ", " marcar ", "marcalo", "marcala",
        " completa ", " completar ", " termina ", " terminar ", "ya termine", "ya hice", "ya acabe",
        "ya complete", " cambia ", " cambiar ", "cambialo", "cambiala", "mueve", "muevelo", "muevela",
        " mover ", "pospon", "edita", " editar ", "renombra", "ponle", "ponlo", "ponla", "pon la ",
        "pon el ", "pon prioridad", "modifica", "corrige", "actualiza la tarea",
        " poner ", "ponerla", "ponerlo", "pasala", "pasalo", "hazla", "hazlo", "convierte", "subele", "bajale",
        // Raíces: cubren "agrega", "agregues", "agregar", "añádeme"… tal como se hable.
        "agreg", "anad", "apunt", "anot", "recuerd", "agendame", "agendar", "programame", "hazme una tarea",
        "registra", "guarda una tarea", "ingresa", "me haces una tarea", "haz una tarea", "una tarea para", "una tarea que",
    ]

    /// Frases con las que el modelo afirma haber cambiado algo. En charla libre nada se escribe,
    /// así que una afirmación así es falsa y no se muestra.
    private static let claimWords = [
        "he actualizado", "he marcado", "he creado", "he agregado", "he anadido", "he cambiado",
        "he modificado", "he completado", "he editado", "ya marque", "ya cambie", "ya cree", "ya actualice",
        "ha sido actualizada", "ha sido marcada", "ha sido creada",
    ]

    static func claimsAction(_ reply: String) -> Bool {
        let t = fold(reply)
        return claimWords.contains { t.contains($0) }
    }

    /// Frases que solo son una orden si acabas de tocar una tarea ("perdón, para hoy a las 4:37").
    private static let followUpWords = [
        "urgente", "importante", "para hoy", "para manana", "perdon", "mejor para", "en realidad", "a las ",
    ]

    private static let questionStarts = [
        "cual", "cuales", "que ", "cuanto", "cuantas", "cuantos", "como ", "donde", "cuando", "quien",
        "por que", "para que",
    ]

    private static let politeRequests = [
        "puedes", "podrias", "podria", "me ayudas", "quiero que", "necesito que",
    ]

    static func isQuestion(_ text: String) -> Bool {
        let t = fold(text).trimmingCharacters(in: .whitespacesAndNewlines)
        if t.contains("?") || t.hasPrefix("¿") { return true }
        return questionStarts.contains { t.hasPrefix($0) }
    }

    private static let briefingPhrases = [
        "resumen del dia", "resumen de hoy", "plan del dia", "plan de hoy", "plan para hoy",
        "que tengo hoy", "que tengo para hoy", "que hago hoy", "que debo hacer hoy", "mi agenda de hoy",
    ]

    /// Pide el resumen del día (agenda + tareas + plan).
    static func isBriefing(_ text: String) -> Bool {
        let t = fold(text)
        return briefingPhrases.contains { t.contains($0) }
    }

    static func isDelete(_ text: String) -> Bool {
        let t = " " + fold(text) + " "
        return deleteWords.contains { t.contains($0) }
    }

    /// `hasRecentContext`: se tocó una tarea hace poco, así que una corrección sin nombre se refiere a ella.
    static func isCommand(_ text: String, hasRecentContext: Bool = false) -> Bool {
        let t = " " + fold(text) + " "
        if commandWords.contains(where: { t.contains($0) }) {
            // Una pregunta no es una orden, salvo que sea una petición educada ("¿puedes marcar…?").
            if isQuestion(text) && !politeRequests.contains(where: { t.contains($0) }) { return false }
            return true
        }
        guard hasRecentContext, !isQuestion(text) else { return false }
        return followUpWords.contains { t.contains($0) }
    }
}

// MARK: - Tiempos relativos ("dentro de cinco minutos")

extension Intent {
    private static let numberWords: [String: Int] = [
        "un": 1, "uno": 1, "una": 1, "dos": 2, "tres": 3, "cuatro": 4, "cinco": 5, "seis": 6, "siete": 7,
        "ocho": 8, "nueve": 9, "diez": 10, "once": 11, "doce": 12, "trece": 13, "catorce": 14, "quince": 15,
        "dieciseis": 16, "diecisiete": 17, "dieciocho": 18, "diecinueve": 19, "veinte": 20, "veinticinco": 25,
        "treinta": 30, "cuarenta": 40, "cincuenta": 50, "sesenta": 60,
    ]

    private static func number(_ raw: String) -> Int? {
        let t = raw.trimmingCharacters(in: .whitespaces)
        if let n = Int(t) { return n }
        if let n = numberWords[t] { return n }
        let parts = t.components(separatedBy: " y ")      // "cuarenta y cinco"
        if parts.count == 2, let a = numberWords[parts[0]], let b = numberWords[parts[1]], a % 10 == 0, b < 10 { return a + b }
        return nil
    }

    /// "dentro de cinco minutos", "en 2 horas", "en media hora" → fecha exacta "AAAA-MM-DD HH:MM".
    /// El cálculo lo hace el código, no el modelo (los modelos pequeños se equivocan sumando).
    static func relativeDue(_ text: String, now: Date) -> String? {
        let t = fold(text).lowercased()
        var minutes: Int?
        if t.contains("media hora") && (t.contains("dentro de") || t.contains(" en media")) {
            minutes = 30
        } else if let re = try? NSRegularExpression(pattern: #"(?:dentro de|de aqui a|en)\s+([a-z0-9]+(?: y [a-z]+)?)\s+(minutos?|min|horas?)\b"#),
                  let m = re.firstMatch(in: t, range: NSRange(t.startIndex..., in: t)),
                  let r1 = Range(m.range(at: 1), in: t), let r2 = Range(m.range(at: 2), in: t),
                  let n = number(String(t[r1])) {
            minutes = String(t[r2]).hasPrefix("h") ? n * 60 : n
        }
        guard let mins = minutes, mins > 0, mins <= 24 * 60,
              let d = Calendar.current.date(byAdding: .minute, value: mins, to: now) else { return nil }
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd HH:mm"
        return f.string(from: d)
    }
}

// MARK: - ¿Es una orden o es charla? (lo decide el modelo, no una lista de palabras)

enum RouterPrompt {
    static let system = """
    Clasificas mensajes para un asistente de tareas. Decide si el usuario le PIDE a la app crear, completar, \
    cambiar o reprogramar una tarea (orden), o si solo conversa, saluda o pregunta (charla).
    Responde ÚNICAMENTE con JSON: {"intent":"orden"} o {"intent":"charla"}.
    Ejemplos:
    necesito que me agregues una tarea para dentro de cinco minutos que se llame presupuestos -> {"intent":"orden"}
    deberías poner Claude para mañana -> {"intent":"orden"}
    ya hice lo de inglés -> {"intent":"orden"}
    me haces una tarea para el lunes que diga estudiar -> {"intent":"orden"}
    hola cómo estás -> {"intent":"charla"}
    cuál es mi tarea más urgente -> {"intent":"charla"}
    qué opinas de organizar mejor el día -> {"intent":"charla"}
    gracias -> {"intent":"charla"}
    """

    static func isOrder(_ reply: String) -> Bool {
        guard let obj = ActionParser.extractJSON(reply),
              let v = (obj["intent"] as? String)?.lowercased() else { return false }
        return v.hasPrefix("orden")
    }
}

// MARK: - Instrucciones para el modelo (modo orden)

enum ActionPrompt {
    static func build(now: Date, tasks: [TaskItem], writable: Set<String>,
                      focus: (number: Int, title: String)? = nil) -> String {
        let cal = Calendar.current
        let weekday = DateFormatter()
        weekday.locale = Locale(identifier: "es_ES")
        weekday.dateFormat = "EEEE"
        let iso = DateFormatter()
        iso.locale = Locale(identifier: "en_US_POSIX")
        iso.dateFormat = "yyyy-MM-dd"
        let hm = DateFormatter()
        hm.locale = Locale(identifier: "en_US_POSIX")
        hm.dateFormat = "HH:mm"

        var days: [String] = []
        for i in 0..<8 {
            guard let d = cal.date(byAdding: .day, value: i, to: now) else { continue }
            let label = i == 0 ? "hoy" : (i == 1 ? "mañana" : weekday.string(from: d))
            days.append("\(label) = \(iso.string(from: d))")
        }
        let tomorrow = iso.string(from: cal.date(byAdding: .day, value: 1, to: now) ?? now)

        var list = ""
        for (i, t) in tasks.enumerated() {
            var line = "\(i + 1). \(t.title)"
            if !t.list.isEmpty { line += " [lista: \(t.list)]" }
            if t.rid.isEmpty || !writable.contains(t.list) { line += " [SOLO LECTURA]" }
            if t.priority != "ninguna" { line += " [prioridad \(t.priority)]" }
            if let d = t.due { line += " [vence: \(iso.string(from: d)) \(hm.string(from: d))]" }
            list += line + "\n"
        }
        if list.isEmpty { list = "(no hay tareas pendientes)\n" }

        // La última tarea que se creó o cambió: a ella se refieren las correcciones sin nombre.
        var focusText = ""
        var focusExample = ""
        if let f = focus {
            focusText = "Última tarea tratada: número \(f.number) («\(f.title)»). Si el usuario corrige algo sin nombrar una tarea (\"perdón, mejor para hoy\", \"márcalo como urgente\", \"ponle...\"), se refiere a ESA tarea y la acción es \"update\". Si el usuario no menciona el nombre de ninguna tarea concreta (dice \"la tarea\", \"esa\", \"ésta\"), usa SIEMPRE el número \(f.number). Si nombra otra tarea, usa el número de la que nombra.\n"
            focusExample = "\nUsuario: perdón, mejor para hoy a las 4:37 pm y márcalo como urgente\n{\"action\":\"update\",\"task\":\(f.number),\"due\":\"\(iso.string(from: now)) 16:37\",\"priority\":\"alta\"}"
        }

        return """
        Eres Jarvis, el asistente personal del usuario. El usuario te da una ORDEN sobre sus tareas.
        Responde ÚNICAMENTE con un objeto JSON, sin texto antes ni después y sin bloques de código.

        Ahora son las \(hm.string(from: now)) del día \(iso.string(from: now)).
        Calendario: \(days.joined(separator: "; ")).
        Las fechas van en el formato "AAAA-MM-DD HH:MM" (24 horas). Si el usuario no dice la hora, usa 09:00.
        Si dice "dentro de N minutos u horas", súmalo a la hora actual.

        Acciones posibles:
        1. Crear una tarea nueva: {"action":"create","title":"...","due":"AAAA-MM-DD HH:MM","priority":"alta|media|baja|ninguna","notes":"..."} (due, priority y notes son opcionales)
        2. Marcar una tarea como completada: {"action":"complete","task":NUMERO}
        3. Cambiar una tarea: {"action":"update","task":NUMERO,"title":"...","due":"AAAA-MM-DD HH:MM","priority":"...","notes":"..."} (incluye SOLO lo que cambia)
        "task" es el NUMERO de la tarea en la lista de abajo, el de la tarea cuyo título el usuario menciona. No inventes números.
        "urgente", "importante" o "prioritaria" significan priority "alta".

        Tareas pendientes:
        \(list)\(focusText)
        Ejemplos:
        Usuario: recuérdame llamar a mi mamá mañana a las 5 de la tarde
        {"action":"create","title":"Llamar a mi mamá","due":"\(tomorrow) 17:00"}
        Usuario: ya terminé la 2
        {"action":"complete","task":2}
        Usuario: cambia la prioridad de la 1 a alta
        {"action":"update","task":1,"priority":"alta"}\(focusExample)
        """
    }
}

// MARK: - Interpretar la respuesta del modelo

enum ParseOutcome {
    case proposal(Proposal)
    case text(String)
}

enum ActionParser {
    /// Extrae el primer objeto JSON de la respuesta (tolera texto o ``` alrededor).
    static func extractJSON(_ s: String) -> [String: Any]? {
        guard let start = s.firstIndex(of: "{") else { return nil }
        var depth = 0
        var inString = false
        var escaped = false
        var end: String.Index?
        var i = start
        while i < s.endIndex {
            let ch = s[i]
            if inString {
                if escaped { escaped = false }
                else if ch == "\\" { escaped = true }
                else if ch == "\"" { inString = false }
            } else {
                if ch == "\"" { inString = true }
                else if ch == "{" { depth += 1 }
                else if ch == "}" {
                    depth -= 1
                    if depth == 0 { end = i; break }
                }
            }
            i = s.index(after: i)
        }
        guard let e = end, let data = String(s[start...e]).data(using: .utf8) else { return nil }
        return (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
    }

    static func text(_ obj: [String: Any], _ key: String) -> String? {
        guard let v = obj[key] as? String else { return nil }
        let t = v.trimmingCharacters(in: .whitespacesAndNewlines)
        return t.isEmpty ? nil : t
    }

    static func intValue(_ v: Any?) -> Int? {
        if let i = v as? Int { return i }
        if let d = v as? Double { return Int(d) }
        if let s = v as? String { return Int(s.trimmingCharacters(in: .whitespaces)) }
        return nil
    }

    static func priority(_ raw: String?) -> String? {
        guard let r = raw else { return nil }
        switch Intent.fold(r).trimmingCharacters(in: .whitespaces) {
        case "alta", "high", "urgente", "importante", "prioritaria", "alto", "critica": return "alta"
        case "media", "medium", "normal", "medio": return "media"
        case "baja", "low", "bajo": return "baja"
        case "ninguna", "none", "sin prioridad": return "ninguna"
        default: return nil
        }
    }

    /// Acepta "AAAA-MM-DD HH:MM", "AAAA-MM-DDTHH:MM" o solo "AAAA-MM-DD" (pone 09:00).
    static func due(_ raw: String?) -> String? {
        guard var s = raw?.trimmingCharacters(in: .whitespaces), !s.isEmpty else { return nil }
        s = s.replacingOccurrences(of: "T", with: " ")
        if s.count == 10 { s += " 09:00" }
        if s.count > 16 { s = String(s.prefix(16)) }
        return Writer.parseDue(s) != nil ? s : nil
    }

    /// `numbered` debe ser exactamente la lista que se le mostró al modelo, en el mismo orden.
    static func interpret(reply: String, numbered: [TaskItem], writable: Set<String>,
                          relativeDue: String? = nil) -> ParseOutcome {
        guard let obj = extractJSON(reply),
              let action = (obj["action"] as? String)?.lowercased() else {
            return .text(reply)
        }
        let prio = priority(text(obj, "priority"))
        // "dentro de 5 minutos" lo calcula el código y manda sobre lo que escriba el modelo.
        let dueText = relativeDue ?? due(text(obj, "due"))

        switch action {
        case "create":
            guard let list = writable.sorted().first else {
                return .text("No hay ninguna lista habilitada para crear tareas.")
            }
            guard let title = text(obj, "title") else {
                return .text("No entendí cuál es el título de la tarea nueva. ¿Me lo repites?")
            }
            return .proposal(Proposal(kind: .create, list: list, title: title, due: dueText,
                                      priority: prio, notes: text(obj, "notes")))

        case "complete", "update":
            guard let n = intValue(obj["task"]), n >= 1, n <= numbered.count else {
                return .text("No identifiqué a cuál tarea te refieres. ¿Puedes decirme su nombre o su número?")
            }
            let t = numbered[n - 1]
            guard !t.rid.isEmpty, writable.contains(t.list) else {
                return .text("La tarea «\(t.title)» está en la lista «\(t.list)», que es solo de lectura. No puedo modificarla.")
            }
            if action == "complete" {
                return .proposal(Proposal(kind: .complete, rid: t.rid, taskTitle: t.title))
            }
            var p = Proposal(kind: .update, rid: t.rid, taskTitle: t.title)
            if let nt = text(obj, "title"), nt != t.title { p.title = nt }
            if let nd = dueText, nd != t.due.map({ Writer.dueString($0) }) { p.due = nd }
            if let np = prio, np != t.priority { p.priority = np }
            if let nn = text(obj, "notes"), nn != (t.notes ?? "") { p.notes = nn }
            if p.title == nil && p.due == nil && p.priority == nil && p.notes == nil {
                return .text("No encontré qué cambiar en «\(t.title)». ¿Qué quieres modificar?")
            }
            return .proposal(p)

        default:
            return .text(reply)
        }
    }
}
