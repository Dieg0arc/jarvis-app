import Foundation

/// Decide QUÉ hacer con lo que dices, con reglas claras en código (no con el modelo de lenguaje).
///
/// Por qué existe: antes el modelo clasificaba casi todo como «orden» y, como solo conocía tres acciones (crear, completar,
/// editar), «reproduce mi playlist» terminaba como «crear tarea: Reproducir playlist». Ahora:
///   · una tarea SOLO se crea si lo pides explícito («crea…», «anota…», «recuérdame…», «tengo esto pendiente: …»);
///   · lo que Jarvis sabe hacer se hace («ya lo hago»);
///   · lo que no sabe hacer se dice claro («eso todavía no puedo»);
///   · todo lo demás es conversación, y NUNCA se convierte en una tarea por su cuenta.
public enum Router {
    public enum Control: Equatable, Sendable { case silence, micOff }

    public enum Route: Equatable, Sendable {
        /// Conversación libre con el modelo.
        case chat
        /// Saludos, cortesía, «qué puedes hacer»…: lo contesta el código.
        case smallTalk
        case control(Control)
        /// Una función de Ultron: abre esto y dile esto al usuario.
        case ultron([RoutineLink], reply: String)
        /// Novedades de IA o de gym (de páginas públicas).
        case news(NewsKind)
        /// Pidió novedades sin decir de qué: se le pregunta «¿de IA o del gym?».
        case newsAsk
        /// Algo que Jarvis todavía no sabe hacer.
        case cantDo
        /// Crear una tarea (lo pidió explícito). `hasTitle` es falso si no dijo cuál.
        case createTask(hasTitle: Bool)
        /// «Tengo que llamar al banco»: no es una orden; se pregunta si quiere anotarlo.
        case askToNote(String)
        /// Completar o editar una tarea que ya existe.
        case taskOrder
        /// Te enseña un proyecto («tengo un proyecto que se llama X, estos son los links…»): se pregunta antes de guardar.
        case teachProject(ProjectDraft)
        /// «Voy a trabajar en X» (un proyecto que ya conoce): abre sus enlaces.
        case openProject(Proyecto)
        /// «Voy a trabajar en X» pero no conoce X: ofrece aprenderlo.
        case askProject(String)
        /// «Corre / despliega el proyecto»: abre Warp y escribe el comando que cada carpeta necesita (el proyecto nombrado o el último).
        case runProject(Proyecto?)
        /// «¿Qué proyectos tienes?» / «¿tienes uno llamado Fingest?»: responde el código con lo guardado (texto ya armado).
        case projectsInfo(String)
        /// «Muéstrame lo que hace Claude»: abre la pestaña de Warp con la conversación en vivo.
        case showClaude(Proyecto?)
        /// «Haz git pull en front y backend» / «sincroniza con GitHub»: Jarvis lo hace él mismo con git (solo avance rápido, sin pisar nada).
        case syncRepos(Proyecto?, only: String?)
        /// «Abre Spotify»: una app de este Mac. Se abre directo, sin preguntar (Diego, 19-nov-2026).
        case openApp(String)
        /// «Abre Gmail» / «abre gmail.com en Brave»: una página web (solo https). Se abre directo, sin preguntar.
        case openWeb(WebRequest)
        /// Solo dijiste que NO a algo («no quiero la playlist»): no se hace y se acepta.
        case dropped
        /// «Crea un evento mañana de 9 a 10…»: tarjeta para crear el evento en el Calendario (solo con tu clic).
        case createEvent(EventDraft)
        /// Pidió un evento pero falta el día, la hora o ambos: se le pregunta (texto ya armado).
        case askEvent(String)
        /// «Mañana no voy al gym» / «quita el gym de mañana»: tarjeta para quitar ESE evento solo de ese día (los demás días no se tocan).
        case removeEvent(RemovalRequest)
        /// «Ejecuta el comando npm test en Fingest»: se muestra tal cual y se corre solo con tu sí.
        case runCommand(CommandRequest)
        /// Pegó rutas o enlaces hablando de «el proyecto», pero no dijo cómo se llama: se lo pregunta (no adivina un nombre).
        case askProjectName
        /// Varias rutas pegadas en una sola línea (se perdieron los saltos de línea): pide mandarlas una por línea.
        case gluedPaths
        /// «Dile a Claude que…»: Claude Code hace el encargo en el proyecto (el nombrado, o el último) y Jarvis cuenta el resultado.
        case tellClaude(Proyecto?, String)
        /// «¿Cómo va Claude?»
        case claudeStatus
        /// «Cancela a Claude»
        case claudeStop
    }

