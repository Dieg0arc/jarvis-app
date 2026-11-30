import Foundation
import Testing
@testable import JarvisCore

private var cal: Calendar {
    var c = Calendar(identifier: .gregorian)
    c.timeZone = TimeZone(identifier: "America/Bogota")!
    return c
}
private func at(_ d: Int, _ m: Int = 11, _ h: Int = 12) -> Date {
    cal.date(from: DateComponents(year: 2026, month: m, day: d, hour: h, minute: 17))!
}
private let hoy = at(23)

/// Mes $700.000, debe $400.000 en la tarjeta, cobra el 28; las cajitas se actualizaron el 19 (datos inventados).
private func libro() -> DineroBook {
    DineroBook(tarjeta: CardSummary(deuda: 400_000, cupo: 1_000_000, corteDia: 28, corteMes: 11),
               cajitas: [Cajita(name: "Fondo de emergencia - NO TOCAR", saldo: 100_000), Cajita(name: "Ahorro metas", saldo: 200_000), Cajita(name: "Mes", saldo: 700_000)],
               actualizado: at(19), corte: nil, cobroDia: 28, cajitasAl: at(19), tarjetaAl: at(19))
}

@Suite("Ingresos: entender la frase")
struct IngresosFraseTests {
    @Test("las dos frases de la captura de Diego → 36.000, nota «Ingreso»")
    func capturaDeDiego() throws {
        for frase in ["oe agregue un ingreso de 36.000 pesos", "me dieron 36.000 pesos"] {
            let d = try #require(ExpenseTalk.parseIncome(frase, now: hoy, calendar: cal), "«\(frase)»")
            #expect(d.amount == 36_000, "«\(frase)»")
            #expect(d.note == "Ingreso", "«\(frase)» → \(d.note)")
        }
    }

    @Test("distintas formas de decir que entró plata")
    func formas() {
        let casos: [(String, Int)] = [
            ("me pagaron 120 mil", 120_000), ("recibí 50 mil", 50_000), ("me llegaron 1,5 millones", 1_500_000),
            ("me consignaron 80.000", 80_000), ("gané 20 lucas", 20_000), ("me depositaron $36.000", 36_000),
            ("anota un ingreso de 15 mil", 15_000), ("registra un ingreso de veinte mil", 20_000), ("agrégame un ingreso de 36000", 36_000),
            ("jarvis, me dieron treinta mil pesos", 30_000),
        ]
        for (frase, esperado) in casos {
            #expect(ExpenseTalk.parseIncome(frase, now: hoy, calendar: cal)?.amount == esperado, "«\(frase)»")
        }
    }

    @Test("la nota guarda de dónde vino, limpia")
    func nota() {
        #expect(ExpenseTalk.parseIncome("me pagaron 120 mil por una monitoría", now: hoy, calendar: cal)?.note == "Monitoría")
        #expect(ExpenseTalk.parseIncome("recibí 50 mil de mi mamá", now: hoy, calendar: cal)?.note == "Mamá")
    }

    @Test("«ayer me dieron…» queda con la fecha de ayer")
    func ayer() throws {
        let d = try #require(ExpenseTalk.parseIncome("ayer me dieron 20 mil", now: hoy, calendar: cal))
        #expect(cal.isDate(d.date, inSameDayAs: at(22)))
    }

    @Test("lo que NO es un ingreso: gastos, preguntas, datos sueltos y números chicos")
    func noEsIngreso() {
        let no = ["gasté 38 mil en almuerzo", "pagué 36.000 de bus", "me cobraron 36.000", "¿cuánto me dieron?", "cuánto me pagaron este mes?",
                  "me pagan el 28", "mi ingreso es de 2 millones", "mi presupuesto es 1.800.000", "me dieron 2 cafés", "hola jarvis",
                  "recibí un mensaje", "cuánto tengo disponible"]
        for frase in no {
            #expect(ExpenseTalk.parseIncome(frase, now: hoy, calendar: cal) == nil, "«\(frase)»")
        }
    }

