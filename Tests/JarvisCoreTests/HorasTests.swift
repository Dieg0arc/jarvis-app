import Foundation
import Testing
@testable import JarvisCore

@Suite("Horas habladas: como las diría una persona")
struct HorasTests {
    func dice(_ s: String) -> String { SpokenTime.naturalize(s) }

    @Test("«07:00» es «7 de la mañana», no «siete cero cero»")
    func enPunto() {
        #expect(dice("a las 07:00") == "a las 7 de la mañana")
        #expect(dice("a las 7am") == "a las 7 de la mañana")
        #expect(dice("a las 7 am") == "a las 7 de la mañana")
        #expect(dice("a las 20:00") == "a las 8 de la noche")
        #expect(dice("a las 18:00") == "a las 6 de la tarde")
        #expect(dice("a las 12:00") == "a las 12 del mediodía")
        #expect(dice("a las 00:00") == "a medianoche")
    }

    @Test("«3:30» es «3 y media»; «:15» es «y cuarto»; «:45» es «menos cuarto»")
    func fracciones() {
        #expect(dice("a las 15:30") == "a las 3 y media de la tarde")
        #expect(dice("a las 3:30 pm") == "a las 3 y media de la tarde")
        #expect(dice("a las 6:15 am") == "a las 6 y cuarto de la mañana")
        #expect(dice("Son las 19:45, señor.") == "Son las 8 menos cuarto de la noche, señor.")
        #expect(dice("a las 9:05") == "a las 9 y 5 de la mañana")
        #expect(dice("a las 10:40") == "a las 10 y 40 de la mañana")
    }

    @Test("la una es femenina: «a la una»")
    func laUna() {
        #expect(dice("a las 13:00") == "a la una de la tarde")
        #expect(dice("mañana a la 1 pm") == "mañana a la una de la tarde")
        #expect(dice("a las 1:30 pm") == "a la una y media de la tarde")
    }

    @Test("los rangos dicen la parte del día una sola vez")
    func rangos() {
        #expect(dice("06:45–07:00 — Comienzo") == "de 7 menos cuarto a 7 de la mañana — Comienzo")
        #expect(dice("12:00–15:30") == "de 12 a 3 y media de la tarde")
        #expect(dice("17:00–20:00") == "de 5 de la tarde a 8 de la noche")
        #expect(dice("20:00–22:00") == "de 8 a 10 de la noche")
        #expect(dice("de 5:30 a 7:30 pm") == "de 5 y media de la tarde a 7 y media de la noche")
        #expect(dice("de 1:00 a 3:00 pm") == "de una a 3 de la tarde")
        #expect(dice("de 11:30 am a 1 pm") == "de 11 y media de la mañana a una de la tarde")
        #expect(dice("Está libre de 10:00 a 12:00") == "Está libre de 10 a 12 del mediodía")
    }

    @Test("formato de las clases del chat («12 a 3:30 pm») también suena bien")
    func clases() {
        #expect(dice("Investigación disciplinar de 12 a 3:30 pm") == "Investigación disciplinar de 12 a 3 y media de la tarde")
        #expect(dice("Gimnasio: Gym de 8 a 10 pm") == "Gimnasio: Gym de 8 a 10 de la noche")
    }

    @Test("lo que NO es una hora no se toca")
    func noEsHora() {
        for s in ["Hoy es jueves, 19 de noviembre.", "Abrí localhost:5173", "Tiene 3 tareas pendientes", "2026-11-19", "cuesta $12.900",
                  "son 15 minutos", "en 20 min", "Zona 4 y 5 amigos"] {
            #expect(dice(s) == s, "«\(s)»")
        }
    }

    @Test("una frase completa del resumen de hoy")
    func resumen() {
        let q = "Hoy tiene clase: Investigación disciplinar de 12:00–15:30 y Gestión de 17:00–20:00. Despertador a las 06:45."
        #expect(dice(q) == "Hoy tiene clase: Investigación disciplinar de 12 a 3 y media de la tarde y Gestión de 5 de la tarde a 8 de la noche. Despertador a las 7 menos cuarto de la mañana.")
    }
}

@Suite("Dinero hablado: en pesos, nunca dólares")
struct DineroHabladoTests {
    func dice(_ s: String) -> String { SpokenMoney.naturalize(s) }