    static func words(_ s: String) -> [String] { MorningRoutine.words(s) }

    /// Frase con espacios a los lados, sin acentos ni signos: para buscar palabras o frases completas.
    static func spaced(_ s: String) -> String { " " + words(s).joined(separator: " ") + " " }

    static func has(_ t: String, _ phrases: [String]) -> Bool { phrases.contains { t.contains(" \($0) ") } }

    static func matches(_ t: String, _ pattern: String) -> Bool {
        t.range(of: pattern, options: .regularExpression) != nil
    }

    // MARK: Léxico

    private static let createVerbs = [
        "crea", "crear", "creame", "agrega", "agregar", "agregame", "anade", "anadir", "anademe",
        "anota", "anotar", "anotame", "apunta", "apuntar", "apuntame", "registra", "registrar", "registrame",
        "ingresa", "agendame", "agenda", "agendar", "programame",
        "agendemos", "agendes", "agende", "agendarme",
    ]
    /// «Programa / programemos…»: también es agendar, PERO solo con una cita a la vista (reunión, salida, calendario…): para un
    /// estudiante de software «voy a programar el front» es código, no una tarea.
    private static let scheduleVerbs: Set<String> = ["programa", "programar", "programame", "programarme", "programemos", "programes", "programen"]
    private static let scheduleNouns = [
        "reunion", "reuniones", "salida", "salidas", "cita", "citas", "evento", "eventos", "recordatorio", "recordatorios", "calendario",
        "agenda", "llamada", "entrevista", "compromiso", "compromisos", "actividad", "actividades", "cumpleanos",
    ]
    private static let reminderPhrases = [
        "recuerdame", "recuerda me", "recordarme", "nueva tarea", "una tarea para", "una tarea que", "una tarea de",
        "hazme una tarea", "haz una tarea", "me haces una tarea", "hazme un recordatorio", "un recordatorio para",
    ]
    private static let pendingPhrases = [
        "tengo esto pendiente", "tengo algo pendiente", "tengo una cosa pendiente", "tengo otra cosa pendiente",
        "tengo un pendiente", "tengo otro pendiente", "tengo pendiente", "me quedo pendiente", "me queda pendiente",
    ]
    /// Cosas que Jarvis sabe hacer sobre tareas que YA existen.
    private static let orderPhrases = [
        "marca", "marcar", "marcalo", "marcala", "completa", "completar", "completala", "completalo", "termina",
        "terminar", "ya termine", "ya hice", "ya acabe", "ya complete", "cambia", "cambiar", "cambialo", "cambiala",
        "mueve", "muevelo", "muevela", "mover", "pospon", "posponer", "edita", "editar", "renombra", "ponle", "ponlo",
        "ponla", "pon prioridad", "modifica", "corrige", "actualiza la tarea", "subele", "bajale", "pasala", "pasalo",
        "hazla", "hazlo", "convierte",
    ]
    private static let followUpWords = ["urgente", "importante", "para hoy", "para manana", "perdon", "mejor para", "en realidad", "a las"]
    private static let obligation = ["tengo que", "debo", "necesito", "hay que", "me toca", "no puedo olvidar"]
    private static let politeWords = ["puedes", "podrias", "podria", "me ayudas", "quiero que", "necesito que"]
    /// Verbos de cosas que Jarvis todavía no hace.
    private static let unsupportedVerbs: Set<String> = [
        "abre", "abrir", "abreme", "enciende", "encender", "apaga", "apagar", "envia", "enviar", "manda", "mandar",
        "llama", "llamar", "busca", "buscar", "compra", "comprar", "reserva", "reservar", "descarga", "descargar",
        "instala", "instalar", "pausa", "pausar", "siguiente", "anterior", "deten", "detener", "sube", "baja",
        "silencia", "escribe", "escribeme", "traduce", "traduceme", "calcula", "calculame", "pide", "pideme",
        "ejecuta", "ejecutar", "corre", "correr", "inicia", "iniciar", "arranca", "arrancar", "lanza", "lanzar",
        "configura", "configurar", "prueba", "probar",
    ]
    private static let musicWords = ["playlist", "musica", "cancion", "canciones", "spotify", "volumen"]

