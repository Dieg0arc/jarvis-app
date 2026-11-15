import SwiftUI

// MARK: - Líneas de luz entre el cerebro y los paneles

struct FramesKey: PreferenceKey {
    static var defaultValue: [String: CGRect] = [:]
    static func reduce(value: inout [String: CGRect], nextValue: () -> [String: CGRect]) {
        value.merge(nextValue()) { $1 }
    }
}

extension View {
    /// Anota dónde está esta vista (en el espacio "dash") para dibujar las líneas del cerebro.
    func trackFrame(_ name: String) -> some View {
        background(GeometryReader { g in
            Color.clear.preference(key: FramesKey.self, value: [name: g.frame(in: .named("dash"))])
        })
    }
}

/// Hilos de luz que salen del cerebro hacia las tareas y la agenda, como si pensara con ellas.
struct NeuralLinks: View {
    let frames: [String: CGRect]
    let thinking: Bool
    let online: Bool

    var body: some View {
        TimelineView(.animation) { tl in
            Canvas { ctx, _ in
                guard online, let orb = frames["orb"], let tasks = frames["tasks"], let agenda = frames["agenda"] else { return }
                let t = tl.date.timeIntervalSinceReferenceDate
                let c = CGPoint(x: orb.midX, y: orb.midY)
                let r = min(orb.width, orb.height) * 0.36
                let speed = thinking ? 70.0 : 18.0
                let alpha = thinking ? 0.7 : 0.4
                let color = Theme.cyan

                func link(from a: CGPoint, to b: CGPoint) {
                    var path = Path()
                    path.move(to: a)
                    let dx = (b.x - a.x) * 0.55
                    path.addCurve(to: b, control1: CGPoint(x: a.x + dx, y: a.y), control2: CGPoint(x: b.x - dx, y: b.y))
                    ctx.stroke(path, with: .color(color.opacity(alpha)),
                               style: StrokeStyle(lineWidth: 1.4, lineCap: .round, dash: [3, 7],
                                                  dashPhase: CGFloat(t * speed * (a.x < b.x ? 1 : -1))))
                    ctx.fill(Path(ellipseIn: CGRect(x: b.x - 3.5, y: b.y - 3.5, width: 7, height: 7)),
                             with: .color(color.opacity(alpha + 0.2)))
                }
                for dy in [-0.32, 0.0, 0.32] {
                    link(from: CGPoint(x: c.x - r, y: c.y + dy * r),
                         to: CGPoint(x: tasks.maxX, y: tasks.minY + tasks.height * (0.28 + dy * 0.7)))
                    link(from: CGPoint(x: c.x + r, y: c.y + dy * r),
                         to: CGPoint(x: agenda.minX, y: agenda.minY + agenda.height * (0.28 + dy * 0.7)))
                }
            }
        }
        .allowsHitTesting(false)
    }
}
