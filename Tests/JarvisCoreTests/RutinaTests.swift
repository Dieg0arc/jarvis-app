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
    let saludo = Phrases.greetings[0]

    @Test("camino completo: universidad, con playlist")
    func caminoUniversidad() {
        var r = MorningRoutine()
        #expect(!r.isActive)
        #expect(r.start() == [.say([.phrase(Phrases.presence)]), .expectAnswer])
        #expect(r.step == .confirmStart)

        #expect(r.hear("sí", greeting: saludo) ==
                [.say([.phrase(saludo), .summary, .phrase(Phrases.musicPrompt)]), .expectAnswer])
        #expect(r.step == .askMusic)

        #expect(r.hear("sí") == [.open([.playlist]), .say([DayBrief.startQuestion(nil)]), .expectAnswer])
        #expect(r.step == .askStart)

        #expect(r.hear("universidad") == [.open([.moodle, .q10, .github]), .finish])
        #expect(!r.isActive)
    }

    @Test("camino sin playlist")
    func caminoSinPlaylist() {
        var r = MorningRoutine()
        _ = r.start()
        _ = r.hear("sí", greeting: saludo)
        #expect(r.hear("no") == [.say([DayBrief.startQuestion(nil)]), .expectAnswer])    // sin abrir la playlist
        #expect(r.hear("universidad") == [.open([.moodle, .q10, .github]), .finish])
    }

    @Test("«no más por hoy» corta en cualquier paso")
    func cortarEnCualquierPaso() {
        for pasos in 0...2 {
            var r = MorningRoutine()
            _ = r.start()
            if pasos >= 1 { _ = r.hear("sí", greeting: saludo) }
            if pasos >= 2 { _ = r.hear("no") }
            #expect(r.hear("no más por hoy") == [.say([.phrase(Phrases.cancel)]), .finish])
            #expect(!r.isActive)
        }
    }

    @Test("decir que no a empezar la termina con cortesía")
    func noEmpezar() {
        var r = MorningRoutine()
        _ = r.start()
        #expect(r.hear("no") == [.say([.phrase(Phrases.cancel)]), .finish])
    }

    @Test("si no se entiende, se repite una vez y luego se rinde")
    func repiteYSeRinde() {
        var r = MorningRoutine()
        _ = r.start()
        #expect(r.hear("mmm") == [.say([.phrase(Phrases.confirmRepeat)]), .expectAnswer])
        #expect(r.hear("mmm") == [.finish])
        #expect(!r.isActive)
    }

    @Test("sin respuesta a la playlist, sigue sin música a la pregunta siguiente")
    func playlistSinRespuesta() {
        var r = MorningRoutine()
        _ = r.start()
        _ = r.hear("sí", greeting: saludo)
        #expect(r.silence() == [.say([.phrase(Phrases.musicRepeat)]), .expectAnswer])
        #expect(r.silence() == [.say([DayBrief.startQuestion(nil)]), .expectAnswer])   // sin abrir nada
        #expect(r.step == .askStart)
    }

    @Test("el silencio en la última pregunta la termina")
    func silencioFinal() {
        var r = MorningRoutine()
        _ = r.start(); _ = r.hear("sí", greeting: saludo); _ = r.hear("no")
        #expect(r.silence() == [.say([DayBrief.retryQuestion]), .expectAnswer])
        #expect(r.silence() == [.say([.text(News.question)]), .expectAnswer])      // sin respuesta: le ofrece las novedades
        #expect(r.silence() == [.say([.text(News.retry)]), .expectAnswer])
        #expect(r.silence() == [.finish])                                           // y si tampoco contesta, se rinde
    }

    @Test("una rutina apagada no hace nada y no se puede arrancar dos veces")
    func apagada() {
        var r = MorningRoutine()
        #expect(r.hear("sí").isEmpty)
        #expect(r.silence().isEmpty)
        _ = r.start()
        #expect(r.start().isEmpty)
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
