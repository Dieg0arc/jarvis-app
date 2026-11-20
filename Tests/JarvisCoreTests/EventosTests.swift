import Foundation
import Testing
@testable import JarvisCore

/// Jueves 19 de noviembre de 2026, 23:00 (cuando Diego escribió estas frases).
private let ahora: Date = {
    var c = DateComponents(); c.year = 2026; c.month = 11; c.day = 19; c.hour = 23; c.minute = 0
    return Calendar.current.date(from: c)!
}()

private func hm(_ d: Date) -> String {
    let c = Calendar.current.dateComponents([.day, .hour, .minute], from: d)
    return String(format: "%d %02d:%02d", c.day ?? 0, c.hour ?? 0, c.minute ?? 0)
}

private func borrador(_ q: String) -> EventDraft? {
    if case .draft(let d)? = EventTalk.parse(q, now: ahora) { return d }
    return nil
}

@Suite("Eventos del Calendario: lo que antes Jarvis solo fingía")
struct EventosTests {
    @Test("la frase real: «crees un evento en mi calendario para mañana de nueve a 10 de la mañana»")
    func fraseReal() {
        let d = borrador("Necesito que crees un evento en mi calendario para mañana de nueve a 10 de la mañana")
        #expect(d?.title == "Evento")
        #expect(d.map { hm($0.start) } == "20 09:00" && d.map { hm($0.end) } == "20 10:00")
    }

    @Test("con nombre: «que se llame aeropuerto»")
    func conNombre() {
        let d = borrador("necesito que agregues un evento para mañana de nueve a 10 de la mañana que se llame aeropuerto en mi calendario")
        #expect(d?.title == "Aeropuerto")
        #expect(d.map { hm($0.start) } == "20 09:00" && d.map { hm($0.end) } == "20 10:00")
    }

    @Test("el router lo manda a la tarjeta de evento, no a charla ni a tarea")
    func router() {
        let q = "necesito que agregues un evento para mañana de nueve a 10 de la mañana que se llame aeropuerto en mi calendario"
        guard case .createEvent(let d) = Router.decide(q, now: ahora) else { Issue.record("debía ser un evento: \(Router.decide(q, now: ahora))"); return }
        #expect(d.title == "Aeropuerto")
    }

    @Test("«reunión con Juan», el día de la semana y la tarde")
    func reunion() {
        let d = borrador("crea una reunión con Juan el viernes de 2 a 4 de la tarde")
        #expect(d?.title == "Reunión con Juan")
        #expect(d.map { hm($0.start) } == "20 14:00" && d.map { hm($0.end) } == "20 16:00")
    }

    @Test("«de 11 a 1 de la tarde» no empieza después de terminar")
    func cruceDeMediodia() {
        let d = borrador("agrega un evento mañana de 11 a 1 de la tarde")
        #expect(d.map { hm($0.start) } == "20 11:00" && d.map { hm($0.end) } == "20 13:00")
    }

    @Test("una sola hora dura una hora; también con fecha escrita")
    func unaHora() {
        let d = borrador("programa una salida el 25 de noviembre a las 3 de la tarde")
        #expect(d?.title == "Salida")
        #expect(d.map { hm($0.start) } == "25 15:00" && d.map { hm($0.end) } == "25 16:00")
        let e = borrador("agenda una reunión mañana a las 9:30 de la mañana")
        #expect(e.map { hm($0.start) } == "20 09:30" && e.map { hm($0.end) } == "20 10:30")
    }

    @Test("si falta el día o la hora, pregunta; no adivina")
    func faltaAlgo() {
        #expect(EventTalk.parse("necesito que programemos unas cosas para el calendario de mañana", now: ahora) == .needsInfo(EventTalk.askTime))
        #expect(EventTalk.parse("crea un evento de 9 a 10 de la mañana", now: ahora) == .needsInfo(EventTalk.askDay))
        #expect(EventTalk.parse("crea un evento en mi calendario", now: ahora) == .needsInfo(EventTalk.askBoth))
    }

