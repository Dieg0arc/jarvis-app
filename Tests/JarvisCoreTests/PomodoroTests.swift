import Foundation
import Testing
@testable import JarvisCore

@Suite("Pomodoro")
struct PomodoroTests {
    private let t0 = Date(timeIntervalSince1970: 1_800_000_000)
    private let tareas = ["Trabajos investigación", "Entrega Proyecto Power Bi", "Comprar shampoo"]

    private func resumen(_ minutos: Int) -> [String] {
        PomodoroPlan.blocks(totalMinutes: minutos).map { "\($0.phase == .focus ? "E" : $0.phase == .shortBreak ? "d" : "D")\($0.minutes)" }
    }

    @Test("el tiempo que tienes se reparte en enfoque y descansos, sin pasarse ni terminar en descanso")
    func reparto() {
        #expect(resumen(25) == ["E25"])
        #expect(resumen(30) == ["E30"], "un sobrante corto se suma al enfoque")
        #expect(resumen(45) == ["E25", "d5", "E15"])
        #expect(resumen(60) == ["E25", "d5", "E30"])
        #expect(resumen(90) == ["E25", "d5", "E25", "d5", "E30"])
        #expect(resumen(120) == ["E25", "d5", "E25", "d5", "E25", "d5", "E30"])
        #expect(resumen(10) == ["E10"] && resumen(2) == ["E5"], "mínimo 5 min")
        for total in [5, 17, 25, 33, 40, 55, 75, 100, 135, 240, 480] {
            let b = PomodoroPlan.blocks(totalMinutes: total)
            #expect(b.reduce(0) { $0 + $1.minutes } <= total, "\(total) min: no se pasa")
            #expect(b.last?.phase == .focus, "\(total) min: termina en enfoque")
            #expect(b.first?.phase == .focus && b.filter { $0.phase == .focus }.allSatisfy { $0.minutes >= 5 })
        }
        // cada 4.º descanso es largo
        let largo = PomodoroPlan.blocks(totalMinutes: 300).filter { $0.phase != .focus }
        #expect(largo.map(\.phase).prefix(4) == [.shortBreak, .shortBreak, .shortBreak, .longBreak])
        #expect(PomodoroPlan.blocks(totalMinutes: 99_999).reduce(0) { $0 + $1.minutes } <= PomodoroPlan.maxTotal)
    }

    @Test("los bloques van uno tras otro sin deriva y al final no hay más")
    func sesion() {
        var s = PomodoroSession.begin(task: "X", totalMinutes: 60, now: t0)   // E25 d5 E30
        #expect(s.phase == .focus && s.end == t0.addingTimeInterval(25 * 60) && s.focusNumber == 1 && s.focusTotal == 2)
        #expect(s.planEnd == t0.addingTimeInterval(60 * 60))
        #expect(!s.isOver(now: t0.addingTimeInterval(24 * 60)) && s.isOver(now: s.end))
        s = s.next()!
        #expect(s.phase == .shortBreak && s.start == t0.addingTimeInterval(25 * 60) && s.focusNumber == 1)
        s = s.next()!
        #expect(s.phase == .focus && s.focusNumber == 2 && s.end == t0.addingTimeInterval(60 * 60) && s.planEnd == s.end)
        #expect(s.next() == nil)
        #expect(abs(s.progress(now: t0.addingTimeInterval(45 * 60)) - 0.5) < 0.001 && s.progress(now: t0) == 0)
    }

    @Test("pausar no gasta tiempo, y saltar pasa al siguiente bloque desde ahora")
    func pausaYSalto() {
        let s = PomodoroSession.begin(task: "X", totalMinutes: 60, now: t0)
        let reanudada = s.shifted(by: 300)   // 5 min de pausa
        #expect(reanudada.end == s.end.addingTimeInterval(300) && reanudada.planEnd == s.planEnd.addingTimeInterval(300))
        #expect(reanudada.index == s.index && reanudada.blocks == s.blocks)
        let ahora = t0.addingTimeInterval(10 * 60)
        let salto = s.skipping(now: ahora)!
        #expect(salto.phase == .shortBreak && salto.start == ahora && salto.end == ahora.addingTimeInterval(5 * 60))
        #expect(salto.focusFinished == 1 && s.focusFinished == 0)
        #expect(salto.next()!.skipping(now: ahora) == nil, "no se salta más allá del último bloque")
    }

    @Test("el reloj: faltan 24:59, nunca negativo")
    func reloj() {
        let s = PomodoroSession.begin(task: "", totalMinutes: 25, now: t0)
        #expect(PomodoroSession.clock(s.remaining(now: t0.addingTimeInterval(1))) == "24:59")
        #expect(PomodoroSession.clock(s.remaining(now: t0)) == "25:00")
        #expect(s.remaining(now: t0.addingTimeInterval(99_999)) == 0 && PomodoroSession.clock(0) == "0:00")
    }

