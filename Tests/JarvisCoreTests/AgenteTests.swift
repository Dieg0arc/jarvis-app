import Foundation
import Testing
@testable import JarvisCore

@Suite("Agente: Claude razona, el código valida")
struct AgenteTests {
    private var cal: Calendar { var c = Calendar(identifier: .gregorian); c.timeZone = TimeZone(identifier: "America/Bogota")!; return c }
    private func f(_ m: Int, _ d: Int, _ h: Int = 0, _ mi: Int = 0) -> Date { cal.date(from: DateComponents(year: 2026, month: m, day: d, hour: h, minute: mi))! }
    private var hoy: Date { f(11, 30, 8) }
    private let apps = ["Spotify", "Brave Browser", "Notas", "Visual Studio Code"]
    private func plan(_ json: String) -> AgentPlan? { Agente.parse(json, now: hoy, apps: apps, calendar: cal) }

    @Test("«abre youtube»: una página https se abre; el texto se dice")
    func abreYoutube() {
        let p = plan(#"{"decir":"Abriendo YouTube, señor.","acciones":[{"tipo":"abrir_url","url":"https://www.youtube.com"}]}"#)
        #expect(p?.say == "Abriendo YouTube, señor.")
        #expect(p?.actions == [.openURL(URL(string: "https://www.youtube.com")!)])
    }

    @Test("solo https con dominio de verdad: nada de http, localhost, IP, usuario@ ni esquemas raros")
    func urlsPeligrosas() {
        for malo in ["http://youtube.com", "https://localhost/x", "https://127.0.0.1", "https://192.168.1.1/admin", "file:///etc/passwd",
                     "javascript:alert(1)", "https://user:pass@evil.com", "https://mi-router.local", "https://intranet", "ftp://x.com", "https://exa mple.com"] {
            #expect(Agente.safeURL(malo) == nil, "«\(malo)» no debía abrirse")
        }
        #expect(Agente.safeURL("https://www.google.com/search?q=hola+mundo") != nil)
    }

    @Test("las apps solo se abren si están instaladas (nombre exacto, sin importar mayúsculas)")
    func abrirApps() {
        #expect(plan(#"{"decir":"ok","acciones":[{"tipo":"abrir_app","nombre":"spotify"}]}"#)?.actions == [.openApp("Spotify")])
        #expect(plan(#"{"decir":"ok","acciones":[{"tipo":"abrir_app","nombre":"Photoshop"}]}"#)?.actions == [])
    }

    @Test("tareas, eventos, gastos, ingresos y pomodoro se leen y se validan")
    func acciones() {
        let p = plan("""
        {"decir":"Listo","acciones":[
          {"tipo":"crear_tarea","titulo":"Llamar al banco","fecha":"2026-12-01T09:00"},
          {"tipo":"crear_evento","titulo":"Examen","inicio":"2026-12-04T08:00","fin":"2026-12-04T12:00"},
          {"tipo":"gasto","monto":38000,"nota":"almuerzo"},
          {"tipo":"ingreso","monto":8000,"nota":"de un parcero"},
          {"tipo":"pomodoro","tarea":"Mejoras Jarvis","minutos":60}]}
        """)
        #expect(p?.actions.count == 5)
        #expect(p?.actions[0] == .createTask(title: "Llamar al banco", due: f(12, 1, 9)))
        #expect(p?.actions[1] == .createEvent(EventDraft(title: "Examen", start: f(12, 4, 8), end: f(12, 4, 12))))
        #expect(p?.actions[2] == .expense(amount: 38000, note: "almuerzo", date: nil))
        #expect(p?.actions[3] == .income(amount: 8000, note: "de un parcero"))
        #expect(p?.actions[4] == .pomodoro(task: "Mejoras Jarvis", minutes: 60))
    }

    @Test("lo dudoso se descarta: montos absurdos, fin antes del inicio, gasto del futuro, pomodoro de 2 min, más de 6 acciones")
    func descarta() {
        #expect(plan(#"{"decir":"x","acciones":[{"tipo":"gasto","monto":-5,"nota":"a"},{"tipo":"gasto","monto":999999999,"nota":"a"},{"tipo":"gasto","monto":10,"nota":""}]}"#)?.actions == [])
        #expect(plan(#"{"decir":"x","acciones":[{"tipo":"crear_evento","titulo":"E","inicio":"2026-12-04T12:00","fin":"2026-12-04T08:00"}]}"#)?.actions == [])
        #expect(plan(#"{"decir":"x","acciones":[{"tipo":"gasto","monto":1000,"nota":"a","fecha":"2027-05-01T10:00"}]}"#)?.actions == [.expense(amount: 1000, note: "a", date: nil)])
        #expect(plan(#"{"decir":"x","acciones":[{"tipo":"pomodoro","minutos":2}]}"#)?.actions == [])
        #expect(plan(#"{"decir":"x","acciones":[{"tipo":"borrar_todo"},{"tipo":"ejecutar","comando":"rm -rf /"}]}"#)?.actions == [])
        let muchas = (0..<10).map { _ in #"{"tipo":"crear_tarea","titulo":"x"}"# }.joined(separator: ",")
        #expect(plan("{\"decir\":\"x\",\"acciones\":[\(muchas)]}")?.actions.count == Agente.maxActions)
    }

    @Test("la plata se pregunta al código local; solo texto sin acciones es una charla; basura no es plan")
    func plataYCharla() {
        #expect(plan(#"{"decir":"Un momento, señor.","acciones":[{"tipo":"plata","pregunta":"cuánto puedo gastar hoy"}]}"#)?.actions == [.money(question: "cuánto puedo gastar hoy")])
        #expect(plan(#"{"decir":"Muy bien, señor.","acciones":[]}"#) == AgentPlan(say: "Muy bien, señor.", actions: []))
        #expect(plan("no sé") == nil && plan(#"{"decir":"","acciones":[]}"#) == nil)
        #expect(plan("Claro:\n```json\n{\"decir\":\"Hola\",\"acciones\":[]}\n```")?.say == "Hola")
    }

    @Test("el prompt lleva el contexto pero nunca plata; y la conversación con cifras no se comparte")
    func privacidad() {
        let ctx = AgentContext(now: hoy, defaultBrowser: "Brave Browser", apps: apps, tasks: [("Entrega Power Bi", f(11, 30, 10))],
                               events: [("Examen", f(12, 4, 8), f(12, 4, 12))], recent: [(true, "hola"), (false, "Disponible $123.456")])
        let p = Agente.prompt(text: "abre youtube", context: ctx, calendar: cal)
        #expect(p.contains("Brave Browser") && p.contains("Entrega Power Bi") && p.contains("<mensaje>\nabre youtube\n</mensaje>"))
        #expect(!Agente.safeToShare("Disponible $123.456") && !Agente.safeToShare("su saldo en la cajita Mes") && Agente.safeToShare("Hoy tiene clase de Electiva II"))
    }
}
