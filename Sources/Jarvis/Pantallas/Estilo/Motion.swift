import SwiftUI

// MARK: - Movimiento (inspirado en el video de referencia): transiciones suaves y con sentido.
// · las pantallas entran subiendo un poco y pasando de borroso a nítido;
// · las tarjetas aparecen una tras otra (escalonadas);
// · los números cuentan hasta su valor;
// · las tarjetas se levantan un poco al pasar el cursor.
// Todo respeta «Reducir movimiento» de macOS: con eso activado, todo aparece de una vez, sin animar.

private struct RiseModifier: ViewModifier {
    let hidden: Bool
    func body(content: Content) -> some View {
        content
            .opacity(hidden ? 0 : 1)
            .offset(y: hidden ? 14 : 0)
            .blur(radius: hidden ? 6 : 0)
    }
}

extension AnyTransition {
    /// Entrada de una pantalla: sube 14 pt y se enfoca. La salida es un simple desvanecer.
    static var rise: AnyTransition {
        .asymmetric(
            insertion: .modifier(active: RiseModifier(hidden: true), identity: RiseModifier(hidden: false)),
            removal: .opacity)
    }
}

/// Aparece con un pequeño retraso según su posición (0, 1, 2…), así las tarjetas llegan en cascada.
private struct Staggered: ViewModifier {
    let index: Int
    @State private var shown = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        let on = shown || reduceMotion
        content
            .opacity(on ? 1 : 0)
            .offset(y: on ? 0 : 16)
            .scaleEffect(on ? 1 : 0.985, anchor: .top)
            .onAppear {
                guard !shown else { return }
                withAnimation(.spring(response: 0.6, dampingFraction: 0.86).delay(0.05 + Double(index) * 0.065)) { shown = true }
            }
    }
}

/// La tarjeta se levanta un poco y se le marca el borde al pasar el cursor.
private struct HoverLift: ViewModifier {
    @State private var hovering = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content
            .scaleEffect(hovering && !reduceMotion ? 1.006 : 1)
            .shadow(color: .black.opacity(hovering ? 0.35 : 0), radius: hovering ? 18 : 0, y: hovering ? 8 : 0)
            .onHover { hovering = $0 }
            .animation(.easeOut(duration: 0.2), value: hovering)
    }
}

extension View {
    func staggered(_ index: Int) -> some View { modifier(Staggered(index: index)) }
    func hoverLift() -> some View { modifier(HoverLift()) }
}

/// Un número que «cuenta» desde donde estaba hasta su valor nuevo (SwiftUI anima el `value`).
struct CountingText: View, Animatable {
    var value: Double
    let format: (Double) -> String
    var animatableData: Double {
        get { value }
        set { value = newValue }
    }

    var body: some View { Text(format(value)) }
}
