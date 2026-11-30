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
    // Fondo azul noche (29-nov-2026, vuelve el cristal): da algo que el cristal de las tarjetas pueda «refractar».
    static let bgTop = Color(hex: 0x050C14)
    static let bgBottom = Color(hex: 0x0B131F)
    /// Cristal: blanco translúcido sobre el fondo. `surface` para tarjetas y botones, `surfaceSoft` para lo que va dentro de ellas.
    static let surface = Color.white.opacity(0.06)
    static let surfaceSoft = Color.white.opacity(0.10)
    static let ink = Color(hex: 0xEEF2F7)
    static let onInk = Color(hex: 0x0C121A)
    // Paleta de DOS colores + neutros (30-nov-2026, mockups aprobados por Diego): «si un color no cambia lo que haces, no lleva color».
    /// LUZ — lo activo y lo que puedes hacer: la pestaña de ahora, los botones de acción, lo que está bien. (OKLCH 0.86 0.07 215.)
    static let cyan = Color(hex: 0x9BDDEE)
    /// ATENCIÓN — solo lo que pide tu ojo: vence hoy, te pasaste, aviso, enfoque del pomodoro. (OKLCH 0.76 0.13 28.)
    static let red = Color(hex: 0xF98F82)
    static let amber = red
    /// Gris azulado para todo lo demás (antes violeta, verde y demás confeti).
    static let neutral = Color(hex: 0x9199A4)
    static let violet = neutral
    /// «Bien» (en línea, dentro del presupuesto, descanso): no lleva color propio, usa Luz.
    static let green = cyan
    /// Pomodoro: enfoque en Atención y descanso en Luz.
    static let focus = red
    static let rest = cyan
    /// Gama para gráficas: una sola tonalidad; más claro = más peso (siempre con el nombre al lado).
    static let ramp: [Color] = [0xA4DCEA, 0x8FC1CD, 0x7BA7B2, 0x678E97, 0x577880, 0x47636A, 0x3A5157].map { Color(hex: $0) }
    static let text = Color(hex: 0xEEF2F7)
    /// Texto que explica (contraste ≥ 4.5:1 sobre el fondo).
    static let text2 = Color(hex: 0xB9BEC6)
    /// Etiquetas y lo de menos peso.
    static let textDim = Color(hex: 0x9199A4)
    static let card = Color.white.opacity(0.045)
    static let stroke = Color.white.opacity(0.10)
}

// MARK: - Cristal

/// El fondo de toda la app: azul noche con dos resplandores muy suaves (cian arriba a la izquierda, donde vive la neurona, e
/// índigo abajo a la derecha). Son lo único «decorativo» y son tenues a propósito: dan profundidad al cristal sin salpicar color.
struct AppBackground: View {
    var body: some View {
        ZStack {
            LinearGradient(colors: [Theme.bgTop, Theme.bgBottom], startPoint: .top, endPoint: .bottom)
            // Un solo resplandor, de Luz y muy tenue, arriba a la izquierda (donde vive la neurona).
            RadialGradient(colors: [Theme.cyan.opacity(0.13), .clear], center: .topLeading, startRadius: 0, endRadius: 760)
        }
        .ignoresSafeArea()
    }
}

private struct GlassStyle: ViewModifier {
    let radius: CGFloat
    let shadow: Bool

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        content
            // 1) Un velo blanco translúcido en degradado (deja ver los resplandores del fondo), 2) un brillo arriba, como luz sobre
            // el vidrio, y 3) un borde de luz. (Se probó `.ultraThinMaterial`: en el dibujo salía como un gris lechoso; no se usa.)
            .background(shape.fill(LinearGradient(colors: [Color.white.opacity(0.075), Color.white.opacity(0.022)],
                                                  startPoint: .topLeading, endPoint: .bottomTrailing)))
            // Borde fino de luz: un poco más claro arriba a la izquierda (cristal callado: sin brillos extra).
            .overlay(shape.strokeBorder(LinearGradient(colors: [Color.white.opacity(0.20), Color.white.opacity(0.06), Color.white.opacity(0.10)],
                                                       startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 1))
            .shadow(color: .black.opacity(shadow ? 0.28 : 0), radius: 18, y: 8)
    }
}

extension View {
    /// Cristal oscuro: relleno translúcido en degradado, borde de luz y sombra suave. Es el estilo de todas las tarjetas.
    func glass(radius: CGFloat = 22, shadow: Bool = true) -> some View { modifier(GlassStyle(radius: radius, shadow: shadow)) }
}

/// Tarjeta de cristal oscuro, usada por todos los paneles.
struct GlassCard<Content: View>: View {
    let content: Content
    init(@ViewBuilder content: () -> Content) { self.content = content() }

    var body: some View {
        // Mismo cristal que las tarjetas del inicio: así Tareas, Agenda y Charla se ven de la misma familia.
        content.glass()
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
