import Foundation

/// Resumen del día: primero los hechos (calculados por código, sin inventar nada) y después,
/// aparte, un plan que redacta el modelo usando solo esos mismos hechos.
public enum Briefing {
    private static func hm(_ d: Date) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "HH:mm"
        return f.string(from: d)
    }

    public struct Groups {
        public var overdue: [TaskItem] = []
        public var today: [TaskItem] = []
        public var undated: [TaskItem] = []
        public var later: [TaskItem] = []
    }

    public static func group(_ tasks: [TaskItem], now: Date) -> Groups {
        let cal = Calendar.current
        var g = Groups()
        for t in tasks where !t.done {
            guard let d = t.due else { g.undated.append(t); continue }
            if cal.isDate(d, inSameDayAs: now) { g.today.append(t) }
            else if d < now { g.overdue.append(t) }
            else { g.later.append(t) }
        }
        let byDue: (TaskItem, TaskItem) -> Bool = { ($0.due ?? .distantFuture) < ($1.due ?? .distantFuture) }
        g.overdue.sort(by: byDue)
        g.today.sort(by: byDue)
        return g
    }

    private static func taskLine(_ t: TaskItem, now: Date) -> String {
        var s = "• \(t.title)"
        if t.high { s += " (prioridad alta)" }
        if let d = t.due {
            if Calendar.current.isDate(d, inSameDayAs: now) {
                // Una tarea de hoy sin hora real aparece a las 00:00; solo mostramos horas con sentido.
                let c = Calendar.current.dateComponents([.hour, .minute], from: d)
                if (c.hour ?? 0) != 0 || (c.minute ?? 0) != 0 { s += " — \(hm(d))" }
            } else {
                s += " — venció el \(shortDay(d))"
            }
        }
        return s
    }

    /// Mensaje inmediato con la agenda, los huecos y las tareas. No usa el modelo.
    /// `greeting`: con saludo y fecha (la primera vez del día, al abrir la app). Si lo pides tú («¿qué tengo hoy?») ya están hablando:
    /// va directo, «Señor, para hoy tiene: …», sin volver a saludar.
    public static func facts(now: Date, tasks: [TaskItem], events: [CalEvent], slots: [FreeSlots.Slot],
                      calendar: CalendarAccess, greeting: Bool = true) -> String {
        let g = group(tasks, now: now)
        var out = greeting ? "\(greetingText(now)), señor. Hoy es \(spanishDate(now).lowercased()).\n" : ""

        if greeting { out += "\n**Agenda de hoy**\n" }
        switch calendar {
        case .denied:
            out += "No tengo permiso para leer tu calendario. Actívalo en Ajustes del Sistema → Privacidad y seguridad → Calendarios.\n"
        case .unknown:
            out += "Aún no he podido leer tu calendario.\n"
        case .granted:
            if events.isEmpty {
                out += greeting ? "Sin eventos hoy.\n" : "Señor, para hoy no tiene nada en la agenda.\n"
            } else {
                if !greeting { out += "Señor, para hoy tiene:\n" }
                for e in events {
                    out += e.allDay ? "• Todo el día — \(e.title)\n" : "• \(hm(e.start))–\(hm(e.end)) — \(e.title)\n"
                }
                if slots.isEmpty {
                    out += greeting ? "No te queda ningún hueco libre de 30 min o más.\n" : "No le queda ningún hueco libre de 30 min o más.\n"
                } else {
                    out += "Libre: " + slots.map { "\(hm($0.start))–\(hm($0.end))" }.joined(separator: ", ") + "\n"
                }
            }
        }

        let pending = g.overdue.count + g.today.count + g.undated.count + g.later.count
        if pending == 0 {
            out += greeting ? "\n**Tareas**\nNo tienes tareas pendientes.\n" : "\nNo tiene tareas pendientes.\n"
            return out
        }
        func block(_ title: String, _ items: [TaskItem]) {
            guard !items.isEmpty else { return }
            out += "\n**\(title)** (\(items.count))\n"
            for t in items.prefix(6) { out += taskLine(t, now: now) + "\n" }
            if items.count > 6 { out += "… y \(items.count - 6) más.\n" }
        }
        block("Vencidas", g.overdue)
        block("Para hoy", g.today)
        block("Sin fecha", g.undated)
        return out
    }

    /// «¿Qué tengo mañana?»: «Señor, para mañana tiene: …». `events` trae varios días (la semana); aquí solo cuentan los de mañana.
    public static func tomorrow(now: Date, tasks: [TaskItem], events: [CalEvent], calendar: CalendarAccess) -> String {
        let cal = Calendar.current
        guard let day = cal.date(byAdding: .day, value: 1, to: cal.startOfDay(for: now)),
              let next = cal.date(byAdding: .day, value: 1, to: day) else { return "No pude calcular mañana, señor." }
        var out = ""
        switch calendar {
        case .denied: out = "No tengo permiso para leer su calendario, señor. Actívelo en Ajustes del Sistema → Privacidad y seguridad → Calendarios.\n"
        case .unknown: out = "Aún no he podido leer su calendario, señor.\n"
        case .granted:
            let mine = events.filter { $0.start < next && $0.end > day }.sorted { $0.start < $1.start }
            if mine.isEmpty { out = "Señor, para mañana no tiene nada en la agenda.\n" }
            else {
                out = "Señor, para mañana tiene:\n"
                for e in mine { out += e.allDay ? "• Todo el día — \(e.title)\n" : "• \(hm(e.start))–\(hm(e.end)) — \(e.title)\n" }
            }
        }
        let due = tasks.filter { !$0.done && ($0.due.map { $0 >= day && $0 < next } ?? false) }
        if !due.isEmpty {
            out += "\nY estas tareas vencen mañana:\n" + due.prefix(6).map { "• \($0.title)" }.joined(separator: "\n") + "\n"
        }
        return out
    }

    /// Un bloque del plan: una tarea puesta en un hueco real del calendario.
    public struct PlanBlock: Identifiable, Hashable {
        public let task: TaskItem
        public let start: Date
        public let end: Date
        public let tight: Bool     // se recortó para que cupiera
        public let warnDue: Bool   // terminaría después de su hora de vencimiento
        public var id: String { task.id }
        public var minutes: Int { Int(end.timeIntervalSince(start) / 60) }
    }

    /// Orden recomendado: vencidas, de hoy, prioridad alta sin fecha, el resto (máximo 8).
    public static func ordered(_ tasks: [TaskItem], now: Date) -> [TaskItem] {
        let g = group(tasks, now: now)
        return Array((g.overdue + g.today + g.undated.filter { $0.high } + g.undated.filter { !$0.high }).prefix(8))
    }

    /// Reparte las tareas en los huecos libres, por código (no lo inventa el modelo).
    /// Duración estimada: 60 min si es vencida o de prioridad alta, 45 si es de hoy, 30 en otro caso.
    public static func schedule(now: Date, tasks: [TaskItem], slots: [FreeSlots.Slot])
        -> (blocks: [PlanBlock], left: [TaskItem]) {
        let g = group(tasks, now: now)
        func minutes(_ t: TaskItem) -> Int {
            if t.high || g.overdue.contains(where: { $0.id == t.id }) { return 60 }
            return g.today.contains(where: { $0.id == t.id }) ? 45 : 30
        }
        func length(_ s: (start: Date, end: Date)) -> Int { Int(s.end.timeIntervalSince(s.start) / 60) }

        var free = slots.map { (start: $0.start, end: $0.end) }
        var blocks: [PlanBlock] = []
        var left: [TaskItem] = []
        for t in ordered(tasks, now: now) {
            var need = minutes(t)
            var idx = free.firstIndex { length($0) >= need }
            var tight = false
            if idx == nil, let big = free.indices.max(by: { length(free[$0]) < length(free[$1]) }), length(free[big]) >= 25 {
                idx = big
                need = length(free[big])
                tight = true
            }
            guard let k = idx else { left.append(t); continue }
            let start = free[k].start
            let end = start.addingTimeInterval(Double(need) * 60)
            free[k].start = end
            var warn = false
            if let d = t.due, Calendar.current.isDate(d, inSameDayAs: now), end > d {
                let c = Calendar.current.dateComponents([.hour, .minute], from: d)
                warn = (c.hour ?? 0) != 0 || (c.minute ?? 0) != 0
            }
            blocks.append(PlanBlock(task: t, start: start, end: end, tight: tight, warnDue: warn))
        }
        return (blocks, left)
    }

    /// Plan en texto para el chat.
    public static func plan(now: Date, tasks: [TaskItem], slots: [FreeSlots.Slot], calendarKnown: Bool)
        -> (text: String, first: TaskItem?) {
        let list = ordered(tasks, now: now)
        guard var first = list.first else { return ("", nil) }

        var out = ""
        if !calendarKnown || slots.isEmpty {
            // Sin calendario o sin huecos: solo el orden recomendado, sin horas.
            for (i, t) in list.enumerated() { out += "\(i + 1). \(t.title)\n" }
            if calendarKnown { out += "(No te queda ningún hueco libre hoy.)\n" }
        } else {
            let r = schedule(now: now, tasks: tasks, slots: slots)
            let byTime = r.blocks.sorted { $0.start < $1.start }
            if let firstBlock = byTime.first { first = firstBlock.task }
            for b in byTime {
                var line = "\(hm(b.start))–\(hm(b.end)) · \(b.task.title) (\(b.minutes) min\(b.tight ? ", ajustado" : ""))"
                if b.warnDue, let d = b.task.due { line += " — ojo: vence a las \(hm(d))" }
                out += line + "\n"
            }
            if !r.left.isEmpty { out += "No caben hoy: " + r.left.map { $0.title }.joined(separator: ", ") + ".\n" }
        }
        out += "\n¿Empezamos con «\(first.title)»?"
        return (out, first)
    }
}
