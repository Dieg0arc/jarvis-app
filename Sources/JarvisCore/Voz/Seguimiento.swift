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

    /// ¿Esta orden es EMPEZAR a trabajar («empecemos con Fingest», «voy a trabajar en inglés», «vamos a empezar»)? Solo entonces
    /// Jarvis hace sus preguntas (Diego, 19-nov-2026: «solo si le digo empecemos con tal cosa»). Cualquier otra orden se hace y ya.
    public static func isStart(_ goal: String) -> Bool {
        let t = " " + ProjectBook.words(goal).joined(separator: " ") + " "
        return ["empecemos", "empezar con", "empiezo con", "empieza con", "empezamos con", "comencemos", "comenzar con", "comienza con",
                "vamos a empezar", "voy a empezar", "trabajemos", "vamos a trabajar", "voy a trabajar", "a trabajar", "sigamos con",
                "retomemos", "vamos con", "voy con"].contains(where: { t.contains(" \($0) ") })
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
