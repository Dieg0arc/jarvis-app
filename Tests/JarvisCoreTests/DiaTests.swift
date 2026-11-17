import Foundation
import Testing
@testable import JarvisCore

private func tarea(_ t: String, due: Date? = nil, high: Bool = false, done: Bool = false) -> TaskItem {
    TaskItem(title: t, due: due, high: high, notes: nil, done: done, list: "Personal", rid: "rid-\(t)", priority: high ? "alta" : "ninguna")
}

private func evento(_ t: String, _ h: Int, _ m: Int = 0, hasta: Int? = nil) -> CalEvent {
    CalEvent(id: t, title: t, start: fecha(2026, 11, 16, h, m), end: fecha(2026, 11, 16, hasta ?? h + 1, m), allDay: false, calendar: "c")
}

@Suite("El día contado en voz alta")
struct DayBriefTests {
    let ahora = fecha(2026, 11, 16, 9, 0)      // lunes
    let tareas: [TaskItem] = [
        tarea("Pagar la luz", due: fecha(2026, 11, 14, 8)),
        tarea("Informe", due: fecha(2026, 11, 16, 17, 30), high: true),
        tarea("Llamar a mamá", due: fecha(2026, 11, 16, 0, 0)),
        tarea("Leer"),
    ]

    @Test("nombra las vencidas, las de hoy con su hora, la agenda y el hueco")
    func completo() {
        let slots = [FreeSlots.Slot(start: fecha(2026, 11, 16, 14), end: fecha(2026, 11, 16, 16, 30))]
        let s = DayBrief.spoken(now: ahora, tasks: tareas, events: [evento("Reunión", 11), evento("Dentista", 15, 30)],
                                calendar: .granted, slots: slots)
        #expect(s.hasPrefix("Hoy es lunes, 16 de noviembre."))
        #expect(s.contains("Tiene 4 tareas pendientes."))
        #expect(s.contains("Una vencida: Pagar la luz."))
        #expect(s.contains("Para hoy: Llamar a mamá y Informe a las 17:30."))     // por hora; la que no tiene hora no se inventa una
        #expect(s.contains("Le quedan 2 eventos: Reunión a las 11:00 y Dentista a las 15:30."))
        #expect(s.contains("Su mayor hueco libre es de 14:00 a 16:30."))
    }

    @Test("lo ya pasado no se cuenta como pendiente en la agenda")
    func agendaYaPasada() {
        let s = DayBrief.spoken(now: fecha(2026, 11, 16, 13), tasks: [], events: [evento("Reunión", 11)], calendar: .granted)
        #expect(s.contains("Ya no le quedan eventos hoy."))
    }

    @Test("sin permiso de calendario no inventa agenda ni huecos")
    func sinCalendario() {
        let s = DayBrief.spoken(now: ahora, tasks: tareas, events: [], calendar: .denied,
                                slots: [FreeSlots.Slot(start: fecha(2026, 11, 16, 9), end: fecha(2026, 11, 16, 21))])
        #expect(!s.contains("evento") && !s.contains("hueco"))
    }

    @Test("día libre")
    func libre() {
        let s = DayBrief.spoken(now: ahora, tasks: [], events: [], calendar: .granted)
        #expect(s.contains("No tiene tareas pendientes.") && s.contains("No tiene eventos en su agenda hoy."))
    }

    @Test("sugiere lo vencido primero y dice por qué")
    func sugerencia() {
        let s = DayBrief.suggestion(now: ahora, tasks: tareas)
        #expect(s?.title == "Pagar la luz")
        #expect(s?.reason.contains("venció el") == true)
        #expect(s?.rid == "rid-Pagar la luz")
    }

    @Test("sin vencidas, lo de hoy; y si cabe en un hueco, lo dice")
    func sugerenciaConHueco() {
        let hoy = [tarea("Informe", due: fecha(2026, 11, 16, 17, 30), high: true), tarea("Leer")]
        let slots = [FreeSlots.Slot(start: fecha(2026, 11, 16, 10), end: fecha(2026, 11, 16, 12))]
        let s = DayBrief.suggestion(now: ahora, tasks: hoy, slots: slots)
        #expect(s?.title == "Informe")
        #expect(s?.reason.contains("es para hoy a las 17:30") == true)
        #expect(s?.reason.contains("hueco libre de 10:00 a 11:00") == true)
        #expect(DayBrief.suggestion(now: ahora, tasks: [tarea("x", done: true)]) == nil)
    }

