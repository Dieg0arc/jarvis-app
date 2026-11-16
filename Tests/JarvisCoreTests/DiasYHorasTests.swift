import Foundation
import Testing
@testable import JarvisCore

/// Fecha local fija para las pruebas (el 15 de noviembre de 2026 es domingo).
func fecha(_ y: Int, _ m: Int, _ d: Int, _ h: Int = 10, _ min: Int = 0) -> Date {
    Calendar.current.date(from: DateComponents(year: y, month: m, day: d, hour: h, minute: min))!
}

@Suite("Días con nombre")
struct DayWordsTests {
    let domingo = fecha(2026, 11, 15)

    @Test("«el lunes» dicho en domingo es el día siguiente (el caso real que fallaba)")
    func lunesDesdeDomingo() {
        let d = Intent.namedDay("mueve el taller de electiva para el lunes a las 8 de la mañana", now: domingo)
        #expect(d == fecha(2026, 11, 16, 0, 0))
    }

    @Test("mañana, pasado mañana y hoy")
    func palabrasRelativas() {
        #expect(Intent.namedDay("recuérdame llamar mañana", now: domingo) == fecha(2026, 11, 16, 0))
        #expect(Intent.namedDay("pasado mañana a las cinco", now: domingo) == fecha(2026, 11, 17, 0))
        #expect(Intent.namedDay("perdón, mejor para hoy", now: domingo) == fecha(2026, 11, 15, 0))
    }

    @Test("un día de la semana es su próxima vez, nunca hoy")
    func mismoDiaSaltaUnaSemana() {
        let lunes = fecha(2026, 11, 16)
        #expect(Intent.namedDay("el lunes", now: lunes) == fecha(2026, 11, 23, 0))
        #expect(Intent.namedDay("el viernes", now: lunes) == fecha(2026, 11, 20, 0))
    }

    @Test("«de la mañana» es parte del día, no el día de mañana")
    func mananaComoParteDelDia() {
        #expect(Intent.namedDay("pon la tarea a las 8 de la mañana", now: domingo) == nil)
        #expect(Intent.namedDay("a las 8 de la mañana el lunes", now: domingo) == fecha(2026, 11, 16, 0))
    }

    @Test("si la frase nombra dos días, no se adivina")
    func ambiguo() {
        #expect(Intent.namedDay("cámbiala del lunes al martes", now: domingo) == nil)
        #expect(Intent.namedDay("sin ningún día", now: domingo) == nil)
    }
}

@Suite("Hora clara")
struct ClearTimeTests {
    @Test("con parte del día")
    func conParteDelDia() {
        #expect(Intent.clearTime("a las 8 de la mañana")?.hour == 8)
        #expect(Intent.clearTime("a las 5 de la tarde")?.hour == 17)
        #expect(Intent.clearTime("a las cinco de la tarde")?.hour == 17)
        #expect(Intent.clearTime("a las 9 de la noche")?.hour == 21)
        #expect(Intent.clearTime("a las 8 pm")?.hour == 20)
        let t = Intent.clearTime("a las 4:30 de la tarde")
        #expect(t?.hour == 16 && t?.minute == 30)
    }

    @Test("formato de 24 horas")
    func veinticuatroHoras() {
        let t = Intent.clearTime("a las 17:30")
        #expect(t?.hour == 17 && t?.minute == 30)
    }

    @Test("«a las 5» sin más es ambiguo: manda el modelo")
    func ambiguoSinParteDelDia() {
        #expect(Intent.clearTime("mañana a las 5") == nil)
        #expect(Intent.clearTime("sin hora") == nil)
    }
}

@Suite("Fecha final (modelo + palabras)")
struct DueFromWordsTests {
    let domingo = fecha(2026, 11, 15)

    @Test("corrige el día que el modelo contó mal")
    func corrigeElLunes() {
        let r = Intent.dueFromWords("mueve el taller para el lunes a las 8 de la mañana",
                                    now: domingo, modelDue: "2026-11-17 08:00")
        #expect(r == "2026-11-16 08:00")
    }

    @Test("respeta la hora del modelo cuando la frase no la aclara")
    func respetaLaHoraDelModelo() {
        let r = Intent.dueFromWords("crea una tarea para el viernes", now: domingo, modelDue: "2026-11-21 09:00")
        #expect(r == "2026-11-20 09:00")
    }

    @Test("nunca inventa una fecha si el modelo no puso ninguna")
    func sinFechaDelModelo() {
        #expect(Intent.dueFromWords("para el lunes", now: domingo, modelDue: nil) == nil)
    }

    @Test("si ya está bien, no hay nada que corregir")
    func yaCorrecta() {
        #expect(Intent.dueFromWords("para el lunes a las 8 de la mañana", now: domingo, modelDue: "2026-11-16 08:00") == nil)
    }

    @Test("sin día con nombre en la frase, no toca nada")
    func sinDia() {
        #expect(Intent.dueFromWords("ponle prioridad alta", now: domingo, modelDue: "2026-11-17 08:00") == nil)
    }
}
