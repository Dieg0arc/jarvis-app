import AVFoundation
import Foundation
import Speech
import JarvisCore

/// Prueba comparativa de modelos para entender órdenes sobre tareas.
/// Se activa SOLO con JARVIS_SELFTEST=chat. Usa tareas INVENTADAS y NO escribe en Recordatorios:
/// solo comprueba qué propuesta saldría de cada frase. Modelos: JARVIS_TEST_MODELS="a,b".
@MainActor
enum ChatTest {
    struct Case {
        let phrase: String
        var withFocus = false   // simula "la última tarea tratada" (para correcciones sin nombre)
        let check: (ParseOutcome) -> Bool
    }

    static func iso(_ d: Date) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd"
        return f.string(from: d)
    }

    /// Próximo día de la semana (1 = domingo ... 7 = sábado), estrictamente después de hoy.
    static func next(_ weekday: Int, after now: Date) -> Date {
        Calendar.current.nextDate(after: now, matching: DateComponents(weekday: weekday), matchingPolicy: .nextTime) ?? now
    }

    static func prop(_ o: ParseOutcome) -> Proposal? {
        if case .proposal(let p) = o { return p }
        return nil
    }

    static func describe(_ o: ParseOutcome) -> String {
        switch o {
        case .proposal(let p):
            return "propuesta[\(p.kind.rawValue)] rid=\(p.rid.suffix(2)) titulo=\(p.title ?? "-") fecha=\(p.due ?? "-") prio=\(p.priority ?? "-")"
        case .text(let t):
            return "texto: \(t.replacingOccurrences(of: "\n", with: " ").prefix(110))"
        }
    }

    static func run() async {
        let jarvis = JarvisClient()
        await jarvis.checkStatus()
        guard jarvis.online else {
            print("Jarvis no esta encendido; no se puede probar.")
            return
        }

        let now = Date()
        let tomorrow = iso(Calendar.current.date(byAdding: .day, value: 1, to: now) ?? now)
        let monday = iso(next(2, after: now))
        let friday = iso(next(6, after: now))

        func t(_ title: String, _ list: String, _ n: Int, prio: String = "ninguna", due: Date? = nil, notes: String? = nil) -> TaskItem {
            TaskItem(title: title, due: due, high: prio == "alta", notes: notes, done: false,
                     list: list, rid: "x-apple-reminder://FIX-\(n)", priority: prio)
        }
        let tasks = [
            t("Proyecto ingles", "Jarvis-pruebas", 1),
            t("Taller Electiva II", "Jarvis-pruebas", 2, prio: "alta", notes: "Repasar para el taller ahora a las 2pm"),
            t("Mejoras Fingest", "Jarvis-pruebas", 3),
            t("Debate etica", "Jarvis-pruebas", 4),
            t("Dinero papa", "Jarvis-pruebas", 5),
            t("Pagar recibo de luz", "Personal", 6, due: Calendar.current.date(byAdding: .day, value: -1, to: now)),
        ]
        let writable: Set<String> = ["Jarvis-pruebas"]
        let system = ActionPrompt.build(now: now, tasks: tasks, writable: writable)
        let systemFocus = ActionPrompt.build(now: now, tasks: tasks, writable: writable, focus: (4, "Debate etica"))
        let today = iso(now)

        func rid(_ p: Proposal?, _ n: Int) -> Bool { p?.rid == "x-apple-reminder://FIX-\(n)" }
        let cases: [Case] = [
            Case(phrase: "recuérdame llamar a mi papá mañana a las 5 de la tarde") { o in
                let p = prop(o); return p?.kind == .create && (p?.title ?? "").lowercased().contains("llamar") && p?.due == "\(tomorrow) 17:00"
            },
            Case(phrase: "recuérdame llamar a mi papá mañana a las 4:30 de la tarde") { o in
                let p = prop(o); return p?.kind == .create && (p?.title ?? "").lowercased().contains("llamar") && p?.due == "\(tomorrow) 16:30"
            },
            // Como llega del micrófono: sin signos y con las horas en palabras.
            Case(phrase: "Recuérdame llamar a mi papá mañana a las cinco de la tarde") { o in
                let p = prop(o); return p?.kind == .create && (p?.title ?? "").lowercased().contains("llamar") && p?.due == "\(tomorrow) 17:00"
            },
            Case(phrase: "marca como hecha la tarea de debate ética por favor") { o in
                let p = prop(o); return p?.kind == .complete && rid(p, 4)
            },
            Case(phrase: "agrega una tarea: comprar café, prioridad alta") { o in
                let p = prop(o); return p?.kind == .create && (p?.title ?? "").lowercased().contains("caf") && p?.priority == "alta"
            },
            Case(phrase: "marca como hecha la tarea de debate ética") { o in
                let p = prop(o); return p?.kind == .complete && rid(p, 4)
            },
            Case(phrase: "ya terminé el proyecto de inglés") { o in
                let p = prop(o); return p?.kind == .complete && rid(p, 1)
            },
            Case(phrase: "cambia la prioridad de mejoras fingest a alta") { o in
                let p = prop(o); return p?.kind == .update && rid(p, 3) && p?.priority == "alta"
            },
            Case(phrase: "mueve el taller de electiva para el lunes a las 8 de la mañana") { o in
                let p = prop(o); return p?.kind == .update && rid(p, 2) && p?.due == "\(monday) 08:00"
            },
            Case(phrase: "renombra la tarea del taller como 'Taller Electiva II - entrega final'") { o in
                let p = prop(o); return p?.kind == .update && rid(p, 2) && (p?.title ?? "").lowercased().contains("entrega final")
            },
            Case(phrase: "marca como hecha la de pagar el recibo de luz") { o in
                if case .text(let t) = o { return t.contains("solo de lectura") }
                return false
            },
            Case(phrase: "ponle prioridad media a la tarea de debate ética") { o in
                let p = prop(o); return p?.kind == .update && rid(p, 4) && p?.priority == "media"
            },
            Case(phrase: "crea una tarea para el viernes que viene a las 10 de la mañana: entregar informe") { o in
                let p = prop(o); return p?.kind == .create && (p?.title ?? "").lowercased().contains("informe") && p?.due == "\(friday) 10:00"
            },
            // Correcciones sin nombrar la tarea: se refieren a la última tratada (aquí, la número 4).
            Case(phrase: "perdon para hoy a las 4:37pm y necesito que sea urgente o sea marcalo como urgente", withFocus: true) { o in
                let p = prop(o); return p?.kind == .update && rid(p, 4) && p?.due == "\(today) 16:37" && p?.priority == "alta"
            },
            Case(phrase: "perdón, mejor para hoy a las 4:37 pm y márcalo como urgente", withFocus: true) { o in
                let p = prop(o); return p?.kind == .update && rid(p, 4) && p?.due == "\(today) 16:37" && p?.priority == "alta"
            },
            Case(phrase: "puedes poner la tarea en urgente", withFocus: true) { o in
                let p = prop(o); return p?.kind == .update && rid(p, 4) && p?.priority == "alta"
            },
            Case(phrase: "puedes poner proyecto ingles como urgente") { o in
                let p = prop(o); return p?.kind == .update && rid(p, 1) && p?.priority == "alta"
            },
            // Tu frase real del chat: antes respondía "escribe la orden…".
            Case(phrase: "necesito que me agregues una tarea para ahorita dentro de cinco minutos que se llame presupuestos") { o in
                let p = prop(o)
                return p?.kind == .create && (p?.title ?? "").lowercased().contains("presupuesto")
                    && p?.due == Intent.relativeDue("dentro de cinco minutos", now: Date())
            },
            Case(phrase: "me haces una tarea para mañana a las 8 de la mañana que diga estudiar ética") { o in
                let p = prop(o); return p?.kind == .create && (p?.title ?? "").lowercased().contains("estudiar") && p?.due == "\(tomorrow) 08:00"
            },
            Case(phrase: "ponle fecha de mañana a las 9 de la mañana", withFocus: true) { o in
                let p = prop(o); return p?.kind == .update && rid(p, 4) && p?.due == "\(tomorrow) 09:00"
            },
        ]

        // Filtros que NO usan el modelo.
        let gates: [(String, Bool)] = [
            ("borra la tarea de dinero papa -> es borrado", Intent.isDelete("borra la tarea de dinero papa")),
            ("¿cuál es mi tarea más importante? -> NO es orden", !Intent.isCommand("¿cuál es mi tarea más importante?")),
            ("¿qué tarea tiene prioridad alta? -> NO es orden", !Intent.isCommand("¿qué tarea tiene prioridad alta?")),
            ("cuántas tareas tengo pendientes -> NO es orden", !Intent.isCommand("cuántas tareas tengo pendientes")),
            ("recuérdame llamar a mi papá -> es orden", Intent.isCommand("recuérdame llamar a mi papá")),
            ("ya terminé el proyecto de inglés -> es orden", Intent.isCommand("ya terminé el proyecto de inglés")),
            ("tu frase literal (con contexto) -> es orden", Intent.isCommand("perdon para hoy a las 4:37pm y necesito que sea urgente o sea marcalo como urgente", hasRecentContext: true)),
            ("tu frase literal (sin contexto) -> es orden por 'marcalo'", Intent.isCommand("perdon para hoy a las 4:37pm y necesito que sea urgente o sea marcalo como urgente")),
            ("'para hoy a las 4:37pm y que sea urgente' CON contexto -> es orden", Intent.isCommand("para hoy a las 4:37pm y que sea urgente", hasRecentContext: true)),
            ("'para hoy a las 4:37pm y que sea urgente' SIN contexto -> NO es orden", !Intent.isCommand("para hoy a las 4:37pm y que sea urgente")),
            ("¿cuál es la más urgente? (con contexto) -> NO es orden", !Intent.isCommand("¿cuál es la más urgente?", hasRecentContext: true)),
            ("¿qué tarea tengo que terminar hoy? -> NO es orden", !Intent.isCommand("¿qué tarea tengo que terminar hoy?")),
            ("¿puedes marcar la de debate como hecha? -> es orden", Intent.isCommand("¿puedes marcar la de debate como hecha?")),
            ("¿cuántas tareas urgentes tengo? (con contexto) -> NO es orden", !Intent.isCommand("¿cuántas tareas urgentes tengo?", hasRecentContext: true)),
            ("'puedes poner la tarea en urgente' -> es orden", Intent.isCommand("puedes poner la tarea en urgente")),
            ("'he actualizado la lista…' -> afirmación falsa detectada", Intent.claimsAction("Sin embargo, he actualizado la lista con Tarea 2 y le he marcado como prioridad alta.")),
            ("respuesta normal -> no es afirmación", !Intent.claimsAction("Tienes 12 tareas pendientes; la más urgente es Proyecto Ingles.")),
        ]
        // Tiempos relativos (los calcula el código).
        let base = Calendar.current.date(bySettingHour: 10, minute: 0, second: 0, of: now) ?? now
        func rel(_ t: String) -> String { Intent.relativeDue(t, now: base).map { String($0.suffix(5)) } ?? "nil" }
        for (phrase, want) in [("dentro de cinco minutos", "10:05"), ("en 2 horas", "12:00"), ("dentro de media hora", "10:30"),
                               ("en cuarenta y cinco minutos", "10:45"), ("en una hora", "11:00"), ("mañana a las 5", "nil")] {
            print("  \(rel(phrase) == want ? "OK " : "MAL") «\(phrase)» -> \(rel(phrase)) (esperaba \(want))")
        }
        print("== Filtros sin modelo ==")
        for (label, ok) in gates { print("  \(ok ? "OK " : "MAL") \(label)") }
        print("(hoy \(iso(now)); mañana \(tomorrow); lunes \(monday); viernes \(friday))")

        let env = ProcessInfo.processInfo.environment["JARVIS_TEST_MODELS"] ?? Config.defaultModel
        for model in env.split(separator: ",").map({ String($0) }) {
            jarvis.modelOverride = model
            print("\n== Modelo \(model) ==")
            // ¿Orden o charla? lo decide el modelo.
            let routes: [(String, Bool)] = [
                ("necesito que me agregues una tarea que se llame presupuestos", true),
                ("deberías poner proyecto ingles para mañana", true),
                ("me haces una tarea para el lunes que diga estudiar", true),
                ("quiero que apuntes llamar al banco", true),
                ("ya hice lo de debate", true),
                ("hola cómo estás", false),
                ("gracias jarvis", false),
                ("qué opinas de levantarme más temprano", false),
                ("cuál es mi tarea más urgente", false),
                ("explícame cómo priorizar", false),
            ]
            var routed = 0
            for (phrase, want) in routes {
                let r = (try? await jarvis.chat(phrase, history: [], system: RouterPrompt.system, json: true)) ?? ""
                let got = Intent.isCommand(phrase) || (!Intent.isQuestion(phrase) && RouterPrompt.isOrder(r))
                if got == want { routed += 1 } else { print("  ✗ ruta «\(phrase)» -> \(got ? "orden" : "charla")") }
            }
            print("  ¿orden o charla?: \(routed)/\(routes.count)")
            var passed = 0
            var total = 0.0
            let repeats = Int(ProcessInfo.processInfo.environment["JARVIS_TEST_REPEAT"] ?? "1") ?? 1
            for c in cases.flatMap({ Array(repeating: $0, count: repeats) }) {
                let t0 = Date()
                var outcome: ParseOutcome
                do {
                    let user = ChatMessage(role: .user, text: c.phrase)
                    let reply = try await jarvis.chat(c.phrase, history: [user], system: c.withFocus ? systemFocus : system, json: true)
                    outcome = ActionParser.interpret(reply: reply, numbered: tasks, writable: writable,
                                                     relativeDue: Intent.relativeDue(c.phrase, now: Date()), userText: c.phrase)
                } catch {
                    outcome = .text("ERROR: \(error.localizedDescription)")
                }
                let secs = Date().timeIntervalSince(t0)
                total += secs
                let ok = c.check(outcome)
                if ok { passed += 1 }
                print("  \(ok ? "PASA" : "FALLA") (\(String(format: "%.1f", secs)) s) \(c.phrase)")
                if !ok { print("        -> \(describe(outcome))") }
            }
            let n = cases.count * repeats
            print("  RESULTADO \(model): \(passed)/\(n) | tiempo medio \(String(format: "%.1f", total / Double(n))) s")
        }
    }

    // MARK: - Resumen del día

    /// JARVIS_SELFTEST=briefing: huecos y texto con datos INVENTADOS, y el plan del modelo.
    static func briefing() async {
        let cal = Calendar.current
        func at(_ h: Int, _ m: Int = 0) -> Date { cal.date(bySettingHour: h, minute: m, second: 0, of: Date()) ?? Date() }
        let now = at(10)
        func ev(_ t: String, _ a: Date, _ b: Date, allDay: Bool = false) -> CalEvent {
            CalEvent(id: t, title: t, start: a, end: b, allDay: allDay, calendar: "Prueba")
        }
        let events = [ev("Clase de prueba", at(11), at(12)), ev("Reunión inventada", at(15), at(16, 30)),
                      ev("Cumpleaños de ejemplo", at(0), at(23, 59), allDay: true)]
        let slots = FreeSlots.compute(events: events, day: now, now: now)
        let got = slots.map { "\(clockText($0.start))-\(clockText($0.end))" }
        let want = ["10:00-11:00", "12:00-15:00", "16:30-21:00"]
        print("huecos: \(got) -> \(got == want ? "OK" : "MAL (esperaba \(want))")")

        // Evento que se solapa con otro y evento que ya terminó.
        let overlap = FreeSlots.compute(events: [ev("A", at(9), at(10, 30)), ev("B", at(10), at(12))], day: now, now: now)
        print("solapados: \(overlap.map { "\(clockText($0.start))-\(clockText($0.end))" }) -> \(overlap.first.map { clockText($0.start) } == "12:00" ? "OK" : "MAL")")

        let yesterday = cal.date(byAdding: .day, value: -1, to: now)
        let tasks = [
            TaskItem(title: "Proyecto inglés", due: yesterday, high: false, notes: nil, done: false, list: "Personal", rid: "x-apple-reminder://B-1"),
            TaskItem(title: "Entregar informe", due: at(17), high: true, notes: "para el profesor", done: false, list: "Personal", rid: "x-apple-reminder://B-2", priority: "alta"),
            TaskItem(title: "Comprar café", due: nil, high: false, notes: nil, done: false, list: "Personal", rid: "x-apple-reminder://B-3"),
        ]
        print("\n--- Hechos (sin modelo) ---")
        print(Briefing.facts(now: now, tasks: tasks, events: events, slots: slots, calendar: .granted))
        print("--- Sin permiso de calendario ---")
        print(Briefing.facts(now: now, tasks: tasks, events: [], slots: [], calendar: .denied).components(separatedBy: "\n").prefix(6).joined(separator: "\n"))

        let plan = Briefing.plan(now: now, tasks: tasks, slots: slots, calendarKnown: true)
        print("--- Plan (código, sin modelo) ---\n\(plan.text)\n")
        let apretado = Briefing.plan(now: now, tasks: tasks, slots: [FreeSlots.Slot(start: at(10), end: at(10, 40))], calendarKnown: true)
        print("--- Plan con un solo hueco de 40 min ---\n\(apretado.text)\n")
        let sinCal = Briefing.plan(now: now, tasks: tasks, slots: [], calendarKnown: false)
        print("--- Plan sin calendario ---\n\(sinCal.text)\n")
        print("--- Sin tareas ---\n'\(Briefing.plan(now: now, tasks: [], slots: slots, calendarKnown: true).text)'")
    }

    /// JARVIS_SELFTEST=calendar: calendario REAL, solo conteos (no imprime títulos).
    static func calendarCheck() async {
        let store = CalendarStore()
        await store.load()
        print("acceso: \(store.access) | calendarios: \(store.calendarNames.count) | eventos hoy: \(store.events.count) (con hora: \(store.events.filter { !$0.allDay }.count))")
        let slots = FreeSlots.compute(events: store.events, day: Date(), now: Date())
        print("huecos libres hoy: \(slots.count) | minutos libres: \(slots.reduce(0) { $0 + $1.minutes })")
    }

    /// JARVIS_SELFTEST=listen: enciende el modo escucha de verdad (micrófono) durante 60 s y cuenta lo que entiende.
    /// Se prueba reproduciendo frases con `say` junto al micrófono.
    static func listenLive() async {
        let svc = VoiceService()
        svc.onEvent = { print("EVENTO: \($0)"); fflush(stdout) }
        svc.onFinal = { print("ORDEN ENTREGADA: \($0)"); fflush(stdout) }
        await svc.startMode()
        print("modo escucha: activo=\(svc.active) aviso=\(svc.notice ?? "-")"); fflush(stdout)
        for _ in 0..<600 where svc.active {
            try? await Task.sleep(nanoseconds: 100_000_000)
        }
        svc.stopMode()
    }

    /// JARVIS_SELFTEST=voice: ¿hay dictado local y voz en español? Con JARVIS_VOICE_FILE=/ruta.aiff transcribe ese audio.
    static func voiceCheck() async {
        for id in ["es-CO", "es-MX", "es-US", "es-ES"] {
            let r = SFSpeechRecognizer(locale: Locale(identifier: id))
            print("dictado \(id): disponible=\(r?.isAvailable ?? false) | local=\(r?.supportsOnDeviceRecognition ?? false)")
        }
        let chosen = VoiceService.makeRecognizer()
        print("dictado elegido: \(chosen?.locale.identifier ?? "ninguno") | local=\(chosen?.supportsOnDeviceRecognition ?? false)")
        if let v = VoiceService.bestVoice() {
            print("voz elegida: \(v.name) (\(v.language)) calidad=\(v.quality.rawValue)")
        } else {
            print("voz elegida: ninguna")
        }

        // La voz produce audio de verdad (sin reproducirlo).
        let synth = AVSpeechSynthesizer()
        let u = AVSpeechUtterance(string: "Buenos días, señor. Tiene doce tareas pendientes.")
        u.voice = VoiceService.bestVoice()
        var frames = 0
        var buffers = 0
        await withCheckedContinuation { (cont: CheckedContinuation<Void, Never>) in
            var finished = false
            synth.write(u) { buffer in
                guard let b = buffer as? AVAudioPCMBuffer else { return }
                if b.frameLength == 0 {
                    if !finished { finished = true; cont.resume() }
                } else {
                    frames += Int(b.frameLength)
                    buffers += 1
                }
            }
        }
        print("voz: \(buffers) bloques de audio, \(frames) muestras -> \(frames > 0 ? "OK" : "MAL")")

        // Voz humana (Piper): ¿está instalada, tarda poco y se entiende al transcribirla?
        print("voz Piper instalada: \(VoiceService.piperAvailable) (\(VoiceService.piperModel))")
        if VoiceService.piperAvailable {
            let svc = VoiceService()
            let t0 = Date()
            if let url = await svc.piperSynthesize("Buenos días, señor. Tiene doce tareas pendientes. ¿Empezamos con el proyecto de inglés?") {
                let secs = Date().timeIntervalSince(t0)
                print("permiso de dictado ahora: \(SFSpeechRecognizer.authorizationStatus().rawValue) (3 = concedido)")
                let player = try? AVAudioPlayer(contentsOf: url)
                print("voz Piper: audio listo en \(String(format: "%.1f", secs)) s, dura \(String(format: "%.1f", player?.duration ?? 0)) s -> \((player?.duration ?? 0) > 2 ? "OK" : "MAL")")
                if SFSpeechRecognizer.authorizationStatus() == .authorized, let back = await svc.transcribe(file: url) {
                    print("voz Piper, lo que entiende el dictado: \(back)")
                }
            } else {
                print("voz Piper: MAL (no generó audio)")
            }
        }

        // Voz de Jarvis (XTTS): el servidor arranca solo, carga y habla español con el timbre de la película.
        print("voz Jarvis (XTTS) instalada: \(VoiceService.xttsAvailable)")
        if VoiceService.xttsAvailable {
            let svc = VoiceService()
            let t0 = Date()
            svc.startXTTS()
            for _ in 0..<150 where !svc.xttsReady { try? await Task.sleep(nanoseconds: 1_000_000_000) }
            print("voz Jarvis: servidor listo=\(svc.xttsReady) tras \(String(format: "%.0f", Date().timeIntervalSince(t0))) s")
            if svc.xttsReady {
                for phrase in ["Buenos días, señor.", "Tiene doce tareas pendientes. ¿Empezamos con el proyecto de inglés?"] {
                    let t1 = Date()
                    if let url = await svc.xttsSynthesize(phrase) {
                        let secs = Date().timeIntervalSince(t1)
                        let dur = (try? AVAudioPlayer(contentsOf: url))?.duration ?? 0
                        var back = ""
                        if SFSpeechRecognizer.authorizationStatus() == .authorized { back = await svc.transcribe(file: url) ?? "(falló)" } else { back = "(sin permiso de dictado en esta prueba)" }
                        print("  «\(phrase)» -> audio en \(String(format: "%.1f", secs)) s, dura \(String(format: "%.1f", dur)) s, el dictado entiende: \(back)")
                    } else { print("  «\(phrase)» -> MAL (sin audio)") }
                }
                print("trozos de un texto largo: \(VoiceService.chunks("Buenos días, señor. Hoy es sábado, 14 de noviembre. Tiene doce tareas pendientes y una cita a las nueve. ¿Empezamos?"))")
            }
        }

        // Palabra de activación: solo las frases que empiezan con «Jarvis» cuentan.
        let wakeCases: [(String, Bool, String)] = [
            ("Jarvis, quiero un café", true, "quiero un café"),
            ("ay qué rico un café", false, ""),
            ("Jarvis", true, ""),
            ("Oye Jarvis qué tengo hoy", true, "qué tengo hoy"),
            ("Yarvis recuérdame llamar a mi papá", true, "recuérdame llamar a mi papá"),
            ("Harvis, dime mis tareas.", true, "dime mis tareas"),
            ("hoy tengo que estudiar para el examen de ética", false, ""),
            ("recuérdame llamar a mi papá mañana a las cinco", false, ""),
            ("Jarbis marca como hecha la de inglés", true, "marca como hecha la de inglés"),
            ("el servicio es muy bueno", false, ""),
        ]
        var wakeOK = 0
        for (text, called, cmd) in wakeCases {
            let r = VoiceService.parseWake(text)
            let ok = r.called == called && r.command == cmd
            if ok { wakeOK += 1 } else { print("  ✗ «\(text)» -> llamó=\(r.called) orden=«\(r.command)»") }
        }
        print("palabra «Jarvis»: \(wakeOK)/\(wakeCases.count) \(wakeOK == wakeCases.count ? "OK" : "MAL")")

        print("texto hablado de un resumen: \(VoiceService.speakable("Buenos días, señor.\n\n**Agenda de hoy**\n• 09:00–11:00 — Gym\nLibre: 08:12–09:00"))")

        if let path = ProcessInfo.processInfo.environment["JARVIS_VOICE_FILE"] {
            let svc = VoiceService()
            let status = await svc.requestSpeechAuthorization()
            print("permiso de reconocimiento de voz: \(status == .authorized ? "concedido" : "NO concedido (\(status.rawValue))")")
            if status == .authorized {
                let t0 = Date()
                let text = await svc.transcribe(file: URL(fileURLWithPath: path))
                print("transcripción (\(String(format: "%.1f", Date().timeIntervalSince(t0))) s): \(text ?? "(falló)")")
            }
        }
    }
}
