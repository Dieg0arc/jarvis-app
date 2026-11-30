import SwiftUI
import JarvisCore

/// Barra de arriba (variante «Oscuro» del rediseño): el logo y el estado a la izquierda, los módulos en una píldora
/// al centro y el micrófono a la derecha. Reemplaza a la barra lateral. ⌘1…⌘5 cambian de módulo.
struct TopNav: View {
    @Binding var module: Module
    let online: Bool
    let overdue: Int
    let micOn: Bool
    let onMic: () -> Void
    @Environment(\.uiScale) private var uiScale
    /// El resaltado blanco se desliza de una opción a otra (en vez de apagarse y encenderse).
    @Namespace private var pillNS

    var body: some View {
        HStack(spacing: 14) {
            brand
            Spacer(minLength: 12)
            pill
            Spacer(minLength: 12)
            mic
        }
        .padding(.horizontal, 28)
        .padding(.top, 14)
    }

    private var brand: some View {
        HStack(spacing: 10) {
            Text("J")
                .jfont(18, .semibold)
                .foregroundStyle(Theme.onInk)
                .frame(width: 40 * uiScale, height: 40 * uiScale)
                .background(Circle().fill(Theme.ink))
            VStack(alignment: .leading, spacing: 3) {
                Text("Jarvis").jfont(16, .semibold).foregroundStyle(Theme.text)
                HStack(spacing: 5) {
                    Circle().fill(online ? Theme.green : Theme.red).frame(width: 6, height: 6)
                    Text(online ? "En línea" : "Apagado").jfont(11).foregroundStyle(Theme.textDim)
                }
            }
        }
        .accessibilityElement(children: .combine)
        .help(online ? "Jarvis en línea" : "Jarvis apagado")
    }

    private var pill: some View {
        HStack(spacing: 2) {
            ForEach(Array(Module.allCases.enumerated()), id: \.element.id) { index, m in
                let selected = module == m
                Button {
                    withAnimation(.spring(response: 0.5, dampingFraction: 0.82)) { module = m }
                } label: {
                    HStack(spacing: 6) {
                        Text(m.title).jfont(14, .medium)
                        if m == .tasks && overdue > 0 {
                            Circle().fill(Theme.red).frame(width: 7, height: 7)
                                .accessibilityLabel("\(overdue) vencidas")
                        }
                    }
                    .foregroundStyle(selected ? Theme.onInk : Theme.textDim)
                    .padding(.horizontal, 16)
                    .frame(height: 38 * uiScale)
                    .background {
                        if selected { Capsule().fill(Theme.ink).matchedGeometryEffect(id: "sel", in: pillNS) }
                    }
                    .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .keyboardShortcut(KeyEquivalent(Character("\(index + 1)")), modifiers: .command)
                .help("\(m.title) (⌘\(index + 1))")
                .accessibilityLabel(m.title)
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
        .padding(5)
        .background(Capsule().fill(Theme.surface))
        .overlay(Capsule().strokeBorder(LinearGradient(colors: [Color.white.opacity(0.24), Color.white.opacity(0.05)], startPoint: .top, endPoint: .bottom), lineWidth: 1))
    }

    private var mic: some View {
        Button(action: onMic) {
            Image(systemName: micOn ? "mic.fill" : "mic")
                .jfont(15, .medium)
                .foregroundStyle(micOn ? Theme.onInk : Theme.textDim)
                .frame(width: 40 * uiScale, height: 40 * uiScale)
                .background(Circle().fill(micOn ? Theme.ink : Theme.surface))
                .overlay(Circle().stroke(Theme.stroke, lineWidth: 1))
        }
        .buttonStyle(.plain)
        .help(micOn ? "Apagar el micrófono" : "Hablarle a Jarvis")
        .accessibilityLabel(micOn ? "Apagar el micrófono" : "Hablarle a Jarvis")
    }
}
