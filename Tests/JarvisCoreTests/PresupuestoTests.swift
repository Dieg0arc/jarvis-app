import Foundation
import Testing
@testable import JarvisCore

private func at(_ d: Int, _ m: Int = 11, _ h: Int = 12) -> Date {
    Calendar.current.date(from: DateComponents(year: 2026, month: m, day: d, hour: h, minute: 17))!
}

/// Mes $700.000, fondo de emergencia y ahorro aparte; debe $400.000 en la tarjeta; cobra el 28. Hoy es 20 de noviembre.
private func libro(mes: Double = 700_000, deuda: Double = 400_000, cobro: Int? = 28, al: Date = at(19)) -> DineroBook {
    DineroBook(tarjeta: CardSummary(deuda: deuda, cupo: 1_000_000, corteDia: 28, corteMes: 11),
               cajitas: [Cajita(name: "Fondo de emergencia - NO TOCAR", saldo: 100_000), Cajita(name: "Ahorro metas", saldo: 200_000), Cajita(name: "Mes", saldo: mes)],
               actualizado: al, corte: nil, cobroDia: cobro, cajitasAl: al, tarjetaAl: al)
}

private func gasto(_ monto: Int, _ d: Date) -> Gasto { Gasto(fecha: d, monto: monto, categoria: "Comida", nota: "x") }

@Suite("Cuánto puedo gastar: la cajita Mes menos la tarjeta, por día hasta el cobro")
struct PresupuestoTests {
    @Test("cada cajita tiene su papel por el nombre")
    func roles() {
        #expect(Presupuesto.role(of: Cajita(name: "Fondo de emergencia - NO TOCAR", saldo: 0)) == .emergencia)
        #expect(Presupuesto.role(of: Cajita(name: "Ahorro metas", saldo: 0)) == .ahorro)
        #expect(Presupuesto.role(of: Cajita(name: "Mes", saldo: 0)) == .mes)
        #expect(Presupuesto.role(of: Cajita(name: "Viaje", saldo: 0)) == nil)
    }

    @Test("disponible = Mes − tarjeta; por día = disponible ÷ días hasta el cobro (solo cuenta «Mes»)")
    func basico() {
        let d = Presupuesto.calcular(book: libro(), gastos: [], now: at(20))
        #expect(d?.disponible == 300_000 && d?.mes == 700_000 && d?.deuda == 400_000)
        #expect(d?.dias == 8 && d?.porDia == 37_500)          // del 20 al 27 = 8 días
        #expect(d.flatMap { $0.cobro }.map { Calendar.current.component(.day, from: $0) } == 28)
    }

    @Test("la plata suelta en cuentas (fuera de las cajitas) también se puede gastar: Mes 0 + cuentas 500.000 − tarjeta 285.000")
    func cuentaSuelta() {
        var l = libro(mes: 0, deuda: 285_000)
        l.cuenta = 500_000
        let d = Presupuesto.calcular(book: l, gastos: [], now: at(20))
        #expect(d?.mes == 0 && d?.cuenta == 500_000 && d?.disponible == 215_000)
        #expect(d?.dias == 8 && d?.porDia == 26_875)
        // lo que se gasta después de actualizar sigue restándose, y el texto dice de dónde sale
        let d2 = Presupuesto.calcular(book: l, gastos: [gasto(15_000, at(20))], now: at(20))
        #expect(d2?.disponible == 200_000)
        #expect(d.map(Presupuesto.text)?.contains("sueltos en sus cuentas") == true)
        // sin el dato (archivo viejo) todo queda como antes
        #expect(Presupuesto.calcular(book: libro(mes: 0, deuda: 285_000), gastos: [], now: at(20))?.disponible == -285_000)
        // un valor negativo nunca suma
        l.cuenta = -10
        #expect(Presupuesto.calcular(book: l, gastos: [], now: at(20))?.cuenta == 0)
    }

    @Test("lo que gastas DESPUÉS de actualizar se resta; lo de antes ya estaba en los saldos")
    func gastosNuevos() {
        let d = Presupuesto.calcular(book: libro(), gastos: [gasto(50_000, at(20)), gasto(99_000, at(15))], now: at(20))
        #expect(d?.gastado == 50_000 && d?.disponible == 250_000 && d?.porDia == 31_250)
    }

    @Test("si actualizaste en momentos distintos, cuenta desde el más viejo (nunca dice que tienes de más)")
    func conservador() {
        var b = libro()
        b.cajitasAl = at(19, 11, 18); b.tarjetaAl = at(20, 11, 9)
        let d = Presupuesto.calcular(book: b, gastos: [gasto(10_000, at(19, 11, 20))], now: at(20))
        #expect(d?.gastado == 10_000)
    }

