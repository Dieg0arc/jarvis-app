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
    public enum Kind: String, Hashable { case create, complete, update, expense, income, budget, event, removeEvent, importExpenses, savings, card, moveExpenses }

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
    // Evento del Calendario (event): título en `title`, aviso de cruces en `notes`.
    public var start: Date? = nil
    public var end: Date? = nil
    // Lo leído de capturas del banco (importExpenses / savings / card): se guarda solo con tu clic.
    public var imports: [ExpenseDraft] = []
    public var cajitas: [Cajita] = []
    public var cardSummary: CardSummary? = nil
    // «La 1, 2 y 3 son del 19» (moveExpenses): compras que cambian de día. Se aplica solo con tu clic.
    public var moves: [ExpenseMove] = []

    /// «Cambiar el día de N compras»: antes → después, para revisar. No toca la hora en que se anotaron.
    public static func moveExpenses(_ moves: [ExpenseMove]) -> Proposal {
        var p = Proposal(kind: .moveExpenses)
        p.moves = moves
        return p
    }

    /// «Anotar N compras de la tarjeta»: la lista completa para revisar. `notes` lleva los avisos (en proceso, sin fecha, repetidas).
    public static func importExpenses(_ drafts: [ExpenseDraft], notes: String?) -> Proposal {
        var p = Proposal(kind: .importExpenses)
        p.imports = drafts; p.notes = notes
        return p
    }

    /// «Anotar mis cajitas»: lo que tienes ahorrado ahora mismo. `notes`: aviso si la suma no cuadra con el total de la pantalla.
    public static func savings(_ cajitas: [Cajita], notes: String? = nil) -> Proposal {
        var p = Proposal(kind: .savings)
        p.cajitas = cajitas; p.notes = notes
        return p
    }

    /// «Anotar mi tarjeta»: deuda, corte y cupo.
    public static func card(_ c: CardSummary) -> Proposal {
        var p = Proposal(kind: .card)
        p.cardSummary = c
        return p
    }

    /// «Crear evento»: nada se escribe en el Calendario hasta que confirmes la tarjeta. `clash`: con qué se cruza (si se cruza).
    public static func event(_ d: EventDraft, clash: String? = nil) -> Proposal {
        var p = Proposal(kind: .event)
        p.title = d.title; p.start = d.start; p.end = d.end; p.notes = clash
        return p
    }

    /// «Quitar de ese día»: quita UNA sola vez de un evento (los demás días de una serie no se tocan). Solo con tu clic.
    public static func removeEvent(_ e: CalEvent) -> Proposal {
        var p = Proposal(kind: .removeEvent)
        p.rid = e.id; p.title = e.title; p.start = e.start; p.end = e.end
        return p
    }

    /// «Anotar gasto»: nada se guarda hasta que confirmes la tarjeta.
    /// «Crear tarea» (con fecha opcional «yyyy-MM-dd HH:mm»): se escribe en Recordatorios solo cuando confirmes la tarjeta.
    public static func newTask(list: String, title: String, due: String?) -> Proposal {
        Proposal(kind: .create, list: list, title: title, due: due, priority: nil, notes: nil)
    }

    public static func expense(_ d: ExpenseDraft) -> Proposal {
        var p = Proposal(kind: .expense)
        p.amount = d.amount; p.category = d.category.rawValue; p.note = d.note; p.expenseDate = d.date
        return p
    }

    /// «Anotar ingreso»: plata que entró. Suma a la cajita «Mes» solo cuando confirmes la tarjeta.
    public static func income(_ d: IncomeDraft) -> Proposal {
        var p = Proposal(kind: .income)
        p.amount = d.amount; p.note = d.note; p.expenseDate = d.date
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
        case .expense, .income, .budget, .event, .removeEvent, .importExpenses, .savings, .card, .moveExpenses:
            return [:]     // no es una orden de Recordatorios: lo guarda GastoStore (gastos) o CalendarStore (evento) al confirmar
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
        case .income: return "Anotar un ingreso"
        case .budget: return "Definir presupuesto mensual"
        case .event: return "Crear evento en el Calendario"
        case .removeEvent: return "Quitar del Calendario solo ese día"
        case .importExpenses: return "Anotar \(imports.count) compras de la tarjeta"
        case .savings: return "Anotar lo que tengo ahorrado"
        case .card: return "Anotar mi tarjeta de crédito"
        case .moveExpenses: return moves.count == 1 ? "Cambiar el día de 1 compra" : "Cambiar el día de \(moves.count) compras"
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
        case .income:
            out.append("+\(Pesos.format(amount)) · se suma a la cajita Mes")
            if !note.isEmpty, note != "Ingreso" { out.append("«\(note)»") }
            if let d = expenseDate { out.append("Fecha: \(Proposal.day(d))") }
        case .budget:
            out.append("\(Pesos.format(amount)) al mes")
        case .event:
            out.append("«\(title ?? "Evento")»")
            if let s = start, let e = end {
                let cal = Calendar.current
                let m: (Date) -> Int = { cal.component(.hour, from: $0) * 60 + cal.component(.minute, from: $0) }
                let label = Proposal.dayLabel(s)
                out.append(label.prefix(1).uppercased() + label.dropFirst() + " · " + SpokenTime.say(rangeFrom: m(s), to: m(e)))
            }
            if let clash = notes, !clash.isEmpty { out.append("Ojo: \(clash)") }
        case .removeEvent:
            out.append("«\(title ?? "Evento")»")
            if let s = start, let e = end {
                let cal = Calendar.current
                let m: (Date) -> Int = { cal.component(.hour, from: $0) * 60 + cal.component(.minute, from: $0) }
                out.append("Solo " + Proposal.dayLabel(s) + " · " + SpokenTime.say(rangeFrom: m(s), to: m(e)))
            }
            out.append("Los demás días no se tocan.")
        case .importExpenses:
            let f = DateFormatter()
            f.locale = Locale(identifier: "es_ES")
            f.dateFormat = "d MMM HH:mm"
            for d in imports { out.append("\(f.string(from: d.date)) · \(d.note) · \(Pesos.format(d.amount)) · \(d.category.rawValue)") }
            out.append("Total: \(Pesos.format(imports.reduce(0) { $0 + $1.amount }))")
            if let n = notes, !n.isEmpty { out.append(n) }
        case .savings:
            for c in cajitas { out.append("\(c.name) · \(Pesos.format(Int(c.saldo.rounded())))") }
            out.append("Total ahorrado: \(Pesos.format(Int(cajitas.reduce(0) { $0 + $1.saldo }.rounded())))")
            if let n = notes, !n.isEmpty { out.append(n) }
        case .moveExpenses:
            let f = DateFormatter()
            f.locale = Locale(identifier: "es_ES")
            f.dateFormat = "d 'de' MMM"
            for m in moves { out.append("\(m.label) \(Pesos.format(m.amount)) · \(f.string(from: m.from)) → \(f.string(from: m.to))") }
            out.append("Solo cambia el día; la hora en que se anotó no se toca.")
        case .card:
            if let c = cardSummary {
                out.append("Debe \(Pesos.format(Int(c.deuda.rounded())))")
                if let cupo = c.cupo { out.append("Cupo disponible: \(Pesos.format(Int(cupo.rounded())))") }
                if let d = c.corteDia {
                    let months = ["", "enero", "febrero", "marzo", "abril", "mayo", "junio", "julio", "agosto", "septiembre", "octubre", "noviembre", "diciembre"]
                    out.append("Corte: \(d)" + (c.corteMes.map { " de \(months[min(max($0, 0), 12)])" } ?? ""))
                }
            }
        }
        return out
    }

    /// «hoy», «ayer» o «jueves 19 de noviembre».
    public static func day(_ d: Date, now: Date = Date()) -> String {
        let cal = Calendar.current
        if cal.isDate(d, inSameDayAs: now) { return "hoy" }
        if let y = cal.date(byAdding: .day, value: -1, to: now), cal.isDate(d, inSameDayAs: y) { return "ayer" }
        if let t = cal.date(byAdding: .day, value: 1, to: now), cal.isDate(d, inSameDayAs: t) { return "mañana" }
        let f = DateFormatter()
        f.locale = Locale(identifier: "es_ES")
        f.dateFormat = "EEEE d 'de' MMMM"
        return f.string(from: d)
    }

    /// «mañana (sábado 21 de noviembre)»: «hoy / mañana / ayer» con la fecha exacta al lado, para que después de medianoche
    /// no haya duda de qué día es «mañana». Otro día: «viernes 20 de noviembre».
    public static func dayLabel(_ d: Date, now: Date = Date()) -> String {
        let base = day(d, now: now)
        guard ["hoy", "mañana", "ayer"].contains(base) else { return base }
        let f = DateFormatter()
        f.locale = Locale(identifier: "es_ES")
        f.dateFormat = "EEEE d 'de' MMMM"
        return "\(base) (\(f.string(from: d)))"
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
