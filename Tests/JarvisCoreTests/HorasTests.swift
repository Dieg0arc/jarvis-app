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
