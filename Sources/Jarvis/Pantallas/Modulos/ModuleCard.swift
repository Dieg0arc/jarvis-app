import SwiftUI
import JarvisCore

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
