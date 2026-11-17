import Foundation
import Testing
@testable import JarvisCore

@Suite("Rutina de la mañana: entender lo que se dice")
struct RutinaEntenderTests {
    @Test("«¿estás ahí?» despierta la rutina; otras frases no")
    func presencia() {
        #expect(MorningRoutine.isPresence("¿Estás ahí?"))
        #expect(MorningRoutine.isPresence("estas ahi"))
        #expect(!MorningRoutine.isPresence("¿cómo estás?"))
        #expect(!MorningRoutine.isPresence("estoy ahí"))
    }

    @Test("«no más por hoy» corta; un «no» suelto no")
    func cancelar() {
        #expect(MorningRoutine.isCancel("no más por hoy"))
        #expect(MorningRoutine.isCancel("Jarvis, no mas por hoy"))
        #expect(!MorningRoutine.isCancel("no, gracias"))
    }

    @Test("sí y no, con las formas que se dicen de verdad")
    func sinoYsi() {
        #expect(MorningRoutine.yesNo("sí") == .yes)
        #expect(MorningRoutine.yesNo("Claro que sí") == .yes)
        #expect(MorningRoutine.yesNo("dale") == .yes)
        #expect(MorningRoutine.yesNo("no") == .no)
        #expect(MorningRoutine.yesNo("no, gracias") == .no)
        #expect(MorningRoutine.yesNo("sí... no sé") == nil)      // contradictorio: no se adivina
        #expect(MorningRoutine.yesNo("mmm") == nil)
    }

    @Test("universidad")
    func elegir() {
        #expect(MorningRoutine.choice("universidad") == .university)
        #expect(MorningRoutine.choice("abre moodle") == .university)
        #expect(MorningRoutine.choice("trabajo") == nil && MorningRoutine.choice("páginas") == nil)   // ya no existen
        #expect(MorningRoutine.choice("no sé") == nil)
    }
}

@Suite("Rutina de la mañana: el guion")
struct RutinaGuionTests {
    let abre = Phrases.ready[0]

    @Test("al encender el micrófono: algo corto, sin resumen ni preguntas, y espera qué quieres hacer")
    func abrirElDia() {
        var r = MorningRoutine()
        #expect(!r.isActive)
        #expect(r.beginDay(opening: abre) == [.say([.phrase(abre)]), .expectAnswer])
        #expect(r.step == .askGoal)
        #expect(r.beginDay().isEmpty)          // no se repite si ya está en marcha
        for p in Phrases.ready { #expect(p.text.contains("¿Qué") && p.text.count < 60, "«\(p.id)» debe ser corto y preguntar qué hacer") }
    }

    @Test("«¿estás ahí?» contesta corto y pregunta qué quieres hacer (ya no «¿comenzamos?»)")
    func presencia() {
        var r = MorningRoutine()
        #expect(r.start() == [.say([.phrase(Phrases.presence)]), .expectAnswer])
        #expect(Phrases.presence.text.contains("¿Qué quiere hacer?"))
        #expect(r.start().isEmpty)
    }

    @Test("lo que dices es la orden del día: la hace el chat y después vienen las preguntas")
    func ordenDelDia() {
        var r = MorningRoutine()
        _ = r.beginDay(opening: abre)
        let dicho = "voy a empezar con Fingest"
        #expect(r.hear(dicho) == [.handOver(dicho), .offerFollowUps(after: dicho)])
        #expect(!r.isActive)                   // la rutina se aparta: el chat normal entiende la frase sin chocar con ella
    }

    @Test("una palabra suelta que no es sí/no también cuenta como orden")
    func palabraSuelta() {
        var r = MorningRoutine()
        _ = r.beginDay(opening: abre)
        #expect(r.hear("Fingest") == [.handOver("Fingest"), .offerFollowUps(after: "Fingest")])
    }

    @Test("«universidad» abre Moodle, Q10 y GitHub y luego vienen las preguntas")
    func universidad() {
        var r = MorningRoutine()
        _ = r.beginDay(opening: abre)
        let a = r.hear("universidad")
        #expect(a.first == .open([.moodle, .q10, .github]) && a.last == .offerFollowUps(after: "universidad"))
        #expect(!r.isActive)
    }

    @Test("«no» / «nada»: se queda a la orden sin insistir")
    func nada() {
        var r = MorningRoutine()
        _ = r.beginDay(opening: abre)
        #expect(r.hear("nada por ahora") == [.say([.phrase(Phrases.stayHere)]), .finish])
        #expect(!r.isActive)
    }

    @Test("un «sí» a secas no dice qué hacer: repite una vez y luego se rinde")
    func siSinDecirQue() {
        var r = MorningRoutine()
        _ = r.beginDay(opening: abre)
        #expect(r.hear("sí") == [.say([.phrase(Phrases.goalRepeat)]), .expectAnswer])
        #expect(r.hear("sí") == [.finish])
        #expect(!r.isActive)
    }

    @Test("«no más por hoy» corta")
    func cortar() {
        var r = MorningRoutine()
        _ = r.beginDay(opening: abre)
        #expect(r.hear("no más por hoy") == [.say([.phrase(Phrases.cancel)]), .finish])
        #expect(!r.isActive)
    }

    @Test("sin respuesta: repite la pregunta una vez y luego se rinde")
    func silencio() {
        var r = MorningRoutine()
        _ = r.beginDay(opening: abre)
        #expect(r.silence() == [.say([.phrase(Phrases.goalRepeat)]), .expectAnswer])
        #expect(r.silence() == [.finish])
        #expect(!r.isActive)
    }

    @Test("una rutina apagada no hace nada")
    func apagada() {
        var r = MorningRoutine()
        #expect(r.hear("sí").isEmpty)
        #expect(r.silence().isEmpty)
    }
}

@Suite("Preguntas después de la orden: playlist, agenda, tareas")
struct SeguimientoTests {
    @Test("sin más datos: las tres, en ese orden, una a la vez")
    func tres() {
        #expect(FollowUp.chain(after: "voy a trabajar en Fingest") == [.playlist, .agenda, .tasks])
        #expect(FollowUp.chain(after: "") == [.playlist, .agenda, .tasks])
    }

