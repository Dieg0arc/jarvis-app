import Foundation

/// La libreta personal: tus cobros mensuales, tus clases y tu gimnasio. Vive en `vida.json` (en openjarvis-local,
/// fuera de git) y aquí solo se calcula con ella: qué se cobra pronto, qué clase tienes ahora, qué toca hoy.
/// Es lógica pura (solo Foundation): no abre nada, no habla, no escribe.
///
/// vida.json:
/// { "universidad_automatica": true,
///   "suscripciones": [ {"nombre":"iCloud","valor":12900,"moneda":"COP","dia":21} ],
///   "clases":        [ {"nombre":"Ética","dia":"mie","inicio":"18:00","fin":"20:00"} ],
///   "gimnasio":      [ {"nombre":"Pechito","dia":"lun","inicio":"14:00","fin":"16:00"} ] }
public struct LifeBook: Codable, Equatable, Sendable {
    /// Un cobro que se repite cada mes el mismo día.
    public struct Subscription: Codable, Equatable, Sendable {
        public var name: String
        public var amount: Double
        public var currency: String
        /// Día del mes (si el mes es más corto, se cobra el último día).
        public var day: Int

        public init(name: String, amount: Double, currency: String = "COP", day: Int) {
            self.name = name; self.amount = amount; self.currency = currency; self.day = day
        }
        enum CodingKeys: String, CodingKey { case name = "nombre", amount = "valor", currency = "moneda", day = "dia" }
    }

    /// Una clase o una sesión de gimnasio de cada semana.
    public struct Slot: Codable, Equatable, Sendable {
        public var name: String
        /// «lun», «mar», «mie», «jue», «vie», «sab», «dom».
        public var dayCode: String
        /// «17:30»
        public var start: String
        public var end: String

        public init(name: String, dayCode: String, start: String, end: String) {
            self.name = name; self.dayCode = dayCode; self.start = start; self.end = end
        }
        enum CodingKeys: String, CodingKey { case name = "nombre", dayCode = "dia", start = "inicio", end = "fin" }

        /// 1 = domingo … 7 = sábado (como `Calendar`).
        public var weekday: Int? { LifeBook.weekdays[dayCode.lowercased()] }
        public var startMinutes: Int? { LifeBook.minutes(start) }
        public var endMinutes: Int? { LifeBook.minutes(end) }
    }

    /// Un cobro ya calculado para una fecha concreta.
    public struct Charge: Equatable, Sendable {
        public let name: String
        public let money: String
        public let date: Date
        public let daysUntil: Int
    }

    /// ¿Abrir Moodle, Q10 y GitHub solo cuando empieza una clase? (Con «ejecuta universidad» siempre se abren.)
    public var autoUniversity: Bool
    public var subscriptions: [Subscription]
    /// Tus materias: SOLO los eventos del calendario con estos nombres cuentan como clase. Lo demás (gym…) son actividades.
    public var subjects: [String]
    public var classes: [Slot]
    public var gym: [Slot]

    public init(autoUniversity: Bool = true, subscriptions: [Subscription] = [], subjects: [String]? = nil,
                classes: [Slot] = [], gym: [Slot] = []) {
        self.autoUniversity = autoUniversity
        self.subscriptions = subscriptions
        self.subjects = subjects ?? Array(Set(classes.map { $0.name })).sorted()
        self.classes = classes
        self.gym = gym
    }

    enum CodingKeys: String, CodingKey {
        case autoUniversity = "universidad_automatica", subscriptions = "suscripciones", subjects = "materias",
             classes = "clases", gym = "gimnasio"
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        autoUniversity = try c.decodeIfPresent(Bool.self, forKey: .autoUniversity) ?? true
        subscriptions = try c.decodeIfPresent([Subscription].self, forKey: .subscriptions) ?? []
        classes = try c.decodeIfPresent([Slot].self, forKey: .classes) ?? []
        gym = try c.decodeIfPresent([Slot].self, forKey: .gym) ?? []
        subjects = try c.decodeIfPresent([String].self, forKey: .subjects) ?? Array(Set(classes.map { $0.name })).sorted()
    }

