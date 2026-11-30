// Genera AppIcon.iconset (y de ahí AppIcon.icns) con la MISMA neurona que dibuja la app (NeuronView):
// fondo casi negro (Theme.bgTop/bgBottom), partículas y nodos blancos, filamentos a los 2 vecinos más cercanos
// Solo negro y blanco (sin color), a pedido de Diego: aro fino + arco grueso blancos, filamentos a los 3 vecinos más cercanos.
// Uso (desde la carpeta jarvis-app):  swift tools/make_icon.swift && iconutil -c icns AppIcon.iconset
import AppKit
import Foundation

// Misma función de «azar» determinista que OrbView.hash, para que la forma sea igual a la de la app.
func hash(_ i: Int) -> Double {
    let x = sin(Double(i) * 127.1 + 311.7) * 43758.5453
    return x - floor(x)
}
func h(_ i: Int, _ salt: Int) -> Double { hash(i &* 7 &+ salt &* 1013) }

func fib(_ i: Int, _ n: Int) -> (x: Double, y: Double, z: Double, th: Double) {
    let y = 1 - 2 * (Double(i) + 0.5) / Double(n)
    let rd = (1 - y * y).squareRoot()
    let th = Double(i) * 2.399963
    return (cos(th) * rd, y, sin(th) * rd, th)
}

struct Dot { let x, y, z, size, alpha: Double }
struct Node { let x, y, z, size: Double }

var dots: [Dot] = []
let nDots = 230
for i in 0..<nDots {
    let b = fib(i, nDots)
    var r = (0.80 + 0.20 * h(i, 1)) * (1 + 0.10 * sin(2.6 * b.th + 3 * b.y))
    if h(i, 2) < 0.16 { r *= h(i, 3) * 0.7 }
    dots.append(Dot(x: b.x * r, y: b.y * r, z: b.z * r, size: 0.9 + 1.3 * h(i, 4), alpha: 0.35 + 0.65 * h(i, 5)))
}
var nodes: [Node] = []
let nNodes = 26
for i in 0..<nNodes {
    let b = fib(i, nNodes)
    let r = 0.84 + 0.16 * h(i, 6)
    func j(_ s: Int) -> Double { (h(i, s) - 0.5) * 0.15 }
    nodes.append(Node(x: b.x * r + j(7), y: b.y * r + j(8), z: b.z * r + j(9), size: 1.6 + 1.6 * h(i, 10)))
}
var seen = Set<Int>()
var edges: [(Int, Int)] = []
for (i, p) in nodes.enumerated() {
    let near = nodes.enumerated().filter { $0.offset != i }
        .map { (j: $0.offset, d: pow($0.element.x - p.x, 2) + pow($0.element.y - p.y, 2) + pow($0.element.z - p.z, 2)) }
        .sorted { $0.d < $1.d }.prefix(3)
    for n in near {
        let key = min(i, n.j) * 100 + max(i, n.j)
        if seen.insert(key).inserted { edges.append((min(i, n.j), max(i, n.j))) }
    }
}

