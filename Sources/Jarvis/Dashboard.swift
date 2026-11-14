import SwiftUI

// Piezas del tablero: módulos, barra lateral, tarjetas de acceso y cabecera de panel.

/// Cada módulo es una pantalla aparte; el inicio solo muestra lo esencial.
enum Module: String, CaseIterable, Identifiable {
    case home, tasks, agenda, chat

    var id: String { rawValue }

    var title: String {
        switch self {
        case .home: return "Inicio"
        case .tasks: return "Tareas"
        case .agenda: return "Agenda"
        case .chat: return "Charla"
        }
    }

    var icon: String {
        switch self {
        case .home: return "circle.hexagongrid"
        case .tasks: return "checklist"
        case .agenda: return "calendar"
        case .chat: return "bubble.left.and.bubble.right"
        }
    }

    var tint: Color {
        switch self {
        case .home: return Theme.cyan
        case .tasks: return Theme.cyan
        case .agenda: return Theme.violet
        case .chat: return Theme.green
        }
    }
}

/// Barra lateral estrecha para pasar de un módulo a otro.
struct SideRail: View {
    @Binding var module: Module
    let online: Bool
    let overdue: Int
    @Environment(\.uiScale) private var uiScale

    var body: some View {
        VStack(spacing: 8) {
            ForEach(Array(Module.allCases.enumerated()), id: \.element.id) { index, m in
                let selected = module == m
                Button {
                    withAnimation(.easeOut(duration: 0.18)) { module = m }
                } label: {
                    VStack(spacing: 5) {
                        ZStack(alignment: .topTrailing) {
                            Image(systemName: m.icon)
                                .jfont(20, .regular)
                                .frame(height: 24 * uiScale)
                            if m == .tasks && overdue > 0 {
                                Circle().fill(Theme.red).frame(width: 9, height: 9)
                                    .offset(x: 6, y: -2)
                            }
                        }
                        Text(m.title)
                            .jfont(11, .medium)
                    }
                    .foregroundStyle(selected ? m.tint : Theme.textDim)
                    .frame(width: 64 * uiScale, height: 62 * uiScale)
                    .background(
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .fill(selected ? m.tint.opacity(0.14) : Color.clear)
                    )
                    .contentShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                }
                .buttonStyle(.plain)
                .keyboardShortcut(KeyEquivalent(Character("\(index + 1)")), modifiers: .command)
                .help("\(m.title) (⌘\(index + 1))")
                .accessibilityLabel(m.title)
            }
            Spacer()
            Circle()
                .fill(online ? Theme.green : Theme.red)
                .frame(width: 9, height: 9)
                .help(online ? "Jarvis en línea" : "Jarvis apagado")
                .padding(.bottom, 6)
        }
        .padding(.vertical, 18)
        .padding(.horizontal, 8)
        .frame(width: 80 * uiScale)
        .frame(maxHeight: .infinity)
        .background(Color.white.opacity(0.03))
        .overlay(alignment: .trailing) {
            Rectangle().fill(Theme.stroke).frame(width: 1)
        }
    }
}

/// Tarjeta del inicio que lleva a un módulo y adelanta una sola cosa.
struct ModuleCard: View {
    let module: Module
    let tint: Color
    let headline: String
    let detail: String
    let action: () -> Void
    @State private var hover = false
    @Environment(\.uiScale) private var uiScale

    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                ZStack {
                    RoundedRectangle(cornerRadius: 12, style: .continuous).fill(tint.opacity(0.15))
                    Image(systemName: module.icon).jfont(18, .semibold).foregroundStyle(tint)
                }
                .frame(width: 44 * uiScale, height: 44 * uiScale)
                VStack(alignment: .leading, spacing: 2) {
                    Text(headline)
                        .jfont(15, .semibold)
                        .foregroundStyle(Theme.text)
                        .lineLimit(1)
                    Text(detail)
                        .jfont(12)
                        .foregroundStyle(Theme.textDim)
                        .lineLimit(1)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right")
                    .jfont(12, .semibold)
                    .foregroundStyle(Theme.textDim.opacity(hover ? 1 : 0.5))
            }
            .padding(.horizontal, 14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .frame(height: 68 * uiScale)
            .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Color.white.opacity(hover ? 0.08 : 0.045)))
            .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(hover ? tint.opacity(0.4) : Theme.stroke, lineWidth: 1))
        }
        .buttonStyle(.plain)
        .onHover { hover = $0 }
        .accessibilityLabel("\(module.title): \(headline). \(detail)")
    }
}

