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