    @Test("sin plata: lo dice claro y cuánto falta")
    func sinPlata() {
        let d = Presupuesto.calcular(book: libro(deuda: 800_000), gastos: [], now: at(20))!
        #expect(d.disponible == -100_000 && d.porDia == nil)
        let t = Presupuesto.text(d)
        #expect(t.contains("ya no le alcanza") && t.contains("$100.000") && t.contains("no gaste más"))
        #expect(Presupuesto.short(d).contains("se pasó por $100.000"))
    }

    @Test("el día del cobro, antes del cobro, y sin decir cuándo cobra")
    func cobro() {
        let hoyCobro = Presupuesto.calcular(book: libro(), gastos: [], now: at(28))!
        #expect(hoyCobro.hoyEsCobro && hoyCobro.porDia == nil && Presupuesto.text(hoyCobro).contains("hoy es su día de cobro"))
        let vispera = Presupuesto.calcular(book: libro(), gastos: [], now: at(27))!
        #expect(vispera.dias == 1 && vispera.porDia == 300_000)
        let sin = Presupuesto.calcular(book: libro(cobro: nil), gastos: [], now: at(20))!
        #expect(sin.porDia == nil && Presupuesto.text(sin).contains("Dígame qué día cobra"))
        // Después del 28 el próximo cobro es el 28 del mes siguiente.
        #expect(Presupuesto.calcular(book: libro(), gastos: [], now: at(29))?.dias == 29)
    }

    @Test("sin la cajita Mes no inventa")
    func sinMes() {
        var b = libro(); b.cajitas.removeAll { Presupuesto.role(of: $0) == .mes }
        #expect(Presupuesto.calcular(book: b, gastos: [], now: at(20)) == nil)
    }

    @Test("el texto dice lo que pediste: máximo hoy, disponible y hasta cuándo")
    func texto() {
        let t = Presupuesto.text(Presupuesto.calcular(book: libro(), gastos: [gasto(50_000, at(20))], now: at(20))!)
        #expect(t.hasPrefix("Señor, hoy puede gastar máximo $31.250."))
        #expect(t.contains("disponible $250.000") && t.contains("28 de noviembre") && t.contains("8 días"))
        #expect(t.contains("$700.000 de la cajita Mes") && t.contains("$400.000 que debe en la tarjeta") && t.contains("$50.000 que ya gastó"))
    }

    @Test("«¿puedo gastar 80 mil?»")
    func puedo() {
        let d = Presupuesto.calcular(book: libro(), gastos: [], now: at(20))!
        #expect(Presupuesto.canSpend(100_000, d).hasPrefix("Sí, señor: le quedarían $200.000"))
        #expect(Presupuesto.canSpend(400_000, d).hasPrefix("No le conviene, señor") && Presupuesto.canSpend(400_000, d).contains("$100.000"))
    }
}

@Suite("Decirle cuánto hay en cada cajita y cuándo cobras")
struct HablarDeLaPlataTests {
    @Test("«me pagan el 28» y variantes")
    func cobro() {
        #expect(MoneyTalk.parse("me pagan el 28") == .setPayday(28))
        #expect(MoneyTalk.parse("mi fecha de cobro es el día 15") == .setPayday(15))
        #expect(MoneyTalk.parse("el día de pago es el 30 de cada mes") == .setPayday(30))
    }

    @Test("«en la cajita de mes tengo 720 mil»")
    func cajita() {
        #expect(MoneyTalk.parse("en la cajita de mes tengo 720 mil") == .setCajita(role: .mes, saldo: 720_000))
        #expect(MoneyTalk.parse("mi cajita de ahorros tiene 1.200.000") == .setCajita(role: .ahorro, saldo: 1_200_000))
        #expect(MoneyTalk.parse("en el fondo de emergencia, esa cajita, tengo 150 mil") == .setCajita(role: .emergencia, saldo: 150_000))
    }

    @Test("preguntas, gastos y frases con «mes» sueltas no son órdenes")
    func noOrden() {
        for q in ["¿cuándo me pagan?", "cuándo se cobra iCloud", "gasté 50 mil de la caja", "este mes tengo 3 clases", "mi tarjeta corta el 28, avísame dos días antes",
                  "en el mes tengo 720 mil", "tengo 720 mil"] {
            #expect(MoneyTalk.parse(q) == nil, "«\(q)»")
        }
    }

    @Test("cuánto quiere gastar")
    func queQuiere() {
        #expect(MoneyTalk.canSpend("¿puedo gastar 80 mil?") == 80_000)
        #expect(MoneyTalk.canSpend("me alcanza para 120.000") == 120_000)
        #expect(MoneyTalk.canSpend("puedo comprar unos tenis de 250 mil") == 250_000)
        #expect(MoneyTalk.canSpend("puedo gastar algo") == nil && MoneyTalk.canSpend("gasté 80 mil") == nil)
    }
}