/// Resumen de una línea de cada módulo, para las tarjetas del inicio.
@MainActor
enum HomeSummary {
    static func overdueCount(_ all: [TaskItem]) -> Int {
        let cal = Calendar.current
        let today = cal.startOfDay(for: Clock.now)
        return all.filter { !$0.done }.filter { t in t.due.map { cal.startOfDay(for: $0) < today } ?? false }.count
    }

    static func tasks(_ all: [TaskItem]) -> (headline: String, detail: String, tint: Color) {
        let cal = Calendar.current
        let today = cal.startOfDay(for: Clock.now)
        let pending = all.filter { !$0.done }
        let overdue = pending.filter { t in t.due.map { cal.startOfDay(for: $0) < today } ?? false }.count
        let dueToday = pending.filter { t in t.due.map { cal.startOfDay(for: $0) == today } ?? false }.count
        let head = pending.count == 1 ? "1 tarea pendiente" : "\(pending.count) tareas pendientes"
        var parts: [String] = []
        if overdue > 0 { parts.append(overdue == 1 ? "1 vencida" : "\(overdue) vencidas") }
        if dueToday > 0 { parts.append(dueToday == 1 ? "1 para hoy" : "\(dueToday) para hoy") }
        return (head, parts.isEmpty ? "Todo al día" : parts.joined(separator: " · "), overdue > 0 ? Theme.red : Theme.cyan)
    }

    static func agenda(_ calendar: CalendarStore) -> (headline: String, detail: String) {
        let now = Clock.now
        if calendar.access == .denied { return ("Sin permiso", "Actívalo en Ajustes") }
        let timed = calendar.events.filter { !$0.allDay }.sorted { $0.start < $1.start }
        if let c = timed.first(where: { $0.start <= now && $0.end > now }) {
            return ("Ahora: \(c.title)", "hasta las \(clockText(c.end))")
        }
        if let n = timed.first(where: { $0.start > now }) {
            let mins = max(1, Int(n.start.timeIntervalSince(now) / 60))
            let when = mins < 60 ? "en \(mins) min" : "en \(mins / 60) h" + (mins % 60 > 0 ? " \(mins % 60) min" : "")
            return ("Siguiente: \(n.title)", "\(clockText(n.start)) · \(when)")
        }
        return ("Nada más hoy", calendar.access == .granted ? "Agenda despejada" : "Leyendo calendario…")
    }
}

/// Cabecera común de los paneles: icono de color, título y una línea de apoyo.
struct PanelHeader<Trailing: View>: View {
    let icon: String
    let tint: Color
    let title: String
    var subtitle: String? = nil
    @ViewBuilder var trailing: () -> Trailing
    @Environment(\.uiScale) private var uiScale

    var body: some View {
        HStack(spacing: 12) {
            ZStack {
                RoundedRectangle(cornerRadius: 10, style: .continuous).fill(tint.opacity(0.16))
                Image(systemName: icon).jfont(15, .semibold).foregroundStyle(tint)
            }
            .frame(width: 34 * uiScale, height: 34 * uiScale)
            VStack(alignment: .leading, spacing: 1) {
                Text(title)
                    .jfont(17, .semibold)
                    .foregroundStyle(Theme.text)
                    .lineLimit(1)
                if let subtitle {
                    Text(subtitle)
                        .jfont(12)
                        .foregroundStyle(Theme.textDim)
                        .lineLimit(1)
                }
            }
            Spacer(minLength: 8)
            trailing()
        }
    }
}