func renderIcon(_ px: Int) -> Data {
    let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil, pixelsWide: px, pixelsHigh: px,
        bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
        colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
    )!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    let ctx = NSGraphicsContext.current!.cgContext
    let cs = CGColorSpaceCreateDeviceRGB()
    let s = CGFloat(px)
    let mid = CGPoint(x: s / 2, y: s / 2)

    func color(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat, _ a: CGFloat) -> CGColor {
        CGColor(red: r, green: g, blue: b, alpha: a)
    }
    func hex(_ v: UInt32, _ a: CGFloat = 1) -> CGColor {
        color(CGFloat((v >> 16) & 0xFF) / 255, CGFloat((v >> 8) & 0xFF) / 255, CGFloat(v & 0xFF) / 255, a)
    }
    func disc(_ c: CGPoint, _ r: CGFloat) -> CGRect { CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2) }

    // Fondo: cuadrado redondeado casi negro (Theme.bgTop → Theme.bgBottom)
    let rect = CGRect(x: s * 0.06, y: s * 0.06, width: s * 0.88, height: s * 0.88)
    ctx.saveGState()
    ctx.addPath(CGPath(roundedRect: rect, cornerWidth: s * 0.2, cornerHeight: s * 0.2, transform: nil))
    ctx.clip()
    let bg = CGGradient(colorsSpace: cs, colors: [hex(0x000000), hex(0x141414)] as CFArray, locations: [0, 1])!
    ctx.drawLinearGradient(bg, start: CGPoint(x: s / 2, y: s * 0.94), end: CGPoint(x: s / 2, y: s * 0.06), options: [])

    // Cámara de la app (yaw fijo, inclinación −0.30), en coordenadas de la imagen (y hacia arriba)
    let R = Double(s) * 0.265
    let yaw = 0.9, pitch = -0.30
    let f = 3.4
    func project(_ x: Double, _ y: Double, _ z: Double) -> (p: CGPoint, depth: CGFloat, k: Double) {
        let x1 = x * cos(yaw) + z * sin(yaw)
        let z1 = -x * sin(yaw) + z * cos(yaw)
        let y2 = y * cos(pitch) - z1 * sin(pitch)
        let z2 = y * sin(pitch) + z1 * cos(pitch)
        let k = f / (f - z2)
        return (CGPoint(x: Double(mid.x) + x1 * R * k, y: Double(mid.y) + y2 * R * k),
                CGFloat(max(0, min(1, (z2 + 1.1) / 2.2))), k)
    }
    let unit = CGFloat(R / 104)

    // Resplandor blanco suave detrás
    let glowR = CGFloat(R) * 1.15
    let glow = CGGradient(colorsSpace: cs, colors: [color(1, 1, 1, 0.14), color(1, 1, 1, 0.035), color(1, 1, 1, 0)] as CFArray, locations: [0, 0.55, 1])!
    ctx.drawRadialGradient(glow, startCenter: mid, startRadius: 0, endCenter: mid, endRadius: glowR, options: [])

    let pn = nodes.map { project($0.x, $0.y, $0.z) }

    // 1. Filamentos
    ctx.setLineCap(.round)
    ctx.setLineWidth(max(0.8, 2.0 * unit))
    for e in edges {
        let a = pn[e.0], b = pn[e.1]
        let d = (a.depth + b.depth) / 2
        ctx.setStrokeColor(color(1, 1, 1, 0.18 + 0.62 * d))
        ctx.move(to: a.p); ctx.addLine(to: b.p); ctx.strokePath()
    }

    // 2. Partículas (de atrás hacia adelante, 5 capas de profundidad)
    var layers = Array(repeating: [CGRect](), count: 5)
    for d in dots {
        let q = project(d.x, d.y, d.z)
        let r = CGFloat(d.size) * unit * (0.55 + 0.9 * q.depth) * CGFloat(q.k) * 0.9
        layers[min(4, Int(q.depth * 5))].append(disc(q.p, r))
    }
    for (i, rects) in layers.enumerated() {
        ctx.setFillColor(color(1, 1, 1, 0.10 + 0.10 * CGFloat(i)))
        for r in rects { ctx.fillEllipse(in: r) }
    }

    // 3. Nodos brillantes, de atrás hacia adelante
    for i in pn.indices.sorted(by: { pn[$0].depth < pn[$1].depth }) {
        let q = pn[i]
        let sz = CGFloat(nodes[i].size) * unit * (0.7 + 0.6 * q.depth) * CGFloat(q.k) * 1.7
        let halo = sz * 2.6
        let hg = CGGradient(colorsSpace: cs,
                            colors: [color(1, 1, 1, 0.42 * (0.4 + 0.6 * q.depth)), color(1, 1, 1, 0)] as CFArray,
                            locations: [0, 1])!
        ctx.drawRadialGradient(hg, startCenter: q.p, startRadius: 0, endCenter: q.p, endRadius: halo, options: [])
        ctx.setFillColor(color(1, 1, 1, 0.55 + 0.45 * q.depth))
        ctx.fillEllipse(in: disc(q.p, sz))
    }

    // Anillo blanco alrededor de la neurona: un aro fino completo y un arco grueso encima (solo blanco)
    ctx.setLineCap(.round)
    ctx.setStrokeColor(color(1, 1, 1, 0.30))
    ctx.setLineWidth(max(0.8, s * 0.006))
    ctx.addArc(center: mid, radius: s * 0.36, startAngle: 0, endAngle: 2 * .pi, clockwise: false)
    ctx.strokePath()
    ctx.setStrokeColor(color(1, 1, 1, 0.95))
    ctx.setLineWidth(max(1.2, s * 0.018))
    ctx.addArc(center: mid, radius: s * 0.36, startAngle: 0.5, endAngle: 1.7, clockwise: false)
    ctx.strokePath()

    ctx.restoreGState()
    NSGraphicsContext.restoreGraphicsState()
    return rep.representation(using: .png, properties: [:])!
}

let out = URL(fileURLWithPath: FileManager.default.currentDirectoryPath).appendingPathComponent("AppIcon.iconset")
try? FileManager.default.removeItem(at: out)
try FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)

let sizes: [(String, Int)] = [
    ("icon_16x16.png", 16), ("icon_16x16@2x.png", 32),
    ("icon_32x32.png", 32), ("icon_32x32@2x.png", 64),
    ("icon_128x128.png", 128), ("icon_128x128@2x.png", 256),
    ("icon_256x256.png", 256), ("icon_256x256@2x.png", 512),
    ("icon_512x512.png", 512), ("icon_512x512@2x.png", 1024),
]
for (name, px) in sizes {
    try renderIcon(px).write(to: out.appendingPathComponent(name))
}
print("Iconset generado en \(out.path)")