/// Hoy 20 de noviembre, cobra el 28: iCloud el 21 (cuenta), Netflix el 28 (el día de cobro entra plata: no cuenta), Spotify en dólares el 25
/// (no se suma), Gym el 5 (ya es del otro ciclo).
private let fijos = LifeBook(subscriptions: [
    .init(name: "iCloud", amount: 12_900, currency: "COP", day: 21),
    .init(name: "Netflix", amount: 30_000, currency: "COP", day: 28),
    .init(name: "Spotify", amount: 5, currency: "USD", day: 25),
    .init(name: "Gym", amount: 90_000, currency: "COP", day: 5),
])

@Suite("Los pagos fijos que vienen antes del cobro se restan")
struct PagosFijosTests {
    @Test("iCloud mañana se resta de lo disponible; lo del día de cobro y del otro ciclo no")
    func resta() {
        let d = Presupuesto.calcular(book: libro(), gastos: [], now: at(20), life: fijos)!
        #expect(d.fijos == 12_900 && d.fijosDetalle.count == 1 && d.fijosDetalle[0].hasPrefix("iCloud"))
        #expect(d.disponible == 287_100 && d.porDia == 287_100 / 8)
        #expect(d.fijosOtraMoneda.count == 1 && d.fijosOtraMoneda[0].hasPrefix("Spotify"))
    }

    @Test("sin libreta, o sin día de cobro, no se resta nada (no sé hasta cuándo contar)")
    func sinDato() {
        #expect(Presupuesto.calcular(book: libro(), gastos: [], now: at(20))!.fijos == 0)
        let sin = Presupuesto.calcular(book: libro(cobro: nil), gastos: [], now: at(20), life: fijos)!
        #expect(sin.fijos == 0 && sin.disponible == 300_000)
    }

    @Test("el texto dice qué se restó; y «¿estás teniendo en cuenta…?» lo explica sin inventar")
    func texto() {
        let d = Presupuesto.calcular(book: libro(), gastos: [], now: at(20), life: fijos)!
        #expect(Presupuesto.text(d).contains("pagos fijos") && Presupuesto.text(d).contains("iCloud"))
        let e = DineroAnswers.answer("estas teniendo en cuenta todo lo que tengo que pagar desde hoy hasta el 01?", book: libro(), now: at(20), life: fijos)
        #expect(e?.contains("iCloud") == true && e?.contains("tarjeta") == true && e?.contains("dólares") == true)
        let g = DineroAnswers.answer("jarvis dime cuanta plata puedo gastarme hoy", book: libro(), now: at(20), life: fijos)
        #expect(g?.contains("287.100") == true || g?.contains("35.887") == true, "→ \(g ?? "nada")")
    }

    @Test("«ya pagué mi suscripción de iCloud» saca la tarjeta con su valor, no la lista de suscripciones")
    func yaPague() {
        for q in ["jarvis ya pague mi suscripcion de iCloud", "ya pagué iCloud", "ya me cobraron icloud"] {
            guard case .draft(let d)? = PaidSubscription.match(q, life: fijos, now: at(20)) else { Issue.record("«\(q)» no lo entendió"); continue }
            #expect(d.amount == 12_900 && d.category == .suscripciones && d.note == "iCloud")
        }
        // Spotify es en dólares: pide los pesos en vez de inventar una tasa.
        if case .needsPesos(let m)? = PaidSubscription.match("ya pague spotify", life: fijos, now: at(20)) { #expect(m.contains("Spotify")) }
        else { Issue.record("Spotify en dólares debía pedir los pesos") }
        // Lo que NO es un aviso de pago.
        #expect(PaidSubscription.match("cuándo pago iCloud", life: fijos, now: at(20)) == nil)
        #expect(PaidSubscription.match("pagué 12.900 de iCloud", life: fijos, now: at(20)) == nil)
        #expect(PaidSubscription.match("ya pagué el almuerzo", life: fijos, now: at(20)) == nil)
        #expect(PaidSubscription.match("qué suscripciones tengo", life: fijos, now: at(20)) == nil)
    }

    @Test("una suscripción ya anotada como pagada deja de restarse como pendiente (sin contarla dos veces)")
    func pagadaNoResta() {
        let pago = Gasto(fecha: at(20), monto: 12_900, categoria: "Suscripciones", nota: "iCloud")
        let d = Presupuesto.calcular(book: libro(), gastos: [pago], now: at(20), life: fijos)!
        #expect(d.fijos == 0 && d.fijosDetalle.isEmpty, "fijos: \(d.fijos) \(d.fijosDetalle)")
        // Un pago de otra suscripción, o de hace un mes, no la quita.
        let otro = Gasto(fecha: at(20), monto: 30_000, categoria: "Suscripciones", nota: "Netflix")
        let viejo = Gasto(fecha: at(20, 10), monto: 12_900, categoria: "Suscripciones", nota: "iCloud")
        #expect(Presupuesto.calcular(book: libro(), gastos: [otro, viejo], now: at(20), life: fijos)!.fijos == 12_900)
    }
}

@Suite("Preguntarle cuánto tiene para gastar")
struct PreguntasDisponibleTests {
    func r(_ q: String, _ b: DineroBook = libro(), gastos: [Gasto] = []) -> String? { DineroAnswers.answer(q, book: b, now: at(20), gastos: gastos) }