    public static let cantDoMessage =
        "Eso todavía no puedo hacerlo, señor. Puedo manejar sus tareas, contarle su día, reproducir su playlist, abrir su universidad (Moodle, Q10 y GitHub), abrir sus proyectos, abrir apps y páginas web, correr comandos (con su permiso), escribirle una instrucción a Claude Code en un proyecto y contarle novedades de IA o del gym."

    // MARK: Decidir

    public static func decide(_ text: String, hasRecentContext: Bool = false, projects: ProjectBook = ProjectBook(), lastProject: String? = nil,
                              inspect: PathInspector = { _ in .missing }, now: Date = Date()) -> Route {
        var text = ActionTalk.normalizeDictation(text)             // «get pool» → «git pull»
        // Lo que NIEGAS no se hace («no quiero que pongas mi playlist y programa una reunión» → solo la reunión).
        switch Negation.strip(text) {
        case .unchanged: break
        case .kept(let rest): text = rest
        case .dropped: return .dropped
        }
        let t = spaced(text)
        let w = words(text)
        guard !w.isEmpty else { return .chat }
        let isPolite = has(t, politeWords)
        let isQuestion = Intent.isQuestion(text) && !isPolite

        // 1) Controlar a Jarvis
        if has(t, ["apaga el microfono", "apagar el microfono", "deja de escucharme", "desactiva el microfono"]) { return .control(.micOff) }
        if w.contains("callate") || w.contains("silencio") || has(t, ["para de hablar", "deja de hablar", "basta"]) { return .control(.silence) }

        // 2) Funciones de Ultron
        let wantsMusic = has(t, ["pon", "ponme", "pone", "reproduce", "reproducir", "reproduceme", "toca", "tocame", "play", "quiero"])
        if has(t, ["playlist", "lista de reproduccion"]) && wantsMusic {
            return .ultron([.playlist], reply: "Enseguida, señor. Reproduciendo su playlist.")
        }
        if has(t, ["musica"]) && wantsMusic && !has(t, ["pausa", "pausar", "siguiente", "sube", "baja", "volumen"]) {
            return .ultron([.playlist], reply: "Enseguida, señor. Reproduciendo su playlist.")
        }
        let open = "(abre|abrir|abreme|empecemos|empezar|empieza|comencemos|comenzar|comienza|inicia|iniciar|arranca|arrancar|ejecuta|ejecutar|lanza|lanzar)"
        // La universidad: Moodle, Q10 y GitHub («ejecuta universidad», «empecé mi clase de ética»).
        if matches(t, " \(open) (con )?(el |mi |la |mis |las |los |a la |a )?(universidad|uni|clase|clases) ")
            || matches(t, " (empece|comence|inicie|arranque) (mi |la |con mi |con la )?(clase|clases) ") {
            return .ultron(RoutineLink.university, reply: "Enseguida, señor. Abriendo Moodle, Q10 y GitHub.")
        }
        if matches(t, " \(open) (el |mi )?moodle ") { return .ultron([.moodle], reply: "Enseguida, señor. Abriendo Moodle.") }
        if matches(t, " \(open) (el |mi )?(q10|notas) ") { return .ultron([.q10], reply: "Enseguida, señor. Abriendo Q10.") }
        if matches(t, " \(open) (el |mi )?github ") { return .ultron([.github], reply: "Enseguida, señor. Abriendo GitHub.") }

        // Novedades de IA o de gym
        if let kind = News.request(text) { return .news(kind) }
        if News.needsKind(text) { return .newsAsk }

        // Te enseña un proyecto con sus enlaces («tengo un proyecto que se llama X…»). Va ANTES de crear tareas:
        // «agrega este link a X» tiene un verbo de crear, pero no es una tarea.
        if ProjectTalk.hasGluedPaths(text) { return .gluedPaths }      // antes de enseñar: rutas fundidas darían un borrador roto
        if let draft = ProjectTalk.teach(text, book: projects, lastProject: lastProject, inspect: inspect) { return .teachProject(draft) }
        if ProjectTalk.givesDataWithoutName(text) { return .askProjectName }
        if ProjectTalk.asksAboutProjects(text) { return .projectsInfo(ProjectTalk.projectsInfo(text, book: projects)) }

        // Páginas web («abre Gmail», «gmail.com en Brave»): directo, sin preguntar. Después de enseñar proyectos (un enlace pegado
        // no es una orden de abrir) y antes de «tengo que…», de crear tareas y de abrir apps.
        if !isQuestion || isPolite, let web = WebTalk.request(text) { return .openWeb(web) }

        // Un evento del Calendario («crea un evento mañana de 9 a 10 que se llame aeropuerto»): antes de crear tareas, que también
        // usan «crea / agrega / programa». «Anota…» y «recuérdame…» siguen siendo tareas.
        if !isQuestion || isPolite, let event = EventTalk.parse(text, now: now) {
            switch event {
            case .draft(let d): return .createEvent(d)
            case .needsInfo(let ask): return .askEvent(ask)
            }
        }
        // Quitar algo de UN día («mañana no voy al gym»): tarjeta con tu clic; solo ese día. Antes de los demás «borra / cancela».
        if !isQuestion || isPolite, let removal = EventTalk.removal(text, now: now) { return .removeEvent(removal) }

        // 3) Crear una tarea: SOLO si lo pides explícito
        if (createCue(t, w) || scheduleCue(t, w)) && !isQuestion {
            // «agrega esta canción a mi playlist» no es una tarea
            if musicWords.contains(where: { t.contains(" \($0) ") }) { return .cantDo }
            return .createTask(hasTitle: creationTitle(text) != nil)
        }

        // 3--) «Muéstrame lo que hace Claude» / «¿qué le dices a Claude?»: abre la conversación en vivo (antes que «dile a Claude…»).
        if ProjectTalk.asksToSeeClaude(text) { return .showClaude(projects.find(in: text)) }

        // 3-) «Haz git pull en el front y el back», «dile a Claude que haga git pull», «sincroniza con GitHub»: lo hace Jarvis directo.
        if !isQuestion || isPolite, ProjectTalk.wantsSync(text) {
            return .syncRepos(projects.find(in: text), only: ProjectTalk.syncScope(text))
        }

        // 3a) «Cancela a Claude» / «¿cómo va Claude?»: controlar el trabajo que Claude está haciendo
        if ProjectTalk.wantsClaudeStopped(text) { return .claudeStop }
        if ProjectTalk.asksClaudeStatus(text) { return .claudeStatus }

        // 3b) «Dile a Claude que haga un testeo del módulo CDT»: Claude Code lo hace en tu proyecto y Jarvis te cuenta
        if let order = ProjectTalk.claudeOrder(text, book: projects) { return .tellClaude(order.project, order.instruction) }

        // 3c) «Ejecuta el comando X» / «ejecuta `X` en Fingest» / «escribe en la terminal X»: un comando que TÚ dictas; se muestra y se corre con tu sí.
        if !isQuestion || isPolite, let cmd = ActionTalk.commandRequest(text, book: projects) { return .runCommand(cmd) }

        // 4) Completar o editar una tarea que ya existe
        if !isQuestion || isPolite {
            if has(t, orderPhrases) { return .taskOrder }
            if hasRecentContext, !Intent.isQuestion(text), has(t, followUpWords) { return .taskOrder }
        }

        // 4-) Una queja con el nombre de un proyecto («¿por qué cuando te digo que trabajemos Fingest no abres eso?»): se hace lo pedido.
        let lastKnown = lastProject.flatMap { name in projects.proyectos.first { $0.nombre == name } }
        if ProjectTalk.complainsNotOpening(text), let named = projects.find(in: text) ?? lastKnown {
            return ProjectTalk.complainsNotRunning(text) ? .runProject(named) : .openProject(named)
        }

        // 4a) «Corre el proyecto», «despliega Fingest», «levanta el servidor»: Warp + el comando de cada carpeta. Sin Claude.
        if !isQuestion || isPolite {
            let named = projects.find(in: text)
            // «Empecemos Fingest, levántalo…» es trabajar: se abre todo (incluye los servidores). Solo «corre…» levanta solo los servidores.
            if ProjectTalk.wantsToRun(text, projectNamed: named != nil), !(named != nil && ProjectTalk.wantsToWork(text) && ProjectTalk.startsWork(text)) {
                return .runProject(named)
            }
        }

        // 4b) «Voy a trabajar en Fingest»: abre los enlaces del proyecto que le enseñaste. Va DESPUÉS de crear tareas:
        //     «anota hacer el documento de Fingest» sigue siendo una tarea.
        if !isQuestion {
            if ProjectTalk.wantsToWork(text), let project = projects.find(in: text) { return .openProject(project) }
            if projects.find(in: text) == nil, let name = ProjectTalk.unknownWorkName(text) { return .askProject(name) }
        }

        // 5) «Tengo que llamar al banco»: no es una orden, se pregunta
        if !isQuestion, !isPolite, has(t, obligation), !has(t, ["tarea", "pendiente"]) {
            return .askToNote(noteText(text))
        }

        // 5b) «Abre Spotify» / «abre la app Notas»: una app de este Mac (si no hay una así, la app lo dice). Va DESPUÉS de proyectos y universidad.
        if !isQuestion || isPolite, let app = ActionTalk.appRequest(text) { return .openApp(app) }

        // 6) Algo que Jarvis todavía no hace («abre Spotify», «envía un correo», «pausa la música»)
        let ignored: Set<String> = ["por", "favor", "jarvis", "puedes", "podrias", "podria", "me", "ayudas", "quiero", "que", "necesito"]
        if let first = w.first(where: { !ignored.contains($0) }), unsupportedVerbs.contains(first) { return .cantDo }
        if musicWords.contains(where: { t.contains(" \($0) ") }), has(t, ["pausa", "pausar", "sube", "baja", "siguiente"]) {
            return .cantDo
        }

        // 7) Saludos, cortesía, «qué puedes hacer»…
        if SmallTalk.kind(text) != nil { return .smallTalk }

        // 8) Todo lo demás: conversación
        return .chat
    }

