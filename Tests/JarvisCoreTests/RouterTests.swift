import Foundation
import Testing
@testable import JarvisCore

private func tarea(_ t: String, due: Date? = nil) -> TaskItem {
    TaskItem(title: t, due: due, high: false, notes: nil, done: false, list: "Personal", rid: "rid-\(t)", priority: "ninguna")
}

@Suite("Router: qué hace Jarvis con lo que dices")
struct RouterTests {
    func ruta(_ q: String, ctx: Bool = false) -> Router.Route { Router.decide(q, hasRecentContext: ctx) }
    func esCrear(_ r: Router.Route) -> Bool { if case .createTask = r { return true } else { return false } }

    // MARK: Las funciones de Ultron se HACEN (antes terminaban como «crear tarea»)

    @Test("«reproduce mi playlist» abre la playlist, no crea una tarea (el error real)")
    func playlist() {
        for q in ["reproduce mi playlist", "pon mi playlist", "ponme mi playlist", "pon música", "quiero música", "reproduce música", "Reproduce mi playlist, por favor"] {
            guard case .ultron(let links, let reply) = ruta(q) else { Issue.record("«\(q)» debía abrir la playlist, salió \(ruta(q))"); continue }
            #expect(links == [.playlist] && reply.contains("playlist"), "«\(q)»")
        }
    }

    @Test("las frases para pasar compras de día llegan a Gastos (.chat), no se vuelven tarea ni evento")
    func cambiarDiaDeCompras() {
        for q in ["¿qué compras tengo del 20?", "la 1, 2 y 3 son del 19", "la primera y la segunda son de ayer", "todas son del 19", "pásalas al 19",
                  "¿qué gasté ayer?", "¿ya anotaste los gastos de ayer?"] {
            guard case .chat = ruta(q) else { Issue.record("«\(q)» debía quedarse en la charla (Gastos), salió \(ruta(q))"); continue }
        }
    }

    @Test("«trabajo» y «páginas» ya no abren nada (Diego las quitó)")
    func trabajoYPaginasYaNo() {
        for q in ["empecemos con trabajo", "abre trabajo", "vamos a trabajar", "abre las páginas", "empecemos con campañas web", "abre webture"] {
            if case .ultron = ruta(q) { Issue.record("«\(q)» ya no debe abrir nada") }
        }
    }

    @Test("«abre github» abre solo GitHub")
    func github() {
        guard case .ultron(let l, _) = ruta("abre github") else { Issue.record("debía abrir GitHub"); return }
        #expect(l == [.github])
    }

    @Test("hablar de trabajar no abre nada")
    func noEsAbrir() {
        #expect(ruta("voy a trabajar mañana en el informe") == .chat)
        #expect(ruta("el trabajo de hoy fue pesado") == .chat)
    }

    // MARK: Crear: SOLO si lo pides explícito

    @Test("lo que SÍ es pedir una tarea")
    func crearExplicito() {
        for q in ["crea una tarea: comprar café", "anota llamar al banco", "apunta pagar la luz", "agrega una tarea para el lunes: estudiar",
                  "tengo esto pendiente: llamar al banco", "recuérdame llamar a mi mamá mañana", "me haces una tarea para el lunes que diga estudiar",
                  "agéndame dentista el viernes", "registra comprar leche"] {
            #expect(esCrear(ruta(q)), "«\(q)» debía crear")
        }
    }

    @Test("sin decir cuál tarea, pregunta en vez de inventarla («regístrame esa tarea»)")
    func crearSinNombre() {
        for q in ["regístrame esa tarea", "agrega una tarea", "anota esto", "crea una tarea"] {
            #expect(ruta(q) == .createTask(hasTitle: false), "«\(q)»")
        }
        #expect(ruta("anota comprar café") == .createTask(hasTitle: true))
    }

