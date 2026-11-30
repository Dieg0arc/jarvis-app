import Foundation
import Testing
@testable import JarvisCore

@Suite("Intérprete (Claude solo lee, las reglas validan)")
struct InterpreteTests {
    private var cal: Calendar { var c = Calendar(identifier: .gregorian); c.timeZone = TimeZone(identifier: "America/Bogota")!; return c }
    private func fecha(_ y: Int, _ m: Int, _ d: Int, _ h: Int = 0, _ mi: Int = 0) -> Date {
        cal.date(from: DateComponents(year: y, month: m, day: d, hour: h, minute: mi))!
    }
    private var hoy: Date { fecha(2026, 11, 30, 8) }

    @Test("el prompt lleva la fecha de hoy y el mensaje, y nada más")
    func prompt() {
        let p = Interprete.eventsPrompt(text: "agrega examen el viernes", now: hoy, calendar: cal)
        #expect(p.contains("30 de noviembre de 2026") && p.contains("America/Bogota"))
        #expect(p.contains("<mensaje>\nagrega examen el viernes\n</mensaje>"))
        #expect(!p.lowercased().contains("saldo") && !p.lowercased().contains("tarea"))
    }

    @Test("la respuesta de Claude se vuelve eventos reales (caso: lista de exámenes)")
    func lee() {
        let r = """
        {"eventos":[{"titulo":"Examen disciplinar: Arquitectura de software · SALA DE SISTEMAS 3 NOGALES","inicio":"2026-12-04T08:00","fin":"2026-12-04T12:00"},
        {"titulo":"Examen de Estadística · SALA DE SISTEMAS 2","inicio":"2026-12-07T08:00","fin":"2026-12-07T12:00"}]}
        """
        let e = Interprete.parseEvents(r, now: hoy, calendar: cal)
        #expect(e.count == 2)
        #expect(e[0].start == fecha(2026, 12, 4, 8) && e[0].end == fecha(2026, 12, 4, 12) && e[0].title.hasPrefix("Examen disciplinar"))
        #expect(e[1].start == fecha(2026, 12, 7, 8))
    }

    @Test("acepta la respuesta envuelta en ``` o con texto alrededor")
    func envuelta() {
        let r = "Claro:\n```json\n{\"eventos\":[{\"titulo\":\"X\",\"inicio\":\"2026-12-04T08:00\",\"fin\":\"2026-12-04T09:00\"}]}\n```"
        #expect(Interprete.parseEvents(r, now: hoy, calendar: cal).count == 1)
    }

    @Test("lo raro se descarta: sin título, fin antes del inicio, más de 12 horas, fecha pasada o lejana, basura")
    func descarta() {
        func uno(_ t: String, _ a: String, _ b: String) -> Int {
            Interprete.parseEvents("{\"eventos\":[{\"titulo\":\"\(t)\",\"inicio\":\"\(a)\",\"fin\":\"\(b)\"}]}", now: hoy, calendar: cal).count
        }
        #expect(uno("ok", "2026-12-04T08:00", "2026-12-04T09:00") == 1)
        #expect(uno("", "2026-12-04T08:00", "2026-12-04T09:00") == 0)
        #expect(uno("x", "2026-12-04T10:00", "2026-12-04T09:00") == 0)
        #expect(uno("x", "2026-12-04T06:00", "2026-12-04T20:00") == 0)
        #expect(uno("x", "2026-10-01T08:00", "2026-10-01T09:00") == 0)
        #expect(uno("x", "2031-12-04T08:00", "2031-12-04T09:00") == 0)
        #expect(uno("x", "2026-12-32T08:00", "2026-12-32T09:00") == 0)
        #expect(Interprete.parseEvents("no sé", now: hoy, calendar: cal).isEmpty)
        #expect(Interprete.parseEvents("{\"eventos\":[]}", now: hoy, calendar: cal).isEmpty)
        #expect(Interprete.parseEvents("{\"otra\":1}", now: hoy, calendar: cal).isEmpty)
        // nunca más de 12
        let muchos = (0..<20).map { _ in "{\"titulo\":\"x\",\"inicio\":\"2026-12-04T08:00\",\"fin\":\"2026-12-04T09:00\"}" }.joined(separator: ",")
        #expect(Interprete.parseEvents("{\"eventos\":[\(muchos)]}", now: hoy, calendar: cal).count == Interprete.maxEvents)
    }

    @Test("solo se le pregunta a Claude con mensajes largos; las frases cortas siguen locales")
    func cuandoPreguntar() {
        #expect(!Interprete.worthAsking("crea un evento mañana"))
        #expect(!Interprete.worthAsking("agrega un examen el viernes\nde 8 a 12"))
        #expect(Interprete.worthAsking("VIERNES 04\nDe 8:00 am a 12:00 m\nExamen de software"))
        #expect(Interprete.worthAsking(String(repeating: "palabra ", count: 25)))
        #expect(Interprete.summary(1).contains("1 evento") && Interprete.summary(5).contains("5 eventos"))
    }
}
