import SwiftUI
import JarvisCore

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
