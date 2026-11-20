import SwiftUI
import JarvisCore

extension Color {
    init(hex: UInt32, opacity: Double = 1) {
        self.init(
            .sRGB,
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255,
            opacity: opacity
        )
    }
}

enum Theme {
    // Fondo casi negro (variante «Oscuro» del rediseño, 19-nov-2026): sobrio, y la neurona blanca resalta.
    static let bgTop = Color(hex: 0x07090D)
    static let bgBottom = Color(hex: 0x0A0D13)
    /// Tarjetas y botones del dashboard: gris muy oscuro, texto casi blanco; el «tinte» de lo seleccionado es blanco sobre negro.
    static let surface = Color(hex: 0x0F1218)
    static let surfaceSoft = Color(hex: 0x171B22)
    static let ink = Color(hex: 0xF1F1EF)
    static let onInk = Color(hex: 0x0A0A0A)
    static let cyan = Color(hex: 0x38D9FF)
    static let violet = Color(hex: 0x8B7BFF)
    static let amber = Color(hex: 0xFFB454)
    static let red = Color(hex: 0xFF5C6C)
    static let green = Color(hex: 0x4ADE80)
    static let text = Color.white.opacity(0.94)
    static let textDim = Color.white.opacity(0.56)
    static let card = Color.white.opacity(0.045)
    static let stroke = Color.white.opacity(0.09)
}

/// Tarjeta de cristal oscuro, usada por todos los paneles.
struct GlassCard<Content: View>: View {
    let content: Content
    init(@ViewBuilder content: () -> Content) { self.content = content() }

    var body: some View {
        content
            .background(
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .fill(LinearGradient(colors: [Color.white.opacity(0.06), Color.white.opacity(0.03)], startPoint: .top, endPoint: .bottom))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .stroke(Theme.stroke, lineWidth: 1)
            )
    }
}

// MARK: - Escala de la interfaz

/// 1.0 en ventanas normales; crece hasta 1.4 en pantallas grandes para que las letras no se vean chicas.
private struct UIScaleKey: EnvironmentKey { static let defaultValue: CGFloat = 1 }

extension EnvironmentValues {
    var uiScale: CGFloat {
        get { self[UIScaleKey.self] }
        set { self[UIScaleKey.self] = newValue }
    }
}

private struct ScaledFont: ViewModifier {
    @Environment(\.uiScale) private var scale
    let size: CGFloat
    let weight: Font.Weight

    func body(content: Content) -> some View {
        content.font(.system(size: size * scale, weight: weight))
    }
}

extension View {
    /// Como `.font(.system(size:weight:))`, pero respeta la escala de la ventana.
    func jfont(_ size: CGFloat, _ weight: Font.Weight = .regular) -> some View {
        modifier(ScaledFont(size: size, weight: weight))
    }
}