    @Test("una frase de ingreso nunca se lee como gasto ni como orden de cajita/cobro (cada una tiene su camino)")
    func sinChoques() {
        for frase in ["oe agregue un ingreso de 36.000 pesos", "me dieron 36.000 pesos", "me pagaron 120 mil"] {
            #expect(ExpenseTalk.parse(frase, now: hoy, calendar: cal) == nil, "gasto: «\(frase)»")
            #expect(MoneyTalk.parse(frase) == nil, "cobro/cajita: «\(frase)»")
        }
        // Y al revés: un gasto o «me pagan el 28» siguen siendo lo que eran.
        #expect(ExpenseTalk.parse("gasté 38 mil en almuerzo", now: hoy, calendar: cal)?.amount == 38_000)
        #expect(MoneyTalk.parse("me pagan el 28") == .setPayday(28))
    }
}

@Suite("Ingresos: se guardan y se suman a «Mes»")
struct IngresosCuentaTests {
    @Test("un gastos.json VIEJO (sin «ingresos») se sigue leyendo; con ingresos, ida y vuelta")
    func archivo() throws {
        let viejo = Data(#"{"presupuesto":1800000,"gastos":[{"id":"6F9619FF-8B86-D011-B42D-00C04FC964FF","fecha":"2026-11-19T17:00:00Z","monto":38000,"categoria":"Comida","nota":"almuerzo"}]}"#.utf8)
        let b = try #require(GastoBook.decode(viejo))
        #expect(b.gastos.count == 1 && b.ingresos.isEmpty && b.presupuesto == 1_800_000)

        var nuevo = b
        nuevo.ingresos.append(Ingreso(fecha: at(23), monto: 36_000, nota: "Ingreso"))
        let escrito = try #require(nuevo.encoded())
        let vuelta = try #require(GastoBook.decode(escrito))
        #expect(vuelta == nuevo && vuelta.ingresos.first?.monto == 36_000)
    }

    @Test("lo disponible = Mes + ingresos − tarjeta; por día sube")
    func suma() throws {
        let sin = try #require(Presupuesto.calcular(book: libro(), gastos: [], now: hoy, calendar: cal))
        let con = try #require(Presupuesto.calcular(book: libro(), gastos: [], ingresos: [Ingreso(fecha: at(23), monto: 36_000, nota: "Ingreso")], now: hoy, calendar: cal))
        #expect(sin.disponible == 300_000 && sin.ingresado == 0)
        #expect(con.ingresado == 36_000 && con.disponible == 336_000 && con.mes == 700_000)
        #expect((con.porDia ?? 0) > (sin.porDia ?? 0))
    }

    @Test("un ingreso de ANTES de actualizar las cajitas no se cuenta dos veces; ingreso y gasto se compensan")
    func noDoble() throws {
        let viejo = Ingreso(fecha: at(15), monto: 50_000, nota: "ya estaba en el saldo")
        let d = try #require(Presupuesto.calcular(book: libro(), gastos: [Gasto(fecha: at(22), monto: 10_000, categoria: "Comida", nota: "x")],
                                                  ingresos: [viejo, Ingreso(fecha: at(22), monto: 36_000, nota: "Ingreso")], now: hoy, calendar: cal))
        #expect(d.ingresado == 36_000 && d.gastado == 10_000 && d.disponible == 326_000)
    }

    @Test("Jarvis cuenta el ingreso al explicar la cuenta, y «¿cuánto tengo disponible?» ya lo incluye")
    func texto() throws {
        let d = try #require(Presupuesto.calcular(book: libro(), gastos: [], ingresos: [Ingreso(fecha: at(23), monto: 36_000, nota: "Ingreso")], now: hoy, calendar: cal))
        #expect(Presupuesto.text(d).contains("$36.000") && Presupuesto.text(d).contains("entraron"))
        #expect(Presupuesto.explain(d).contains("$36.000"))
        let r = DineroAnswers.answer("cuánta plata tengo disponible", book: libro(), now: hoy,
                                     ingresos: [Ingreso(fecha: at(23), monto: 36_000, nota: "Ingreso")], calendar: cal)
        #expect(r?.contains("$336.000") == true, "\(r ?? "nil")")
    }

    @Test("la tarjeta de confirmación dice qué va a pasar y no es una orden de Recordatorios")
    func tarjeta() {
        let p = Proposal.income(IncomeDraft(amount: 36_000, note: "Ingreso", date: hoy))
        #expect(p.kind == .income && p.headline == "Anotar un ingreso")
        #expect(p.lines.first == "+$36.000 · se suma a la cajita Mes")
        #expect(p.command.isEmpty)
    }
}