    @Test("tareas, preguntas y charla NO son eventos")
    func noEsEvento() {
        for q in ["anota reunión con Juan mañana", "recuérdame la reunión de mañana", "crea una tarea para mañana", "dime lo que tengo en mi agenda",
                  "¿qué tengo mañana en el calendario?", "voy a programar el front mañana", "abre mi calendario", "mañana tengo una reunión"] {
            if case .createEvent = Router.decide(q, now: ahora) { Issue.record("«\(q)» no debe crear un evento") }
            if case .askEvent = Router.decide(q, now: ahora) { Issue.record("«\(q)» no debe preguntar por un evento") }
        }
    }

    @Test("la tarjeta lo dice natural y avisa de un cruce")
    func tarjeta() {
        let d = borrador("crea un evento mañana de nueve a 10 de la mañana que se llame aeropuerto")!
        let p = Proposal.event(d, clash: "se cruza con «Gym» (9 a 11 de la mañana).")
        #expect(p.headline == "Crear evento en el Calendario")
        #expect(p.lines.count == 3 && p.lines[0] == "«Aeropuerto»" && p.lines[2].hasPrefix("Ojo: se cruza con «Gym»"))
        #expect(p.lines[1].hasSuffix("9 a 10 de la mañana"))
        #expect(p.command.isEmpty)       // no es una orden de Recordatorios
    }
}

@Suite("Jarvis no afirma lo que no hizo")
struct SinMentirTests {
    @Test("las dos mentiras reales de las capturas se descartan")
    func mentiras() {
        #expect(Intent.claimsAction("Estoy creando el evento «Aeropuerto» para mañana de 9:00 a 10:00. ¿Con qué tarea quiere empezar hoy?"))
        #expect(Intent.claimsAction("El evento «Aeropuerto» está programado para mañana de 9:00 a 10:00, señor."))
        #expect(!Intent.claimsAction("Para crear un evento dígame: «crea un evento mañana de 9 a 10»."))
    }
}

@Suite("«¿Qué tengo hoy?» sin saludar de nuevo")
struct ResumenNaturalTests {
    let evento = CalEvent(id: "1", title: "Investigación disciplinar", start: ahora.addingTimeInterval(-11 * 3600), end: ahora.addingTimeInterval(-7 * 3600), allDay: false, calendar: "x")

    @Test("pedido a media charla: «Señor, para hoy tiene:», sin «Buenas noches»")
    func sinSaludo() {
        let t = Briefing.facts(now: ahora, tasks: [], events: [evento], slots: [], calendar: .granted, greeting: false)
        #expect(t.hasPrefix("Señor, para hoy tiene:\n"))
        #expect(!t.contains("Buenas") && !t.contains("Hoy es jueves"))
        #expect(t.contains("No le queda ningún hueco") && t.contains("No tiene tareas pendientes"))
    }

    @Test("el saludo del día se conserva al abrir la app")
    func conSaludo() {
        let t = Briefing.facts(now: ahora, tasks: [], events: [evento], slots: [], calendar: .granted)
        #expect(t.hasPrefix("Buenas noches, señor. Hoy es jueves"))
    }

    @Test("sin eventos: «Señor, para hoy no tiene nada en la agenda»")
    func vacio() {
        let t = Briefing.facts(now: ahora, tasks: [], events: [], slots: [], calendar: .granted, greeting: false)
        #expect(t.hasPrefix("Señor, para hoy no tiene nada en la agenda."))
    }

    @Test("«¿qué tengo mañana?»: agenda de mañana, no la de hoy")
    func manana() {
        let cal = Calendar.current
        let manana9 = cal.date(byAdding: .hour, value: 10, to: ahora)!        // 20-nov 09:00
        let aero = CalEvent(id: "2", title: "Aeropuerto", start: manana9, end: manana9.addingTimeInterval(3600), allDay: false, calendar: "x")
        let t = Briefing.tomorrow(now: ahora, tasks: [], events: [evento, aero], calendar: .granted)
        #expect(t.hasPrefix("Señor, para mañana tiene:\n"))
        #expect(t.contains("Aeropuerto") && !t.contains("Investigación"))
        #expect(Briefing.tomorrow(now: ahora, tasks: [], events: [evento], calendar: .granted).hasPrefix("Señor, para mañana no tiene nada en la agenda."))
        for q in ["qué tengo mañana", "¿Qué tengo para mañana?", "mi agenda de mañana"] { #expect(Intent.isTomorrowBriefing(q), "«\(q)»") }
        #expect(!Intent.isTomorrowBriefing("qué tengo hoy"))
    }
}
