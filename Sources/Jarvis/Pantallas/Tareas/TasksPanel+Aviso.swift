import SwiftUI
import JarvisCore

// MARK: - Aviso de resultado (con botón Deshacer)

extension TasksPanel {
    var toast: some View {
        Group {
            if let m = store.message {
                HStack(spacing: 10) {
                    Image(systemName: store.messageIsError ? "exclamationmark.triangle.fill" : "checkmark.circle.fill")
                        .foregroundStyle(store.messageIsError ? Theme.red : Theme.green)
                    Text(m)
                        .jfont(14, .medium)
                        .foregroundStyle(Theme.text)
                        .lineLimit(3)
                    if !store.messageIsError && store.undoCount > 0 {
                        Button("Deshacer") { store.undo() }
                            .buttonStyle(.plain)
                            .jfont(14, .semibold)
                            .foregroundStyle(Theme.cyan)
                    }
                }
                .padding(.horizontal, 18)
                .padding(.vertical, 12)
                .background(Capsule().fill(Color(hex: 0x141C30)))
                .overlay(Capsule().stroke(Theme.stroke, lineWidth: 1))
                .padding(.bottom, 16)
                .padding(.horizontal, 20)
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(.easeInOut(duration: 0.25), value: store.message)
    }
}
