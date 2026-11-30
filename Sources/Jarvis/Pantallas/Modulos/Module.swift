import SwiftUI
import JarvisCore

/// Cada módulo es una pantalla aparte; el inicio solo muestra lo esencial.
enum Module: String, CaseIterable, Identifiable {
    case home, tasks, agenda, gastos, chat, pomodoro

    var id: String { rawValue }

    var title: String {
        switch self {
        case .home: return "Inicio"
        case .tasks: return "Tareas"
        case .agenda: return "Agenda"
        case .chat: return "Charla"
        case .gastos: return "Gastos"
        case .pomodoro: return "Pomodoro"
        }
    }

    var icon: String {
        switch self {
        case .home: return "circle.hexagongrid"
        case .tasks: return "checklist"
        case .agenda: return "calendar"
        case .chat: return "bubble.left.and.bubble.right"
        case .gastos: return "chart.bar.xaxis"
        case .pomodoro: return "timer"
        }
    }

    var tint: Color {
        switch self {
        case .home: return Theme.cyan
        case .tasks: return Theme.cyan
        case .agenda: return Theme.cyan
        case .chat: return Theme.cyan
        case .gastos: return Theme.cyan
        case .pomodoro: return Theme.cyan
        }
    }
}
