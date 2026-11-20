import Foundation
import JarvisCore

/// JARVIS_SELFTEST=proyectos JARVIS_SIN_ABRIR=1 JARVIS_PROYECTOS_DIR=<carpeta vacía de prueba>
/// Recorre de punta a punta lo de «voy a trabajar en Fingest» por el MISMO `sendMessage` de la ventana:
/// enseñar (con un mensaje como el tuyo) → «sí» → abrir. No abre nada de verdad y no toca tus proyectos: las carpetas y
/// el PDF son de mentira (dentro de tu carpeta personal, y se borran al final) y `proyectos.json` va a la carpeta de prueba.
@MainActor
enum ProyectosTest {
    static func run() async {
        let fm = FileManager.default
        let env = ProcessInfo.processInfo.environment
        guard env["JARVIS_SIN_ABRIR"] != nil, let testDir = env["JARVIS_PROYECTOS_DIR"], !testDir.isEmpty else {
            print("Esta prueba necesita JARVIS_SIN_ABRIR=1 y JARVIS_PROYECTOS_DIR=<carpeta vacía de prueba>: así no abre nada ni toca tus proyectos.")
            return
        }
        try? fm.createDirectory(atPath: testDir, withIntermediateDirectories: true)
        setenv("JARVIS_LOGS_DIR", testDir + "/logs", 1)
        try? fm.removeItem(atPath: testDir + "/proyectos.json")

        // Un «Fingest» de mentira, con la misma forma que el tuyo.
        let root = URL(fileURLWithPath: ProjectLauncher.home).appendingPathComponent(".jarvis-prueba-proyectos-\(UUID().uuidString.prefix(8))")
        let proyecto = root.appendingPathComponent("Proyecto")
        let front = proyecto.appendingPathComponent("Fingest-Front/frontend_fingest")
        let back = proyecto.appendingPathComponent("softure_fingest")
        let pdf = proyecto.appendingPathComponent("FORMATO GUIA DEL PROYECTO (información base).pdf")
        defer {
            try? fm.removeItem(at: root)
            try? fm.removeItem(atPath: testDir + "/proyectos.json")
        }
        for dir in [front, back] {
            try? fm.createDirectory(at: dir, withIntermediateDirectories: true)
            try? Data(#"{"scripts":{"dev":"vite"}}"#.utf8).write(to: dir.appendingPathComponent("package.json"))
        }
        try? Data("%PDF-1.4".utf8).write(to: pdf)

        let m = AppModel()
        func decir(_ frase: String) async -> (texto: String, abierto: [String]) {
            RoutineConfig.abiertoEnPruebas = []
            let n = m.chat.count
            m.input = frase
            m.sendMessage(byVoice: false)
            for _ in 0..<50 {
                try? await Task.sleep(nanoseconds: 200_000_000)
                if m.chat.count > n + 1, !m.jarvis.thinking { break }
            }
            return (m.chat.last?.text ?? "", RoutineConfig.abiertoEnPruebas)
        }
        let check = SondaTest.check
        let file = ProjectsFile.file

        print("== Enseñar: un mensaje como el tuyo (carpetas, local, PDF y una ruta con error) ==")
        let enseñanza = """
        Jarvis esto es todo lo que uso para mi proyecto fingest   este archivo es todo sobre el proyecto: \(proyecto.path)/Gestionst
        http://localhost:5173/

        estas son las URL de donde guardo

        mi front: \(front.path)
        mi back: \(back.path)


        este archivo es todo sobre el proyecto: \(pdf.path)
        """
        var r = await decir(enseñanza)
        print("   Jarvis: \(r.texto)")
        check(r.texto.contains("¿Guardo el proyecto «Fingest»"), "entiende el nombre «Fingest» (en mayúscula, aunque lo escribiste en minúscula)")
        check(r.texto.contains("3 terminales (front, front servidor, back servidor)"), "arma 3 terminales: Claude en el front y un servidor por carpeta")
        check(r.texto.contains("1 archivo") && r.texto.contains("localhost:5173"), "entiende el PDF y la dirección local")
        check(r.texto.contains("No encontré") && r.texto.contains("Gestionst"), "avisa de la ruta que no existe («…/Gestionst»)")
        check(m.pendingProject != nil && !fm.fileExists(atPath: file.path), "pregunta y NO guarda nada hasta el «sí»")
        check(r.abierto.isEmpty, "no abre nada mientras enseñas (abre \(r.abierto))")

        print("\n== Decir «sí» ==")
        r = await decir("sí")
        print("   Jarvis: \(r.texto)")
        let book = ProjectsFile.load()
        let p = book?.proyectos.first
        check(r.texto.contains("Guardado") && book?.proyectos.count == 1, "lo guarda")
        check(p?.terminales.count == 3 && p?.archivos == [pdf.path] && p?.local == "http://localhost:5173/", "guardó 3 terminales, el PDF y el local")
        check(p?.terminales.first?.comandos == ["claude"] && p?.terminales.dropFirst().first?.comandos == ["npm run dev"], "Claude Code en el front y «npm run dev» en los servidores")
        let perms = (try? fm.attributesOfItem(atPath: file.path))?[.posixPermissions] as? Int
        check(perms == 0o600, "proyectos.json queda con permiso 600 (\(perms.map { String($0, radix: 8) } ?? "?"))")

        print("\n== «Voy a trabajar en Fingest» (también como lo escribe el dictado) ==")
        for frase in ["voy a trabajar en Fingest", "vamos a trabajar en fin gest"] {
            r = await decir(frase)
            print("   «\(frase)» → \(r.texto)")
            let esperado: Set<String> = ["terminal:front", "terminal:front servidor", "terminal:back servidor", "archivo:\(pdf.path)", "local:http://localhost:5173/"]
            check(Set(r.abierto) == esperado, "abre las 3 terminales, el PDF y localhost (abrió \(r.abierto.count): \(r.abierto.map { $0.prefix(26) }))")
            check(r.texto.contains("Enseguida") && r.texto.contains("3 terminales") && r.texto.contains("1 archivo"), "lo cuenta: «\(r.texto.prefix(80))…»")
        }

        print("\n== Después de abrir: pregunta una a la vez la playlist, la agenda y las tareas de hoy ==")
        r = await decir("voy a trabajar en Fingest")
        check(r.texto.hasSuffix(ProjectTalk.askPlaylist) && m.followUps.first == .playlist, "ofrece la playlist al final: «…\(r.texto.suffix(34))»")
        r = await decir("sí")
        check(r.abierto == ["playlist"] && r.texto.contains("Reproduciendo") && r.texto.hasSuffix(FollowUp.agenda.question) && m.followUps.first == .agenda, "«sí» → pone la playlist y pregunta por la agenda: «\(r.texto)»")
        r = await decir("sí")
        check(r.texto.hasSuffix(FollowUp.tasks.question), "«sí» → dice la agenda y pregunta por las tareas: «\(r.texto.suffix(60))»")
        r = await decir("no")
        check(r.texto.contains("A la orden") && m.followUps.isEmpty, "«no» a las tareas → «\(r.texto)»")
        _ = await decir("voy a trabajar en Fingest")
        r = await decir("no")
        check(r.abierto.isEmpty && r.texto.hasSuffix(FollowUp.agenda.question) && m.followUps.first == .agenda, "«no» a la playlist: no la pone y pregunta por la agenda")
        _ = await decir("no")
        _ = await decir("no")
        r = await decir("qué hora es")
        check(m.followUps.isEmpty, "otra pregunta cualquiera no deja nada pendiente")

        print("\n== Repetir lo mismo no duplica ==")
        r = await decir("tengo un proyecto que se llama Fingest, mi front: \(front.path)")
        check(r.texto.contains("Ya tengo todo eso") && m.pendingProject == nil, "«\(r.texto)»")

        print("\n== Decir «no» no guarda ==")
        r = await decir("tengo un proyecto que se llama Zaza, estos son los links: https://github.com/diego/zaza")
        check(r.texto.contains("¿Guardo el proyecto «Zaza»"), "pregunta por Zaza")
        r = await decir("no")
        check(r.texto.contains("No lo guardo") && ProjectsFile.load()?.proyectos.count == 1, "«no» → «\(r.texto)» y siguen 1 solo proyecto")

        print("\n== «no, llámalo Zeta»: corrige el nombre y vuelve a preguntar (no es un «no») ==")
        r = await decir("tengo un proyecto que se llama Zaza, estos son los links: https://github.com/diego/zaza")
        r = await decir("no, llámalo \"Zeta\"")
        check(r.texto.contains("¿Guardo el proyecto «Zeta»") && m.pendingProject?.name == "Zeta", "pregunta de nuevo con el nombre nuevo: «\(r.texto.prefix(60))…»")
        r = await decir("no")
        check(ProjectsFile.load()?.proyectos.count == 1, "y con «no» no se guarda nada")

        print("\n== Un nombre que no conoce ==")
        r = await decir("voy a trabajar en Quimera")
        check(r.texto.contains("No conozco «Quimera»") && r.abierto.isEmpty, "ofrece aprenderlo: «\(r.texto.prefix(60))…»")

        print("\n== «Corre / despliega el proyecto»: Warp y el comando que cada carpeta necesita (sin Claude) ==")
        for frase in ["corre el proyecto", "despliega Fingest", "levanta el servidor"] {
            r = await decir(frase)
            print("   «\(frase)» → \(r.texto)")
            let esperado: Set<String> = ["terminal:front servidor", "terminal:back servidor", "local:http://localhost:5173/"]
            check(Set(r.abierto) == esperado, "«\(frase)» abre Warp con los 2 servidores y la página local, y NADA más: \(r.abierto)")
            check(r.texto.contains("front servidor con npm run dev") && r.texto.contains("back servidor con npm run dev"), "cuenta qué comando puso en cada una")
            check(!r.abierto.contains { $0.hasPrefix("claude:") || $0.hasPrefix("archivo:") }, "no le encarga nada a Claude ni abre el PDF")
        }
        // El comando se detecta hoy, mirando cada carpeta: el front usa pnpm y el back solo tiene «start».
        try? Data("".utf8).write(to: front.appendingPathComponent("pnpm-lock.yaml"))
        try? Data(#"{"scripts":{"start":"node index.js"}}"#.utf8).write(to: back.appendingPathComponent("package.json"))
        r = await decir("corre fingest")
        print("   (front con pnpm, back con start) → \(r.texto)")
        check(r.texto.contains("front servidor con pnpm dev") && r.texto.contains("back servidor con npm start"), "detecta pnpm dev y npm start según la carpeta")
        try? Data(#"{"scripts":{"dev":"vite"}}"#.utf8).write(to: back.appendingPathComponent("package.json"))
        try? fm.removeItem(at: front.appendingPathComponent("pnpm-lock.yaml"))
        r = await decir("corre las pruebas del proyecto")
        check(r.abierto.isEmpty, "«corre las pruebas…» NO levanta servidores")

        print("\n== Una dirección local pegada sola: se pregunta, se guarda y después se abre ==")
        r = await decir("http://localhost:5173/login")
        print("   Jarvis: \(r.texto)")
        check(r.texto.contains("Ya conozco «Fingest»") && r.texto.contains("¿Le agrego la dirección localhost:5173/login?"), "entiende que es la página local del último proyecto y pregunta antes de guardar")
        r = await decir("sí")
        check(ProjectsFile.load()?.proyectos.first?.local == "http://localhost:5173/login", "con el «sí» la guarda")
        r = await decir("corre el proyecto")
        check(r.abierto.contains("local:http://localhost:5173/login"), "y «corre el proyecto» abre ESA página: \(r.abierto)")

        print("\n== Sin página local guardada: la deduce por el servidor (Vite → 5173) y lo dice ==")
        if var sinLocal = ProjectsFile.load() {
            sinLocal.proyectos[0].local = nil
            _ = ProjectsFile.save(sinLocal)
        }
        r = await decir("empecemos fingest, levantalo y abre el localhost")
        print("   Jarvis: \(r.texto)")
        check(r.abierto.contains("local:http://localhost:5173/"), "abre la página que dedujo (5173): \(r.abierto)")
        check(r.texto.contains("probé con") && r.texto.contains("localhost:5173"), "avisa que la dedujo y que no la tenía guardada")
        check(r.abierto.contains("terminal:front servidor") && r.abierto.contains("terminal:back servidor"), "«empecemos… levántalo» abre todo (incluye los servidores)")

        print("\n== «no abriste esto ?» es una queja, no un «no» a la playlist ==")
        _ = await decir("voy a trabajar en Fingest")
        r = await decir("no abriste esto ?")
        print("   Jarvis: \(r.texto)")
        check(!r.texto.contains("novedades de IA") && r.texto.contains("Abro «Fingest»"), "hace lo pedido en vez de seguir con las novedades")
        r = await decir("por que no abres eso cuando te lo pido?")
        check(r.texto.contains("Abro «Fingest»"), "una queja sin nombre usa el último proyecto: «\(r.texto.prefix(60))…»")
        _ = await decir("no")

        if env["JARVIS_CLAUDE_REAL"] == nil {
            print("\n== Jarvis le encarga cosas a Claude Code (simulado: no corre Claude de verdad) ==")
            r = await decir("dile a claude que haga un testeo del modulo cdt por que parece que no esta calculando bien en segundo plano")
            print("   Jarvis: \(r.texto)")
            let aClaude = r.abierto.filter { $0.hasPrefix("claude:") }
            check(aClaude.count == 1 && aClaude[0].hasPrefix("claude:Fingest:") && aClaude[0].contains("testeo del modulo cdt"),
                  "le pasa el encargo a Claude en Fingest (el último proyecto): \(aClaude.map { $0.prefix(60) })")
            check(r.abierto.contains { $0.hasPrefix("terminal-comando:tail -n 300 -F ") && $0.hasSuffix("claude-fingest.log") },
                  "y abre una pestaña de Warp que muestra la conversación en vivo (tail -F del registro): \(r.abierto.map { $0.suffix(36) })")
            check(r.abierto.filter { $0.hasPrefix("terminal-comando:") }.count == 1, "una sola pestaña, no una por cada paso")
            check(m.chat.contains { $0.text.contains("Claude terminó en «Fingest»") }, "cuando Claude termina, Jarvis lo cuenta en el chat")
            check(ClaudeRunner.shared.awaitingReply == "Fingest", "queda esperando lo que le quieras decir a Claude")
            r = await decir("qué hora es")
            check(r.abierto.isEmpty, "una pregunta que Jarvis sabe («qué hora es») NO se le manda a Claude")
            r = await decir("sí, haz eso")
            check(r.abierto.count == 1 && r.abierto[0].contains("Diego responde: Sí, adelante"), "«sí» → se lo dice a Claude: \(r.abierto.map { $0.prefix(70) })")
            r = await decir("arregla la tasa del calculo y vuelve a probar")
            check(r.abierto.count == 1 && r.abierto[0].contains("arregla la tasa"), "lo que le dices después también se lo pasa a Claude")
            r = await decir("no")
            check(r.abierto.isEmpty && r.texto.contains("No le digo nada a Claude") && ClaudeRunner.shared.awaitingReply == nil, "«no» → no le dice nada y deja de esperar")
            r = await decir("cómo va claude")
            check(r.texto.contains("no está trabajando"), "«cómo va Claude» → «\(r.texto)»")
            r = await decir("cancela a claude")
            check(r.texto.contains("no está trabajando"), "«cancela a Claude» sin nada en marcha → «\(r.texto)»")
            r = await decir("anota decirle a claude que revise el modulo")
            check(r.abierto.isEmpty, "«anota…» sigue siendo una tarea, no un encargo a Claude")

            print("\n== Contención (WP0.1b): árbol sucio y «sí, autorizo» ==")
            func git(_ dir: URL, _ args: [String]) {
                let p = Process()
                p.executableURL = URL(fileURLWithPath: "/usr/bin/git")
                p.arguments = ["-C", dir.path, "-c", "user.name=prueba", "-c", "user.email=prueba@example.com"] + args
                p.standardOutput = FileHandle.nullDevice
                p.standardError = FileHandle.nullDevice
                try? p.run()
                p.waitUntilExit()
            }
            git(front, ["init", "-q"]); git(front, ["add", "."]); git(front, ["commit", "-q", "-m", "base"])
            let sucio = front.appendingPathComponent("sin-guardar.txt")
            try? Data("cambio".utf8).write(to: sucio)
            r = await decir("dile a claude que haga un testeo del modulo cdt en segundo plano")
            print("   Jarvis: \(r.texto)")
            check(r.abierto.isEmpty && r.texto.contains("cambios sin guardar") && r.texto.contains("frontend_fingest") && r.texto.contains("¿Lo autoriza"),
                  "con un archivo sin guardar PREGUNTA (no lo rechaza): «¿lo autoriza igual?» y dice cuál carpeta")
            check(!r.texto.contains(ProjectLauncher.home), "la pregunta no muestra la ruta completa")
            r = await decir("no")
            check(r.abierto.isEmpty && r.texto.contains("No lo hago"), "«no» → no se lo encarga a Claude")
            r = await decir("dile a claude que haga un testeo del modulo cdt en segundo plano")
            r = await decir("sí")
            check(r.abierto.count == 1 && r.abierto[0].hasPrefix("claude:Fingest:"), "con tu «sí» SÍ se lo encarga y sigue solo, sin más preguntas: \(r.abierto.map { $0.prefix(40) })")
            check(m.chat.contains { $0.silent && $0.text.contains("Claude terminó de trabajar en «Fingest»") && $0.text.contains("• Claude lee package.json") },
                  "en el chat queda lo que se le dijo a Claude y sus pasos en vivo (mensaje que no se lee en voz alta)")
            let registro = (try? String(contentsOf: ClaudeLog.file(for: "Fingest"), encoding: .utf8)) ?? ""
            check(registro.contains("JARVIS → CLAUDE (Fingest)") && registro.contains("Petición de Diego:") && registro.contains("testeo del modulo cdt") && registro.contains("CLAUDE TERMINÓ"),
                  "el registro guarda el mensaje completo que Jarvis le mandó y el final")
            check(((try? fm.attributesOfItem(atPath: ClaudeLog.file(for: "Fingest").path)[.posixPermissions] as? Int) ?? 0) == 0o600, "el registro es privado (permiso 600)")
            r = await decir("muéstrame lo que hace claude")
            check(r.abierto.contains { $0.hasPrefix("terminal-comando:tail") } && r.texto.contains("Abrí en Warp"), "«muéstrame lo que hace Claude» abre la vista en vivo: «\(r.texto.prefix(50))»")
            try? fm.removeItem(at: sucio)
            ClaudeRunner.shared.awaitingReply = nil

            print("\n== Comandos que a Claude se le niegan: se muestran EXACTOS y con tu sí sigue solo ==")
            setenv("JARVIS_CLAUDE_NIEGA", "npm run dev", 1)
            r = await decir("dile a claude que levante el servidor y pruebe la pagina en segundo plano")
            let preguntaGrant = m.chat.last(where: { $0.text.contains("¿Los autoriza") })?.text ?? ""
            check(preguntaGrant.contains("• npm run dev") && preguntaGrant.contains("¿Los autoriza") && m.pendingAuth != nil, "pregunta por el comando exacto: «\(preguntaGrant.suffix(80))»")
            check(r.abierto.filter { $0.hasPrefix("claude:") }.count == 1, "mientras no autorizas no arranca otra vez")
            r = await decir("sí, autorizo")
            check(r.abierto.contains { $0.contains("autorizados:npm run dev") && $0.contains("Diego autorizó estos comandos exactos") }, "con tu «sí» Claude sigue con ESE comando exacto: \(r.abierto.map { $0.suffix(60) })")
            unsetenv("JARVIS_CLAUDE_NIEGA")
            ClaudeRunner.shared.awaitingReply = "Fingest"
            ClaudeRunner.shared.awaitingSince = Date()
            ClaudeRunner.shared.lastDenied = true
            r = await decir("sí, autorizo")
            print("   Jarvis: \(r.texto)")
            check(r.abierto.isEmpty && r.texto.contains("No tengo nada pendiente"), "«sí, autorizo» sin nada pendiente no le manda nada a Claude")
            ClaudeRunner.shared.lastDenied = false
            ClaudeRunner.shared.awaitingReply = nil
        }

        if env["JARVIS_CLAUDE_REAL"] != nil {
            print("\n== Claude Code DE VERDAD (gasta un poco de tu uso; carpeta de mentira) ==")
            let antes = m.chat.count
            r = await decir("dile a claude que lea package.json y diga en una frase qué scripts tiene. No cambies nada en segundo plano")
            print("   Jarvis: \(r.texto)")
            for _ in 0..<900 where !m.chat.dropFirst(antes).contains(where: { $0.text.contains("Claude terminó") || $0.text.contains("no pudo terminar") || $0.text.contains("no respondió") }) {
                try? await Task.sleep(nanoseconds: 200_000_000)
            }
            let contado = m.chat.dropFirst(antes).first { $0.text.contains("Claude terminó en «Fingest»") || $0.text.contains("Claude no pudo terminar") }
            print("   Chat: \(contado?.text ?? "(nada)")")
            check(contado?.text.contains("Claude terminó en «Fingest»") == true && contado?.text.contains("dev") == true,
                  "Claude corrió de verdad, leyó package.json y Jarvis contó el resultado")
            check(ClaudeRunner.shared.awaitingReply == "Fingest" && ClaudeRunner.shared.savedSession("Fingest") != nil,
                  "quedó esperando tu respuesta y guardó la conversación para retomarla")
        }

        print("\n== «Dile a Cloud Code…» (como lo dicta tu voz): Claude Code se abre en Warp a la vista, con tu encargo ==")
        r = await decir("necesito que le digas a Cloud Code que despliegue el proyecto")
        print("   Jarvis: \(r.texto)")
        check(r.abierto.count == 1 && r.abierto[0] == "terminal-comando:claude -- 'Trabajas en el proyecto «Fingest». despliegue el proyecto'",
              "abre UNA pestaña de Warp con Claude Code y el encargo: \(r.abierto.map { $0.suffix(70) })")
        check(r.texto.contains("Abrí Claude Code en Warp") && r.texto.contains("puede escribirle directamente"), "dice dónde lo abrió y que puede escribirle")
        check(!r.abierto.contains { $0.hasPrefix("claude:") } && !r.abierto.contains { $0.contains("npm run dev") }, "no levanta servidores ni corre Claude escondido")
        r = await decir("dile a claude que revise el login en el backend")
        check(r.abierto.count == 1 && r.abierto[0].contains("revise el login"), "con «en el backend» lo abre en esa carpeta: \(r.abierto.map { $0.prefix(30) })")
        RoutineConfig.abiertoEnPruebas = []
        m.input = "dile a claude que revise el login en los dos"; m.sendMessage(byVoice: false)
        try? await Task.sleep(nanoseconds: 2_500_000_000)
        check(RoutineConfig.abiertoEnPruebas.filter { $0.hasPrefix("terminal-comando:claude") }.count == 2, "con «los dos» abre Claude en las dos carpetas: \(RoutineConfig.abiertoEnPruebas.count)")

        print("\n== Abrir apps y páginas: directo, sin preguntar. Comandos: se muestra y esperas tu sí ==")
        r = await decir("abre calculadora")
        print("   Jarvis: \(r.texto)")
        check(r.abierto.count == 1 && r.abierto[0].hasPrefix("app:") && r.texto.contains("Abrí") && m.pendingAuth == nil, "abre la app al instante, sin preguntar: \(r.abierto)")
        r = await decir("abre gmail")
        check(r.abierto == ["https://mail.google.com"] && r.texto.contains("Gmail") && m.pendingAuth == nil, "«abre gmail» abre la página en el navegador, sin preguntar: \(r.abierto)")
        r = await decir("necesito que en Brave browser abra un link que se llame Gmail.com")
        check(r.abierto == ["https://gmail.com"] && m.pendingAuth == nil, "la frase real de Diego abre gmail.com: \(r.abierto)")

        print("\n== Eventos del Calendario: tarjeta, y solo con tu clic se crea (aquí simulado: no toca tu Calendario) ==")
        r = await decir("necesito que crees un evento en mi calendario para mañana de nueve a 10 de la mañana que se llame aeropuerto")
        let tarjetaEvento = m.chat.last?.proposal
        check(tarjetaEvento?.kind == .event && tarjetaEvento?.title == "Aeropuerto" && r.abierto.isEmpty,
              "«crees un evento…» → tarjeta «\(tarjetaEvento?.lines.joined(separator: " | ") ?? "ninguna")», y NO se creó nada todavía: \(r.abierto)")
        if let msg = m.chat.last { m.confirm(msg) }
        try? await Task.sleep(nanoseconds: 600_000_000)
        check(RoutineConfig.abiertoEnPruebas == ["evento:Aeropuerto"], "al confirmar se crea el evento: \(RoutineConfig.abiertoEnPruebas)")
        if case .done? = m.chat.last?.proposal?.status { check(true, "la tarjeta queda en «hecho»") } else { check(false, "la tarjeta quedó en estado hecho") }
        r = await decir("necesito que programemos unas cosas para el calendario de mañana")
        check(r.texto.contains("¿A qué hora") && m.chat.last?.proposal == nil, "sin hora: pregunta en vez de inventar: «\(r.texto)»")
        r = await decir("qué tengo para hoy")
        try? await Task.sleep(nanoseconds: 2_500_000_000)
        let resumen = m.chat.last?.text ?? ""
        check(!resumen.contains("Buenas") && !resumen.contains("Preparando"), "«qué tengo para hoy» responde directo, sin volver a saludar: «\(resumen.prefix(60))»")

        print("\n== Quitar el gym SOLO de mañana: tarjeta, y solo con tu clic (simulado) ==")
        r = await decir("mañana no voy al gym")
        try? await Task.sleep(nanoseconds: 1_500_000_000)
        if let card = m.chat.last?.proposal, card.kind == .removeEvent {
            check(RoutineConfig.abiertoEnPruebas.isEmpty && card.lines.last == "Los demás días no se tocan.", "tarjeta «\(card.lines.joined(separator: " | "))» y todavía NO se quitó nada")
            if let msg = m.chat.last { m.confirm(msg) }
            try? await Task.sleep(nanoseconds: 600_000_000)
            check(RoutineConfig.abiertoEnPruebas.count == 1 && RoutineConfig.abiertoEnPruebas[0].hasPrefix("quitar:"), "al confirmar se quita ese evento (simulado): \(RoutineConfig.abiertoEnPruebas)")
        } else {
            let t = m.chat.last?.text ?? ""
            check(t.contains("No veo nada") || t.contains("No encuentro") || t.contains("¿Cuál"), "sin un gym mañana en tu calendario: lo dice sin inventar: «\(t.prefix(80))»")
        }
        r = await decir("borra la tarea de mañana")
        check(m.chat.last?.proposal == nil && r.texto.contains("No puedo borrar tareas"), "borrar TAREAS sigue sin poder: «\(r.texto.prefix(50))»")
        r = await decir("abre zzqqxx")
        check(r.texto.contains("No encontré una app"), "si no existe lo dice: «\(r.texto)»")
        r = await decir("ejecuta el comando echo hola en Fingest")
        print("   Jarvis: \(r.texto)")
        check(r.texto.contains("echo hola") && r.texto.contains("¿Lo autoriza") && r.abierto.isEmpty, "muestra el comando exacto y no lo corre todavía")
        r = await decir("no")
        check(r.texto.contains("No lo hago") && r.abierto.isEmpty && m.pendingAuth == nil, "«no» → no corre nada")
        r = await decir("ejecuta el comando echo hola en Fingest")
        r = await decir("hazlo")
        check(r.abierto == ["comando:echo hola"], "«hazlo» → lo corre (simulado): \(r.abierto)")
        r = await decir("ejecuta el comando sudo ls")
        check(r.texto.contains("No ejecuto ese comando") && m.pendingAuth == nil, "lo peligroso no se pide ni con permiso: «\(r.texto.prefix(60))»")
        r = await decir("ejecuta el comando ls en warp")
        r = await decir("qué hora es")
        check(m.pendingAuth == nil && r.abierto.isEmpty, "si dices otra cosa, la pregunta se olvida y se atiende lo nuevo")
        let real = await CommandRunner.run("echo hola; echo error >&2; exit 3", folder: ProjectLauncher.home)
        check(real.status == 3 && real.output.contains("hola") && real.output.contains("error") && !real.timedOut, "comando REAL: devuelve código 3 y la salida (\(real.output.replacingOccurrences(of: "\n", with: " ")))")
        let lento = await CommandRunner.run("sleep 5", folder: ProjectLauncher.home, timeout: 1)
        check(lento.timedOut, "comando REAL que tarda demasiado: se corta y lo dice")
        r = await decir("guarda esto como Directo\n\(front.path)")
        check(r.texto.contains("Guardado") && m.pendingProject == nil, "«guarda esto como…» guarda SIN preguntar: «\(r.texto.prefix(50))»")
        libroDirecto: do {
            var b = ProjectsFile.load() ?? ProjectBook()
            b.proyectos.removeAll { $0.nombre == "Directo" }
            _ = ProjectsFile.save(b)
        }

        print("\n== Protocolo de inicio de verdad: GitHub de mentira (repositorio local), sincronizar, detenerse, servidores, informe ==")
        func g(_ dir: String, _ args: [String]) {
            let p = Process()
            p.executableURL = URL(fileURLWithPath: "/usr/bin/git")
            p.arguments = ["-C", dir, "-c", "user.name=prueba", "-c", "user.email=prueba@example.com", "-c", "init.defaultBranch=dev"] + args
            p.standardOutput = FileHandle.nullDevice
            p.standardError = FileHandle.nullDevice
            try? p.run()
            p.waitUntilExit()
        }
        let gh = root.appendingPathComponent("gh")                   // el «GitHub»: un repositorio vacío compartido
        let backA = root.appendingPathComponent("back-a"), backB = root.appendingPathComponent("back-b")
        let frontA = root.appendingPathComponent("front-a"), frontB = root.appendingPathComponent("front-b")
        try? fm.createDirectory(at: gh, withIntermediateDirectories: true)
        g(gh.path, ["init", "-q", "--bare"])
        // «a» es la carpeta de Diego; «b» es otra persona que sube cambios.
        for (a, b, name) in [(backA, backB, "back"), (frontA, frontB, "front")] {
            let remote = root.appendingPathComponent("gh-\(name)")
            try? fm.createDirectory(at: remote, withIntermediateDirectories: true)
            g(remote.path, ["init", "-q", "--bare"])
            g(root.path, ["clone", "-q", remote.path, b.path])
            try? Data(#"{"scripts":{"dev":"vite"}}"#.utf8).write(to: b.appendingPathComponent("package.json"))
            g(b.path, ["add", "."]); g(b.path, ["commit", "-q", "-m", "base"]); g(b.path, ["push", "-q", "origin", "dev"])
            g(root.path, ["clone", "-q", remote.path, a.path])
        }
        func subir(_ b: URL, _ archivo: String) {              // otra persona sube un cambio a GitHub
            try? Data(archivo.utf8).write(to: b.appendingPathComponent(archivo))
            g(b.path, ["add", "."]); g(b.path, ["commit", "-q", "-m", archivo]); g(b.path, ["push", "-q", "origin", "dev"])
        }
        let reportA = GitSync.inspect(folder: backA.path, label: "Backend (back-a)")
        check(ProjectProtocol.decide(reportA) == .upToDate && reportA.branch == "dev", "git real: repositorio al día → rama dev, sin nada que descargar")
        subir(backB, "nuevo1.txt"); subir(backB, "nuevo2.txt")
        var rep = GitSync.inspect(folder: backA.path, label: "Backend (back-a)")
        check(rep.behind == 2 && ProjectProtocol.decide(rep) == .pull, "git real: ve que GitHub tiene 2 cambios nuevos (behind \(rep.behind))")
        rep = GitSync.fastForward(rep)
        check(rep.pulled == 2 && fm.fileExists(atPath: backA.appendingPathComponent("nuevo2.txt").path), "git real: los descarga con avance rápido y el archivo nuevo aparece")
        subir(backB, "nuevo3.txt")
        try? Data("mi trabajo".utf8).write(to: backA.appendingPathComponent("mio.txt"))               // cambio local sin guardar
        rep = GitSync.inspect(folder: backA.path, label: "Backend (back-a)")
        check(rep.dirty && rep.behind == 1 && { if case .blocked = ProjectProtocol.decide(rep) { return true } else { return false } }(),
              "git real: con cambios locales y novedades en GitHub se DETIENE (no descarga)")
        check(!fm.fileExists(atPath: backA.appendingPathComponent("nuevo3.txt").path) && fm.fileExists(atPath: backA.appendingPathComponent("mio.txt").path),
              "git real: no tocó nada: tu archivo sigue y el nuevo no llegó")
        let noRepo = GitSync.inspect(folder: pdf.deletingLastPathComponent().path, label: "X")
        check(!noRepo.isRepo, "git real: una carpeta que no es repositorio se dice, no se inventa")

        // El protocolo completo por el chat: proyecto con protocolo guardado, dos carpetas con repositorio.
        var libro = ProjectBook()
        let draft = ProjectDraft(name: "Proto", terminales: [
            Terminal(nombre: "back-a", carpeta: backA.path, comandos: ["claude"]),
            Terminal(nombre: "front", carpeta: frontA.path, comandos: ["claude"]),
            Terminal(nombre: "front servidor", carpeta: frontA.path, comandos: ["npm run dev"])],
            archivos: [pdf.path], local: "http://localhost:5199/", protocolo: true)
        _ = libro.learn(draft)
        check(ProjectsFile.save(libro) && ProjectsFile.load()?.proyectos.first?.protocolo == true, "el proyecto con protocolo se guarda y se vuelve a leer")
        subir(frontB, "front-nuevo.txt")
        try? fm.removeItem(at: backA.appendingPathComponent("mio.txt"))
        g(backA.path, ["merge", "--ff-only", "origin/dev"])
        RoutineConfig.abiertoEnPruebas = []
        m.input = "vamos a empezar con Proto"; m.sendMessage(byVoice: false)
        for _ in 0..<100 where !(m.chat.last?.text.contains("Así quedó") == true) { try? await Task.sleep(nanoseconds: 200_000_000) }
        let informe = m.chat.last?.text ?? ""
        print(informe.split(separator: "\n").map { "   | \($0)" }.joined(separator: "\n"))
        let abierto = RoutineConfig.abiertoEnPruebas
        check(informe.contains("Así quedó «Proto»") && informe.contains("rama dev"), "informe final con rama de cada repositorio")
        check(informe.contains("Frontend (front-a): rama dev, descargué 1 cambio nuevo"), "descargó el cambio nuevo del frontend y lo cuenta")
        check(informe.contains("Backend (back-a): rama dev, al día"), "el backend ya estaba al día")
        check(informe.contains("no pude comprobar") || informe.contains("responde"), "dice el estado del servidor sin fingir (simulado: no se comprueba el puerto)")
        let iClaude = abierto.firstIndex(of: "terminal:back-a") ?? 99, iServ = abierto.firstIndex(of: "terminal:front servidor") ?? -1
        check(iClaude < iServ && abierto.contains("terminal:front"), "orden: primero las terminales con Claude, después el servidor (\(abierto))")
        check(frontA.path.isEmpty == false && fm.fileExists(atPath: frontA.appendingPathComponent("front-nuevo.txt").path), "el frontend recibió el archivo nuevo de GitHub")
        // Detenerse: cambios locales + novedades.
        m.protocolRunning = false
        subir(frontB, "front-nuevo2.txt")
        try? Data("trabajo mio".utf8).write(to: frontA.appendingPathComponent("local.txt"))
        RoutineConfig.abiertoEnPruebas = []
        ProjectLauncher.resetOpenedForTests()
        m.input = "vamos a empezar con Proto"; m.sendMessage(byVoice: false)
        for _ in 0..<100 where m.pendingProtocol == nil { try? await Task.sleep(nanoseconds: 200_000_000) }
        let parada = m.chat.last?.text ?? ""
        check(m.pendingProtocol != nil && parada.contains("Me detengo") && parada.contains("Frontend (front-a)"), "con cambios locales + novedades el protocolo SE DETIENE y pregunta")
        check(!RoutineConfig.abiertoEnPruebas.contains("terminal:front servidor"), "no levantó servidores mientras esperaba tu permiso")
        check(!fm.fileExists(atPath: frontA.appendingPathComponent("front-nuevo2.txt").path), "y no descargó nada que pudiera pisar tu trabajo")
        r = await decir("no")
        check(r.texto.contains("No levanto los servidores") && m.pendingProtocol == nil, "«no» → no levanta nada: «\(r.texto.prefix(50))»")

        print("\n== «Dile a Claude que haga git pull» / «Get Pool»: lo hace Jarvis con git, sin pausas (git real) ==")
        subir(backB, "para-el-pull.txt")
        RoutineConfig.abiertoEnPruebas = []
        let antesChat = m.chat.count
        m.input = "necesito que le digas a claude que haga Get Pool tanto en front como en backend en Proto"; m.sendMessage(byVoice: false)
        for _ in 0..<100 where !m.chat.dropFirst(antesChat).contains(where: { $0.text.contains("git pull de «Proto»") }) { try? await Task.sleep(nanoseconds: 200_000_000) }
        let pull = m.chat.dropFirst(antesChat).first { $0.text.contains("git pull de «Proto»") }?.text ?? ""
        print(pull.split(separator: "\n").map { "   | \($0)" }.joined(separator: "\n"))
        check(!pull.isEmpty && RoutineConfig.abiertoEnPruebas.allSatisfy { !$0.hasPrefix("claude:") }, "no se lo pasa a Claude: lo hace Jarvis directo")
        check(pull.contains("Frontend (front-a)") && pull.contains("Backend (back-a)"), "el pull cubre front y backend")
        check(pull.contains("Backend (back-a): rama dev, descargué 1 cambio") && fm.fileExists(atPath: backA.appendingPathComponent("para-el-pull.txt").path), "descargó lo nuevo del backend (git real)")
        check(pull.contains("Frontend (front-a): rama dev, descargué 1 cambio") && fm.fileExists(atPath: frontA.appendingPathComponent("front-nuevo2.txt").path)
              && fm.fileExists(atPath: frontA.appendingPathComponent("local.txt").path),
              "en el frontend con cambios locales también descargó, y TU archivo local sigue ahí")
        m.pendingAuth = nil

        print("\n\(SondaTest.bad == 0 ? "TODO BIEN" : "HAY \(SondaTest.bad) FALLOS")")
    }
}