    @Test("si todo tiene fecha futura, igual sugiere la que vence primero (caso real que fallaba)")
    func todoAFuturo() {
        let futuras = [tarea("Taller", due: fecha(2026, 11, 20, 8)), tarea("Informe", due: fecha(2026, 11, 17, 9)), tarea("Leer", due: fecha(2026, 11, 25, 9))]
        let s = DayBrief.suggestion(now: ahora, tasks: futuras)
        #expect(s?.title == "Informe")
        #expect(s?.reason.contains("vence primero") == true)
        let dicho = DayBrief.spoken(now: ahora, tasks: futuras, events: [], calendar: .granted)
        #expect(dicho.contains("Ninguna es urgente. La próxima en vencer es Informe"))
        let rapida = QuickAnswers.answer("¿cuántas tareas tengo?", now: ahora, tasks: futuras, events: [], calendar: .granted)
        #expect(rapida == "Tiene 3 tareas pendientes. Las primeras: Informe, Taller y Leer.")
        let masUrgente = QuickAnswers.answer("¿cuál es mi tarea más urgente?", now: ahora, tasks: futuras, events: [], calendar: .granted)
        #expect(masUrgente?.hasPrefix("Le sugiero Informe") == true)
    }

    @Test("la pregunta propone con qué empezar y ofrece la universidad")
    func pregunta() {
        let s = DayBrief.suggestion(now: ahora, tasks: tareas)
        guard case .text(let t) = DayBrief.startQuestion(s) else { Issue.record("debía ser texto"); return }
        #expect(t.contains("¿Con qué comenzamos hoy?") && t.contains("Pagar la luz") && t.contains("universidad"))
        #expect(DayBrief.startQuestion(nil) == .text("Bueno, ¿con qué comenzamos hoy?"))      // sin tareas, la de siempre
    }

    @Test("listas legibles")
    func listas() {
        #expect(DayBrief.list(["A"]) == "A")
        #expect(DayBrief.list(["A", "B"]) == "A y B")
        #expect(DayBrief.list(["A", "B", "C"]) == "A, B y C")
        #expect(DayBrief.list(["A", "B", "C", "D", "E"]) == "A, B, C y 2 más")
    }
}

@Suite("Respuestas directas (sin modelo)")
struct QuickAnswersTests {
    let ahora = fecha(2026, 11, 16, 9, 0)
    let tareas: [TaskItem] = [
        tarea("Pagar la luz", due: fecha(2026, 11, 14, 8)),
        tarea("Informe", due: fecha(2026, 11, 16, 17, 30), high: true),
        tarea("Leer"),
    ]
    func r(_ q: String, calendar: CalendarAccess = .granted, events: [CalEvent] = []) -> String? {
        QuickAnswers.answer(q, now: ahora, tasks: tareas, events: events, calendar: calendar)
    }

    @Test("la hora y el día")
    func horaYDia() {
        #expect(r("¿qué hora es?") == "Son las 09:00, señor.")
        #expect(r("¿qué día es hoy?")?.contains("lunes, 16 de noviembre") == true)
    }

    @Test("la tarea más urgente y con qué empezar")
    func urgente() {
        for q in ["¿cuál es mi tarea más urgente?", "¿con qué empiezo?", "¿qué hago ahora?", "¿qué sigue?"] {
            #expect(r(q)?.hasPrefix("Le sugiero Pagar la luz") == true, "«\(q)»")
        }
    }

    @Test("vencidas, y cuántas tareas hay")
    func vencidasYCuentas() {
        #expect(r("¿tengo algo vencido?") == "Tiene una tarea vencida: Pagar la luz.")
        #expect(r("¿cuántas tareas tengo?") == "Tiene 3 tareas pendientes. Las primeras: Pagar la luz, Informe y Leer.")
    }

