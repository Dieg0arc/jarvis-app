import SwiftUI
import JarvisCore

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
