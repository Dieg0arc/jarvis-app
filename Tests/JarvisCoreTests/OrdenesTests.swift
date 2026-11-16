import Foundation
import Testing
@testable import JarvisCore

@Suite("Elegir lista")
struct ListChoiceTests {
    @Test("una tarea nueva va a tu lista real, no a la de pruebas")
    func prefiereLaListaReal() {
        #expect(ListChoice.choose(requested: nil, writable: ["Jarvis-pruebas", "Personal"]) == "Personal")
    }

    @Test("si solo hay lista de pruebas, se usa esa")
    func soloPruebas() {
        #expect(ListChoice.choose(requested: nil, writable: ["Jarvis-pruebas"]) == "Jarvis-pruebas")
    }

    @Test("si piden una lista permitida, esa (sin importar mayúsculas)")
    func listaPedida() {
        #expect(ListChoice.choose(requested: "personal", writable: ["Jarvis-pruebas", "Personal"]) == "Personal")
        #expect(ListChoice.choose(requested: "Jarvis-pruebas", writable: ["Jarvis-pruebas", "Personal"]) == "Jarvis-pruebas")
    }

    @Test("una lista no permitida se ignora")
    func listaNoPermitida() {
        #expect(ListChoice.choose(requested: "Trabajo", writable: ["Personal"]) == "Personal")
    }

    @Test("sin listas permitidas no hay dónde crear")
    func sinListas() {
        #expect(ListChoice.choose(requested: nil, writable: []) == nil)
    }
}

@Suite("Interpretar la respuesta del modelo")
struct ActionParserTests {
    let writable: Set<String> = ["Jarvis-pruebas", "Personal"]
    let tareas = [
        TaskItem(title: "Taller electiva", due: nil, high: false, notes: nil, done: false,
                 list: "Personal", rid: "x-apple-reminder://A", priority: "ninguna"),
        TaskItem(title: "Solo lectura", due: nil, high: false, notes: nil, done: false,
                 list: "Trabajo", rid: "x-apple-reminder://B", priority: "ninguna"),
    ]

    func propuesta(_ o: ParseOutcome) -> Proposal? { if case .proposal(let p) = o { return p } else { return nil } }

    @Test("crear: va a la lista real y conserva título, hora y prioridad")
    func crear() {
        let r = ActionParser.interpret(
            reply: #"{"action":"create","title":"Llamar a mamá","due":"2026-11-16 17:00","priority":"urgente"}"#,
            numbered: tareas, writable: writable)
        let p = propuesta(r)
        #expect(p?.kind == .create)
        #expect(p?.list == "Personal")
        #expect(p?.title == "Llamar a mamá")
        #expect(p?.due == "2026-11-16 17:00")
        #expect(p?.priority == "alta")
    }

    @Test("crear: corrige el día cuando el modelo cuenta mal")
    func crearCorrigeElDia() {
        let r = ActionParser.interpret(
            reply: #"{"action":"create","title":"Estudiar","due":"2026-11-17 08:00"}"#,
            numbered: tareas, writable: writable,
            userText: "me haces una tarea para el lunes a las 8 de la mañana que diga estudiar",
            now: fecha(2026, 11, 15))
        #expect(propuesta(r)?.due == "2026-11-16 08:00")
    }

    @Test("«dentro de cinco minutos» lo calcula el código y manda sobre el modelo")
    func relativoManda() {
        let r = ActionParser.interpret(
            reply: #"{"action":"create","title":"Presupuestos","due":"2026-01-01 00:00"}"#,
            numbered: tareas, writable: writable, relativeDue: "2026-11-15 10:05",
            userText: "dentro de cinco minutos", now: fecha(2026, 11, 15))
        #expect(propuesta(r)?.due == "2026-11-15 10:05")
    }

