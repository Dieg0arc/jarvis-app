import Foundation

// MARK: - Interpretar la respuesta del modelo

public enum ParseOutcome {
    case proposal(Proposal)
    case text(String)
}

public enum ActionParser {
    /// Extrae el primer objeto JSON de la respuesta (tolera texto o ``` alrededor).
    public static func extractJSON(_ s: String) -> [String: Any]? {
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

    public static func text(_ obj: [String: Any], _ key: String) -> String? {
        guard let v = obj[key] as? String else { return nil }
        let t = v.trimmingCharacters(in: .whitespacesAndNewlines)
        return t.isEmpty ? nil : t
    }

    public static func intValue(_ v: Any?) -> Int? {
        if let i = v as? Int { return i }
        if let d = v as? Double { return Int(d) }
        if let s = v as? String { return Int(s.trimmingCharacters(in: .whitespaces)) }
        return nil
    }

    public static func priority(_ raw: String?) -> String? {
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
    public static func due(_ raw: String?) -> String? {
        guard var s = raw?.trimmingCharacters(in: .whitespaces), !s.isEmpty else { return nil }
        s = s.replacingOccurrences(of: "T", with: " ")
        if s.count == 10 { s += " 09:00" }
        if s.count > 16 { s = String(s.prefix(16)) }
        return DueFormat.parse(s) != nil ? s : nil
    }

    /// `numbered` debe ser exactamente la lista que se le mostró al modelo, en el mismo orden.
    /// `userText` y `now`: lo que dijo el usuario, para corregir días con nombre («el lunes», «mañana»).
    public static func interpret(reply: String, numbered: [TaskItem], writable: Set<String>,
                          relativeDue: String? = nil, userText: String? = nil, now: Date = Date(),
                          allow: Set<Proposal.Kind> = [.create, .complete, .update]) -> ParseOutcome {
        guard let obj = extractJSON(reply),
              let action = (obj["action"] as? String)?.lowercased() else {
            return .text(reply)
        }
        // Solo se acepta el tipo de acción que corresponde a lo que el usuario pidió (crear ≠ editar).
        let kinds: [String: Proposal.Kind] = ["create": .create, "complete": .complete, "update": .update]
        if let k = kinds[action], !allow.contains(k) {
            return .text(k == .create
                ? "No identifiqué a cuál tarea se refiere, señor. ¿Puede decirme su nombre?"
                : "No entendí cuál es la tarea nueva, señor. Dígame, por ejemplo: «anota comprar café».")
        }
        var prio = priority(text(obj, "priority"))
        var notesText = text(obj, "notes")
        // "dentro de 5 minutos" lo calcula el código y manda sobre lo que escriba el modelo.
        var dueText = relativeDue ?? due(text(obj, "due"))
        // Lo que el usuario NO dijo no se inventa: sin fecha, prioridad o notas en su frase, no se ponen
        // (el modelo ponía «vence hoy 21:40» o «Notas: tarea creada por Jarvis»).
        if let userText {
            if relativeDue == nil, !Router.mentionsTime(userText, now: now) { dueText = nil }
            if !Router.mentionsPriority(userText) { prio = nil }
            if !Router.mentionsNotes(userText) { notesText = nil }
        }
        // Lo mismo con «mañana», «el lunes»…: el modelo se equivoca contando días de la semana.
        if relativeDue == nil, let userText, let fixed = Intent.dueFromWords(userText, now: now, modelDue: dueText) {
            dueText = fixed
        }

        switch action {
        case "create":
            guard let list = ListChoice.choose(requested: text(obj, "list"), writable: writable) else {
                return .text("No hay ninguna lista habilitada para crear tareas.")
            }
            guard let title = text(obj, "title") else {
                return .text("No entendí cuál es el título de la tarea nueva. ¿Me lo repites?")
            }
            return .proposal(Proposal(kind: .create, list: list, title: title, due: dueText,
                                      priority: prio, notes: notesText))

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
            if let nd = dueText, nd != t.due.map({ DueFormat.string($0) }) { p.due = nd }
            if let np = prio, np != t.priority { p.priority = np }
            if let nn = notesText, nn != (t.notes ?? "") { p.notes = nn }
            if p.title == nil && p.due == nil && p.priority == nil && p.notes == nil {
                return .text("No encontré qué cambiar en «\(t.title)». ¿Qué quieres modificar?")
            }
            return .proposal(p)

        default:
            return .text(reply)
        }
    }
}
