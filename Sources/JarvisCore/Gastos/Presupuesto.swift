import Foundation

// MARK: - «¿Cuánto puedo gastar?»: lo que de verdad te queda, con tus tres cajitas
//
// Tus tres cajitas del banco: «Fondo de emergencia – NO TOCAR», «Ahorro metas» y «Mes» (la plata neta para gastar en el mes).
// La tarjeta de crédito se paga de «Mes», así que lo disponible es:
//
//     disponible = lo que hay en «Mes» − lo que debes en la tarjeta − lo que gastaste y anotaste DESPUÉS de actualizar
//     por día    = disponible ÷ los días que faltan hasta tu fecha de cobro
//
// El fondo de emergencia y el ahorro NO entran: no se tocan. Puro: solo Foundation.

public enum CajitaRole: String, Sendable, Hashable { case mes, ahorro, emergencia }

public struct Disponible: Equatable, Sendable {
    public var mes: Double              // lo que hay en la cajita de gastar
    public var deuda: Double            // lo que debes en la tarjeta (se paga de ahí)
    public var hayTarjeta: Bool
    public var gastado: Double          // lo anotado después de la última actualización
    public var fijos: Double = 0        // suscripciones y pagos fijos en pesos que caen ANTES del cobro (ej. iCloud mañana)
    public var fijosDetalle: [String] = []      // «iCloud $12.900»
    public var fijosOtraMoneda: [String] = []   // los que están en dólares: no se suman (no invento una tasa)
    public var ingresado: Double = 0    // plata que entró (y anotaste) DESPUÉS de actualizar las cajitas: suma a «Mes»
    public var cuenta: Double = 0       // plata suelta en tus cuentas (fuera de las cajitas): también se puede gastar
    public var disponible: Double       // mes + ingresado − deuda − gastado − fijos (puede ser negativo)
    public var cobro: Date?             // próxima fecha de cobro
    public var dias: Int                // días que faltan hasta el cobro, contando hoy (mínimo 1)
    public var hoyEsCobro: Bool
    public var porDia: Double?          // nil si no se sabe el cobro, es hoy el cobro, o ya no alcanza
}

public enum Presupuesto {
    private static func peso(_ v: Double) -> String { Pesos.format(Int(v.rounded())) }

    /// Qué papel juega una cajita, por su nombre: «Fondo de emergencia – NO TOCAR», «Ahorro metas», «Mes».
    public static func role(of c: Cajita) -> CajitaRole? {
        let words = MorningRoutine.words(c.name)
        if words.contains("emergencia") || words.contains("fondo") || (words.contains("no") && words.contains("tocar")) { return .emergencia }
        if words.contains("mes") { return .mes }
        if words.contains("ahorro") || words.contains("ahorros") || words.contains("metas") { return .ahorro }
        return nil
    }

    public static func mesCajita(_ book: DineroBook) -> Cajita? { book.cajitas.first { role(of: $0) == .mes } }

    /// nil si todavía no se sabe cuánto hay en la cajita de «Mes».
    public static func calcular(book: DineroBook, gastos: [Gasto], ingresos: [Ingreso] = [], now: Date, calendar cal: Calendar = .current, life: LifeBook? = nil) -> Disponible? {
        guard let mes = mesCajita(book) else { return nil }
        let deuda = book.tarjeta?.deuda ?? 0
        // Lo que gastaste después de actualizar cajitas y tarjeta ya no está en esos saldos. Si las actualizaste en momentos distintos se
        // cuenta desde la más vieja: puede restar de más, pero nunca te dice que tienes más plata de la que hay.
        let ref = [book.cajitasAl, book.tarjetaAl].compactMap { $0 }.min() ?? book.actualizado
        let gastado = ref.map { r in gastos.filter { $0.fecha > r }.reduce(0) { $0 + Double($1.monto) } } ?? 0
        // Igual con lo que entró: si actualizas las cajitas después, esa plata ya está en el saldo y no se cuenta dos veces.
        let ingresado = ref.map { r in ingresos.filter { $0.fecha > r }.reduce(0) { $0 + Double($1.monto) } } ?? 0
        var dias = 1, hoyEsCobro = false
        let cobro = book.nextPayday(from: now, calendar: cal)
        if let cobro {
            let d = cal.dateComponents([.day], from: cal.startOfDay(for: now), to: cobro).day ?? 1
            if d == 0 { hoyEsCobro = true } else { dias = max(d, 1) }
        }
        // Lo que vas a pagar antes de que entre la plata (iCloud, suscripciones…) ya está «comprometido»: no se puede gastar.
        // Sin día de cobro no sé hasta cuándo contar, así que no resto nada (y Jarvis te lo dice).
        var fijos = 0.0, detalle: [String] = [], otra: [String] = []
        if let cobro, !hoyEsCobro, let life {
            let p = life.pendingCharges(now: now, before: cobro, paid: gastos, calendar: cal)
            fijos = p.cop; detalle = p.detalle; otra = p.otraMoneda
        }
        let cuenta = max(book.cuenta ?? 0, 0)
        let disponible = mes.saldo + cuenta + ingresado - deuda - gastado - fijos
        let porDia: Double? = (cobro != nil && !hoyEsCobro && disponible > 0) ? disponible / Double(dias) : nil
        return Disponible(mes: mes.saldo, deuda: deuda, hayTarjeta: book.tarjeta != nil, gastado: gastado, fijos: fijos, fijosDetalle: detalle,
                          fijosOtraMoneda: otra, ingresado: ingresado, cuenta: cuenta, disponible: disponible, cobro: cobro, dias: dias, hoyEsCobro: hoyEsCobro, porDia: porDia)
    }

