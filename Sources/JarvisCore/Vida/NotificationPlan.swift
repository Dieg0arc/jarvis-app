import Foundation

/// Un aviso que el Mac debe mostrar a una hora exacta, aunque Jarvis esté cerrado.
public struct PlannedNotice: Equatable, Hashable, Sendable {
    /// Estable: el mismo aviso siempre tiene el mismo id (así no se duplica al recalcular).
    public let id: String
    public let title: String
    public let body: String
    public let fire: Date

    public init(id: String, title: String, body: String, fire: Date) {
        self.id = id; self.title = title; self.body = body; self.fire = fire
    }
}

/// Qué avisos de reloj programar: clase por empezar, corte de la tarjeta, cobros de suscripciones y tareas con hora.
/// Es pura: recibe tus datos ya cargados y devuelve la lista; quien la usa se la entrega al Mac. No lee ni escribe nada.
public enum NotificationPlan {
    /// El Mac guarda como máximo 64 avisos pendientes por app: nos quedamos con los más cercanos y dejamos sitio
    /// (hasta ~18) a los de un pomodoro de 8 horas.
    public static let maxPending = 45
    public static let classLeadMinutes = 10
    public static let classDays = 7
    public static let moneyDays = 35
    public static let taskDays = 14
    /// Hora del día (9 am) a la que salen los avisos de plata y las tareas sin hora.
    public static let morningHour = 9

    public static func build(now: Date, life: LifeBook?, dinero: DineroBook?, gastos: [Gasto], tasks: [TaskItem],
                             calendar cal: Calendar = .current) -> [PlannedNotice] {
        var out: [PlannedNotice] = []
        let today = cal.startOfDay(for: now)

        func at(_ day: Date, hour: Int, minute: Int = 0) -> Date { cal.date(bySettingHour: hour, minute: minute, second: 0, of: day) ?? day }
        func key(_ d: Date) -> String {
            let c = cal.dateComponents([.year, .month, .day], from: d)
            return String(format: "%04d%02d%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
        }
        func add(_ id: String, _ title: String, _ body: String, _ fire: Date, within days: Int) {
            guard fire > now, let limit = cal.date(byAdding: .day, value: days, to: today), fire < limit else { return }
            out.append(PlannedNotice(id: id, title: title, body: body, fire: fire))
        }

        // 1. Clases: 10 minutos antes de empezar.
        if let life {
            for i in 0..<classDays {
                guard let day = cal.date(byAdding: .day, value: i, to: today) else { continue }
                for s in life.classes(on: day, calendar: cal) {
                    guard let start = s.startMinutes else { continue }
                    let fire = at(day, hour: 0).addingTimeInterval(TimeInterval((start - classLeadMinutes) * 60))
                    add("clase-\(key(day))-\(s.name)-\(s.start)", "Clase en \(classLeadMinutes) minutos",
                        "«\(s.name)» · \(LifeBook.range(s))", fire, within: classDays)
                }
            }
        }

        // 2. Corte de la tarjeta: `avisoDias` antes y el mismo día, a las 9 am.
        if let dinero, let cut = dinero.nextCut(from: now, calendar: cal) {
            let cutDay = cal.startOfDay(for: cut)
            let debt = dinero.tarjeta.map { Int($0.deuda.rounded()) } ?? 0
            let tail = debt > 0 ? " Debe \(Pesos.format(debt)). No olvide pagarla." : " Revise su deuda antes del corte."
            for offset in Set([dinero.avisoDias, 0]).sorted(by: >) {
                guard let day = cal.date(byAdding: .day, value: -offset, to: cutDay) else { continue }
                let title = offset == 0 ? "Hoy corta su tarjeta" : offset == 1 ? "Mañana corta su tarjeta" : "Su tarjeta corta en \(offset) días"
                add("tarjeta-\(key(cutDay))-\(offset)", title, "Tarjeta de crédito." + tail, at(day, hour: morningHour), within: moneyDays)
            }
        }

        // 3. Cobros de suscripciones: 2 días antes y el mismo día (si ya la pagaste, no avisa).
        if let life {
            for c in life.charges(now: now, calendar: cal) {
                if let s = life.subscriptions.first(where: { $0.name == c.name }),
                   PaidSubscription.isPaid(s, gastos: gastos, dueOn: c.date, calendar: cal) { continue }
                for offset in [2, 0] {
                    guard let day = cal.date(byAdding: .day, value: -offset, to: cal.startOfDay(for: c.date)) else { continue }
                    let title = offset == 0 ? "Hoy se cobra \(c.name)" : "En 2 días se cobra \(c.name)"
                    add("cobro-\(c.name)-\(key(c.date))-\(offset)", title, c.money + ".", at(day, hour: morningHour), within: moneyDays)
                }
            }
        }

        // 4. Tareas: a su hora; si solo tienen día (00:00), a las 9 am de ese día.
        for t in tasks where !t.done {
            guard let due = t.due else { continue }
            let c = cal.dateComponents([.hour, .minute], from: due)
            let hasTime = (c.hour ?? 0) != 0 || (c.minute ?? 0) != 0
            let fire = hasTime ? due : at(cal.startOfDay(for: due), hour: morningHour)
            add("tarea-\(t.id)", "Tarea", t.title, fire, within: taskDays)
        }

        return Array(out.sorted { $0.fire == $1.fire ? $0.id < $1.id : $0.fire < $1.fire }.prefix(maxPending))
    }
}
