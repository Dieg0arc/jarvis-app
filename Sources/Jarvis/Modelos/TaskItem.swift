import Foundation
import SwiftUI

// MARK: - Tareas

struct TaskItem: Identifiable, Hashable {
    let uid = UUID()
    var title: String
    var due: Date?
    var high: Bool
    var notes: String?
    var done: Bool
    var list: String = ""
    var rid: String = ""          // identificador único de Recordatorios
    var priority: String = "ninguna"   // ninguna | baja | media | alta

    /// Estable entre refrescos cuando hay identificador, para que la lista no parpadee.
    var id: String { rid.isEmpty ? uid.uuidString : rid }
}
