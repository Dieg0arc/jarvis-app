import EventKit
import Foundation
import JarvisCore

/// JARVIS_SELFTEST=sonda [JARVIS_SONDA="frase 1|frase 2"]: pasa frases por el MISMO camino de decisión que usa Jarvis y
/// muestra qué decide en cada paso. SOLO LEE: no escribe en tus tareas, no abre nada, no habla.
@MainActor
enum SondaTest {
    static let frasesPorDefecto = [
        "cómo estás", "hola", "gracias", "cuéntame un chiste", "qué opinas de mi día",
        "reproduce mi playlist", "pon mi playlist", "pon música", "abre trabajo", "empecemos con trabajo", "abre las páginas",
        "tengo esto pendiente: llamar al banco", "crea una tarea: comprar café", "regístrame esa tarea",
        "qué tengo hoy", "apaga el micrófono",
    ]

    /// JARVIS_SELFTEST=conversacion JARVIS_SIN_ABRIR=1: manda frases por el MISMO sendMessage que usa la ventana y revisa
    /// qué queda en pantalla. No abre nada de verdad y no escribe en tus tareas (solo hay tarjetas, que nadie confirma).
    static var bad = 0
    static func check(_ ok: Bool, _ text: String) { if !ok { bad += 1 }; print("  \(ok ? "ok " : "MAL") \(text)") }

    static func conversacion() async {
        let m = AppModel()
        m.tasks.load()
        await m.calendar.load()
        await m.jarvis.checkStatus()
        let antes = m.tasks.tasks.map { "\($0.rid)|\($0.title)|\($0.done)|\($0.due.map { "\($0)" } ?? "-")" }
        print("modelo: \(m.jarvis.model) | en línea: \(m.jarvis.online) | tareas: \(m.tasks.tasks.count)\n")

        func decir(_ frase: String) async -> (texto: String, tarjeta: Proposal?, abierto: [String]) {
            RoutineConfig.abiertoEnPruebas = []
            let n = m.chat.count
            m.input = frase
            m.sendMessage(byVoice: false)
            for _ in 0..<200 {                         // hasta ~40 s por si interviene el modelo
                try? await Task.sleep(nanoseconds: 200_000_000)
                if m.chat.count > n + 1, !m.jarvis.thinking { break }
            }
            let nuevos = m.chat.dropFirst(n + 1)
            let ultimo = nuevos.last
            return (ultimo?.text ?? "", nuevos.compactMap { $0.proposal }.first, RoutineConfig.abiertoEnPruebas)
        }

        var tarjetas = 0
        print("== Funciones de Ultron: «ya lo hago» ==")
        var r = await decir("reproduce mi playlist")
        check(r.abierto == ["playlist"] && r.tarjeta == nil && r.texto.contains("Reproduciendo"), "«reproduce mi playlist» → abre \(r.abierto), dice «\(r.texto)», tarjeta: \(r.tarjeta == nil ? "ninguna" : "SÍ")")
        r = await decir("empecemos con trabajo")
        check(r.abierto == ["meet"] && r.tarjeta == nil, "«empecemos con trabajo» → abre \(r.abierto), dice «\(r.texto)»")
        r = await decir("abre las páginas")
        check(r.abierto == ["webture", "github"] && r.tarjeta == nil, "«abre las páginas» → abre \(r.abierto), dice «\(r.texto)»")
        r = await decir("empecemos con campañas web")
        check(r.abierto == ["webture", "github"] && r.tarjeta == nil, "«empecemos con campañas web» → abre \(r.abierto)")

        print("\n== Lo que no puede: «no puedo hacer eso» ==")
        for f in ["abre spotify", "envía un correo a juan", "pausa la música"] {
            r = await decir(f)
            check(r.texto.contains("todavía no puedo") && r.tarjeta == nil && r.abierto.isEmpty, "«\(f)» → «\(r.texto.prefix(60))…»")
        }

        print("\n== Conversación: sabe de ti, no vuelca tareas ==")
        let titulos = m.tasks.tasks.map { $0.title }
        for f in ["cómo estás", "hola", "gracias"] {
            r = await decir(f)
            check(r.tarjeta == nil && !titulos.contains(where: { r.texto.contains($0) } ) || f == "hola", "«\(f)» → «\(r.texto)»")
        }
        r = await decir("qué puedes hacer")
        check(r.texto.contains("playlist") && r.texto.contains("tareas"), "«qué puedes hacer» → «\(r.texto.prefix(90))…»")
        r = await decir("cuéntame un chiste")
        check(r.tarjeta == nil && !r.texto.isEmpty && !r.texto.hasPrefix("{"), "«cuéntame un chiste» → «\(r.texto.prefix(100))»")
        r = await decir("cuál es mi tarea más urgente")
        check(r.texto.hasPrefix("Le sugiero"), "«cuál es mi tarea más urgente» → «\(r.texto)»")

        print("\n== Tareas: solo cuando lo pides explícito (y siempre con tarjeta) ==")
        r = await decir("regístrame esa tarea")
        check(r.tarjeta == nil && r.texto.contains("¿Cómo se llama la tarea"), "«regístrame esa tarea» → pregunta el nombre: «\(r.texto)»")
        r = await decir("tengo que llamar al banco")
        check(r.tarjeta == nil && r.texto.contains("¿Lo anoto como tarea"), "«tengo que llamar al banco» → «\(r.texto)»")
        r = await decir("anota comprar café")
        if r.tarjeta != nil { tarjetas += 1 }
        check(r.tarjeta?.kind == .create && r.tarjeta?.title?.lowercased().contains("café") == true && r.tarjeta?.due == nil,
              "«anota comprar café» → tarjeta de crear «\(r.tarjeta?.title ?? "—")» sin fecha inventada (\(r.tarjeta?.due ?? "sin fecha"))")

        let totalTarjetas = m.chat.compactMap { $0.proposal }.count
        check(totalTarjetas == 1, "en toda la conversación solo hubo \(totalTarjetas) tarjeta (esperada: 1, la de «anota comprar café»)")
        let despues = m.tasks.tasks.map { "\($0.rid)|\($0.title)|\($0.done)|\($0.due.map { "\($0)" } ?? "-")" }
        check(antes == despues && !m.tasks.writing && m.tasks.undoCount == 0, "tus tareas quedaron exactamente igual (nada se escribió)")
        print(bad == 0 ? "\nTODO BIEN: Jarvis se comporta como se acordó" : "\nMAL: \(bad) comprobación(es) fallaron")
    }