    // MARK: Piezas

    static func createCue(_ t: String, _ w: [String]) -> Bool {
        if w.contains(where: { createVerbs.contains($0) }) { return true }
        return has(t, reminderPhrases) || has(t, pendingPhrases)
    }

    /// «Programemos una reunión mañana», «agendemos una salida»: agendar algo. Con el infinitivo («programar») hace falta una cita
    /// a la vista; con una orden («programa…», «programemos…») basta con decir para cuándo.
    static func scheduleCue(_ t: String, _ w: [String]) -> Bool {
        guard let verb = w.first(where: { scheduleVerbs.contains($0) }) else { return false }
        if has(t, scheduleNouns) { return true }
        guard verb != "programar", verb != "programarme" else { return false }
        return matches(t, " para (hoy|manana|pasado manana|el (lunes|martes|miercoles|jueves|viernes|sabado|domingo)) ")
    }

    private static let fillers: Set<String> = [
        "necesito", "quiero", "ciertas", "ciertos", "cosas", "calendario", "agenda", "manana", "hoy", "pasado",
        "tarea", "una", "un", "la", "el", "esa", "ese", "esta", "este", "eso", "esto", "que", "para", "me", "por", "favor",
        "nueva", "nuevo", "otra", "otro", "pendiente", "tengo", "algo", "cosa", "recordatorio", "de", "a", "mi", "diga",
        "llame", "llamada", "se", "jarvis", "puedes", "podrias", "como", "lo", "las", "los", "al", "en", "mas", "haces", "haz", "hazme", "hacer",
    ]