    @Test("completar y editar por número, aunque el modelo envuelva el JSON en texto")
    func completarYEditar() {
        let c = ActionParser.interpret(reply: #"{"action":"complete","task":1}"#, numbered: tareas, writable: writable)
        #expect(propuesta(c)?.kind == .complete)
        let u = ActionParser.interpret(
            reply: "Claro, aquí está:\n```json\n{\"action\":\"update\",\"task\":1,\"priority\":\"baja\"}\n```",
            numbered: tareas, writable: writable)
        #expect(propuesta(u)?.kind == .update)
        #expect(propuesta(u)?.priority == "baja")
    }

    @Test("lo que NO debe generar tarjeta")
    func sinTarjeta() {
        let casos = [
            #"{"action":"complete","task":999}"#,        // número que no existe
            #"{"action":"complete"}"#,                   // sin número
            #"{"action":"delete","task":1}"#,            // borrar nunca
            "Claro, con gusto te ayudo.",                // texto sin JSON
            #"{"action":"create"}"#,                     // crear sin título
            #"{"action":"complete","task":2}"#,          // lista de solo lectura
        ]
        for caso in casos {
            #expect(propuesta(ActionParser.interpret(reply: caso, numbered: tareas, writable: writable)) == nil, "«\(caso)»")
        }
    }

    @Test("sin listas permitidas no se crea nada")
    func sinListasPermitidas() {
        let r = ActionParser.interpret(reply: #"{"action":"create","title":"x"}"#, numbered: tareas, writable: [])
        #expect(propuesta(r) == nil)
    }

    @Test("una fecha inválida se ignora")
    func fechaInvalida() {
        let r = ActionParser.interpret(reply: #"{"action":"create","title":"x","due":"mañana"}"#,
                                       numbered: tareas, writable: writable)
        #expect(propuesta(r)?.due == nil)
    }
}

@Suite("Intención")
struct IntentTests {
    @Test("borrar nunca es una orden válida") func borrar() {
        #expect(Intent.isDelete("borra la tarea de dinero papa"))
        #expect(!Intent.isDelete("marca como hecha la de dinero papa"))
    }

    @Test("órdenes y preguntas") func ordenesYPreguntas() {
        #expect(Intent.isCommand("recuérdame llamar a mi papá"))
        #expect(Intent.isCommand("ya terminé el proyecto de inglés"))
        #expect(!Intent.isCommand("¿cuál es mi tarea más importante?"))
        #expect(Intent.isCommand("¿puedes marcar la de debate como hecha?"))
    }

    @Test("una corrección solo es orden si acabas de tocar una tarea") func contexto() {
        #expect(Intent.isCommand("perdón, mejor para hoy a las 4:37 y que sea urgente", hasRecentContext: true))
        #expect(!Intent.isCommand("para hoy a las 4:37 y que sea urgente", hasRecentContext: false))
    }

    @Test("el resumen del día") func resumen() {
        #expect(Intent.isBriefing("dame el resumen del día"))
        #expect(!Intent.isBriefing("hola, cómo estás"))
    }

    @Test("el modelo no puede afirmar que ya hizo un cambio en charla libre") func afirmacionFalsa() {
        #expect(Intent.claimsAction("He actualizado tu lista."))
        #expect(!Intent.claimsAction("Tienes tres tareas pendientes."))
    }

    @Test("tiempos relativos los calcula el código") func relativos() {
        let ahora = fecha(2026, 11, 15, 10, 0)
        #expect(Intent.relativeDue("dentro de cinco minutos", now: ahora) == "2026-11-15 10:05")
        #expect(Intent.relativeDue("en 2 horas", now: ahora) == "2026-11-15 12:00")
        #expect(Intent.relativeDue("dentro de media hora", now: ahora) == "2026-11-15 10:30")
        #expect(Intent.relativeDue("en cuarenta y cinco minutos", now: ahora) == "2026-11-15 10:45")
        #expect(Intent.relativeDue("mañana a las 5", now: ahora) == nil)
    }
}