    @Test("lo que dice el aviso al terminar cada bloque")
    func avisos() {
        let f = PomodoroSession.begin(task: "Trabajos investigación", totalMinutes: 60, now: t0)
        #expect(f.endNotice.title == "Pomodoro 1 terminado" && f.endNotice.body.contains("5 minutos"))
        let d = f.next()!
        #expect(d.endNotice.title == "Se acabó el descanso" && d.endNotice.body.contains("pomodoro 2") && d.endNotice.body.contains("«Trabajos investigación»"))
        #expect(d.next()!.endNotice.title == "Pomodoro completo")
    }

    @Test("cuánto tiempo dice la frase")
    func duraciones() {
        let casos: [(String, Int?)] = [
            ("una hora", 60), ("1 hora", 60), ("2 horas", 120), ("hora y media", 90), ("una hora y media", 90), ("media hora", 30),
            ("45 minutos", 45), ("cuarenta y cinco minutos", 45), ("tengo 50 min", 50), ("2 h", 120), ("1.5 horas", 90),
            ("dos horas y 15 minutos", 135), ("empieza un pomodoro con trabajos de una hora", 60),
            ("hola", nil), ("2 minutos", nil), ("12 horas", nil), ("", nil),
        ]
        for (texto, esperado) in casos { #expect(PomodoroTalk.minutes(in: texto) == esperado, "«\(texto)»") }
        #expect(PomodoroTalk.minutes(in: "45") == nil && PomodoroTalk.minutes(in: "45", bareIsMinutes: true) == 45)
        #expect(PomodoroTalk.durationText(45) == "45 minutos" && PomodoroTalk.durationText(60) == "1 hora" && PomodoroTalk.durationText(150) == "2 horas y 30 minutos")
    }

    @Test("«pomodoro con mi tarea» la reconoce y el tiempo si lo dice")
    func empezar() {
        #expect(PomodoroTalk.parse("Jarvis empieza un pomodoro con trabajos investigación", among: tareas) == .start(task: "Trabajos investigación", minutes: nil))
        #expect(PomodoroTalk.parse("pon un pomodoro de 1 hora para entrega proyecto power bi", among: tareas) == .start(task: "Entrega Proyecto Power Bi", minutes: 60))
        #expect(PomodoroTalk.parse("quiero hacer un pomodoro", among: tareas) == .start(task: nil, minutes: nil))
        #expect(PomodoroTalk.parse("pomodoro con otra cosa que no está", among: tareas) == .start(task: nil, minutes: nil))
    }

    @Test("parar y preguntar cuánto falta")
    func pararYEstado() {
        for f in ["para el pomodoro", "Jarvis detén el pomodoro", "cancela el pomodoro", "termina el pomodoro ya"] {
            #expect(PomodoroTalk.parse(f, among: tareas) == .stop, "«\(f)»")
        }
        for f in ["cuánto falta del pomodoro", "¿cómo va el pomodoro?", "cuánto queda de mi pomodoro"] {
            #expect(PomodoroTalk.parse(f, among: tareas) == .status, "«\(f)»")
        }
    }

    @Test("lo que no habla del pomodoro, o solo pregunta qué es, no lo toca")
    func noEsOrden() {
        for f in ["¿qué es un pomodoro?", "qué tengo hoy", "comprar tomates", "empieza con trabajos investigación", ""] {
            #expect(PomodoroTalk.parse(f, among: tareas) == nil, "«\(f)»")
        }
    }

    @Test("las respuestas")
    func respuestas() {
        var cal = Calendar(identifier: .gregorian); cal.timeZone = TimeZone(identifier: "America/Bogota")!
        let ahora = cal.date(from: DateComponents(year: 2026, month: 11, day: 29, hour: 16, minute: 0))!
        #expect(PomodoroTalk.started(task: "X", minutes: 60, now: ahora, calendar: cal) == "Listo, señor. 1 hora con «X»: 2 pomodoros, termina a las 5 pm. Le aviso en cada cambio.")
        #expect(PomodoroTalk.started(task: nil, minutes: 25, now: ahora, calendar: cal) == "Listo, señor. 25 minutos: 1 pomodoro, termina a las 4:25 pm. Le aviso en cada cambio.")
        #expect(PomodoroTalk.askTime(task: "X").contains("«X»") && PomodoroTalk.askTime(task: nil).hasPrefix("¿Cuánto tiempo tiene, señor?"))
        #expect(PomodoroTalk.isCancel("no, déjalo") && PomodoroTalk.isCancel("olvídalo") && !PomodoroTalk.isCancel("una hora"))
        #expect(PomodoroTalk.status(nil, now: t0) == PomodoroTalk.none)
        let s = PomodoroSession.begin(task: "X", totalMinutes: 60, now: t0)
        #expect(PomodoroTalk.status(s, now: t0.addingTimeInterval(60)) == "Enfoque en «X»: faltan 24:00, señor.")
    }
}