    public static func decode(_ data: Data) -> LifeBook? { try? JSONDecoder().decode(LifeBook.self, from: data) }

    // MARK: Días y horas

    static let weekdays = ["dom": 1, "lun": 2, "mar": 3, "mie": 4, "jue": 5, "vie": 6, "sab": 7]
    static let dayNames = ["", "domingo", "lunes", "martes", "miércoles", "jueves", "viernes", "sábado"]
    static let monthNames = ["", "enero", "febrero", "marzo", "abril", "mayo", "junio", "julio", "agosto", "septiembre",
                             "octubre", "noviembre", "diciembre"]

    static func minutes(_ hhmm: String) -> Int? {
        let p = hhmm.split(separator: ":").compactMap { Int($0) }
        guard p.count == 2, (0...23).contains(p[0]), (0...59).contains(p[1]) else { return nil }
        return p[0] * 60 + p[1]
    }

    /// «5:30», «6», con «pm»/«am» aparte.
    private static func clock(_ m: Int) -> (text: String, period: String) {
        let h = m / 60, min = m % 60
        let h12 = h % 12 == 0 ? 12 : h % 12
        return (min == 0 ? "\(h12)" : "\(h12):" + (min < 10 ? "0\(min)" : "\(min)"), h < 12 ? "am" : "pm")
    }

    /// «5:30 a 7:30 pm» · «11:30 am a 1 pm».
    public static func range(_ s: Slot) -> String {
        guard let a = s.startMinutes, let b = s.endMinutes else { return "" }
        let x = clock(a), y = clock(b)
        return x.period == y.period ? "\(x.text) a \(y.text) \(y.period)" : "\(x.text) \(x.period) a \(y.text) \(y.period)"
    }

    /// «6 pm»
    public static func at(_ minutes: Int) -> String { let c = clock(minutes); return "\(c.text) \(c.period)" }

    // MARK: El calendario manda

