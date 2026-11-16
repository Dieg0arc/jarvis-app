import SwiftUI
import JarvisCore

/// Los cuatro estados del cerebro (y apagado):
///  · idle       en reposo, azul tranquilo
///  · listening  te escucha (micrófono abierto), azul más vivo
///  · thinking   el modelo está pensando, ámbar con anillos rápidos
///  · speaking   habla: el núcleo late con el volumen real de la voz
enum OrbState { case offline, idle, listening, thinking, speaking }

/// Estado continuo de la animación. Suaviza los cambios entre estados para que
/// el orbe acelere y se calme de forma fluida, sin saltos.
final class OrbSim {
    var angle = 0.0
    var activity = 0.35   // ~0 apagado, ~0.35 reposo, 1 pensando
    var online = 1.0      // 0 desconectado, 1 conectado
    var amber = 0.0       // 0 azul, 1 ámbar (pensando)
    var voice = 0.0       // volumen suavizado de la voz que suena
    private var last: Date?

    /// `level`: volumen real de la voz (0 a 1). Solo se usa mientras habla.
    func advance(to now: Date, state: OrbState, level: Double = 0) {
        let dt = min(0.1, last.map { now.timeIntervalSince($0) } ?? 0.016)
        last = now
        voice += (level - voice) * min(1, dt * 14)
        let targetActivity: Double
        let targetOnline: Double
        switch state {
        case .offline: targetActivity = 0.05; targetOnline = 0
        case .idle: targetActivity = 0.35; targetOnline = 1
        case .listening: targetActivity = 0.55; targetOnline = 1
        case .thinking: targetActivity = 1.0; targetOnline = 1
        case .speaking: targetActivity = 0.50 + 0.50 * voice; targetOnline = 1
        }
        // Al hablar el orbe sigue la voz de cerca; en los demás estados cambia con calma.
        let k = min(1, dt * (state == .speaking ? 9 : 2.5))
        activity += (targetActivity - activity) * k
        online += (targetOnline - online) * min(1, dt * 2.5)
        amber += ((state == .thinking ? 1.0 : 0.0) - amber) * min(1, dt * 3)
        angle += dt * (0.10 + 0.95 * activity)
    }
}

/// El «cerebro» de Jarvis, inspirado en la interfaz circular de J.A.R.V.I.S. de Iron Man:
/// anillos concéntricos con marcas, arcos que giran en sentidos opuestos, un anillo segmentado
/// que se enciende como un indicador, una corona de ondas de voz y un núcleo luminoso al centro.
struct OrbView: View {
    let state: OrbState
    /// Versión pequeña (sin marcas finas ni texto) para usarla como icono.
    var compact = false
    /// Volumen real de la voz de Jarvis; el orbe lo lee en cada cuadro mientras habla.
    var meter: VoiceMeter? = nil
    @State private var sim = OrbSim()

    var body: some View {
        TimelineView(.animation) { tl in
            Canvas { ctx, size in
                sim.advance(to: tl.date, state: state, level: meter?.level ?? 0)
                OrbView.render(&ctx, size: size, sim: sim, time: tl.date.timeIntervalSinceReferenceDate, compact: compact)
            }
        }
    }

    // MARK: Utilidades

    static func hash(_ i: Int) -> Double {
        let x = sin(Double(i) * 127.1 + 311.7) * 43758.5453
        return x - floor(x)
    }

    static func blend(online: Double, activity: Double, amber: Double = 0) -> Color {
        typealias RGB = (Double, Double, Double)
        func mix(_ a: RGB, _ b: RGB, _ t: Double) -> RGB {
            (a.0 + (b.0 - a.0) * t, a.1 + (b.1 - a.1) * t, a.2 + (b.2 - a.2) * t)
        }
        let off: RGB = (0.62, 0.40, 0.44)
        let idle: RGB = (0.24, 0.80, 1.00)
        let think: RGB = (0.55, 0.92, 1.00)
        let base = mix(off, idle, online)
        let t = max(0, min(1, (activity - 0.35) / 0.65))
        let lit = mix(base, think, t)
        let warm: RGB = (1.00, 0.72, 0.22)        // ámbar de «pensando»
        let c = mix(lit, warm, max(0, min(1, amber)))
        return Color(.sRGB, red: c.0, green: c.1, blue: c.2, opacity: 1)
    }