    /// El nombre de la tarea que pidió crear, si lo dijo («anota comprar café» → «comprar café»).
    public static func creationTitle(_ text: String) -> String? {
        let w = words(text).filter { !createVerbs.contains($0) && !scheduleVerbs.contains($0) && !["recuerdame", "recuerda", "recordarme"].contains($0) }
        let meaningful = w.filter { !fillers.contains($0) && $0.count >= 3 }
        return meaningful.isEmpty ? nil : w.joined(separator: " ")
    }

    /// «Tengo que llamar al banco» → «llamar al banco».
    static func noteText(_ text: String) -> String {
        let s = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let lower = s.lowercased()
        for p in obligation {
            if let r = lower.range(of: p) {
                return String(s[r.upperBound...]).trimmingCharacters(in: CharacterSet(charactersIn: " ,.:;¡!¿?"))
            }
        }
        return s
    }

    // MARK: Lo que NO se debe inventar

    /// ¿Mencionó una fecha u hora? Si no, la tarea nueva queda sin fecha (el modelo inventaba «hoy 21:40»).
    public static func mentionsTime(_ text: String, now: Date = Date()) -> Bool {
        if Intent.namedDay(text, now: now) != nil || Intent.relativeDue(text, now: now) != nil || Intent.clearTime(text) != nil { return true }
        let t = spaced(text)
        return has(t, ["a las", "a la una", "esta noche", "esta tarde", "esta manana", "manana", "hoy", "pasado manana",
                       "semana", "proxima", "proximo", "mes", "dia", "fecha", "madrugada", "mediodia", "medianoche"])
            || matches(t, " (am|pm) ") || matches(t, "[0-9]")
    }

    public static func mentionsPriority(_ text: String) -> Bool {
        has(spaced(text), ["urgente", "importante", "prioridad", "prioritaria", "prioritario", "alta", "alto", "media", "baja", "critica"])
    }

    public static func mentionsNotes(_ text: String) -> Bool {
        has(spaced(text), ["nota", "notas", "detalle", "detalles", "descripcion", "comentario"])
    }

    /// ¿Esta frase necesita saber de tu día (tareas, agenda) para responder? Si no, no se le cuentan tus tareas.
    public static func needsDayContext(_ text: String) -> Bool {
        let t = spaced(text)
        return has(t, ["tarea", "tareas", "pendiente", "pendientes", "agenda", "dia", "hoy", "manana", "semana", "plan", "prioridad",
                       "organizar", "organizo", "organiza", "empezar", "empiezo", "reunion", "reuniones", "evento", "eventos",
                       "calendario", "vencida", "vencidas", "urgente", "productivo", "productividad", "tiempo", "hacer"])
    }
}
