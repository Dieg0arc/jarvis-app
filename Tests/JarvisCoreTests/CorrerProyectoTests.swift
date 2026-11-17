import Testing
import Foundation
@testable import JarvisCore

@Suite("Correr el proyecto: Warp y el comando de cada carpeta")
struct CorrerProyectoTests {
    private let libro = ProjectBook(proyectos: [Proyecto(nombre: "Fingest", alias: ["fin gest"])])

    private func ruta(_ frase: String) -> Router.Route { Router.decide(frase, projects: libro) }
    private func esCorrer(_ frase: String) -> Bool { if case .runProject = ruta(frase) { return true } else { return false } }

    @Test("«corre», «despliega», «levanta»… el proyecto o el servidor lo levantan (sin Claude)")
    func frasesQueSi() {
        for f in ["corre el proyecto", "despliega el proyecto", "despliega fingest", "corre fingest", "levanta el servidor",
                  "levanta el proyecto de fingest", "arranca el back", "inicia el servidor", "enciende el front", "ejecuta el servidor",
                  "puedes correr el proyecto", "necesito que despliegues el proyecto", "despliega mi app", "pon a correr el servidor"] {
            #expect(esCorrer(f), "«\(f)» → \(ruta(f))")
        }
    }

    @Test("el nombre del proyecto llega en la ruta; sin nombre va vacío (se usa el último)")
    func nombre() {
        if case .runProject(let p) = ruta("despliega fin gest") { #expect(p?.nombre == "Fingest") } else { Issue.record("no es runProject") }
        if case .runProject(let p) = ruta("corre el proyecto") { #expect(p == nil) } else { Issue.record("no es runProject") }
    }

    @Test("lo que NO es correr el proyecto sigue su camino")
    func frasesQueNo() {
        #expect(!esCorrer("corre las pruebas del proyecto"))
        #expect(!esCorrer("corre el testeo de fingest"))
        #expect(!esCorrer("voy a trabajar en Fingest"))
        #expect(!esCorrer("ejecuta el proyecto Fingest"), "«ejecuta el proyecto» sigue abriendo todo")
        #expect(!esCorrer("ejecuta universidad"))
        #expect(!esCorrer("¿qué es desplegar un proyecto?"))
        #expect(!esCorrer("anota correr el proyecto mañana"), "una tarea sigue siendo una tarea")
        if case .tellClaude = ruta("dile a claude que corra el proyecto y avísame") {} else { Issue.record("con «dile a Claude» debe seguir siendo un encargo a Claude") }
    }

    @Test("el comando se elige por los scripts y el gestor; nada fuera de la lista cerrada")
    func comando() {
        #expect(ProjectTalk.serverCommand(scripts: ["dev", "build"], lockfiles: []) == "npm run dev")
        #expect(ProjectTalk.serverCommand(scripts: ["dev"], lockfiles: ["pnpm-lock.yaml"]) == "pnpm dev")
        #expect(ProjectTalk.serverCommand(scripts: ["dev"], lockfiles: ["yarn.lock"]) == "yarn dev")
        #expect(ProjectTalk.serverCommand(scripts: ["dev"], lockfiles: ["bun.lockb"]) == "bun dev")
        #expect(ProjectTalk.serverCommand(scripts: ["start", "test"], lockfiles: []) == "npm start")
        #expect(ProjectTalk.serverCommand(scripts: ["dev", "start"], lockfiles: []) == "npm run dev", "dev manda sobre start")
        #expect(ProjectTalk.serverCommand(scripts: ["build", "test"], lockfiles: []) == nil)
        for s in [Set(["dev"]), Set(["start"])] {
            for l in [Set<String>(), ["pnpm-lock.yaml"], ["yarn.lock"], ["bun.lock"]] {
                if let c = ProjectTalk.serverCommand(scripts: s, lockfiles: l) { #expect(ProjectBook.allowedCommands.contains(c)) }
            }
        }
    }

    @Test("lo que Jarvis cuenta: qué levantó, o por qué no pudo")
    func textos() {
        let p = Proyecto(nombre: "Fingest")
        let t = ProjectTalk.running(p, started: [("front servidor", "npm run dev"), ("back servidor", "npm start")], waitingLocal: "http://localhost:5173/")
        #expect(t.contains("front servidor con npm run dev") && t.contains("back servidor con npm start") && t.contains("localhost:5173"))
        #expect(ProjectTalk.running(p, started: [], waitingLocal: nil).contains("No encontré cómo correr"))
        #expect(ProjectTalk.noProjectToRun(known: []).contains("Enséñeme"))
        #expect(ProjectTalk.noProjectToRun(known: ["Fingest", "Zaza"]).contains("Fingest, Zaza"))
    }

    private func abre(_ frase: String) -> Bool { if case .openProject(let p) = ruta(frase) { return p.nombre == "Fingest" } else { return false } }

    @Test("«trabajemos Fingest» (sin «en») y sus variantes abren el proyecto")
    func trabajemos() {
        for f in ["trabajemos fingest", "trabajemos en fingest", "a trabajar fingest", "sigamos con fingest", "continuemos con fin gest",
                  "retomemos fingest", "avancemos en fingest", "vamos a trabajar fingest"] {
            #expect(abre(f), "«\(f)» → \(ruta(f))")
        }
    }

    @Test("la queja de la captura se resuelve haciendo lo pedido, no con una excusa del modelo")
    func queja() {
        #expect(abre("entonces por que cuando te digo que trabajemos fingest no abres eso"))
        #expect(abre("¿por qué no abres fingest cuando te lo pido?"))
        #expect(esCorrer("por que no corres fingest"))
        #expect(!abre("¿cuánto he trabajado en fingest?"), "una pregunta de curiosidad no abre nada")
        #expect(!esCorrer("¿qué es desplegar fingest?"))
    }

    @Test("el modelo ya no manda al usuario a «decirle a Claude» que abra o corra algo")
    func modeloNoMandaAClaude() {
        let s = ChatPrompt.system(useTasks: false, tasks: [], events: [], calendarGranted: false)
        #expect(s.contains("NUNCA le sugieras decirle a Claude que abra, corra o despliegue"))
        #expect(s.contains("voy a trabajar en") && s.contains("corre <proyecto>"))
    }

    private func rutaUltimo(_ frase: String) -> Router.Route { Router.decide(frase, projects: libro, lastProject: "Fingest") }

    @Test("las frases de la segunda captura: «abra», «levantalo y abre el localhost», quejas sin nombre")
    func segundaCaptura() {
        if case .openProject(let p) = rutaUltimo("necesito que abra el proyecto fingest Localhost/1573") { #expect(p.nombre == "Fingest") } else { Issue.record("«que abra el proyecto fingest» no abre") }
        if case .openProject = rutaUltimo("empecemos fingest, levantalo y abre el localhost") {} else { Issue.record("«empecemos… levantalo» debe abrir todo, no solo correr: \(rutaUltimo("empecemos fingest, levantalo y abre el localhost"))") }
        if case .openProject(let p) = rutaUltimo("por que no abres eso cuando te lo pido?") { #expect(p.nombre == "Fingest") } else { Issue.record("la queja sin nombre debe usar el último proyecto") }
        if case .openProject = rutaUltimo("no abriste esto ?") {} else { Issue.record("«no abriste esto ?» es una queja, no un «no»") }
        if case .runProject = rutaUltimo("despliegalo fingest") {} else { Issue.record("«despliégalo Fingest» debe correr") }
        // sin proyecto conocido no se inventa nada
        if case .openProject = Router.decide("por que no abres eso cuando te lo pido?", projects: libro) { Issue.record("sin último proyecto no hay qué abrir") }
    }

    @Test("una dirección local pegada sola es la página del último proyecto (se pregunta antes de guardar)")
    func localSuelto() {
        if case .teachProject(let d) = rutaUltimo("http://localhost:5173/login") {
            #expect(d.name == "Fingest" && d.local == "http://localhost:5173/login")
        } else { Issue.record("no entendió la dirección local suelta: \(rutaUltimo("http://localhost:5173/login"))") }
        if case .teachProject = Router.decide("http://localhost:5173/login", projects: libro) { Issue.record("sin último proyecto no se adivina a cuál pertenece") }
        #expect(ProjectTalk.localURL(in: "abre localhost:5173/login por favor") == "http://localhost:5173/login")
        #expect(ProjectTalk.localURL(in: "Localhost/1573") == nil, "sin puerto ni http no es una dirección")
        #expect(ProjectTalk.localURL(in: "abre el localhost") == nil)
        #expect(ProjectTalk.localURL(in: "http://localhost:5173/") == "http://localhost:5173/")
    }

    @Test("sin página local guardada se deduce por el servidor, y un puerto escrito manda")
    func adivinarLocal() {
        #expect(ProjectTalk.guessLocal(devScript: "vite") == "http://localhost:5173/")
        #expect(ProjectTalk.guessLocal(devScript: "vite --port 3001") == "http://localhost:3001/")
        #expect(ProjectTalk.guessLocal(devScript: "next dev -p 4000") == "http://localhost:4000/")
        #expect(ProjectTalk.guessLocal(devScript: "next dev") == "http://localhost:3000/")
        #expect(ProjectTalk.guessLocal(devScript: "ng serve") == "http://localhost:4200/")
        #expect(ProjectTalk.guessLocal(devScript: "node server.js") == nil)
        #expect(ProjectBook.isValidLocal(ProjectTalk.guessLocal(devScript: "vite")!))
    }

    @Test("«no abriste esto ?» NO es un «no»; «sí», «no gracias» y «sí, ponla» sí lo son")
    func respuestasCortas() {
        for r in ["sí", "no", "no gracias", "sí, ponla", "claro", "dale", "sí, haz eso", "ahora no", "no, luego"] { #expect(ProjectTalk.isPlainAnswer(r), "«\(r)»") }
        for r in ["no abriste esto ?", "no abriste esto", "por que no abres eso", "no entiendo", "sí abre el localhost", "empecemos fingest", "¿no?"] { #expect(!ProjectTalk.isPlainAnswer(r), "«\(r)»") }
    }
}

@Suite("Enseñar un proyecto: el nombre correcto y qué hace si falta")
struct NombreDelProyectoTests {
    let carpeta: PathInspector = { _ in .folder(hasDevScript: true) }
    let front = "/Users/diego/Projects/fingest-front"

    @Test("«ruta» nunca es el nombre: ni suelta, ni en el renglón de abajo")
    func rutaNoEsNombre() {
        for q in ["Proyecto Fingest\nRuta: \(front)", "este es el proyecto Fingest, ruta: \(front)",
                  "la ruta del proyecto Fingest es \(front)", "Mi proyecto se llama Fingest.\nRuta del front: \(front)"] {
            #expect(ProjectTalk.teach(q, book: ProjectBook(), inspect: carpeta)?.name == "Fingest", "«\(q)»")
        }
        for q in ["Ruta al proyecto: \(front)", "el proyecto se llama ruta al proyecto \(front)"] {
            #expect(ProjectTalk.teach(q, book: ProjectBook(), inspect: carpeta) == nil, "«\(q)» no debe inventar el nombre «Ruta»")
        }
    }

    @Test("si pega rutas hablando del proyecto sin nombre, Jarvis pregunta cómo se llama (no lo manda al modelo)")
    func preguntaElNombre() {
        let q = "Ruta al proyecto: \(front)"
        #expect(ProjectTalk.givesDataWithoutName(q))
        #expect(Router.decide(q, projects: ProjectBook(), inspect: carpeta) == .askProjectName)
        #expect(!ProjectTalk.givesDataWithoutName("abre el proyecto"))
        #expect(!ProjectTalk.givesDataWithoutName("Proyecto Fingest \(front)"))
    }

    @Test("«voy a empezar con Fingest» abre todo lo suyo, con y sin «el proyecto»")
    func empezarCon() {
        let book = ProjectBook(proyectos: [Proyecto(nombre: "Fingest", terminales: [Terminal(nombre: "front", carpeta: front, comandos: ["claude"])])])
        for q in ["voy a empezar con Fingest", "Jarvis voy a empezar con fingest", "empecemos con fingest", "vamos a empezar fingest"] {
            guard case .openProject(let p) = Router.decide(q, projects: book, inspect: carpeta) else {
                Issue.record("«\(q)» debía abrir Fingest, salió \(Router.decide(q, projects: book, inspect: carpeta))"); continue
            }
            #expect(p.nombre == "Fingest")
        }
    }
}

@Suite("Preguntas sobre proyectos y «empieza con…»")
struct PreguntasProyectosTests {
    let vacio = ProjectBook()
    let fingest = ProjectBook(proyectos: [Proyecto(nombre: "Fingest", terminales: [Terminal(nombre: "front", carpeta: "/Users/diego/Projects/f", comandos: ["claude"])])])

    @Test("«qué proyectos tienes» lo contesta el código; vacío dice que no hay ninguno (el modelo se inventaba uno)")
    func lista() {
        for q in ["qué proyectos tienes ahora mismo en tu memoria", "tienes algún proyecto llamado fingest?", "Tienes algún proyecto que se llame Fest", "cuáles proyectos tienes guardados"] {
            guard case .projectsInfo(let t) = Router.decide(q, projects: vacio) else { Issue.record("«\(q)» debía contestar el código, salió \(Router.decide(q, projects: vacio))"); continue }
            #expect(t.hasPrefix("No tengo ningún proyecto guardado"), "«\(q)»")
        }
        guard case .projectsInfo(let t) = Router.decide("qué proyectos tienes", projects: fingest) else { Issue.record("sin respuesta"); return }
        #expect(t == "Tengo guardado: Fingest.")
        guard case .projectsInfo(let t2) = Router.decide("tienes algún proyecto llamado fingest", projects: fingest) else { Issue.record("sin respuesta"); return }
        #expect(t2.hasPrefix("Sí, señor: tengo «Fingest»"))
        guard case .projectsInfo(let t3) = Router.decide("tienes algún proyecto llamado zaza", projects: fingest) else { Issue.record("sin respuesta"); return }
        #expect(t3.contains("No tengo «zaza»") || t3.contains("No tengo «Zaza»"))
    }

    @Test("«empieza con el proyecto de X» con X desconocido ofrece aprenderlo (no charla con el modelo)")
    func empiezaDesconocido() {
        for q in ["empieza con el proyecto de Finding Houston", "empieza con el proyecto Finding Houston", "empieza con Fingest", "voy a empezar con Fingest"] {
            guard case .askProject(let n) = Router.decide(q, projects: vacio) else { Issue.record("«\(q)» debía ofrecer aprenderlo, salió \(Router.decide(q, projects: vacio))"); continue }
            #expect(n.hasPrefix("Finding Houston") || n == "Fingest", "«\(q)» → \(n)")
        }
        // ni «empieza con el gym» ni «empieza con la tarea de inglés» son un proyecto nuevo
        for q in ["empieza con el gym", "empieza con la tarea de inglés"] {
            if case .askProject = Router.decide(q, projects: vacio) { Issue.record("«\(q)» no es un proyecto") }
        }
    }

    @Test("«empieza con el proyecto de Fingest» abre Fingest si lo conoce")
    func empiezaConocido() {
        for q in ["empieza con el proyecto de Fingest", "empieza con fingest", "empiezo con fingest"] {
            guard case .openProject(let p) = Router.decide(q, projects: fingest) else { Issue.record("«\(q)» debía abrir, salió \(Router.decide(q, projects: fingest))"); continue }
            #expect(p.nombre == "Fingest")
        }
    }

    @Test("el modelo sabe que no ve los proyectos")
    func promptDelModelo() {
        let s = ChatPrompt.system(useTasks: false, tasks: [], events: [], calendarGranted: false, now: Date(), slots: [])
        #expect(s.contains("NUNCA digas qué proyectos tiene guardados"))
    }
}

@Suite("Ponerle el nombre que tú dices")
struct NombreExplicitoTests {
    let base = "/Users/diego/Documents/Universidad/SemestreVIII/Materias/Gestion"
    var inspector: PathInspector {
        let b = base
        return { p in p.hasSuffix(".pdf") ? .file : (p.hasPrefix(b) ? .folder(hasDevScript: p.contains("frontend_fingest")) : .missing) }
    }

    /// El texto de verdad que pegó Diego (recortado): la línea del PDF trae la palabra «PROYECTO» y antes se tomó como nombre.
    var pegado: String {
        """
        guarda esto como Fingest

        # **FINGEST — CONFIGURACIÓN, RECURSOS Y PROTOCOLO DE INICIO**

        ## **2. CARPETA PRINCIPAL DEL PROYECTO**
        Ruta:
        `\(base)/`

        ## **4. FRONTEND**
        Nombre: Fingest-Front
        Ruta completa:
        `\(base)/Proyecto/Fingest-Front/frontend_fingest/`

        ## **5. DOCUMENTO PDF — INFORMACIÓN BASE**
        Nombre:
        `FORMATO GUIA DEL PROYECTO NUCLEAR -8S-II-2026 (información base).pdf`
        Ruta completa:
        `\(base)/Proyecto/FORMATO GUIA DEL PROYECTO NUCLEAR -8S-II-2026 (información base).pdf`
        """
    }

    @Test("«guarda esto como Fingest» manda sobre cualquier «proyecto» del texto pegado")
    func guardaComo() {
        let d = ProjectTalk.teach(pegado, book: ProjectBook(), inspect: inspector)
        #expect(d?.name == "Fingest")
        #expect(d?.archivos.count == 1)
    }

    @Test("el nombre de un archivo no es el nombre del proyecto")
    func archivoNoEsNombre() {
        #expect(ProjectTalk.declaredName("`FORMATO GUIA DEL PROYECTO NUCLEAR -8S-II-2026 (información base).pdf`") == nil)
    }

    @Test("formas de decir el nombre")
    func formas() {
        #expect(ProjectTalk.explicitName("no, llámalo \"Fingest\"") == "Fingest")
        #expect(ProjectTalk.explicitName("llamalo fingest") == "Fingest")
        #expect(ProjectTalk.explicitName("guárdalo como Fingest Universidad") == "Fingest Universidad")
        #expect(ProjectTalk.explicitName("ponle de nombre Fingest") == "Fingest")
        #expect(ProjectTalk.explicitName("el nombre del proyecto es Fingest.") == "Fingest")
        #expect(ProjectTalk.explicitName("sí") == nil && ProjectTalk.explicitName("no gracias") == nil)
        #expect(ProjectTalk.explicitName("guarda esto como la tarea") == nil)
    }
}

@Suite("El nombre sale del título del texto pegado")
struct TituloTests {
    let base = "/Users/diego/Documents/Universidad/SemestreVIII/Materias/Gestion"

    @Test("«# FINGEST — CONFIGURACIÓN…» da «Fingest», sin que lo digas aparte")
    func titulo() {
        #expect(ProjectTalk.headingName("# **FINGEST — CONFIGURACIÓN, RECURSOS Y PROTOCOLO DE INICIO**\n\n## **1. X**") == "Fingest")
        #expect(ProjectTalk.headingName("## Zaza App: recursos\n...") == "Zaza App")
        #expect(ProjectTalk.headingName("hola\n# Fingest") == nil)                 // no es la primera línea
        #expect(ProjectTalk.headingName("# 1. REPOSITORIOS DE GITHUB") == nil)
    }

    @Test("pegar el texto sin decir el nombre lo guarda como Fingest (antes preguntaba el nombre y no hacía nada)")
    func pegadoSinNombre() {
        let b = base
        let insp: PathInspector = { p in p.hasSuffix(".pdf") ? .file : (p.hasPrefix(b) ? .folder(hasDevScript: p.contains("frontend_fingest")) : .missing) }
        let texto = """
        # **FINGEST — CONFIGURACIÓN, RECURSOS Y PROTOCOLO DE INICIO**

        ## **2. CARPETA PRINCIPAL DEL PROYECTO**
        Ruta:
        `\(b)/`

        ## **4. FRONTEND**
        Ruta completa:
        `\(b)/Proyecto/Fingest-Front/frontend_fingest/`

        ## **5. DOCUMENTO PDF — INFORMACIÓN BASE**
        Nombre:
        `FORMATO GUIA DEL PROYECTO NUCLEAR -8S-II-2026 (información base).pdf`
        Ruta completa:
        `\(b)/Proyecto/FORMATO GUIA DEL PROYECTO NUCLEAR -8S-II-2026 (información base).pdf`
        """
        guard case .teachProject(let d) = Router.decide(texto, projects: ProjectBook(), inspect: insp) else {
            Issue.record("debía enseñar el proyecto, salió \(Router.decide(texto, projects: ProjectBook(), inspect: insp))"); return
        }
        #expect(d.name == "Fingest" && d.archivos.count == 1 && d.terminales.count == 3)   // Gestion + front + front servidor
    }
}

@Suite("Protocolo de inicio: decisiones y textos")
struct ProtocoloInicioTests {
    func repo(_ label: String = "Backend (Gestion)", _ f: (inout RepoReport) -> Void = { _ in }) -> RepoReport {
        var r = RepoReport(label: label, folder: "/Users/diego/x"); r.branch = "dev"; f(&r); return r
    }

    @Test("al día → sigue; le faltan commits y está limpio → descarga (avance rápido)")
    func seguro() {
        #expect(ProjectProtocol.decide(repo()) == .upToDate)
        #expect(ProjectProtocol.decide(repo { $0.behind = 3 }) == .pull)
        #expect(ProjectProtocol.decide(repo { $0.ahead = 2 }) == .upToDate)           // lo tuyo que GitHub no tiene no se toca
        #expect(ProjectProtocol.decide(repo { $0.dirty = true }) == .upToDate)         // cambios locales pero nada que descargar: no hay riesgo
    }

    @Test("lo que puede perder trabajo DETIENE: cambios locales + nuevos en GitHub, conflictos, ramas separadas, sin internet")
    func detiene() {
        for r in [repo { $0.behind = 2; $0.dirty = true }, repo { $0.conflicts = true }, repo { $0.behind = 1; $0.ahead = 1 },
                  repo { $0.fetchFailed = true }, repo { $0.branch = nil }] {
            guard case .blocked = ProjectProtocol.decide(r) else { Issue.record("debía detenerse: \(r)"); continue }
        }
    }

    @Test("no es repositorio o no tiene remoto: se dice y se sigue (no se inventa una sincronización)")
    func sinRepo() {
        #expect(ProjectProtocol.decide(repo { $0.isRepo = false }) == .skip("no es un repositorio de git"))
        guard case .skip = ProjectProtocol.decide(repo { $0.hasRemote = false }) else { Issue.record("debía saltarse"); return }
        #expect(ProjectProtocol.syncLine(repo { $0.isRepo = false }).contains("no es un repositorio de git"))
    }

    @Test("el informe dice rama y estado de cada repositorio, y lo que NO pudo comprobar")
    func informe() {
        let back = repo("Backend (Gestion)") { $0.behind = 0 }
        var front = repo("Frontend (frontend_fingest)") { $0.branch = "main"; $0.behind = 0; $0.pulled = 3 }
        front.others = [.init(name: "dev", behind: 2, updated: true, diverged: false)]
        let p = Proyecto(nombre: "Fingest")
        let t = ProjectProtocol.finalReport(p, repos: [back, front],
            servers: [.init(label: "Frontend (frontend_fingest)", command: "npm run dev", url: "http://localhost:5173/", responding: true, status: 200),
                      .init(label: "Backend (Gestion)", command: nil)],
            opened: "http://localhost:5173/", warnings: [])
        #expect(t.contains("Backend (Gestion): rama dev, al día con GitHub."))
        #expect(t.contains("Frontend (frontend_fingest): rama main, descargué 3 cambios nuevos de GitHub."))
        #expect(t.contains("«dev» estaba 2 cambios atrás y la puse al día."))
        #expect(t.contains("responde en localhost:5173 (código 200)"))
        #expect(t.contains("Servidor de Backend (Gestion): no sé cómo se inicia"))
        #expect(t.contains("Abrí localhost:5173"))
    }

    @Test("si el servidor no respondió no dice que abrió el navegador ni que funciona")
    func nuncaFinge() {
        let t = ProjectProtocol.finalReport(Proyecto(nombre: "Fingest"), repos: [],
            servers: [.init(label: "Frontend (f)", command: "npm run dev", url: "http://localhost:5173/", responding: false)],
            opened: nil, warnings: [])
        #expect(t.contains("NO respondió") && t.contains("No abrí el navegador") && !t.contains("Abrí localhost"))
        let sinPuerto = ProjectProtocol.serverLine(.init(label: "Backend (b)", command: "npm start"))
        #expect(sinPuerto.contains("no sé en qué puerto") && sinPuerto.contains("no pude comprobar"))
    }

    @Test("roles y repositorios: el front manda cuando comparten carpeta; una terminal por carpeta")
    func roles() {
        let p = Proyecto(nombre: "Fingest", terminales: [
            Terminal(nombre: "Gestion", carpeta: "/Users/d/Gestion", comandos: ["claude"]),
            Terminal(nombre: "front", carpeta: "/Users/d/Gestion/f/frontend_fingest", comandos: ["claude"]),
            Terminal(nombre: "front servidor", carpeta: "/Users/d/Gestion/f/frontend_fingest", comandos: ["npm run dev"])])
        let t = ProjectProtocol.repoTargets(of: p)
        #expect(t.map(\.label) == ["Backend (Gestion)", "Frontend (frontend_fingest)"])
        #expect(t.count == 2)
    }

    @Test("detenido: lista cada repositorio y pregunta sí o no")
    func pregunta() {
        let r = repo("Frontend (f)") { $0.behind = 2; $0.dirty = true }
        let t = ProjectProtocol.blockedText(Proyecto(nombre: "Fingest"), reports: [r])
        #expect(t.hasPrefix("Me detengo, señor") && t.contains("cambios sin guardar") && t.hasSuffix("Dígame sí o no."))
    }

    @Test("el texto pegado con «PROTOCOLO AUTOMÁTICO DE INICIO… sincronizar…» activa el protocolo; backend también abre Claude")
    func detectaProtocolo() {
        let b = "/Users/diego/Documents/Universidad/SemestreVIII/Materias/Gestion"
        let insp: PathInspector = { p in p.hasSuffix(".pdf") ? .file : .folder(hasDevScript: p.contains("frontend_fingest")) }
        let texto = "# **FINGEST — CONFIGURACIÓN**\n## 6. PROTOCOLO AUTOMÁTICO DE INICIO DE FINGEST\nSincronizar los dos repositorios con GitHub antes de iniciar los servidores.\n`\(b)/`\n`\(b)/Proyecto/Fingest-Front/frontend_fingest/`\n"
        guard case .teachProject(let d) = Router.decide(texto, projects: ProjectBook(), inspect: insp) else { Issue.record("debía enseñar"); return }
        #expect(d.protocolo && d.name == "Fingest")
        #expect(d.terminales.first { $0.nombre == "Gestion" }?.comandos == ["claude"])        // backend con Claude
        #expect(!ProjectTalk.mentionsProtocol("abre el proyecto") && !ProjectTalk.mentionsProtocol("protocolo de la reunión"))
        var book = ProjectBook()
        #expect(book.learn(d) == .created && book.proyectos[0].protocolo == true)
        #expect(ProjectTalk.confirmQuestion(d, book: ProjectBook()).contains("protocolo de inicio"))
    }

    @Test("el archivo viejo sin «protocolo» se sigue leyendo")
    func compat() {
        let json = #"{"proyectos":[{"nombre":"Fingest","enlaces":["https://x.dev"]}]}"#.data(using: .utf8)!
        #expect(ProjectBook.decode(json)?.proyectos[0].protocolo == nil)
    }
}

@Suite("Actualizar un proyecto ya guardado con el protocolo")
struct ActualizarConProtocoloTests {
    @Test("el backend guardado sin comandos pasa a abrir Claude, sin duplicar la terminal")
    func sinDuplicar() {
        let f = "/Users/d/Gestion/Proyecto/Fingest-Front/frontend_fingest/", b = "/Users/d/Gestion/"
        var book = ProjectBook(proyectos: [Proyecto(nombre: "Fingest", terminales: [
            Terminal(nombre: "Gestion", carpeta: b), Terminal(nombre: "front", carpeta: f, comandos: ["claude"]),
            Terminal(nombre: "front servidor", carpeta: f, comandos: ["npm run dev"])])])
        let draft = ProjectDraft(name: "Fingest", terminales: [
            Terminal(nombre: "Gestion", carpeta: b, comandos: ["claude"]), Terminal(nombre: "front", carpeta: f, comandos: ["claude"]),
            Terminal(nombre: "front servidor", carpeta: f, comandos: ["npm run dev"])], protocolo: true)
        let q = ProjectTalk.confirmQuestion(draft, book: book)
        #expect(q.contains("Claude Code en Gestion") && q.contains("protocolo de inicio") && !q.contains("3 terminales"))
        #expect(book.learn(draft) == .updated(added: 2))
        #expect(book.proyectos[0].terminales.count == 3)
        #expect(book.proyectos[0].terminales[0].comandos == ["claude"] && book.proyectos[0].protocolo == true)
        #expect(book.learn(draft) == .unchanged)                       // repetirlo no cambia nada
    }
}