    private static func dayText(_ d: Date) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "es_ES")
        f.dateFormat = "d 'de' MMMM"
        return f.string(from: d)
    }

    /// «Señor, hoy puede gastar máximo $30.857. Tiene disponible $246.855 hasta su fecha de cobro…»
    public static func text(_ d: Disponible) -> String {
        var cuentas = "Salen de los \(peso(d.mes)) de la cajita Mes"
        if d.cuenta > 0 { cuentas += ", más \(peso(d.cuenta)) que tiene sueltos en sus cuentas" }
        if d.ingresado > 0 { cuentas += ", más \(peso(d.ingresado)) que le entraron después" }
        if d.hayTarjeta { cuentas += ", menos \(peso(d.deuda)) que debe en la tarjeta" }
        if d.gastado > 0 { cuentas += ", menos \(peso(d.gastado)) que ya gastó después" }
        if d.fijos > 0 { cuentas += ", menos \(peso(d.fijos)) de pagos fijos que vienen antes del cobro (\(fijosLista(d)))" }
        cuentas += "."
        // Sin tarjeta, gastos nuevos ni pagos fijos no hay cuenta que explicar: disponible = lo que hay en Mes.
        if !d.hayTarjeta && d.gastado <= 0 && d.fijos <= 0 && d.ingresado <= 0 && d.cuenta <= 0 { cuentas = "" }
        if d.disponible <= 0 {
            var s = "Señor, ojo: ya no le alcanza. La cajita Mes tiene \(peso(d.mes))"
            if d.cuenta > 0 { s += " y tiene \(peso(d.cuenta)) sueltos en sus cuentas" }
            if d.hayTarjeta { s += " y debe \(peso(d.deuda)) en la tarjeta" }
            if d.gastado > 0 { s += " y ha gastado \(peso(d.gastado)) después" }
            if d.fijos > 0 { s += " y le vienen \(peso(d.fijos)) de pagos fijos (\(fijosLista(d)))" }
            return s + ": le faltan \(peso(-d.disponible)) para cubrirlo todo. Mejor no gaste más hasta que cobre."
        }
        let extra = cuentas.isEmpty ? "" : " " + cuentas
        if d.hoyEsCobro { return "Señor, hoy es su día de cobro. Antes de que entre la plata le quedaban \(peso(d.disponible)) disponibles.\(extra)" }
        guard let cobro = d.cobro, let porDia = d.porDia else {
            return "Señor, tiene disponible \(peso(d.disponible)).\(extra) Dígame qué día cobra («me pagan el 28») y le calculo cuánto puede gastar por día."
        }
        let dias = d.dias == 1 ? "1 día" : "\(d.dias) días"
        return "Señor, hoy puede gastar máximo \(peso(porDia)). Tiene disponible \(peso(d.disponible)) hasta su fecha de cobro, el \(dayText(cobro)) (\(dias)).\(extra)"
    }

    /// Solo la cifra, para «solo dime el valor»: sin cuentas ni consejos.
    public static func onlyValue(_ d: Disponible) -> String {
        d.disponible > 0 ? "Le quedan \(peso(d.disponible)) disponibles, señor." : "No le queda nada disponible, señor: le faltan \(peso(-d.disponible))."
    }

    /// «iCloud $12.900, Netflix $30.000 y 2 más»: máximo tres nombres.
    private static func fijosLista(_ d: Disponible) -> String {
        let shown = d.fijosDetalle.prefix(3)
        let rest = d.fijosDetalle.count - shown.count
        return shown.joined(separator: ", ") + (rest > 0 ? " y \(rest) más" : "")
    }

    /// «¿Estás teniendo en cuenta todo lo que tengo que pagar?»: qué entra en la cuenta y qué NO (sin inventar).
    public static func explain(_ d: Disponible) -> String {
        var s = "Señor, a lo que hay en la cajita Mes (\(peso(d.mes)))"
        if d.cuenta > 0 { s += " le sumo lo que tiene suelto en sus cuentas (\(peso(d.cuenta)))" + (d.ingresado > 0 ? "," : " y") }
        if d.ingresado > 0 { s += " le sumo lo que le entró después (\(peso(d.ingresado)))" }
        s += d.ingresado > 0 ? " y le resto" : " le resto"
        var parts: [String] = []
        if d.hayTarjeta { parts.append("la tarjeta (\(peso(d.deuda)))") }
        if d.fijos > 0 { parts.append("los pagos fijos de su libreta que caen antes del cobro (\(fijosLista(d)))") }
        if d.gastado > 0 { parts.append("lo que anotó que gastó después (\(peso(d.gastado)))") }
        s += parts.isEmpty ? " nada más." : " " + parts.joined(separator: ", ") + "."
        if d.cobro == nil { s += " Como no sé qué día cobra, todavía no puedo sumar los pagos fijos: dígame «me pagan el 1»." }
        if !d.fijosOtraMoneda.isEmpty { s += " No sumo los que están en dólares (\(d.fijosOtraMoneda.joined(separator: ", "))): no quiero inventar la tasa." }
        s += " Lo que no esté en su libreta ni en la tarjeta (un pago que no me haya contado) no lo veo: dígamelo."
        return s
    }

    /// Lo corto que se dice después de anotar un gasto: «Le quedan $246.855 disponibles; hoy máximo $30.857.»
    public static func short(_ d: Disponible) -> String {
        if d.disponible <= 0 { return "Ojo, señor: ya se pasó por \(peso(-d.disponible)) de lo que tiene en la cajita Mes." }
        if let porDia = d.porDia { return "Le quedan \(peso(d.disponible)) disponibles; hoy máximo \(peso(porDia))." }
        return "Le quedan \(peso(d.disponible)) disponibles."
    }

    /// «¿Puedo gastar 80 mil?»
    public static func canSpend(_ amount: Int, _ d: Disponible) -> String {
        let rest = d.disponible - Double(amount)
        if rest < 0 {
            return "No le conviene, señor: tiene disponible \(peso(d.disponible)) y le faltarían \(peso(-rest)) para pagar \(Pesos.format(amount))."
        }
        var s = "Sí, señor: le quedarían \(peso(rest)) disponibles"
        if d.cobro != nil, !d.hoyEsCobro, d.dias > 0 { s += " (\(peso(rest / Double(d.dias))) por día hasta el cobro)" }
        return s + "."
    }
}