    @Test("sus palabras: «cuánto tengo disponible», «cuánto puedo gastar hoy»")
    func preguntas() {
        for q in ["¿cuánto tengo disponible para gastarme?", "cuánto puedo gastar hoy", "cuánto me queda del mes", "cuánta plata tengo disponible", "cuánto puedo gastar por día"] {
            #expect(r(q)?.contains("máximo $37.500") == true, "«\(q)» → \(r(q) ?? "nada")")
        }
    }

    @Test("otras palabras para lo mismo: «presupuesto máximo para hoy», «mi tope de hoy»; y lo ya gastado no cae aquí")
    func otrasPalabras() {
        for q in ["cuál es mi presupuesto máximo para hoy", "cuál es mi tope de hoy", "cuál es lo máximo que puedo gastar", "mi presupuesto diario"] {
            #expect(r(q)?.contains("máximo $37.500") == true, "«\(q)» → \(r(q) ?? "nada")")
        }
        #expect(r("cuánto llevo gastado de mi presupuesto hoy") == nil)
        #expect(r("cuál es mi presupuesto mensual") == nil)
    }

    @Test("«cuánta plata me queda disponible» y parecidas las contesta el código, no el modelo")
    func meQueda() {
        for q in ["cuanta plata me queda disponible", "cuánta plata me queda", "cuánto me sobra este mes", "cuánto dinero tengo disponible",
                  "qué me queda disponible para hoy"] {
            #expect(r(q)?.contains("máximo $37.500") == true, "«\(q)» → \(r(q) ?? "nada")")
        }
        // Con una letra mal escrita (el error real: «cuanta plara me queda»).
        for q in ["cuanta plara me queda", "cuánta plta me queda disponible", "cuanto dinro me queda"] {
            #expect(r(q)?.contains("máximo $37.500") == true, "«\(q)» → \(r(q) ?? "nada")")
        }
        // «solo dime el valor»: una frase con la cifra, sin el párrafo.
        let corto = r("cuanta plata tengo disponible solo dime el valor")
        #expect(corto == "Le quedan $300.000 disponibles, señor.", "→ \(corto ?? "nada")")
        #expect(r("cuánto me queda de cupo")?.contains("máximo $37.500") != true)
        #expect(r("cuánto me queda de tarea") == nil)
    }

    @Test("«sé puntual» pide la cifra corta; y una frase de SU plata que nadie entendió no se deja al modelo")
    func puntualYRedDeSeguridad() {
        for q in ["se puntual", "sé preciso", "más corto", "solo dime el valor", "puntual por favor"] { #expect(DineroAnswers.asksShort(q), "«\(q)»") }
        #expect(!DineroAnswers.asksShort("sé puntual con la reunión de mañana a las tres y media en la universidad"))
        #expect(!DineroAnswers.asksShort("qué hora es"))
        for q in ["cuántos dólares tengo en mi saldo", "cuánta plata me queda de mi ahorro raro", "mi dinero donde está"] { #expect(DineroAnswers.isAboutMyMoney(q), "«\(q)»") }
        for q in ["cuánto cuesta una Mac", "qué tareas tengo hoy", "háblame del proyecto", "abre Spotify"] { #expect(!DineroAnswers.isAboutMyMoney(q), "«\(q)»") }
    }

    @Test("«¿puedo gastar…?» dice si alcanza")
    func alcanza() {
        #expect(r("¿puedo gastar 100 mil?")?.hasPrefix("Sí, señor: le quedarían $200.000") == true)
        #expect(r("me alcanza para 500 mil")?.hasPrefix("No le conviene") == true)
    }

    @Test("sin la cajita Mes, pide el dato; y lo de siempre sigue igual")
    func sinDato() {
        #expect(r("cuánto puedo gastar hoy", DineroBook())?.contains("«en la cajita de mes tengo 720 mil»") == true)
        #expect(r("cuánto debo en la tarjeta")?.contains("$400.000") == true)
        #expect(r("qué tengo hoy") == nil)
    }
}
