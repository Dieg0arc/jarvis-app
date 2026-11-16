import Foundation
import JarvisCore

/// Proyectos que Jarvis aprende hablando: «tengo un proyecto que se llama Fingest, estos son los links…» →
/// «¿lo guardo?» → «sí». Después «voy a trabajar en Fingest» abre sus enlaces en tu navegador.
/// Solo se abren enlaces https que TÚ le diste; lo que digas en voz alta nunca se convierte en un comando.
extension AppModel {
    private static let unreadable =
        "No puedo leer proyectos.json, señor, y no quiero sobrescribirlo. Revíselo en openjarvis-local y vuelva a intentarlo."

    /// Entendió que le enseñas un proyecto: pregunta antes de guardar (la respuesta «sí/no» la toma `sendMessage`).
    func askToSaveProject(_ draft: ProjectDraft) -> String {
        guard let book = ProjectsFile.load() else { return Self.unreadable }
        if book.newLinks(in: draft).isEmpty {
            return ProjectBook.isValidName(draft.name) ? ProjectTalk.nothingNew(draft.name) : "No entendí el nombre del proyecto, señor."
        }
        pendingProject = draft
        return ProjectTalk.confirmQuestion(draft, book: book)
    }

    /// Dijiste «sí»: se guarda (o se suman enlaces nuevos). Nunca borra ni reemplaza lo que ya había.
    func saveProject(_ draft: ProjectDraft) -> String {
        guard var book = ProjectsFile.load() else { return Self.unreadable }
        let result = book.learn(draft)
        switch result {
        case .created, .updated:
            guard ProjectsFile.save(book) else { return "No pude guardar el proyecto, señor." }
        case .unchanged, .full:
            break
        }
        return ProjectTalk.saved(draft, result: result)
    }

    /// «Voy a trabajar en Fingest»: abre sus enlaces.
    func openProject(_ project: Proyecto) -> String {
        let opened = RoutineConfig.load().openLinks(project.enlaces)
        if opened < project.enlaces.count {
            voice.flash("No pude abrir todos los enlaces de «\(project.nombre)». Revise el navegador en routine.json.")
        }
        return ProjectTalk.opened(project, count: opened)
    }
}