    static func disc(_ c: CGPoint, _ r: Double) -> Path {
        Path(ellipseIn: CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2))
    }

    static func arc(_ c: CGPoint, _ r: Double, from a: Double, to b: Double) -> Path {
        var p = Path()
        p.addArc(center: c, radius: r, startAngle: .radians(a), endAngle: .radians(b), clockwise: false)
        return p
    }

    /// Marcas radiales (como las de un dial) entre dos radios.
    static func ticks(_ c: CGPoint, count: Int, inner: Double, outer: Double, rotation: Double,
                      every: Int = 0, longOuter: Double = 0) -> (short: Path, long: Path) {
        var s = Path(), l = Path()
        for k in 0..<count {
            let a = rotation + Double(k) / Double(count) * 2 * Double.pi
            let isLong = every > 0 && k % every == 0
            let o = isLong ? longOuter : outer
            let from = CGPoint(x: c.x + cos(a) * inner, y: c.y + sin(a) * inner)
            let to = CGPoint(x: c.x + cos(a) * o, y: c.y + sin(a) * o)
            if isLong { l.move(to: from); l.addLine(to: to) } else { s.move(to: from); s.addLine(to: to) }
        }
        return (s, l)
    }

    // MARK: Dibujo

    static func render(_ ctx: inout GraphicsContext, size: CGSize, sim: OrbSim, time: Double, compact: Bool = false) {
        let c = CGPoint(x: size.width / 2, y: size.height / 2)
        let U = min(size.width, size.height) / 2 * 0.97      // radio total
        let act = sim.activity
        let on = sim.online
        let presence = 0.35 + 0.65 * on
        let main = blend(online: on, activity: act, amber: sim.amber)
        let breath = 0.5 + 0.5 * sin(time * (1.2 + 1.8 * act))
        let a = sim.angle
        let line = compact ? max(1.2, U / 60) : max(1, U / 190)          // grosor base que escala con el tamaño

        // Halo de fondo
        let haloR = U * (1.0 + 0.06 * act * breath)
        ctx.fill(disc(c, haloR), with: .radialGradient(
            Gradient(colors: [main.opacity((0.16 + 0.14 * act * breath) * presence), main.opacity(0.05 * presence), main.opacity(0)]),
            center: c, startRadius: U * 0.1, endRadius: haloR))

        // 1. Anillo exterior de marcas (dial)
        let outerTicks = ticks(c, count: 180, inner: U * 0.945, outer: U * 0.975, rotation: a * 0.10, every: 5, longOuter: U * 1.0)
        if !compact {
            ctx.stroke(outerTicks.short, with: .color(main.opacity(0.28 * presence)), lineWidth: line * 0.8)
            ctx.stroke(outerTicks.long, with: .color(main.opacity(0.55 * presence)), lineWidth: line * 1.2)
        }
        ctx.stroke(disc(c, U * 0.925), with: .color(main.opacity(0.22 * presence)), lineWidth: line * 0.9)

        // 2. Arcos gruesos que giran (sentido contrario al siguiente)
        for k in 0..<4 {
            let start = a * 0.45 + Double(k) * Double.pi / 2
            let bright = k % 2 == 0
            ctx.stroke(arc(c, U * 0.865, from: start, to: start + (bright ? 0.95 : 0.55)),
                       with: .color(main.opacity(((bright ? 0.70 : 0.38) + 0.25 * act) * presence)),
                       style: StrokeStyle(lineWidth: line * (bright ? 3.4 : 2.2), lineCap: .butt))
        }
        ctx.stroke(disc(c, U * 0.815), with: .color(main.opacity(0.30 * presence)),
                   style: StrokeStyle(lineWidth: line * 0.9, dash: [line * 1.5, line * 5], dashPhase: CGFloat(a * 40)))

        // 3. Anillo segmentado que se enciende como un indicador
        let segs = 48
        let lit = Int(Double(segs) * (0.20 + 0.45 * act))
        let chase = Int(time * (4 + 14 * act)) % segs
        let segR = U * 0.745
        for k in 0..<segs {
            let a0 = Double(k) / Double(segs) * 2 * Double.pi + a * -0.18
            let d = (k - chase + segs) % segs
            let isLit = d < lit
            let fade = isLit ? (1 - Double(d) / Double(max(lit, 1))) : 0
            let alpha = (0.14 + 0.78 * fade) * presence
            ctx.stroke(arc(c, segR, from: a0, to: a0 + 2 * Double.pi / Double(segs) * 0.72),
                       with: .color((isLit ? main : main.opacity(0.7)).opacity(alpha)),
                       style: StrokeStyle(lineWidth: line * 5.5, lineCap: .butt))
        }

        // 4. Anillo fino con marcas hacia adentro
        let innerTicks = ticks(c, count: 96, inner: U * 0.62, outer: U * 0.655, rotation: -a * 0.25, every: 8, longOuter: U * 0.675)
        if !compact {
            ctx.stroke(innerTicks.short, with: .color(main.opacity(0.30 * presence)), lineWidth: line * 0.8)
            ctx.stroke(innerTicks.long, with: .color(main.opacity(0.65 * presence)), lineWidth: line * 1.3)
        }
        ctx.stroke(disc(c, U * 0.60), with: .color(main.opacity(0.35 * presence)), lineWidth: line)

        // 5. Dos arcos interiores veloces
        for k in 0..<2 {
            let start = -a * 0.9 + Double(k) * Double.pi
            ctx.stroke(arc(c, U * 0.555, from: start, to: start + 1.25),
                       with: .color(main.opacity((0.45 + 0.4 * act) * presence)),
                       style: StrokeStyle(lineWidth: line * 2.4, lineCap: .round))
        }
        for k in 0..<3 {
            let start = a * 1.2 + Double(k) * 2 * Double.pi / 3
            ctx.stroke(arc(c, U * 0.515, from: start, to: start + 0.42),
                       with: .color(Color.white.opacity((0.30 + 0.45 * act) * presence)),
                       style: StrokeStyle(lineWidth: line * 1.6, lineCap: .round))
        }

        // 6. Corona de barras de voz: casi quieta en reposo, se agita al escuchar y hablar
        let bars = 72
        for k in 0..<bars {
            let ang = Double(k) / Double(bars) * 2 * Double.pi
            let wobble = 0.5 + 0.5 * sin(time * (3 + 6 * act) + hash(k) * 25 + ang * 3)
            let len = U * (0.015 + (0.012 + 0.075 * act) * wobble)
            let r0 = U * 0.425
            var p = Path()
            p.move(to: CGPoint(x: c.x + cos(ang) * r0, y: c.y + sin(ang) * r0))
            p.addLine(to: CGPoint(x: c.x + cos(ang) * (r0 + len), y: c.y + sin(ang) * (r0 + len)))
            ctx.stroke(p, with: .color(main.opacity((0.40 + 0.5 * wobble * act) * presence)),
                       style: StrokeStyle(lineWidth: line * 1.7, lineCap: .round))
        }

        // 7. Núcleo luminoso con el nombre
        let coreR = U * 0.36
        let strength = (0.30 + 0.45 * act * (0.6 + 0.4 * breath)) * presence
        ctx.fill(disc(c, coreR), with: .radialGradient(
            Gradient(colors: [Color.white.opacity(strength * 0.9), main.opacity(strength * 0.65), main.opacity(0.05)]),
            center: c, startRadius: 0, endRadius: coreR))
        ctx.stroke(disc(c, coreR), with: .color(main.opacity(0.9 * presence)), lineWidth: line * 1.6)
        ctx.stroke(disc(c, coreR * 0.86), with: .color(Color.white.opacity(0.22 * presence)), lineWidth: line * 0.8)

        if compact { return }
        let label = Text("J.A.R.V.I.S")
            .font(.system(size: max(8, U * 0.05), weight: .semibold))
            .tracking(U * 0.006)
            .foregroundColor(Color.white.opacity(0.92 * presence))
        ctx.draw(label, at: c, anchor: .center)
    }
}