    @Test("NINGUNA otra frase crea una tarea")
    func nuncaCreaPorSuCuenta() {
        let frases = [
            "hola", "gracias", "cómo estás", "cuéntame un chiste", "qué opinas de mi día", "reproduce mi playlist", "pon música",
            "abre trabajo", "empecemos con trabajo", "abre las páginas", "qué tengo pendiente", "cuál es mi tarea más urgente",
            "apaga el micrófono", "abre spotify", "pausa la música", "sube el volumen", "necesito que me ayudes con mi día",
            "voy a trabajar mañana", "tengo que llamar al banco", "debo pagar la luz", "estoy cansado", "qué hora es",
            "dame un consejo para organizarme", "explícame qué es una api", "qué puedes hacer", "quién eres", "adiós",
            "buenos días", "cállate", "envía un correo a juan", "busca restaurantes", "llama a mi mamá", "qué tengo que hacer",
            "mueve el taller para el lunes", "marca como hecha la tarea de inglés", "ya terminé el informe",
        ]
        for q in frases { #expect(!esCrear(ruta(q)), "«\(q)» NO debía crear una tarea, salió \(ruta(q))") }
    }

    @Test("«tengo que…» no es una orden: pregunta si quiere anotarlo")
    func obligaciones() {
        #expect(ruta("tengo que llamar al banco") == .askToNote("llamar al banco"))
        #expect(ruta("debo pagar la luz") == .askToNote("pagar la luz"))
        #expect(ruta("necesito comprar café") == .askToNote("comprar café"))
        #expect(ruta("¿qué tengo que hacer hoy?") == .chat)
    }

    // MARK: Tareas que ya existen

    @Test("completar y editar")
    func completarYEditar() {
        for q in ["marca como hecha la tarea de inglés", "ya terminé el proyecto de inglés", "cambia la prioridad de mejoras fingest a alta",
                  "mueve el taller de electiva para el lunes", "ponle prioridad media a la tarea de debate", "¿puedes marcar la de debate como hecha?",
                  "renombra la tarea del taller", "ya hice lo de la luz"] {
            #expect(ruta(q) == .taskOrder, "«\(q)»")
        }
    }

    @Test("una corrección sin nombre solo cuenta si acabas de tocar una tarea")
    func contexto() {
        #expect(ruta("perdón, mejor para hoy a las 4:37 y que sea urgente", ctx: true) == .taskOrder)
        #expect(ruta("perdón, mejor para hoy a las 4:37 y que sea urgente", ctx: false) == .chat)
    }

    // MARK: Lo que NIEGAS no se hace (el error real del 19-nov: «no quiero la playlist» puso la playlist)

    @Test("la frase real de Diego: no quiere playlist y sí quiere agendar una salida")
    func negacionFraseReal() {
        let q = "no quiero que pongas mi playlist y necesito que programes una reunión o bueno una salida para mañana de nueve a 10 de la mañana"
        if case .ultron = ruta(q) { Issue.record("puso la playlist aunque dijo que NO") }
        guard case .createEvent(let d) = ruta(q) else { Issue.record("debía preparar el evento: \(ruta(q))"); return }
        let c = Calendar.current.dateComponents([.hour], from: d.start), e = Calendar.current.dateComponents([.hour], from: d.end)
        #expect(c.hour == 9 && e.hour == 10)
    }

    @Test("solo decir que no a algo que Jarvis hace: lo acepta y no hace nada")
    func soloNegar() {
        for q in ["no quiero la playlist", "no pongas música", "no quiero que reproduzcas mi playlist", "sin música por favor", "nada de playlist"] {
            #expect(ruta(q) == .dropped, "«\(q)»")
        }
    }

    @Test("un «no» normal no se confunde con negar un pedido")
    func noEsNegar() {
        for q in ["no quiero estudiar hoy", "no tengo clase mañana", "¿por qué no abres Fingest?", "no sé qué hacer"] {
            #expect(Negation.strip(q) == .unchanged, "«\(q)»")
        }
        #expect(ruta("reproduce mi playlist") != .dropped)
        if case .ultron = ruta("pero sí pon mi playlist") {} else { Issue.record("«sí pon mi playlist» debe seguir poniéndola") }
    }

    @Test("«no, mejor programa…»: la corrección se atiende, no la negación")
    func correccion() {
        #expect(Negation.strip("no pongas música, programa una reunión mañana") == .kept("programa una reunión mañana"))
    }

    // MARK: «Programa / programemos / agendemos» = agendar (pero «programar» código no)

    @Test("«programemos algo para el calendario de mañana» es un evento: con hora lo prepara, sin hora pregunta")
    func programemos() {
        #expect(ruta("necesito que programemos una ciertas cosas para el calendario de mañana") == .askEvent(EventTalk.askTime))
        #expect(ruta("agendemos una salida para el viernes") == .askEvent(EventTalk.askTime))
        #expect(ruta("necesito que me programes una salida para mañana") == .askEvent(EventTalk.askTime))
        guard case .createEvent(let d) = ruta("programa una reunión mañana a las 9") else { Issue.record("debía preparar un evento"); return }
        #expect(d.title == "Reunión")
        // Las TAREAS siguen con «anota / recuérdame»:
        #expect(ruta("anota comprar café mañana") == .createTask(hasTitle: true))
    }

    @Test("programar código no es agendar")
    func programarCodigo() {
        for q in ["voy a programar el front mañana", "estoy aprendiendo a programar", "quiero programar en Swift", "el programa se cerró"] {
            #expect(!esCrear(ruta(q)), "«\(q)» es código, no una tarea")
        }
    }

    // MARK: Abrir páginas y apps: directo (Diego, 19-nov-2026)

    @Test("«abre gmail» y «gmail.com» abren la página")
    func paginasWeb() {
        #expect(ruta("abre gmail") == .openWeb(WebRequest(url: "https://mail.google.com", label: "Gmail")))
        #expect(ruta("abre youtube en brave") == .openWeb(WebRequest(url: "https://www.youtube.com", label: "YouTube")))
        #expect(ruta("abre gmail.com") == .openWeb(WebRequest(url: "https://gmail.com", label: "gmail.com")))
        // La frase real (el dictado oyó «hable» por «abra»):
        #expect(ruta("necesito que en Brave browser hable un link que se llame Gmail.com") == .openWeb(WebRequest(url: "https://gmail.com", label: "gmail.com")))
        #expect(ruta("necesito que en Brave browser abra un link que se llame Gmail.com") == .openWeb(WebRequest(url: "https://gmail.com", label: "gmail.com")))
    }

    @Test("lo que NO es una página: correos, archivos y apps siguen su camino")
    func noEsPagina() {
        for q in ["mi correo es diego@gmail.com", "abre Jarvis.app", "abre el archivo notas.txt", "¿qué es gmail.com?", "gmail es lento hoy"] {
            if case .openWeb = ruta(q) { Issue.record("«\(q)» no pide abrir una página") }
        }
        #expect(ruta("abre whatsapp") == .openApp("whatsapp"))
        #expect(ruta("abre spotify") == .openApp("spotify"))
    }

    // MARK: Lo que no sabe hacer

    @Test("dice claro que no puede, en vez de inventar una tarea")
    func noPuede() {
        for q in ["envía un correo a juan", "busca restaurantes cerca", "pausa la música", "sube el volumen",
                  "agrega esta canción a mi playlist", "llama a mi mamá"] {
            #expect(ruta(q) == .cantDo, "«\(q)»")
        }
        // Abrir una app SÍ se puede (con su permiso): antes era «eso todavía no puedo».
        #expect(ruta("abre spotify") == .openApp("spotify"))
        #expect(ruta("¿puedes abrir el correo?") == .openApp("correo"))
        #expect(Router.cantDoMessage.contains("todavía no puedo"))
    }

    @Test("no finge que ejecuta pruebas ni que inicia programas")
    func noFingeEjecutar() {
        for q in ["ejecuta las pruebas", "inicia claude code", "corre las pruebas de cloud code", "configura el entorno", "arranca warp"] {
            #expect(ruta(q) == .cantDo, "«\(q)»")
        }
        // Lo que SÍ hace sigue funcionando
        #expect(ruta("jarvis ejecuta universidad") == .ultron(RoutineLink.university, reply: "Enseguida, señor. Abriendo Moodle, Q10 y GitHub."))
    }

    // MARK: Controlar a Jarvis, cortesía y conversación

    @Test("control por voz")
    func control() {
        #expect(ruta("cállate") == .control(.silence))
        #expect(ruta("silencio") == .control(.silence))
        #expect(ruta("apaga el micrófono") == .control(.micOff))
        #expect(ruta("deja de escucharme") == .control(.micOff))
    }

    @Test("saludos y cortesía los contesta el código")
    func cortesia() {
        for q in ["hola", "cómo estás", "hola jarvis, ¿cómo estás?", "gracias", "muchas gracias", "buenas noches", "adiós", "hasta luego",
                  "qué puedes hacer", "quién eres", "buenos días señor"] {
            #expect(ruta(q) == .smallTalk, "«\(q)»")
        }
    }

    @Test("lo demás es conversación con el modelo")
    func charla() {
        for q in ["cuéntame un chiste", "qué opinas de mi día", "explícame qué es una api", "estoy cansado", "dame un consejo para organizarme"] {
            #expect(ruta(q) == .chat, "«\(q)»")
        }
    }
}

@Suite("Lo que no se inventa")
struct NoInventarTests {
    let writable: Set<String> = ["Jarvis-pruebas", "Personal"]
    let ahora = fecha(2026, 11, 15, 21, 40)