    @Test("la agenda, y avisa si no puede leerla")
    func agenda() {
        #expect(r("¿qué reuniones tengo?", events: [evento("Reunión", 11)]) == "Le queda un evento: Reunión a las 11:00.")
        #expect(r("¿qué reuniones tengo?", calendar: .denied)?.contains("no puedo leer su calendario") == true)
    }

    @Test("las órdenes y lo demás NO se contestan aquí: siguen su camino")
    func noSecuestra() {
        #expect(r("marca como hecha la tarea de la luz") == nil)
        #expect(r("recuérdame llamar a mi mamá mañana") == nil)
        #expect(r("borra la tarea de leer") == nil)
        #expect(r("cuéntame un chiste") == nil)
        #expect(r("hola, ¿cómo estás?") == nil)
    }
}

@Suite("El día en pedazos: agenda y tareas por separado")
struct DiaEnPedazosTests {
    let ahora = fecha(2026, 11, 16, 9, 0)
    let evento = CalEvent(id: "1", title: "Reunión", start: fecha(2026, 11, 16, 11), end: fecha(2026, 11, 16, 12), allDay: false, calendar: "c")

    @Test("el resumen completo sigue siendo fecha + tareas + agenda (no cambió)")
    func completo() {
        let t = [tarea("Informe", due: fecha(2026, 11, 16, 17), high: true)]
        let todo = DayBrief.spoken(now: ahora, tasks: t, events: [evento], calendar: .granted)
        let tareas = DayBrief.spokenTasks(now: ahora, tasks: t)
        let agenda = DayBrief.spokenAgenda(now: ahora, events: [evento], calendar: .granted)
        #expect(todo.hasPrefix("Hoy es "))
        #expect(todo.hasSuffix(tareas + " " + agenda))
    }

    @Test("solo la agenda: dice los eventos y no habla de tareas")
    func soloAgenda() {
        let a = DayBrief.spokenAgenda(now: ahora, events: [evento], calendar: .granted)
        #expect(a.contains("Reunión a las 11:00") && !a.contains("tarea"))
        #expect(DayBrief.spokenAgenda(now: ahora, events: [], calendar: .granted) == "No tiene eventos en su agenda hoy.")
    }

    @Test("agenda que no se pudo leer: lo dice, no inventa")
    func agendaSinPermiso() {
        #expect(DayBrief.spokenAgenda(now: ahora, events: [], calendar: .denied) == "No pude leer su agenda, señor.")
    }

    @Test("solo las tareas, con la sugerencia de por dónde empezar")
    func soloTareas() {
        let t = [tarea("Informe", due: fecha(2026, 11, 16, 17), high: true)]
        let s = DayBrief.suggestion(now: ahora, tasks: t)
        let dicho = DayBrief.spokenTasks(now: ahora, tasks: t, suggestion: s)
        #expect(dicho.contains("Tiene una tarea pendiente") && dicho.contains("Le sugiero empezar con Informe") && !dicho.contains("agenda"))
        #expect(DayBrief.spokenTasks(now: ahora, tasks: []) == "No tiene tareas pendientes.")
    }
}

@Suite("Carácter del modelo")
struct CaracterTests {
    @Test("mayordomo proactivo con el resumen del día")
    func personaYResumen() {
        let ahora = fecha(2026, 11, 16, 9, 0)
        let t = [tarea("Pagar la luz", due: fecha(2026, 11, 14, 8)), tarea("Informe", due: fecha(2026, 11, 16, 17), high: true)]
        let s = ChatPrompt.system(useTasks: true, tasks: t, events: [], calendarGranted: true, now: ahora,
                                  slots: [FreeSlots.Slot(start: fecha(2026, 11, 16, 14), end: fecha(2026, 11, 16, 16))])
        #expect(s.contains("mayordomo") && s.contains("señor") && s.contains("pregunta corta"))
        #expect(s.contains("Resumen: 1 vencidas, 1 para hoy, 0 sin fecha, 0 con fecha futura. Total pendientes: 2."))
        #expect(s.contains("Mayor hueco libre hoy: 14:00–16:00."))
    }
}