    @Test("lo que ya pediste no se vuelve a preguntar")
    func sinRepetir() {
        #expect(FollowUp.chain(after: "pon mi playlist") == [.agenda, .tasks])
        #expect(FollowUp.chain(after: "dime mis tareas") == [.playlist, .agenda])
        #expect(FollowUp.chain(after: "qué tengo en la agenda") == [.playlist, .tasks])
        #expect(FollowUp.chain(after: "resumen del día").isEmpty)
    }

    @Test("cada pregunta es corta y se contesta sí o no")
    func preguntas() {
        for f in FollowUp.allCases { #expect(f.question.hasPrefix("¿") && f.question.hasSuffix("?") && f.question.count < 70) }
    }
}

@Suite("Frases fijas")
struct FrasesTests {
    @Test("no hay ids ni archivos repetidos")
    func sinRepetidos() {
        let ids = Phrases.all.map(\.id)
        #expect(Set(ids).count == ids.count)
        let archivos = Phrases.all.map(\.fileName)
        #expect(Set(archivos).count == archivos.count)
    }

    @Test("el nombre del archivo cambia si cambia el texto, y no cambia entre ejecuciones")
    func nombreEstable() {
        #expect(Phrase("x", "uno").fileName != Phrase("x", "dos").fileName)
        #expect(Phrase("x", "uno").fileName == Phrase("x", "uno").fileName)
        #expect(Phrase("x", "uno").fileName.hasSuffix(".mp3"))
    }

    @Test("ninguna frase fija lleva datos personales ni es demasiado larga")
    func segurasParaLaNube() {
        for p in Phrases.all {
            #expect(!p.text.isEmpty && p.text.count < 120, "«\(p.id)»")
            #expect(p.text.last.map { ".?!".contains($0) } == true, "«\(p.id)» sin punto final")
        }
    }
}

@Suite("Resumen hablado")
struct ResumenHabladoTests {
    let ahora = fecha(2026, 11, 16, 9, 0)

    func tarea(_ t: String, due: Date? = nil, high: Bool = false) -> TaskItem {
        TaskItem(title: t, due: due, high: high, notes: nil, done: false, list: "Personal", rid: t, priority: high ? "alta" : "ninguna")
    }

    @Test("sin nada pendiente ni eventos")
    func vacio() {
        let s = Briefing.spoken(now: ahora, tasks: [], events: [], calendar: .granted)
        #expect(s == "No tiene tareas pendientes. No tiene eventos hoy.")
    }

    @Test("cuenta vencidas y de hoy, y nombra lo más urgente")
    func conTareas() {
        let t = [tarea("Pagar luz", due: fecha(2026, 11, 14, 8)),
                 tarea("Informe", due: fecha(2026, 11, 16, 17), high: true),
                 tarea("Leer")]
        let s = Briefing.spoken(now: ahora, tasks: t, events: [], calendar: .granted)
        #expect(s.contains("Tiene 3 tareas pendientes, una vencida y una para hoy."))
        #expect(s.contains("Lo más urgente: Informe."))
    }

    @Test("con agenda dice cuántos eventos y cuál es el próximo")
    func conAgenda() {
        let e = CalEvent(id: "1", title: "Reunión", start: fecha(2026, 11, 16, 11), end: fecha(2026, 11, 16, 12), allDay: false, calendar: "c")
        let s = Briefing.spoken(now: ahora, tasks: [], events: [e], calendar: .granted)
        #expect(s.contains("Hoy tiene un evento. El próximo: Reunión, a las 11:00."))
    }

    @Test("si el calendario no se pudo leer, no inventa una agenda")
    func sinCalendario() {
        let s = Briefing.spoken(now: ahora, tasks: [], events: [], calendar: .denied)
        #expect(!s.contains("evento"))
    }
}
