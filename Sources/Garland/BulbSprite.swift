import CoreGraphics

/// Draws each bulb once with Core Graphics and caches the bitmap. The glow is
/// baked into the image, so no layer shadows or filters are needed, and every
/// layer that shows the same color shares one backing store.
@MainActor
enum BulbSprite {
    struct Metrics {
        let canvas: CGSize
        /// Distance from the top of the canvas down to the point where the bulb hangs from the cable.
        let topPad: CGFloat
        /// Unit-space anchor at the hang point (y-up layer coordinates).
        let anchor: CGPoint
    }

    static func metrics(_ s: CGFloat) -> Metrics {
        let side = (s * 2.4).rounded(.up)  // whole points: avoid fractional layer sizes
        let topPad = (s * 0.35).rounded()
        return Metrics(
            canvas: CGSize(width: side, height: side),
            topPad: topPad,
            anchor: CGPoint(x: 0.5, y: (side - topPad) / side)
        )
    }

    private struct Key: Hashable {
        let color: RGB, size: CGFloat, scale: CGFloat, lit: Bool
    }

    private static var cache: [Key: CGImage] = [:]

    static func image(color: RGB, size: CGFloat, scale: CGFloat, lit: Bool) -> CGImage {
        let key = Key(color: color, size: size, scale: scale, lit: lit)
        if let hit = cache[key] { return hit }
        let img = render(key)
        cache[key] = img
        return img
    }

    static func purge() { cache.removeAll() }

    private static func render(_ k: Key) -> CGImage {
        let m = metrics(k.size)
        let s = k.size
        let ctx = CGContext(
            data: nil,
            width: Int((m.canvas.width * k.scale).rounded()),
            height: Int((m.canvas.height * k.scale).rounded()),
            bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpace(name: CGColorSpace.sRGB)!,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        )!
        ctx.scaleBy(x: k.scale, y: k.scale)
        ctx.interpolationQuality = .high

        let cx = m.canvas.width / 2
        let hangY = m.canvas.height - m.topPad
        let socketH = s * 0.32, socketW = s * 0.42
        let bodyH = s, bodyW = s * 0.64, hw = bodyW / 2
        let bodyTop = hangY - socketH + s * 0.04
        let bodyBottom = bodyTop - bodyH
        let center = CGPoint(x: cx, y: bodyTop - bodyH * 0.45)
        let space = CGColorSpace(name: CGColorSpace.sRGB)!
        let c = k.color

        // Glow halo (lit only).
        if k.lit {
            let glow = CGGradient(
                colorsSpace: space,
                colors: [c.cg(0.7), c.cg(0.3), c.cg(0.08), c.cg(0)] as CFArray,
                locations: [0, 0.3, 0.65, 1]
            )!
            let radius = min(cx, center.y) - 0.5
            ctx.drawRadialGradient(glow, startCenter: center, startRadius: 0,
                                   endCenter: center, endRadius: radius, options: [])
        }

        // C9-style bulb body.
        let body = CGMutablePath()
        body.move(to: CGPoint(x: cx - hw * 0.55, y: bodyTop))
        body.addCurve(to: CGPoint(x: cx - hw, y: bodyTop - bodyH * 0.38),
                      control1: CGPoint(x: cx - hw * 0.8, y: bodyTop - bodyH * 0.04),
                      control2: CGPoint(x: cx - hw, y: bodyTop - bodyH * 0.2))
        body.addCurve(to: CGPoint(x: cx, y: bodyBottom),
                      control1: CGPoint(x: cx - hw, y: bodyTop - bodyH * 0.64),
                      control2: CGPoint(x: cx - hw * 0.3, y: bodyBottom + bodyH * 0.04))
        body.addCurve(to: CGPoint(x: cx + hw, y: bodyTop - bodyH * 0.38),
                      control1: CGPoint(x: cx + hw * 0.3, y: bodyBottom + bodyH * 0.04),
                      control2: CGPoint(x: cx + hw, y: bodyTop - bodyH * 0.64))
        body.addCurve(to: CGPoint(x: cx + hw * 0.55, y: bodyTop),
                      control1: CGPoint(x: cx + hw, y: bodyTop - bodyH * 0.2),
                      control2: CGPoint(x: cx + hw * 0.8, y: bodyTop - bodyH * 0.04))
        body.closeSubpath()

        let fillColors: [CGColor]
        if k.lit {
            fillColors = [c.mixed(with: .white, 0.75).cg(), c.mixed(with: .white, 0.3).cg(),
                          c.cg(), c.scaled(0.72).cg()]
        } else {
            let base = c.mixed(with: RGB(r: 0.16, g: 0.16, b: 0.18), 0.62)
            fillColors = [base.mixed(with: .white, 0.22).cg(), base.cg(),
                          base.scaled(0.85).cg(), base.scaled(0.65).cg()]
        }
        let fill = CGGradient(colorsSpace: space, colors: fillColors as CFArray,
                              locations: [0, 0.25, 0.65, 1])!
        ctx.saveGState()
        ctx.addPath(body)
        ctx.clip()
        let hot = CGPoint(x: cx - hw * 0.25, y: bodyTop - bodyH * 0.38)
        ctx.drawRadialGradient(fill, startCenter: hot, startRadius: 0,
                               endCenter: center, endRadius: bodyH * 0.75,
                               options: [.drawsAfterEndLocation])
        ctx.restoreGState()

        // Specular highlight.
        ctx.setFillColor(RGB.white.cg(k.lit ? 0.55 : 0.22))
        ctx.fillEllipse(in: CGRect(x: cx - hw * 0.62, y: bodyTop - bodyH * 0.6,
                                   width: hw * 0.36, height: bodyH * 0.3))

        // Socket.
        let socket = CGRect(x: cx - socketW / 2, y: hangY - socketH, width: socketW, height: socketH)
        ctx.addPath(CGPath(roundedRect: socket, cornerWidth: socketW * 0.2,
                           cornerHeight: socketW * 0.2, transform: nil))
        ctx.setFillColor(RGB(r: 0.12, g: 0.24, b: 0.13).cg())
        ctx.fillPath()
        ctx.setStrokeColor(RGB(r: 0.05, g: 0.12, b: 0.06).cg(0.8))
        ctx.setLineWidth(max(0.5, s * 0.04))
        for f in [0.35, 0.68] as [CGFloat] {
            let y = socket.minY + socket.height * f
            ctx.move(to: CGPoint(x: socket.minX + 0.5, y: y))
            ctx.addLine(to: CGPoint(x: socket.maxX - 0.5, y: y))
        }
        ctx.strokePath()

        return ctx.makeImage()!
    }
}
