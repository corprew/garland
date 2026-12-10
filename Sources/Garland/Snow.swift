import AppKit
import QuartzCore

enum SnowAmount: String, CaseIterable {
    case light, moderate, heavy

    var title: String { rawValue.capitalized }

    /// Flakes on screen for every 1000pt of screen width.
    var flakesPer1000pt: CGFloat {
        switch self {
        case .light: 25
        case .moderate: 50
        case .heavy: 100
        }
    }
}

struct SnowConfig: Equatable {
    var amount: SnowAmount
    var layering: Layering
}

/// Falling snow across each display: one small layer per flake.
/// Core Animation runs the movement in its render server, so the app
/// process does no per-frame work.
@MainActor
final class SnowController {
    private var panels: [OverlayPanel] = []
    private var builtFor: (screens: [CGRect], scales: [CGFloat], config: SnowConfig)?

    func update(config: SnowConfig?, visible: Bool) {
        guard let config else { tearDown(); return }
        let screens = NSScreen.screens
        let frames = screens.map(\.frame), scales = screens.map(\.backingScaleFactor)
        if builtFor?.screens != frames || builtFor?.scales != scales || builtFor?.config != config {
            tearDown()
            panels = screens.map { Self.makePanel(screen: $0, config: config) }
            builtFor = (frames, scales, config)
        }
        for p in panels { visible ? p.orderFrontRegardless() : p.orderOut(nil) }
    }

    private func tearDown() {
        for p in panels { p.orderOut(nil); p.contentView = nil; p.close() }
        panels = []
        builtFor = nil
    }

    private static func makePanel(screen: NSScreen, config: SnowConfig) -> OverlayPanel {
        let frame = screen.frame
        let panel = OverlayPanel(contentRect: frame, styleMask: [.borderless, .nonactivatingPanel],
                                 backing: .buffered, defer: false)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.ignoresMouseEvents = true
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        panel.isMovable = false
        panel.animationBehavior = .none
        panel.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenNone]
        switch config.layering {
        case .aboveWindows:
            panel.level = .statusBar
        case .desktopOnly:
            panel.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.desktopIconWindow)) + 1)
        }

        let scale = screen.backingScaleFactor
        let view = NSView(frame: CGRect(origin: .zero, size: frame.size))
        let root = CALayer()
        root.contentsScale = scale
        view.layer = root
        view.wantsLayer = true
        panel.contentView = view
        panel.setFrame(frame, display: false)

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        for layer in flakes(size: frame.size, scale: scale, amount: config.amount) { root.addSublayer(layer) }
        CATransaction.commit()
        return panel
    }

    /// Snow steps on a fixed clock, like the lights: each flake moves once per tick
    /// rather than every display frame, so the full-screen window only needs a new
    /// frame on each tick. A multiple of the lights' 12 Hz keeps the ticks aligned.
    /// Measured: about the same WindowServer cost at 12 and 24 Hz, and 24 looks smoother.
    static let hz = 24

    private static func flakes(size: CGSize, scale: CGFloat, amount: SnowAmount) -> [CALayer] {
        let image = flakeImage(scale: scale)
        let count = Int(amount.flakesPer1000pt * size.width / 1000)
        let hz = Double(Self.hz)
        let pixel = { (v: CGFloat) -> Double in Double((v * scale).rounded() / scale) }
        var rng = SplitMix(seed: 0x5A0E)
        var layers: [CALayer] = []

        for _ in 0..<count {
            let depth = CGFloat.random(in: 0...1, using: &rng)  // 0 = far, 1 = near
            let d = (4 + 7 * depth).rounded()
            let speed = 20 + 28 * depth + CGFloat.random(in: -4...4, using: &rng)  // points per second
            let x0 = CGFloat.random(in: 0...size.width, using: &rng)
            let top = size.height + d, travel = size.height + 2 * d

            let layer = CALayer()
            layer.contents = image
            layer.contentsScale = scale
            layer.bounds = CGRect(x: 0, y: 0, width: d, height: d)
            layer.opacity = Float(0.45 + 0.45 * depth)
            layer.position = CGPoint(x: x0, y: top)

            // Falling, top to bottom.
            let fallTicks = max(1, Int((travel / speed) * hz))
            let fall = stepped("position.y", hz: hz, rng: &rng, values: (0..<fallTicks).map { t in
                pixel(top - CGFloat(t) / CGFloat(fallTicks) * travel)
            })
            // Swaying side to side, on its own shorter loop.
            let swayTicks = Int(hz * Double.random(in: 4...8, using: &rng))
            let amp = 5 + 9 * depth
            let sway = stepped("position.x", hz: hz, rng: &rng, values: (0..<swayTicks).map { t in
                pixel(x0 + amp * sin(2 * .pi * CGFloat(t) / CGFloat(swayTicks)))
            })
            layer.add(fall, forKey: "fall")
            layer.add(sway, forKey: "sway")
            layers.append(layer)
        }
        return layers
    }

    /// A discrete animation with one value per tick, on the app's shared clock,
    /// starting at a random tick so flakes are spread over the whole screen at once.
    private static func stepped(_ keyPath: String, hz: Double, rng: inout SplitMix,
                                values: [Double]) -> CAKeyframeAnimation {
        let a = CAKeyframeAnimation(keyPath: keyPath)
        a.calculationMode = .discrete
        a.values = values
        a.duration = Double(values.count) / hz
        a.timeOffset = Double(Int.random(in: 0..<values.count, using: &rng)) / hz
        a.beginTime = AnimationClock.epoch
        a.repeatCount = .infinity
        a.isRemovedOnCompletion = false
        a.preferredFrameRateRange = CAFrameRateRange(minimum: 8, maximum: Float(hz), preferred: Float(hz))
        return a
    }

    /// A soft white dot, drawn once.
    private static func flakeImage(scale: CGFloat) -> CGImage {
        let pt: CGFloat = 14
        let px = Int(pt * scale)
        let ctx = CGContext(data: nil, width: px, height: px, bitsPerComponent: 8, bytesPerRow: 0,
                            space: CGColorSpace(name: CGColorSpace.sRGB)!,
                            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        let g = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB)!,
                           colors: [CGColor(gray: 1, alpha: 1), CGColor(gray: 1, alpha: 0.85),
                                    CGColor(gray: 1, alpha: 0)] as CFArray,
                           locations: [0, 0.45, 1])!
        let c = CGPoint(x: CGFloat(px) / 2, y: CGFloat(px) / 2)
        ctx.drawRadialGradient(g, startCenter: c, startRadius: 0, endCenter: c,
                               endRadius: CGFloat(px) / 2, options: [])
        return ctx.makeImage()!
    }
}