    @Test("los montos que pediste: «quinientos mil pesos» y «doscientos mil quinientos pesos»")
    func tusEjemplos() {
        #expect(dice("$500.000") == "quinientos mil pesos")
        #expect(dice("$200.500") == "doscientos mil quinientos pesos")
    }

    @Test("cantidades de todos los tamaños")
    func tamanos() {
        #expect(SpokenMoney.pesos(1) == "un peso")
        #expect(SpokenMoney.pesos(21) == "veintiún pesos")
        #expect(SpokenMoney.pesos(120) == "ciento veinte pesos")
        #expect(SpokenMoney.pesos(101) == "ciento un pesos")
        #expect(SpokenMoney.pesos(1_000) == "mil pesos")
        #expect(SpokenMoney.pesos(12_900) == "doce mil novecientos pesos")
        #expect(SpokenMoney.pesos(21_000) == "veintiún mil pesos")
        #expect(SpokenMoney.pesos(100_000) == "cien mil pesos")
        #expect(SpokenMoney.pesos(473_670) == "cuatrocientos setenta y tres mil seiscientos setenta pesos")
        #expect(SpokenMoney.pesos(1_000_000) == "un millón de pesos")
        #expect(SpokenMoney.pesos(2_000_000) == "dos millones de pesos")
        #expect(SpokenMoney.pesos(1_454_330) == "un millón cuatrocientos cincuenta y cuatro mil trescientos treinta pesos")
        #expect(SpokenMoney.pesos(31_000_500) == "treinta y un millones quinientos pesos")
    }

    @Test("dentro de una frase, con centavos y con espacio después del «$»")
    func enFrases() {
        #expect(dice("Debe $473.670 y le quedan $1.454.330 de cupo, señor.") == "Debe cuatrocientos setenta y tres mil seiscientos setenta pesos y le quedan un millón cuatrocientos cincuenta y cuatro mil trescientos treinta pesos de cupo, señor.")
        #expect(dice("Total ahorrado: $ 920.770,40") == "Total ahorrado: novecientos veinte mil setecientos setenta pesos")
        #expect(dice("En «Mes» tiene $100.122,52.") == "En «Mes» tiene cien mil ciento veintitrés pesos.")      // redondea, igual que el chat ($100.123)
        #expect(dice("Hoy puede gastar máximo $30.791.") == "Hoy puede gastar máximo treinta mil setecientos noventa y un pesos.")
        #expect(dice("Se cobra iCloud ($12.900)") == "Se cobra iCloud (doce mil novecientos pesos)")
    }

    @Test("lo que no es dinero no se toca")
    func noEsDinero() {
        for s in ["Hoy es 20 de noviembre", "Tiene 3 tareas", "cuesta 50 mil", "el símbolo $ solo", "$abc", "a las 3:30"] {
            #expect(dice(s) == s, "«\(s)»")
        }
    }

    @Test("junto con las horas")
    func conHoras() {
        let t = SpokenTime.naturalize(SpokenMoney.naturalize("A las 15:30 gastó $23.000 en el Oxxo."))
        #expect(t == "A las 3 y media de la tarde gastó veintitrés mil pesos en el Oxxo.")
    }
}

@Suite("Preguntas de siempre: solo al EMPEZAR")
struct EmpezarTests {
    @Test("«empecemos con…» y «voy a trabajar en…» sí disparan las preguntas")
    func siEmpieza() {
        for q in ["empecemos con Fingest", "voy a trabajar en Fingest", "vamos a empezar con inglés", "voy a empezar con el gym", "trabajemos en el proyecto",
                  "Jarvis, empecemos con la universidad", "sigamos con Fingest"] {
            #expect(FollowUp.isStart(q), "«\(q)»")
        }
    }

    @Test("cualquier otra orden se hace y ya, sin preguntas")
    func noEmpieza() {
        for q in ["abre Docker", "qué hora es", "dime lo que tengo hoy en mi agenda", "anota comprar café", "abre gmail", "ejecuta universidad",
                  "programa una reunión mañana a las 9", "pon mi playlist", "WhatsApp"] {
            #expect(!FollowUp.isStart(q), "«\(q)»")
        }
    }
}
