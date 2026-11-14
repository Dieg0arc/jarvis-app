// Genera AppIcon.icns: una esfera de neuronas sobre un fondo oscuro.
// Uso (desde la carpeta jarvis-app):  swift tools/make_icon.swift
import AppKit
import Foundation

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

    // Fondo: cuadrado redondeado oscuro
    let rect = CGRect(x: s * 0.06, y: s * 0.06, width: s * 0.88, height: s * 0.88)
    let path = CGPath(roundedRect: rect, cornerWidth: s * 0.2, cornerHeight: s * 0.2, transform: nil)
    ctx.saveGState()
    ctx.addPath(path)
    ctx.clip()

    let bg = CGGradient(
        colorsSpace: cs,
        colors: [color(0.02, 0.04, 0.09, 1), color(0.06, 0.10, 0.19, 1)] as CFArray,
        locations: [0, 1]
    )!
    ctx.drawLinearGradient(bg, start: CGPoint(x: s / 2, y: s * 0.94), end: CGPoint(x: s / 2, y: s * 0.06), options: [])

    // Halo
    let halo = CGGradient(
        colorsSpace: cs,
        colors: [color(0.22, 0.85, 1, 0.38), color(0.22, 0.85, 1, 0)] as CFArray,
        locations: [0, 1]
    )!
    ctx.drawRadialGradient(halo, startCenter: mid, startRadius: 0, endCenter: mid, endRadius: s * 0.44, options: [])

    // Nodos sobre una esfera (espiral de Fibonacci), rotados y proyectados
    let n = 48
    let golden = Double.pi * (3 - 5.0.squareRoot())
    let R = Double(s) * 0.27
    var pts: [(Double, Double, Double)] = []
    for i in 0..<n {
        let y = 1 - (Double(i) / Double(n - 1)) * 2
        let r = (1 - y * y).squareRoot()
        let t = golden * Double(i)
        let j = 0.88 + 0.12 * sin(Double(i) * 12.9898)
        let x0 = cos(t) * r * j, y0 = y * j, z0 = sin(t) * r * j
        let ay = 0.7, ax = 0.4
        let x1 = x0 * cos(ay) + z0 * sin(ay)
        let z1 = -x0 * sin(ay) + z0 * cos(ay)
        let y2 = y0 * cos(ax) - z1 * sin(ax)
        let z2 = y0 * sin(ax) + z1 * cos(ax)
        let persp = 1.0 / (1.0 - z2 * 0.22)
        pts.append((Double(mid.x) + x1 * R * persp, Double(mid.y) + y2 * R * persp, z2))
    }
    ctx.setLineWidth(max(0.6, s * 0.0035))
    for i in 0..<n {
        for j in (i + 1)..<n {
            let dx = pts[i].0 - pts[j].0, dy = pts[i].1 - pts[j].1
            let d = (dx * dx + dy * dy).squareRoot()
            if d < R * 0.62 {
                let depth = CGFloat(((pts[i].2 + pts[j].2) / 2 + 1) / 2)
                ctx.setStrokeColor(color(0.35, 0.88, 1, 0.12 + 0.35 * depth))
                ctx.move(to: CGPoint(x: pts[i].0, y: pts[i].1))
                ctx.addLine(to: CGPoint(x: pts[j].0, y: pts[j].1))
                ctx.strokePath()
            }
        }
    }
    for p in pts {
        let depth = CGFloat((p.2 + 1) / 2)
        let r = s * (0.004 + 0.009 * depth)
        ctx.setFillColor(color(0.55, 0.93, 1, 0.35 + 0.65 * depth))
        ctx.fillEllipse(in: CGRect(x: CGFloat(p.0) - r, y: CGFloat(p.1) - r, width: r * 2, height: r * 2))
    }

    // Núcleo
    let core = CGGradient(
        colorsSpace: cs,
        colors: [color(1, 1, 1, 0.55), color(0.3, 0.88, 1, 0.25), color(0.3, 0.88, 1, 0)] as CFArray,
        locations: [0, 0.4, 1]
    )!
    ctx.drawRadialGradient(core, startCenter: mid, startRadius: 0, endCenter: mid, endRadius: s * 0.17, options: [])

    // Arcos tipo HUD
    ctx.setLineCap(.round)
    ctx.setStrokeColor(color(0.3, 0.88, 1, 0.75))
    ctx.setLineWidth(max(1, s * 0.012))
    for k in 0..<3 {
        let start = CGFloat(k) * (2 * .pi / 3) + 0.4
        ctx.addArc(center: mid, radius: s * 0.365, startAngle: start, endAngle: start + 0.85, clockwise: false)
        ctx.strokePath()
    }
    ctx.setStrokeColor(color(0.3, 0.88, 1, 0.22))
    ctx.setLineWidth(max(0.6, s * 0.004))
    ctx.addArc(center: mid, radius: s * 0.405, startAngle: 0, endAngle: 2 * .pi, clockwise: false)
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
