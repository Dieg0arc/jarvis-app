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
        m.life = LifeFile.load()
        m.tasks.life = m.life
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
        check(r.abierto.isEmpty && r.tarjeta == nil, "«empecemos con trabajo» ya no abre nada (abre \(r.abierto))")
        r = await decir("abre las páginas")
        check(r.abierto.isEmpty && r.tarjeta == nil, "«abre las páginas» ya no abre nada (abre \(r.abierto))")

        print("\n== Universidad y libreta (vida.json) ==")
        check(!m.tasks.tasks.contains { m.life?.isSubscription(title: $0.title) == true }, "las suscripciones ya no cuentan como tareas (quedan \(m.tasks.tasks.count) en la lista)")
        check(m.life != nil, "vida.json se lee (\(m.life?.subscriptions.count ?? 0) suscripciones, \(m.life?.classes.count ?? 0) clases, \(m.life?.gym.count ?? 0) gimnasio)")
        let cfg = RoutineConfig.load()
        check(cfg.moodle.map(RoutineConfig.isValidWebURL) == true && cfg.q10.map(RoutineConfig.isValidWebURL) == true && cfg.github.map(RoutineConfig.isValidWebURL) == true, "routine.json tiene enlaces https válidos de Moodle, Q10 y GitHub")
        r = await decir("jarvis ejecuta universidad")
        check(r.abierto == ["moodle", "q10", "github"] && r.tarjeta == nil, "«jarvis ejecuta universidad» → abre \(r.abierto), dice «\(r.texto)»")
        r = await decir("qué suscripciones tengo y cuándo las pago")
        check(r.texto.contains("Tiene 6 suscripciones") && r.texto.contains("Claude") && r.abierto.isEmpty, "«qué suscripciones tengo…» → \(r.texto.split(separator: "\n").count) líneas")
        r = await decir("qué materias tengo hoy")
        check(r.tarjeta == nil && r.abierto.isEmpty && !r.texto.isEmpty, "«qué materias tengo hoy» (del CALENDARIO: \(m.calendar.week.count) eventos en 7 días) → «\(r.texto)»")
        r = await decir("qué materias tengo mañana")
        check(r.texto.hasPrefix("Mañana") && r.tarjeta == nil, "«qué materias tengo mañana» → «\(r.texto)»")
        // La clase de ahora (con JARVIS_FAKE_NOW="17:45" un lunes): avisa por chat y abre Moodle y Q10 una sola vez.
        if m.liveLife?.currentClass(now: Clock.now) != nil {
            RoutineConfig.abiertoEnPruebas = []
            let n = m.chat.count
            m.checkClass(); m.checkClass()
            check(RoutineConfig.abiertoEnPruebas == ["moodle", "q10", "github"] && m.chat.count == n + 1, "en clase → avisa por chat «\(m.chat.last?.text ?? "")» y abre \(RoutineConfig.abiertoEnPruebas) UNA vez")
            UserDefaults.standard.removeObject(forKey: "lastUniversityOpen")
        } else { print("  (ahora no hay clase: para probar el aviso de clase usa JARVIS_FAKE_NOW=\"17:45\" un lunes)") }

        print("\n== Novedades de IA y de gym (páginas públicas, internet real) ==")
        for f in ["novedades de IA", "dame las novedades del gym"] {
            r = await decir(f)
            check(r.texto.hasPrefix("Novedades") && r.texto.contains("•") && r.tarjeta == nil && r.abierto.isEmpty, "«\(f)» →\n\(r.texto)")
        }

        r = await decir("Dime una noticia de ella del día")
        check(r.texto.hasPrefix("Novedades de IA") && r.tarjeta == nil, "«Dime una noticia de ella del día» (IA mal dictada) → «\(r.texto.prefix(60))…»")
        r = await decir("dime una noticia del día")
        check(r.texto == News.whichOne, "«dime una noticia del día» (sin tema) → pregunta «\(r.texto)»")
        r = await decir("el gym")
        check(r.texto.hasPrefix("Novedades del gym"), "y al contestar «el gym» → «\(r.texto.prefix(40))…»")

        // «sí» o «no» a la pregunta «¿IA o gym?» (la que hace tras «dime una noticia del día»).
        r = await decir("dame las noticias")
        check(r.texto == News.whichOne && m.awaitingNewsKind, "«dame las noticias» pregunta «\(r.texto)»")
        r = await decir("no")
        check(r.texto == "Entendido, señor." && r.abierto.isEmpty && !m.awaitingNewsKind, "contestas «no» → «\(r.texto)»")

        print("\n== Lo que no puede: «no puedo hacer eso» ==")
        for f in ["busca restaurantes cerca", "envía un correo a juan", "pausa la música"] {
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
        // Sin tareas reales (las suscripciones no cuentan) la respuesta correcta es «no tiene tareas»; con tareas, una sugerencia.
        let hayTareas = m.tasks.tasks.contains { !$0.done }
        check(hayTareas ? r.texto.hasPrefix("Le sugiero") : r.texto.hasPrefix("No tiene tareas pendientes"), "«cuál es mi tarea más urgente» → «\(r.texto)»")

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

    /// JARVIS_SELFTEST=gastos JARVIS_GASTOS_FILE=/ruta/de-prueba.json: el flujo completo de gastos por el MISMO sendMessage que usa
    /// la ventana: frase → tarjeta → (nada escrito) → Confirmar → archivo. Sin modelo ni red. Se niega a tocar tu gastos.json real.
    static func gastos() async {
        guard let path = ProcessInfo.processInfo.environment["JARVIS_GASTOS_FILE"], !path.contains("openjarvis-local") else {
            print("Falta JARVIS_GASTOS_FILE=/ruta/de-prueba.json (fuera de openjarvis-local): esta prueba escribe gastos y no toca tu archivo real.")
            return
        }
        try? FileManager.default.removeItem(atPath: path)
        let m = AppModel()
        func decir(_ frase: String) -> (texto: String, tarjeta: Proposal?) {
            let n = m.chat.count
            m.input = frase
            m.sendMessage(byVoice: false)
            let nuevos = m.chat.dropFirst(n + 1)
            return (nuevos.last?.text ?? "", nuevos.compactMap { $0.proposal }.first)
        }
        let existe = { FileManager.default.fileExists(atPath: path) }

        print("== Gastos: frase → tarjeta → Confirmar ==")
        var r = decir("gasté 38 mil en almuerzo")
        check(r.tarjeta?.kind == .expense && r.tarjeta?.amount == 38_000 && r.tarjeta?.category == "Comida" && r.tarjeta?.note == "almuerzo",
              "«gasté 38 mil en almuerzo» → tarjeta \(r.tarjeta?.lines ?? [])")
        check(!existe() && m.gastos.book.gastos.isEmpty, "con la tarjeta sin confirmar NO se escribió nada")
        if let msg = m.chat.last { m.confirm(msg) }
        check(existe() && m.gastos.book.gastos.count == 1 && m.gastos.book.gastos.first?.monto == 38_000, "al confirmar: se guardó 1 gasto de 38.000")
        let perm = (try? FileManager.default.attributesOfItem(atPath: path)[.posixPermissions] as? Int) ?? 0
        check(perm == 0o600, "el archivo es solo tuyo (permiso \(String(perm, radix: 8)))")
        if case .done(let t)? = m.chat.last?.proposal?.status { check(t.contains("$38.000") && t.contains("Comida"), "la tarjeta dice «\(t)»") } else { check(false, "la tarjeta quedó en estado hecho") }

        r = decir("¿cuánto he gastado este mes?")
        check(r.tarjeta == nil && r.texto.contains("$38.000"), "«¿cuánto he gastado este mes?» → «\(r.texto)»")
        r = decir("pagué 12.000 de bus ayer")
        check(r.tarjeta?.kind == .expense && r.tarjeta?.amount == 12_000 && r.tarjeta?.category == "Transporte", "«pagué 12.000 de bus ayer» → \(r.tarjeta?.lines ?? [])")
        if let msg = m.chat.last { m.cancel(msg) }
        check(m.gastos.book.gastos.count == 1, "cancelar la tarjeta no guarda nada (siguen \(m.gastos.book.gastos.count) gasto)")

        print("\n== Presupuesto ==")
        r = decir("mi presupuesto es 1.800.000")
        check(r.tarjeta?.kind == .budget && r.tarjeta?.amount == 1_800_000 && m.gastos.book.presupuesto == nil, "«mi presupuesto es 1.800.000» → tarjeta, sin guardar todavía")
        if let msg = m.chat.last { m.confirm(msg) }
        check(m.gastos.book.presupuesto == 1_800_000, "al confirmar queda el presupuesto de \(m.gastos.book.presupuesto.map(Pesos.format) ?? "—")")

        print("\n== Ingresos: las dos frases de la captura de Diego ==")
        for frase in ["oe agregue un ingreso de 36.000 pesos", "me dieron 36.000 pesos"] {
            let antes = m.gastos.book.ingresos.count
            r = decir(frase)
            check(r.tarjeta?.kind == .income && r.tarjeta?.amount == 36_000, "«\(frase)» → tarjeta \(r.tarjeta?.lines ?? []) (texto: «\(r.texto)»)")
            check(m.gastos.book.ingresos.count == antes, "con la tarjeta sin confirmar NO se guardó el ingreso")
            if r.tarjeta?.kind == .income, let msg = m.chat.last {
                if frase.hasPrefix("me dieron") { m.cancel(msg) } else { m.confirm(msg) }
            }
        }
        check(m.gastos.book.ingresos.count == 1 && m.gastos.book.ingresos.first?.monto == 36_000, "confirmar guardó 1 ingreso de 36.000; cancelar no guardó nada (hay \(m.gastos.book.ingresos.count))")
        check(m.gastos.book.gastos.count == 1, "el ingreso NO se mezcló con los gastos (siguen \(m.gastos.book.gastos.count))")
        let permIng = (try? FileManager.default.attributesOfItem(atPath: path)[.posixPermissions] as? Int) ?? 0
        check(permIng == 0o600, "el archivo sigue siendo solo tuyo (permiso \(String(permIng, radix: 8)))")

        print("\n== Lo que NO es un gasto ==")
        r = decir("¿cuánto es mi presupuesto?")
        check(r.tarjeta == nil, "una pregunta nunca crea tarjeta")
        let tarjetas = m.chat.compactMap { $0.proposal }.count
        check(tarjetas == 5, "en toda la prueba hubo \(tarjetas) tarjetas (esperadas: 5 = gasto, bus, presupuesto y 2 de ingreso)")
        let guardado = GastoBook.decode((try? Data(contentsOf: URL(fileURLWithPath: path))) ?? Data())
        check(guardado?.gastos.count == 1 && guardado?.ingresos.count == 1 && guardado?.presupuesto == 1_800_000, "lo que quedó en el archivo coincide con lo confirmado")
        try? FileManager.default.removeItem(atPath: path)
        print(bad == 0 ? "\nTODO BIEN: los gastos solo se guardan con tu clic" : "\nMAL: \(bad) comprobación(es) fallaron")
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
            case .news(let k): print("   → NOVEDADES: trae las de \(k.title) de páginas públicas y las dice")
            case .newsAsk: print("   → pregunta «¿IA o gym?»")
            case .teachProject(let d): print("   → ENSEÑAR proyecto «\(d.name)» con \(d.urls.count) enlace(s): pregunta «¿lo guardo?» (no guarda hasta el sí)")
            case .openProject(let p): print("   → ABRE el proyecto «\(p.nombre)»: \(p.enlaces.count) enlace(s)")
            case .askProject(let n): print("   → no conoce «\(n)»: ofrece aprenderlo")
            case .runProject(let p): print("   → CORRE el proyecto «\(p?.nombre ?? "el último")»: Warp + el comando de cada carpeta")
            case .tellClaude(let p, let i): print("   → CLAUDE CODE hace el encargo en «\(p?.nombre ?? "el último proyecto")»: «\(i.prefix(120))»")
            case .claudeStatus: print("   → pregunta cómo va Claude")
            case .claudeStop: print("   → cancela a Claude")
            case .showClaude(let p): print("   → abre en Warp lo que Claude hace en «\(p?.nombre ?? "el último proyecto")» (en vivo)")
            case .syncRepos(let p, let o): print("   → git pull (avance rápido) en \(o ?? "todos los repositorios") de «\(p?.nombre ?? "el último proyecto")»")
            case .openApp(let n): print("   → ABRE la app «\(n)» directo, sin preguntar")
            case .openWeb(let w): print("   → ABRE la página \(w.url) en Brave, sin preguntar")
            case .dropped: print("   → dijiste que NO: lo acepta y no hace nada («Entendido, señor. No lo hago.»)")
            case .createEvent(let d): print("   → TARJETA «Crear evento»: «\(d.title)» \(d.start) → \(d.end) (se crea solo con tu clic)")
            case .askEvent(let q): print("   → pregunta lo que falta del evento: «\(q.prefix(60))»")
            case .removeEvent(let r): print("   → TARJETA «Quitar solo ese día» de lo que se parezca a \(r.words) el \(r.day) (se quita solo con tu clic)")
            case .runCommand(let c): print("   → muestra el comando «\(c.command)» y espera tu sí (\(c.inWarp ? "en Warp" : "en segundo plano"))")
            case .projectsInfo(let t): print("   → dice qué proyectos tiene guardados: «\(t.prefix(100))»")
            case .askProjectName: print("   → pegó rutas sin decir el nombre: pregunta cómo se llama el proyecto")
            case .gluedPaths: print("   → rutas pegadas en una línea: pide mandarlas una por línea")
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
