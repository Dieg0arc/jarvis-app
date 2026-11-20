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

@Suite("Quitar un evento de UN solo día")
struct QuitarUnDiaTests {
    func ev(_ id: String, _ title: String, day: Int, _ h1: Int, _ h2: Int) -> CalEvent {
        var c = DateComponents(); c.year = 2026; c.month = 11; c.day = day
        c.hour = h1; let s = Calendar.current.date(from: c)!
        c.hour = h2; let e = Calendar.current.date(from: c)!
        return CalEvent(id: id, title: title, start: s, end: e, allDay: false, calendar: "x")
    }

    @Test("«mañana no voy al gym» y variantes piden quitar el gym de mañana")
    func frases() {
        for (q, palabra) in [("mañana no voy al gym", "gym"), ("ya mañana no voy a ir al gimnasio", "gimnasio"), ("quita el gym de mañana", "gym"),
                             ("borra el gym de mañana, solo ese día, no de los días futuros", "gym"), ("cancela la reunión del viernes", "reunion"),
                             ("señor, mañana no voy a ir al gym entonces quítalo de ese día", "gym")] {
            guard let r = EventTalk.removal(q, now: ahora) else { Issue.record("«\(q)» debía pedir quitar algo"); continue }
            #expect(r.words.contains(palabra), "«\(q)» → \(r.words)")
            #expect(Calendar.current.component(.day, from: r.day) == (q.contains("viernes") ? 20 : 20), "«\(q)»")
        }
    }

    @Test("tus frases reales de las capturas (con las faltas del dictado)")
    func fraseReal() {
        let casos: [(String, [String])] = [
            ("La tarea o bueno el calendario que tengo para mañana de gym espaldilla bórralo sólo el de mañana", ["gym", "espaldilla"]),
            ("necesito que el evento que tengo mañana de gym lo borres sólo el de mañana 20 de noviembre", ["gym"]),
            ("necesito que elimines el evento de mañana que se llama gym", ["gym"]),
            ("Mañana tengo un evento que se llama Jim-espaldilla bórralo", ["jim", "espaldilla"]),
        ]
        for (q, palabras) in casos {
            guard let r = EventTalk.removal(q, now: ahora) else { Issue.record("«\(q)» debía pedir quitar algo"); continue }
            #expect(Set(palabras).isSubset(of: Set(r.words)), "«\(q)» → \(r.words)")
            #expect(Calendar.current.component(.day, from: r.day) == 20, "«\(q)»")
            if case .removeEvent = Router.decide(q, now: ahora) {} else { Issue.record("«\(q)» debía ir a la tarjeta de quitar: \(Router.decide(q, now: ahora))") }
        }
    }

    @Test("una fecha escrita manda sobre «mañana» (después de medianoche «mañana» es otro día)")
    func fechaEscrita() {
        let pasadaLaMedianoche = Calendar.current.date(byAdding: .hour, value: 2, to: ahora)!      // 20-nov 01:00
        let r = EventTalk.removal("mañana no voy al gym el 20 de noviembre", now: pasadaLaMedianoche)
        #expect(r.map { Calendar.current.component(.day, from: $0.day) } == 20)
    }

    @Test("el dictado destroza el nombre y aun así lo encuentra, y distingue entre dos gyms")
    func dictado() {
        let eventos = [ev("a", "Gym - Pechito", day: 20, 20, 22), ev("b", "Gym - Espaldiña", day: 20, 9, 11), ev("c", "Aeropuerto", day: 20, 9, 10)]
        let dia = Calendar.current.date(from: DateComponents(year: 2026, month: 11, day: 20))!
        #expect(EventTalk.match(RemovalRequest(day: dia, words: ["jim", "espaldilla"]), events: eventos).map(\.id) == ["b"])
        #expect(EventTalk.match(RemovalRequest(day: dia, words: ["gym"]), events: eventos).map(\.id) == ["b", "a"])      // dos (por hora): pregunta cuál
        #expect(EventTalk.match(RemovalRequest(day: dia, words: ["aeropuerto"]), events: eventos).map(\.id) == ["c"])
        #expect(EventTalk.match(RemovalRequest(day: dia, words: ["dentista"]), events: eventos).isEmpty)
        #expect(EventTalk.distance("espaldilla", "espaldina") == 2)
    }

    @Test("el router lo manda a la tarjeta de quitar")
    func router() {
        guard case .removeEvent(let r) = Router.decide("mañana no voy al gym", now: ahora) else { Issue.record("debía ser quitar un evento: \(Router.decide("mañana no voy al gym", now: ahora))"); return }
        #expect(r.words == ["gym"])
    }

    @Test("tareas, preguntas y frases sin día NO quitan nada")
    func noQuita() {
        for q in ["borra la tarea de mañana", "mañana tengo gym", "no voy a pagar eso", "cancela a Claude", "¿mañana voy al gym?", "quita el volumen", "no voy a ir"] {
            if case .removeEvent = Router.decide(q, now: ahora) { Issue.record("«\(q)» no debe quitar un evento") }
        }
    }

    @Test("solo coincide el evento de ESE día (no el de hoy ni otros)")
    func soloEseDia() {
        let eventos = [ev("a", "Gym - Pechito", day: 19, 20, 22), ev("b", "Gym - Espaldiña", day: 20, 9, 11), ev("c", "Ética", day: 20, 13, 14)]
        let hits = EventTalk.match(RemovalRequest(day: Calendar.current.date(from: DateComponents(year: 2026, month: 11, day: 20))!, words: ["gym"]), events: eventos)
        #expect(hits.map(\.id) == ["b"])
        let gimnasio = EventTalk.match(RemovalRequest(day: Calendar.current.date(from: DateComponents(year: 2026, month: 11, day: 20))!, words: ["gimnasio"]), events: eventos)
        #expect(gimnasio.map(\.id) == ["b"])          // «gimnasio» = «gym»
    }

    @Test("la tarjeta dice que solo quita ese día")
    func tarjeta() {
        let p = Proposal.removeEvent(ev("b", "Gym - Espaldiña", day: 20, 9, 11))
        #expect(p.headline == "Quitar del Calendario solo ese día" && p.rid == "b" && p.command.isEmpty)
        #expect(p.lines[0] == "«Gym - Espaldiña»" && p.lines[1].hasPrefix("Solo ") && p.lines[1].hasSuffix("9 a 11 de la mañana"))
        #expect(p.lines[2] == "Los demás días no se tocan.")
    }

    @Test("el modelo no puede afirmar que ya quitó algo")
    func sinMentir() {
        #expect(Intent.claimsAction("Ya quité el gym de mañana, señor."))
        #expect(Intent.claimsAction("El evento ha sido cancelado."))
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
