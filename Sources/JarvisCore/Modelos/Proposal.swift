import Foundation

// MARK: - Propuesta de cambio (lo que Jarvis entendió y espera que confirmes)

public enum ProposalStatus: Hashable {
    case pending
    case working
    case done(String)
    case failed(String)
    case cancelled
}

public struct Proposal: Hashable {
    public enum Kind: String, Hashable { case create, complete, update, expense, budget }

    public var kind: Kind
    public var rid: String = ""          // identificador de la tarea (complete / update)
    public var taskTitle: String = ""    // título actual, solo para mostrarlo
    public var list: String = ""         // lista donde se crea (create)
    public var title: String? = nil      // título nuevo (create / update)
    public var due: String? = nil        // "yyyy-MM-dd HH:mm"
    public var priority: String? = nil   // ninguna | baja | media | alta
    public var notes: String? = nil
    public var status: ProposalStatus = .pending
    // Gastos (expense / budget): se guardan en gastos.json, no en Recordatorios.
    public var amount: Int = 0
    public var category: String = ""
    public var note: String = ""
    public var expenseDate: Date? = nil

    /// «Anotar gasto»: nada se guarda hasta que confirmes la tarjeta.
    public static func expense(_ d: ExpenseDraft) -> Proposal {
        var p = Proposal(kind: .expense)
        p.amount = d.amount; p.category = d.category.rawValue; p.note = d.note; p.expenseDate = d.date
        return p
    }

    public static func budget(_ amount: Int) -> Proposal {
        var p = Proposal(kind: .budget)
        p.amount = amount
        return p
    }

    /// La orden que entiende reminders_write.py. Solo la usa la app cuando confirmas.
    public var command: [String: Any] {
        switch kind {
        case .expense, .budget:
            return [:]       // no es una orden de Recordatorios: lo guarda GastoStore al confirmar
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

    public var headline: String {
        switch kind {
        case .create: return "Crear tarea nueva"
        case .complete: return "Marcar como completada"
        case .update: return "Editar tarea"
        case .expense: return "Anotar un gasto"
        case .budget: return "Definir presupuesto mensual"
        }
    }

    /// Descripción en español, pensada para que verifiques fechas y nombres antes de confirmar.
    public var lines: [String] {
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
        case .expense:
            out.append("\(Pesos.format(amount)) · \(category)")
            if !note.isEmpty { out.append("«\(note)»") }
            if let d = expenseDate { out.append("Fecha: \(Proposal.day(d))") }
        case .budget:
            out.append("\(Pesos.format(amount)) al mes")
        }
        return out
    }

    /// «hoy», «ayer» o «jueves 19 de noviembre».
    static func day(_ d: Date, now: Date = Date()) -> String {
        let cal = Calendar.current
        if cal.isDate(d, inSameDayAs: now) { return "hoy" }
        if let y = cal.date(byAdding: .day, value: -1, to: now), cal.isDate(d, inSameDayAs: y) { return "ayer" }
        let f = DateFormatter()
        f.locale = Locale(identifier: "es_ES")
        f.dateFormat = "EEEE d 'de' MMMM"
        return f.string(from: d)
    }

    public static func pretty(_ due: String) -> String {
        guard let d = DueFormat.parse(due) else { return due }
        let f = DateFormatter()
        f.locale = Locale(identifier: "es_ES")
        f.dateFormat = "EEEE d 'de' MMMM, HH:mm"
        let s = f.string(from: d)
        return s.prefix(1).uppercased() + s.dropFirst()
    }
}
