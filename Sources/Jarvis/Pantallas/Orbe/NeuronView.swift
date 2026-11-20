import SwiftUI
import JarvisCore

/// La neurona 3D de Jarvis: una nube de partículas con nodos brillantes unidos por filamentos por donde viaja la luz.
/// Gira despacio en 3D (con perspectiva y profundidad: lo de atrás se ve más tenue) y reacciona al estado real:
///  · reposo      gira lento y respira
///  · te escucha  un poco más viva
///  · pensando    ámbar, gira más rápido y los pulsos de luz corren por los filamentos
///  · habla       late con el volumen real de la voz de Jarvis
///  · apagado     tenue y rojiza
/// Usa el mismo `OrbSim` que el orbe anterior, así los cambios de estado son igual de suaves. Respeta «reducir movimiento».
struct NeuronView: View {
    let state: OrbState
    /// Volumen real de la voz de Jarvis; la neurona lo lee en cada cuadro mientras habla.
    var meter: VoiceMeter? = nil
    @State private var sim = OrbSim()
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        TimelineView(.animation(paused: reduceMotion)) { tl in
            Canvas { ctx, size in
                sim.advance(to: tl.date, state: state, level: meter?.level ?? 0)
                NeuronView.render(&ctx, size: size, sim: sim, time: reduceMotion ? 0 : tl.date.timeIntervalSinceReferenceDate)
            }
        }
        .accessibilityHidden(true)
    }
}

// MARK: - La forma (se genera una sola vez)

/// Puntos sobre una esfera de radio 1. Es siempre igual: nada aleatorio, así la neurona no «salta» al reabrir la app.
private final class NeuronGeometry {
    struct Dot { let x, y, z, size, alpha: Double }
    struct Node { let x, y, z, size: Double }

    let dots: [Dot]
    let nodes: [Node]
    let edges: [(Int, Int)]

    static let shared = NeuronGeometry()

    private static func fib(_ i: Int, _ n: Int) -> (x: Double, y: Double, z: Double, th: Double) {
        let y = 1 - 2 * (Double(i) + 0.5) / Double(n)
        let rd = (1 - y * y).squareRoot()
        let th = Double(i) * 2.399963
        return (cos(th) * rd, y, sin(th) * rd, th)
    }

    init() {
        func h(_ i: Int, _ salt: Int) -> Double { OrbView.hash(i &* 7 &+ salt &* 1013) }

        var dots: [Dot] = []
        let nDots = 230
        for i in 0..<nDots {
            let b = NeuronGeometry.fib(i, nDots)
            var r = (0.80 + 0.20 * h(i, 1)) * (1 + 0.10 * sin(2.6 * b.th + 3 * b.y))   // cáscara ondulada
            if h(i, 2) < 0.16 { r *= h(i, 3) * 0.7 }                                    // algunas partículas adentro
            dots.append(Dot(x: b.x * r, y: b.y * r, z: b.z * r, size: 0.9 + 1.3 * h(i, 4), alpha: 0.35 + 0.65 * h(i, 5)))
        }

        var nodes: [Node] = []
        let nNodes = 26
        for i in 0..<nNodes {
            let b = NeuronGeometry.fib(i, nNodes)
            let r = 0.84 + 0.16 * h(i, 6)
            func j(_ s: Int) -> Double { (h(i, s) - 0.5) * 0.15 }
            nodes.append(Node(x: b.x * r + j(7), y: b.y * r + j(8), z: b.z * r + j(9), size: 1.6 + 1.6 * h(i, 10)))
        }

        // Cada nodo se une con sus dos vecinos más cercanos (sin repetir).
        var seen = Set<Int>()
        var edges: [(Int, Int)] = []
        for (i, p) in nodes.enumerated() {
            let near = nodes.enumerated().filter { $0.offset != i }
                .map { (j: $0.offset, d: pow($0.element.x - p.x, 2) + pow($0.element.y - p.y, 2) + pow($0.element.z - p.z, 2)) }
                .sorted { $0.d < $1.d }.prefix(2)
            for n in near {
                let key = min(i, n.j) * 100 + max(i, n.j)
                if seen.insert(key).inserted { edges.append((min(i, n.j), max(i, n.j))) }
            }
        }
        self.dots = dots; self.nodes = nodes; self.edges = edges
    }
}

// MARK: - Dibujo

extension NeuronView {
    /// Gira en Y, inclina un poco y proyecta con perspectiva. Devuelve la posición en pantalla, la profundidad (0 atrás … 1 frente) y la escala.
    private struct Cam {
        let cx, cy, R, cosY, sinY, cosX, sinX: Double
        let f = 3.4

        func project(_ x: Double, _ y: Double, _ z: Double, grow: Double) -> (p: CGPoint, depth: Double, k: Double) {
            let x1 = (x * cosY + z * sinY) * grow
            let z1 = (-x * sinY + z * cosY) * grow
            let y1 = y * grow
            let y2 = y1 * cosX - z1 * sinX
            let z2 = y1 * sinX + z1 * cosX
            let k = f / (f - z2)
            return (CGPoint(x: cx + x1 * R * k, y: cy + y2 * R * k), max(0, min(1, (z2 + 1.1) / 2.2)), k)
        }
    }