    private static func plain(_ s: String) -> String {
        Intent.fold(s).lowercased().trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// ¿Este evento es una de tus materias? El título es igual al nombre, o empieza con él y sigue algo que no es letra
    /// ni número («Ética - parcial» sí; «Electiva II» NO es «Electiva I»).
    public func isSubject(_ title: String) -> Bool {
        let t = Self.plain(title)
        return subjects.contains { s in
            let n = Self.plain(s)
            guard !n.isEmpty, t.hasPrefix(n) else { return false }
            let rest = t.dropFirst(n.count)
            return rest.isEmpty || !(rest.first!.isLetter || rest.first!.isNumber)
        }
    }

    /// «Gym - Pechito», «Gimnasio…»
    public static func isGym(_ title: String) -> Bool {
        let t = plain(title)
        for p in ["gym", "gimnasio"] where t.hasPrefix(p) {
            let rest = t.dropFirst(p.count)
            if rest.isEmpty || !(rest.first!.isLetter || rest.first!.isNumber) { return true }
        }
        return false
    }

    private static let dayCodes = ["", "dom", "lun", "mar", "mie", "jue", "vie", "sab"]

    private static func slot(_ e: CalEvent, _ calendar: Calendar) -> Slot {
        func hhmm(_ d: Date) -> String {
            let c = calendar.dateComponents([.hour, .minute], from: d)
            return String(format: "%02d:%02d", c.hour ?? 0, c.minute ?? 0)
        }
        let sameDay = calendar.isDate(e.end, inSameDayAs: e.start)
        return Slot(name: e.title, dayCode: dayCodes[calendar.component(.weekday, from: e.start)],
                    start: hhmm(e.start), end: sameDay ? hhmm(e.end) : "23:59")
    }

    /// La libreta con tus clases y tu gimnasio sacados del CALENDARIO (los próximos 7 días): lo que ahí cambies, Jarvis lo sabe.
    /// Si el calendario no trae nada, se queda con lo anotado en vida.json.
    public func withCalendar(_ events: [CalEvent], now: Date, calendar: Calendar = .current) -> LifeBook {
        guard !events.isEmpty else { return self }
        let from = calendar.startOfDay(for: now)
        let to = calendar.date(byAdding: .day, value: 7, to: from) ?? from
        var copy = self
        copy.classes = []
        copy.gym = []
        for e in events.sorted(by: { $0.start < $1.start }) where !e.allDay && e.start >= from && e.start < to {
            if isSubject(e.title) { copy.classes.append(Self.slot(e, calendar)) }
            else if Self.isGym(e.title) { copy.gym.append(Self.slot(e, calendar)) }
        }
        return copy
    }

    // MARK: Cobros

    /// Cobros de cada suscripción: la próxima vez que caen (hoy cuenta), ordenados del más cercano al más lejano.
    public func charges(now: Date, calendar: Calendar = .current) -> [Charge] {
        let today = calendar.startOfDay(for: now)
        func date(_ day: Int, inMonthOf ref: Date) -> Date {
            let days = calendar.range(of: .day, in: .month, for: ref)?.count ?? 28
            var c = calendar.dateComponents([.year, .month], from: ref)
            c.day = min(max(day, 1), days)
            return calendar.date(from: c) ?? ref
        }
        return subscriptions.map { s in
            var d = date(s.day, inMonthOf: today)
            if d < today, let next = calendar.date(byAdding: .month, value: 1, to: today) { d = date(s.day, inMonthOf: next) }
            let left = calendar.dateComponents([.day], from: today, to: d).day ?? 0
            return Charge(name: s.name, money: Self.money(s.amount, s.currency), date: d, daysUntil: left)
        }.sorted { ($0.date, $0.name) < ($1.date, $1.name) }
    }

    /// Lo que se te cobra desde hoy (cuenta) hasta ANTES de `until` (el día de cobro entra plata nueva, así que ese día no se resta).
    /// `cop` suma los de pesos; los de otra moneda (dólares) no se convierten sin inventar una tasa: van aparte en `otraMoneda`.
    /// `paid`: los gastos anotados; una suscripción que ya anotaste como pagada («ya pagué iCloud») no se cuenta como pendiente.
    public func pendingCharges(now: Date, before until: Date, paid: [Gasto] = [], calendar: Calendar = .current)
        -> (cop: Double, detalle: [String], otraMoneda: [String]) {
        let today = calendar.startOfDay(for: now)
        var cop = 0.0, detalle: [String] = [], otra: [String] = []
        for s in subscriptions {
            let days = calendar.range(of: .day, in: .month, for: today)?.count ?? 28
            var c = calendar.dateComponents([.year, .month], from: today)
            c.day = min(max(s.day, 1), days)
            var d = calendar.date(from: c) ?? today
            if d < today, let next = calendar.date(byAdding: .month, value: 1, to: today) {
                let nd = calendar.range(of: .day, in: .month, for: next)?.count ?? 28
                var nc = calendar.dateComponents([.year, .month], from: next)
                nc.day = min(max(s.day, 1), nd)
                d = calendar.date(from: nc) ?? d
            }
            guard d < until else { continue }
            if PaidSubscription.isPaid(s, gastos: paid, dueOn: d, calendar: calendar) { continue }
            if s.currency.uppercased() == "COP" || s.currency.isEmpty {
                cop += s.amount
                detalle.append("\(s.name) \(Self.money(s.amount, s.currency))")
            } else {
                otra.append("\(s.name) \(Self.money(s.amount, s.currency))")
            }
        }
        return (cop, detalle, otra)
    }

    /// ¿Este recordatorio es una de tus suscripciones («Crunchy» = Crunchyroll)? Entonces es un cobro, no una tarea.
    /// Cuenta si el título es igual al nombre, o casi (el uno empieza con el otro y difieren en 4 letras o menos).
    public func isSubscription(title: String) -> Bool {
        let t = Intent.fold(title).lowercased().trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty else { return false }
        return subscriptions.contains { s in
            let n = Intent.fold(s.name).lowercased().trimmingCharacters(in: .whitespacesAndNewlines)
            let (short, long) = t.count <= n.count ? (t, n) : (n, t)
            return short.count >= 4 && long.hasPrefix(short) && long.count - short.count <= 4
        }
    }

    /// ¿Este recordatorio es el pago de la tarjeta de crédito («Tarjeta Credito», «Pagar tarjeta de crédito»)?
    /// Esa tarjeta ya la cuida la pestaña Gastos (corte, deuda, avisos): es un cobro, no una tarea.
    public static func isCardCharge(title: String) -> Bool {
        let t = Intent.fold(title).lowercased()
        return t.contains("tarjeta") && t.contains("credito")
    }

    /// «$12.900» · «20 dólares».
    public static func money(_ amount: Double, _ currency: String) -> String {
        if currency.uppercased() == "USD" {
            let whole = amount == amount.rounded()
            return whole ? "\(Int(amount)) dólares" : String(format: "%.2f dólares", amount)
        }
        return "$" + grouped(Int(amount.rounded()))
    }

    static func grouped(_ n: Int) -> String {
        var s = String(abs(n)), out = ""
        while s.count > 3 { out = "." + s.suffix(3) + out; s.removeLast(3) }
        return (n < 0 ? "-" : "") + s + out
    }

    /// Lo que sale cada mes: pesos por un lado y dólares por otro.
    public func monthlyTotal() -> String {
        let cop = subscriptions.filter { $0.currency.uppercased() != "USD" }.reduce(0) { $0 + $1.amount }
        let usd = subscriptions.filter { $0.currency.uppercased() == "USD" }.reduce(0) { $0 + $1.amount }
        var parts: [String] = []
        if cop > 0 { parts.append(Self.money(cop, "COP")) }
        if usd > 0 { parts.append(Self.money(usd, "USD")) }
        return parts.joined(separator: " y ")
    }

    /// El aviso de cobros: SOLO los que caen hoy o dentro de 2 días. Nil si no hay ninguno.
    public func billingAlert(now: Date, calendar: Calendar = .current) -> String? {
        let all = charges(now: now, calendar: calendar)
        let today = all.filter { $0.daysUntil == 0 }
        let soon = all.filter { $0.daysUntil == 2 }
        func line(_ list: [Charge], _ one: String, _ many: String) -> String {
            let names = list.map { "\($0.name) (\($0.money))" }
            return (list.count == 1 ? one : many) + DayBrief.list(names, max: 6) + "."
        }
        var parts: [String] = []
        if !today.isEmpty { parts.append(line(today, "Hoy se cobra ", "Hoy se cobran ")) }
        if !soon.isEmpty { parts.append(line(soon, "En 2 días se cobra ", "En 2 días se cobran ")) }
        guard !parts.isEmpty else { return nil }
        return "Cobros, señor. " + parts.joined(separator: " ") + " Deje saldo en la tarjeta."
    }

    /// La lista completa de cobros, para «¿qué suscripciones tengo y cuándo las pago?».
    public func chargesText(now: Date, calendar: Calendar = .current) -> String {
        let all = charges(now: now, calendar: calendar)
        guard !all.isEmpty else { return "No tengo suscripciones anotadas, señor." }
        let rows = all.map { c -> String in
            let d = calendar.dateComponents([.day, .month], from: c.date)
            let when = c.daysUntil == 0 ? "hoy" : c.daysUntil == 1 ? "mañana"
                : "el \(d.day ?? 0) de \(Self.monthNames[d.month ?? 0]) (en \(c.daysUntil) días)"
            return "• \(c.name): \(c.money), \(when)"
        }
        return "Tiene \(all.count) suscripciones, señor:\n" + rows.joined(separator: "\n") + "\nEn total: \(monthlyTotal()) al mes."
    }

    // MARK: Clases y gimnasio

    private func slots(_ list: [Slot], on day: Date, calendar: Calendar) -> [Slot] {
        let wd = calendar.component(.weekday, from: day)
        return list.filter { $0.weekday == wd && $0.startMinutes != nil && $0.endMinutes != nil }
            .sorted { ($0.startMinutes ?? 0) < ($1.startMinutes ?? 0) }
    }

    public func classes(on day: Date, calendar: Calendar = .current) -> [Slot] { slots(classes, on: day, calendar: calendar) }
    public func gym(on day: Date, calendar: Calendar = .current) -> [Slot] { slots(gym, on: day, calendar: calendar) }

    /// La clase en la que estás: desde 10 minutos antes de que empiece hasta que termina.
    public func currentClass(now: Date, calendar: Calendar = .current, leadMinutes: Int = 10) -> Slot? {
        let m = calendar.component(.hour, from: now) * 60 + calendar.component(.minute, from: now)
        return classes(on: now, calendar: calendar).first { ($0.startMinutes ?? 0) - leadMinutes <= m && m < ($0.endMinutes ?? 0) }
    }

    /// La próxima clase que empieza (hoy más tarde o en los próximos 7 días) y el día en que cae.
    public func nextClass(after now: Date, calendar: Calendar = .current) -> (slot: Slot, day: Date)? {
        let today = calendar.startOfDay(for: now)
        let m = calendar.component(.hour, from: now) * 60 + calendar.component(.minute, from: now)
        for i in 0..<8 {
            guard let day = calendar.date(byAdding: .day, value: i, to: today) else { continue }
            if let s = classes(on: day, calendar: calendar).first(where: { i > 0 || ($0.startMinutes ?? 0) > m }) { return (s, day) }
        }
        return nil
    }

    /// Lo que se escribe en el chat (nunca se dice en voz) cuando se detecta una clase.
    /// `alreadyOpen` = los nombres («Moodle», «Q10», «GitHub») que ya estaban abiertos: esos no se abren de nuevo y el aviso lo dice.
    public func classNotice(_ s: Slot, now: Date, calendar: Calendar = .current, alreadyOpen: [String] = []) -> String {
        let m = calendar.component(.hour, from: now) * 60 + calendar.component(.minute, from: now)
        let tail = Self.openingText(alreadyOpen: alreadyOpen)
        if m < (s.startMinutes ?? 0) {
            return "Su clase «\(s.name)» empieza a las \(Self.at(s.startMinutes ?? 0)), señor. \(tail)"
        }
        return "Está en clase de «\(s.name)» (\(Self.range(s))), señor. \(tail)"
    }

    /// «Le abro Moodle, Q10 y GitHub.» · «Ya tiene Moodle, Q10 y GitHub abiertos.» · «Le abro Q10; ya tenía abiertos Moodle y GitHub.»
    public static func openingText(alreadyOpen: [String]) -> String {
        let all = ["Moodle", "Q10", "GitHub"]
        let have = all.filter { alreadyOpen.contains($0) }
        let need = all.filter { !alreadyOpen.contains($0) }
        func join(_ xs: [String]) -> String { xs.count <= 1 ? (xs.first ?? "") : xs.dropLast().joined(separator: ", ") + " y " + xs.last! }
        if have.isEmpty { return "Le abro \(join(need))." }
        if need.isEmpty { return "Ya tiene \(join(have)) abiertos." }
        return "Le abro \(join(need)); ya tenía \(have.count == 1 ? "abierto" : "abiertos") \(join(have))."
    }

    /// «Gestión de Proyectos de Software de 5:30 a 7:30 pm y Ética de 6 a 8 pm»
    public static func describe(_ slots: [Slot]) -> String {
        DayBrief.list(slots.map { "\($0.name) de \(range($0))" }, max: 6)
    }

    /// El resumen de tu día en la libreta, para la primera vez que abres Jarvis: cobros cercanos, clases y gimnasio.
    public func opening(now: Date, calendar: Calendar = .current) -> String? {
        var lines: [String] = []
        if let b = billingAlert(now: now, calendar: calendar) { lines.append(b) }
        let c = classes(on: now, calendar: calendar), g = gym(on: now, calendar: calendar)
        if !c.isEmpty { lines.append("Hoy tiene clase: " + Self.describe(c) + ".") }
        if !g.isEmpty { lines.append("Gimnasio de hoy: " + Self.describe(g) + ".") }
        return lines.isEmpty ? nil : lines.joined(separator: "\n")
    }
}
