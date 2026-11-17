import Foundation

/// Las preguntas que Jarvis hace DESPUÉS de hacer lo que pediste (abrir un proyecto, tu universidad…), una a la vez:
/// ¿su playlist? → ¿su agenda de hoy? → ¿sus tareas de hoy? Cada una se contesta «sí» o «no». Lo que ya pediste no se pregunta.
public enum FollowUp: Equatable, Sendable, CaseIterable {
    case playlist, agenda, tasks

    public var question: String {
        switch self {
        case .playlist: return ProjectTalk.askPlaylist
        case .agenda: return "¿Quiere que le diga lo que tiene hoy en su agenda?"
        case .tasks: return "¿Quiere que le diga sus tareas de hoy?"
        }
    }

    /// Las preguntas que faltan después de esa orden, en orden. Si la orden ya era el resumen del día, no queda ninguna.
    public static func chain(after goal: String) -> [FollowUp] {
        if Intent.isBriefing(goal) { return [] }
        let w = Set(ProjectBook.words(goal))
        func mentions(_ words: [String]) -> Bool { !w.isDisjoint(with: words) }
        let covered: Set<FollowUp> = [
            mentions(["playlist", "musica", "spotify", "cancion", "canciones"]) ? .playlist : nil,
            mentions(["agenda", "calendario", "reunion", "reuniones", "eventos", "clases"]) ? .agenda : nil,
            mentions(["tareas", "tarea", "pendientes", "pendiente"]) ? .tasks : nil,
        ].compactMap { $0 }.reduce(into: Set<FollowUp>()) { $0.insert($1) }
        return allCases.filter { !covered.contains($0) }
    }
}