    @Test("sin fecha, prioridad ni notas en tu frase, la tarea queda sin ellas")
    func sinInventos() {
        let r = ActionParser.interpret(
            reply: #"{"action":"create","title":"Llamar al banco","due":"2026-11-15 09:00","priority":"media","notes":"Tarea creada por Jarvis"}"#,
            numbered: [], writable: writable, userText: "tengo esto pendiente: llamar al banco", now: ahora)
        guard case .proposal(let p) = r else { Issue.record("debía haber tarjeta"); return }
        #expect(p.title == "Llamar al banco" && p.due == nil && p.priority == nil && p.notes == nil)
        #expect(p.list == "Personal")
    }

    @Test("lo que SÍ dijiste se respeta")
    func conLoDicho() {
        let r = ActionParser.interpret(
            reply: #"{"action":"create","title":"Informe","due":"2026-11-17 08:00","priority":"alta","notes":"revisar cifras"}"#,
            numbered: [], writable: writable,
            userText: "anota informe para el lunes a las 8 de la mañana, urgente, con nota revisar cifras", now: ahora)
        guard case .proposal(let p) = r else { Issue.record("debía haber tarjeta"); return }
        #expect(p.due == "2026-11-16 08:00" && p.priority == "alta" && p.notes == "revisar cifras")
    }