    /// JARVIS_SELFTEST=enlaces: ¿dónde traen el enlace de la llamada tus reuniones? Solo lectura; NO imprime títulos ni notas.
    static func enlaces() async {
        let store = EKEventStore()
        let ok = (try? await store.requestFullAccessToEvents()) ?? false
        guard ok else { print("sin permiso de calendario"); return }
        let now = Date()
        let end = now.addingTimeInterval(14 * 86400)
        let events = store.events(matching: store.predicateForEvents(withStart: now, end: end, calendars: nil)).filter { !$0.isAllDay }
        func hosts(_ s: String?) -> [String] {
            guard let s else { return [] }
            let re = try? NSRegularExpression(pattern: #"https?://[^\s<>"')\]]+"#)
            return (re?.matches(in: s, range: NSRange(s.startIndex..., in: s)) ?? []).compactMap { m in
                Range(m.range, in: s).flatMap { URL(string: String(s[$0]))?.host }
            }
        }
        var campos: [String: Int] = [:], sitios: [String: Int] = [:]
        var conEnlace = 0
        for e in events {
            var halladoEn: [String] = []
            if let u = e.url?.host { halladoEn.append("url"); sitios[u, default: 0] += 1 }
            let h1 = hosts(e.location); if !h1.isEmpty { halladoEn.append("ubicación"); h1.forEach { sitios[$0, default: 0] += 1 } }
            let h2 = hosts(e.notes); if !h2.isEmpty { halladoEn.append("notas"); h2.forEach { sitios[$0, default: 0] += 1 } }
            if !halladoEn.isEmpty { conEnlace += 1 }
            for c in halladoEn { campos[c, default: 0] += 1 }
        }
        print("eventos con hora en los próximos 14 días: \(events.count) | con algún enlace: \(conEnlace)")
        print("dónde está el enlace: \(campos.isEmpty ? "(en ninguno)" : campos.map { "\($0.key)=\($0.value)" }.sorted().joined(separator: ", "))")
        print("sitios de esos enlaces: \(sitios.isEmpty ? "(ninguno)" : sitios.sorted { $0.value > $1.value }.map { "\($0.key)×\($0.value)" }.joined(separator: ", "))")
        let porHora = Dictionary(grouping: events) { Calendar.current.component(.hour, from: $0.startDate) }
        print("horas de inicio más comunes: \(porHora.sorted { $0.value.count > $1.value.count }.prefix(4).map { "\($0.key):00×\($0.value.count)" }.joined(separator: ", "))")
        print("calendarios con eventos: \(Set(events.compactMap { $0.calendar?.title }).count)")
    }

    static func run() async {
        let env = ProcessInfo.processInfo.environment["JARVIS_SONDA"]
        let frases = env?.split(separator: "|").map { $0.trimmingCharacters(in: .whitespaces) } ?? frasesPorDefecto
        let tasks = TaskStore()
        tasks.load()
        let cal = CalendarStore()
        await cal.load()
        let jarvis = JarvisClient()
        await jarvis.checkStatus()
        print("modelo: \(jarvis.model.isEmpty ? "(sin respuesta)" : jarvis.model) | tareas: \(tasks.tasks.count) | listas permitidas: \(tasks.writable.sorted())\n")

        let now = Clock.now
        let numbered = tasks.tasks.filter { !$0.done }
        for q in frases {
            // Es el mismo orden que usa la app: rutina → borrar → resumen → respuestas directas → Router.
            if MorningRoutine.isPresence(q) { print("«\(q)»\n   → la rutina de la mañana\n"); continue }
            if Intent.isDelete(q) { print("«\(q)»\n   → rechazo de borrado\n"); continue }
            if Intent.isBriefing(q) { print("«\(q)»\n   → resumen del día\n"); continue }
            if let a = QuickAnswers.answer(q, now: now, tasks: tasks.tasks, events: cal.events, calendar: cal.access) {
                print("«\(q)»\n   → respuesta directa del código: «\(a.prefix(150))»\n"); continue
            }
            let route = Router.decide(q, hasRecentContext: false)
            print("«\(q)»")
            switch route {
            case .control(let c): print("   → control: \(c)")
            case .ultron(let links, let reply): print("   → YA LO HAGO: abre \(links.map { $0.rawValue }) y dice «\(reply)»")
            case .cantDo: print("   → NO PUEDO: «\(Router.cantDoMessage.prefix(90))…»")
            case .smallTalk: print("   → cortesía: «\(SmallTalk.answer(q, now: now, tasks: tasks.tasks) ?? "")»")
            case .askToNote(let r): print("   → pregunta si anotarlo: «¿Lo anoto como tarea, señor? Dígame «anota \(r)».»")
            case .createTask(let hasTitle) where !hasTitle: print("   → pregunta el nombre: «¿Cómo se llama la tarea, señor?»")
            case .createTask, .taskOrder:
                let allow: Set<Proposal.Kind> = route == .taskOrder ? [.complete, .update] : [.create]
                let system = ActionPrompt.build(now: now, tasks: numbered, writable: tasks.writable)
                let reply = (try? await jarvis.chat(q, history: [ChatMessage(role: .user, text: q)], system: system, json: true)) ?? "(sin respuesta)"
                switch ActionParser.interpret(reply: reply, numbered: numbered, writable: tasks.writable,
                                              relativeDue: Intent.relativeDue(q, now: now), userText: q, now: now, allow: allow) {
                case .proposal(let p): print("   → TARJETA para confirmar (\(route == .taskOrder ? "editar" : "crear")): \(p.headline) | \(p.lines.joined(separator: " | "))")
                case .text(let t): print("   → texto: \(t.prefix(140))")
                }
            case .chat:
                let ctx = Router.needsDayContext(q)
                let system = ChatPrompt.system(useTasks: ctx, tasks: tasks.tasks, events: cal.events, calendarGranted: cal.access == .granted, now: now)
                let reply = (try? await jarvis.chat(q, history: [ChatMessage(role: .user, text: q)], system: system)) ?? "(sin respuesta)"
                print("   → charla con el modelo (\(ctx ? "con" : "sin") tus tareas): «\(reply.prefix(220))»")
            }
            print()
        }
    }
}