    static func render(_ ctx: inout GraphicsContext, size: CGSize, sim: OrbSim, time: Double) {
        let g = NeuronGeometry.shared
        let act = sim.activity
        let presence = 0.35 + 0.65 * sim.online
        let breath = 0.5 + 0.5 * sin(time * (1.1 + 1.6 * act))
        let R = min(size.width, size.height) / 2 * 0.80
        let unit = R / 104                      // los tamaños de los puntos se pensaron para un radio de 104 px

        // Color: blanco; ámbar al pensar; rojizo apagado si Jarvis está desconectado.
        let warm = max(0, min(1, sim.amber)), off = 1 - sim.online
        func mix(_ a: Double, _ b: Double, _ t: Double) -> Double { a + (b - a) * t }
        let tint = Color(.sRGB,
                         red: mix(mix(1, 1.00, warm), 0.85, off),
                         green: mix(mix(1, 0.72, warm), 0.58, off),
                         blue: mix(mix(1, 0.22, warm), 0.60, off), opacity: 1)

        let yaw = sim.angle * 0.34
        let pitch = -0.30 + 0.05 * sin(time * 0.21)
        let grow = 1 + 0.025 * breath + 0.12 * sim.voice
        let cam = Cam(cx: size.width / 2, cy: size.height / 2, R: R,
                      cosY: cos(yaw), sinY: sin(yaw), cosX: cos(pitch), sinX: sin(pitch))
        let c = CGPoint(x: cam.cx, y: cam.cy)

        // Resplandor detrás de todo
        let glowR = R * (1.05 + 0.06 * act * breath + 0.12 * sim.voice)
        ctx.fill(OrbView.disc(c, glowR), with: .radialGradient(
            Gradient(colors: [tint.opacity((0.16 + 0.16 * act) * presence), tint.opacity(0.04 * presence), tint.opacity(0)]),
            center: c, startRadius: 0, endRadius: glowR))

        // Nodos proyectados (los filamentos y los pulsos dependen de ellos)
        let nodes = g.nodes.map { cam.project($0.x, $0.y, $0.z, grow: grow) }

        // 1. Filamentos y la luz que viaja por ellos
        for (n, e) in g.edges.enumerated() {
            let a = nodes[e.0], b = nodes[e.1]
            let depth = (a.depth + b.depth) / 2
            var line = Path()
            line.move(to: a.p); line.addLine(to: b.p)
            ctx.stroke(line, with: .color(tint.opacity((0.10 + 0.28 * depth) * presence)), lineWidth: max(0.6, 0.8 * unit))
            if n % 2 == 0 || act > 0.8 {
                let speed = 0.18 + 0.55 * act
                let t = (time * speed + OrbView.hash(n + 40)).truncatingRemainder(dividingBy: 1)
                let p = CGPoint(x: a.p.x + (b.p.x - a.p.x) * t, y: a.p.y + (b.p.y - a.p.y) * t)
                let fade = sin(t * Double.pi)
                ctx.fill(OrbView.disc(p, 2.4 * unit), with: .color(tint.opacity(0.75 * fade * (0.35 + 0.65 * depth) * presence)))
            }
        }

        // 2. Partículas, de atrás hacia adelante y en 5 capas de profundidad (un solo trazo por capa)
        var layers = Array(repeating: Path(), count: 5)
        for d in g.dots {
            let q = cam.project(d.x, d.y, d.z, grow: grow)
            let r = d.size * unit * (0.55 + 0.9 * q.depth) * q.k
            let layer = min(4, Int(q.depth * 5))
            layers[layer].addEllipse(in: CGRect(x: q.p.x - r, y: q.p.y - r, width: r * 2, height: r * 2))
        }
        for (i, path) in layers.enumerated() {
            let alpha = (0.14 + 0.18 * Double(i)) * (0.65 + 0.35 * act) * presence
            ctx.fill(path, with: .color(tint.opacity(alpha)))
        }

        // 3. Nodos brillantes encima, también de atrás hacia adelante
        let order = g.nodes.indices.sorted { nodes[$0].depth < nodes[$1].depth }
        for i in order {
            let q = nodes[i], s = g.nodes[i].size * unit * (0.7 + 0.6 * q.depth) * q.k
            let pulse = 0.75 + 0.25 * sin(time * 2.2 + Double(i))
            let halo = s * (3.2 + 1.5 * act * pulse)
            ctx.fill(OrbView.disc(q.p, halo), with: .radialGradient(
                Gradient(colors: [tint.opacity(0.42 * (0.4 + 0.6 * q.depth) * presence), tint.opacity(0)]),
                center: q.p, startRadius: 0, endRadius: halo))
            ctx.fill(OrbView.disc(q.p, s), with: .color(tint.opacity((0.55 + 0.45 * q.depth) * presence)))
        }
    }
}
