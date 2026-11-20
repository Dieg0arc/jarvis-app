import SwiftUI
import JarvisCore

/// Cada módulo es una pantalla aparte; el inicio solo muestra lo esencial.
enum Module: String, CaseIterable, Identifiable {
    case home, tasks, agenda, chat, gastos

    var id: String { rawValue }

    var title: String {
        switch self {
        case .home: return "Inicio"
        case .tasks: return "Tareas"
        case .agenda: return "Agenda"
        case .chat: return "Charla"
        case .gastos: return "Gastos"
        }
    }

    var icon: String {
        switch self {
        case .home: return "circle.hexagongrid"
        case .tasks: return "checklist"
        case .agenda: return "calendar"
        case .chat: return "bubble.left.and.bubble.right"
        case .gastos: return "chart.bar.xaxis"
        }
    }

    var tint: Color {
        switch self {
        case .home: return Theme.cyan
        case .tasks: return Theme.cyan
        case .agenda: return Theme.violet
        case .chat: return Theme.green
        case .gastos: return Theme.cyan
        }
    }
}
