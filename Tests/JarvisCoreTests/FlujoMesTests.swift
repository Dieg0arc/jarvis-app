import Foundation
import Testing
@testable import JarvisCore

@Suite("Cómo va el mes: lo que entró y lo que salió")
struct FlujoMesTests {
    private var cal: Calendar { var c = Calendar(identifier: .gregorian); c.timeZone = TimeZone(identifier: "America/Bogota")!; return c }
    private func f(_ m: Int, _ d: Int, _ h: Int = 12) -> Date { cal.date(from: DateComponents(year: 2026, month: m, day: d, hour: h))! }

    @Test("acumula por día hasta hoy; solo cuenta el mes actual; el gasto usa el día real de la compra")
    func acumula() {
        let gastos = [Gasto(fecha: f(11, 3), monto: 1000, categoria: "Comida", nota: "a"),
                      Gasto(fecha: f(11, 5), monto: 500, categoria: "Comida", nota: "b", dia: f(11, 2)),   // anotado el 5, fue el 2
                      Gasto(fecha: f(10, 30), monto: 9999, categoria: "Comida", nota: "mes pasado"),
                      Gasto(fecha: f(12, 1), monto: 7777, categoria: "Comida", nota: "futuro")]
        let ingresos = [Ingreso(fecha: f(11, 1), monto: 3000, nota: "x"), Ingreso(fecha: f(11, 4), monto: 200, nota: "y"),
                        Ingreso(fecha: f(10, 15), monto: 5, nota: "mes pasado")]
        let r = FlujoMes.build(gastos: gastos, ingresos: ingresos, now: f(11, 5), calendar: cal)
        #expect(r.dias.count == 5 && r.daysInMonth == 30)
        #expect(r.dias[0] == FlujoDia(day: 1, entro: 3000, salio: 0))
        #expect(r.dias[1] == FlujoDia(day: 2, entro: 3000, salio: 500))
        #expect(r.dias[2] == FlujoDia(day: 3, entro: 3000, salio: 1500))
        #expect(r.dias[4] == FlujoDia(day: 5, entro: 3200, salio: 1500))
        #expect(r.entro == 3200 && r.salio == 1500 && r.queda == 1700)
    }

    @Test("sin datos no se rompe, y si gastaste más de lo que entró, «queda» es negativo")
    func bordes() {
        let vacio = FlujoMes.build(gastos: [], ingresos: [], now: f(11, 1), calendar: cal)
        #expect(vacio.dias.count == 1 && vacio.queda == 0)
        let mas = FlujoMes.build(gastos: [Gasto(fecha: f(11, 2), monto: 900, categoria: "x", nota: "x")],
                                 ingresos: [Ingreso(fecha: f(11, 1), monto: 100, nota: "x")], now: f(11, 2), calendar: cal)
        #expect(mas.queda == -800)
    }
}