// MARK: - Órdenes habladas: lo que tienes en cada cajita y cuándo te pagan

public enum MoneyOrder: Equatable, Sendable {
    /// «Me pagan el 28» / «mi fecha de cobro es el 28».
    case setPayday(Int)
    /// «En la cajita de mes tengo 720 mil».
    case setCajita(role: CajitaRole, saldo: Double)
}

public enum MoneyTalk {
    private static func isQuestion(_ text: String, _ words: [String]) -> Bool {
        text.contains("?") || ["cuando", "cuanto", "cual", "como", "donde", "quien"].contains(words.first ?? "")
    }

    private static let paydayPhrases = ["fecha de cobro", "dia de cobro", "me pagan", "dia de pago", "fecha de pago", "me consignan", "me depositan",
                                        "cobro mi sueldo", "cobro mi salario", "cobro mi quincena", "cobro mi mesada"]

    public static func parse(_ text: String) -> MoneyOrder? {
        let words = MorningRoutine.words(text)
        guard !isQuestion(text, words) else { return nil }
        let t = " " + words.joined(separator: " ") + " "
        if paydayPhrases.contains(where: { t.contains(" \($0) ") }), let d = CardTalk.day(words.joined(separator: " ")) { return .setPayday(d) }
        // «En la cajita de mes tengo 720 mil», «mi cajita de ahorros tiene 1.200.000»: hace falta decir «cajita» (o «caja»).
        guard words.contains("cajita") || words.contains("caja") || words.contains("cajitas") else { return nil }
        let role: CajitaRole? = words.contains { ["emergencia", "fondo"].contains($0) } ? .emergencia
            : words.contains("mes") ? .mes
            : words.contains { ["ahorro", "ahorros", "metas"].contains($0) } ? .ahorro : nil
        guard let role, !words.contains(where: { $0.hasPrefix("gast") }), let amount = ExpenseTalk.firstAmount(in: text) else { return nil }
        return .setCajita(role: role, saldo: Double(amount.value))
    }

    /// «¿Puedo gastar 80 mil?», «¿me alcanza para 120.000?»: cuánto quiere gastar.
    public static func canSpend(_ text: String) -> Int? {
        let t = " " + MorningRoutine.words(text).joined(separator: " ") + " "
        guard ["puedo gastar", "me puedo gastar", "puedo gastarme", "me alcanza", "puedo comprar", "me da para", "me conviene gastar"].contains(where: { t.contains(" \($0) ") }) else { return nil }
        return ExpenseTalk.firstAmount(in: text)?.value
    }
}
