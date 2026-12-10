// Renders Garland's 1024×1024 app icon to the path given as the first argument.
// Compiled together with BulbSprite.swift and Settings.swift (see scripts/make-icon.sh)
// so the icon's bulbs are the same artwork the app draws.
import AppKit

let out = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "AppIcon-1024.png"
let size = 1024
let ctx = CGContext(data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: 0,
                    space: CGColorSpace(name: CGColorSpace.sRGB)!,
                    bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
let space = CGColorSpace(name: CGColorSpace.sRGB)!

// macOS icon grid: an 824pt rounded square centered in 1024, corner radius ~185.
let body = CGRect(x: 100, y: 100, width: 824, height: 824)
let shape = CGPath(roundedRect: body, cornerWidth: 185, cornerHeight: 185, transform: nil)

// Soft drop shadow under the tile.
ctx.saveGState()
ctx.setShadow(offset: CGSize(width: 0, height: -12), blur: 28, color: CGColor(gray: 0, alpha: 0.35))
ctx.addPath(shape)
ctx.setFillColor(CGColor(srgbRed: 0.05, green: 0.09, blue: 0.2, alpha: 1))
ctx.fillPath()
ctx.restoreGState()

ctx.saveGState()
ctx.addPath(shape)
ctx.clip()

// Night sky.
let sky = CGGradient(colorsSpace: space, colors: [
    RGB(0x24387A).cg(), RGB(0x13214F).cg(), RGB(0x0A1230).cg(),
] as CFArray, locations: [0, 0.55, 1])!
ctx.drawLinearGradient(sky, start: CGPoint(x: 512, y: body.maxY), end: CGPoint(x: 512, y: body.minY), options: [])

// A few snowflakes.
var rng = SplitMix(seed: 0x5EED)
for _ in 0..<26 {
    let x = CGFloat.random(in: body.minX...body.maxX, using: &rng)
    let y = CGFloat.random(in: body.minY...body.maxY, using: &rng)
    let r = CGFloat.random(in: 3...8, using: &rng)
    ctx.setFillColor(CGColor(gray: 1, alpha: CGFloat.random(in: 0.25...0.6, using: &rng)))
    ctx.fillEllipse(in: CGRect(x: x - r, y: y - r, width: 2 * r, height: 2 * r))
}

// The cable: one swoop across the tile.
let p0 = CGPoint(x: body.minX - 20, y: 720), c = CGPoint(x: 512, y: 430), p2 = CGPoint(x: body.maxX + 20, y: 720)
func point(_ t: CGFloat) -> CGPoint {
    let u = 1 - t
    return CGPoint(x: u * u * p0.x + 2 * u * t * c.x + t * t * p2.x,
                   y: u * u * p0.y + 2 * u * t * c.y + t * t * p2.y)
}
func slope(_ t: CGFloat) -> CGFloat {
    let dx = 2 * (1 - t) * (c.x - p0.x) + 2 * t * (p2.x - c.x)
    let dy = 2 * (1 - t) * (c.y - p0.y) + 2 * t * (p2.y - c.y)
    return dy / dx
}
let cable = CGMutablePath()
cable.move(to: p0)
cable.addQuadCurve(to: p2, control: c)
ctx.setLineCap(.round)
ctx.addPath(cable)
ctx.setStrokeColor(RGB(0x1B3A20).cg())
ctx.setLineWidth(16)
ctx.strokePath()
ctx.addPath(cable.copy(using: [CGAffineTransform(translationX: 0, y: 3)]) ?? cable)
ctx.setStrokeColor(RGB(0x3F7A46).cg(0.7))
ctx.setLineWidth(5)
ctx.strokePath()

// Three lit bulbs hanging from the cable.
let s: CGFloat = 200
let bulbs: [(CGFloat, RGB)] = [(0.2, RGB(0xE82A2A)), (0.5, RGB(0xFFB81C)), (0.8, RGB(0x22B24C))]
MainActor.assumeIsolated {
    let m = BulbSprite.metrics(s)
    for (t, color) in bulbs {
        let img = BulbSprite.image(color: color, size: s, scale: 1, lit: true)
        let hang = point(t)
        ctx.saveGState()
        ctx.translateBy(x: hang.x, y: hang.y)
        ctx.rotate(by: atan(slope(t)) * 0.5)
        ctx.draw(img, in: CGRect(x: -m.canvas.width / 2, y: -(m.canvas.height - m.topPad),
                                 width: m.canvas.width, height: m.canvas.height))
        ctx.restoreGState()
    }
}

// Gentle sheen across the top of the tile.
let sheen = CGGradient(colorsSpace: space, colors: [CGColor(gray: 1, alpha: 0.12), CGColor(gray: 1, alpha: 0)] as CFArray,
                       locations: [0, 1])!
ctx.drawLinearGradient(sheen, start: CGPoint(x: 512, y: body.maxY), end: CGPoint(x: 512, y: body.midY + 120), options: [])
ctx.restoreGState()

// Hairline edge.
ctx.addPath(shape)
ctx.setStrokeColor(CGColor(gray: 1, alpha: 0.1))
ctx.setLineWidth(2)
ctx.strokePath()

let rep = NSBitmapImageRep(cgImage: ctx.makeImage()!)
try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: out))
print("Wrote \(out)")