    @Test("una orden de editar no puede acabar creando, ni una de crear editando")
    func tipoDeAccion() {
        let tareas = [tarea("Taller")]
        let crear = #"{"action":"create","title":"Taller 2"}"#
        let editar = #"{"action":"update","task":1,"priority":"alta"}"#
        if case .proposal = ActionParser.interpret(reply: crear, numbered: tareas, writable: writable, allow: [.complete, .update]) {
            Issue.record("una orden de editar creó una tarea")
        }
        if case .proposal = ActionParser.interpret(reply: editar, numbered: tareas, writable: writable, allow: [.create]) {
            Issue.record("una orden de crear editó una tarea")
        }
        guard case .text(let t) = ActionParser.interpret(reply: crear, numbered: tareas, writable: writable, allow: [.complete, .update]) else { return }
        #expect(t.contains("a cuál tarea"))
    }

    @Test("detecta qué mencionaste")
    func menciones() {
        #expect(!Router.mentionsTime("llamar al banco") && !Router.mentionsTime("comprar café"))
        for q in ["mañana a las 5", "el lunes", "dentro de cinco minutos", "esta noche", "a las 8 de la mañana", "para el 20"] {
            #expect(Router.mentionsTime(q, now: ahora), "«\(q)»")
        }
        #expect(Router.mentionsPriority("que sea urgente") && !Router.mentionsPriority("llamar al banco"))
        #expect(Router.mentionsNotes("con nota revisar") && !Router.mentionsNotes("comprar café"))
    }

    @Test("solo se le cuentan tus tareas al modelo si hablas de tu día")
    func contextoDelDia() {
        #expect(Router.needsDayContext("¿con qué debería empezar mi día?"))
        #expect(Router.needsDayContext("qué tareas tengo pendientes"))
        #expect(!Router.needsDayContext("cuéntame un chiste") && !Router.needsDayContext("explícame qué es una api"))
    }
}

@Suite("Cortesía que sabe de ti")
struct SmallTalkTests {
    let ahora = fecha(2026, 11, 16, 9, 0)

    @Test("saluda y, si hay algo vencido, lo menciona en una línea")
    func saludoConAviso() {
        let t = [tarea("Pagar la luz", due: fecha(2026, 11, 14, 8)), tarea("Leer")]
        let s = SmallTalk.answer("hola", now: ahora, tasks: t)
        #expect(s == "Buenos días, señor. Por cierto, tiene una tarea vencida: Pagar la luz. ¿Quiere que empecemos por ahí?")
    }

    @Test("de madrugada saluda con «Buenas noches», no con «Buenos días»")
    func saludoDeMadrugada() {
        #expect(greetingText(fecha(2026, 11, 16, 1, 26)) == "Buenas noches")
        #expect(greetingText(fecha(2026, 11, 16, 4, 59)) == "Buenas noches")
        #expect(greetingText(fecha(2026, 11, 16, 5, 0)) == "Buenos días")
        #expect(greetingText(fecha(2026, 11, 16, 15, 0)) == "Buenas tardes")
    }

    @Test("sin nada urgente, no vuelca tus tareas")
    func saludoSinAviso() {
        let t = [tarea("Leer", due: fecha(2026, 11, 25, 9))]
        #expect(SmallTalk.answer("hola", now: ahora, tasks: t) == "Buenos días, señor. ¿En qué le ayudo?")
        let c = SmallTalk.answer("cómo estás", now: ahora, tasks: t) ?? ""
        #expect(c.contains("Muy bien, señor") && !c.contains("Leer"))
    }

    @Test("dice qué puede hacer (y solo eso)")
    func capacidades() {
        let s = SmallTalk.answer("qué puedes hacer", now: ahora, tasks: []) ?? ""
        #expect(s.contains("tareas") && s.contains("playlist") && s.contains("universidad"))
    }

    @Test("gracias y adiós")
    func gracias() {
        #expect(SmallTalk.answer("gracias", now: ahora, tasks: []) == "Para eso estoy, señor.")
        #expect(SmallTalk.answer("adiós", now: ahora, tasks: [])?.contains("Hasta luego") == true)
    }
}
