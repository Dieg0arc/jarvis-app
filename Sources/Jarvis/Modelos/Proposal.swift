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
