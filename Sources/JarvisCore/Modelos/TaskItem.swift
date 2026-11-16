import Foundation

// MARK: - Tareas

public struct TaskItem: Identifiable, Hashable {
    public let uid = UUID()
    public var title: String
    public var due: Date?
    public var high: Bool
    public var notes: String?
    public var done: Bool
    public var list: String = ""
    public var rid: String = ""          // identificador único de Recordatorios
    public var priority: String = "ninguna"   // ninguna | baja | media | alta

    /// Estable entre refrescos cuando hay identificador, para que la lista no parpadee.
    public var id: String { rid.isEmpty ? uid.uuidString : rid }

    public init(title: String, due: Date? = nil, high: Bool, notes: String? = nil, done: Bool,
                list: String = "", rid: String = "", priority: String = "ninguna") {
        self.title = title; self.due = due; self.high = high; self.notes = notes; self.done = done
        self.list = list; self.rid = rid; self.priority = priority
    }
}
