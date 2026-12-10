import AppKit
import QuartzCore

struct StripConfig: Equatable {
    var palette: Palette
    var effect: Effect
    var size: BulbSize
    var layering: Layering
}

/// Where a menu bar is, for one display.
struct ScreenSlot: Equatable {
    let displayID: CGDirectDisplayID
    let frame: CGRect
    /// Screen y (global coordinates) of the bottom edge of the menu bar.
    let menuBarBottom: CGFloat
    let scale: CGFloat

    /// The display's menu bar, or nil if it has none right now (auto-hidden, or a
    /// secondary display when "Displays have separate Spaces" is off).
    @MainActor
    static func current() -> [ScreenSlot] {
        NSScreen.screens.compactMap { screen in
            let menuBarHeight = screen.frame.maxY - screen.visibleFrame.maxY
            guard menuBarHeight >= 10,
                  let n = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber
            else { return nil }
            return ScreenSlot(displayID: n.uint32Value, frame: screen.frame,
                              menuBarBottom: screen.visibleFrame.maxY,
                              scale: screen.backingScaleFactor)
        }
    }
}

/// A borderless, click-through panel that never takes focus.
final class OverlayPanel: NSPanel {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect { frameRect }
}

/// One thin strip of lights hanging under one display's menu bar.
@MainActor
final class LightStrip {
    let panel: OverlayPanel

    init(slot: ScreenSlot, config: StripConfig) {
        let s = config.size.points
        let m = BulbSprite.metrics(s)
        let sag = (s * 0.6).rounded()
        // The cable sits 1pt below the menu bar. The view reaches up by topPad so
        // the glow above each socket isn't clipped.
        let viewH = (1 + sag + m.canvas.height).rounded(.up)
        let cableY = viewH - m.topPad - 1
        let frame = CGRect(x: slot.frame.minX,
                           y: slot.menuBarBottom - cableY,
                           width: slot.frame.width,
                           height: viewH)

        panel = OverlayPanel(contentRect: frame,
                             styleMask: [.borderless, .nonactivatingPanel],
                             backing: .buffered, defer: false)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.ignoresMouseEvents = true
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        panel.isMovable = false
        panel.animationBehavior = .none
        // Every Space, untouched by Mission Control, kept out of Cmd-Tab, and not
        // shown in full-screen Spaces (no menu bar there anyway).
        panel.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenNone]
        switch config.layering {
        case .aboveWindows:
            panel.level = .statusBar  // above the menu bar (24), below menus and popovers (101)
        case .desktopOnly:
            panel.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.desktopIconWindow)) + 1)
        }

        let view = NSView(frame: CGRect(origin: .zero, size: frame.size))
        let root = CALayer()
        root.contentsScale = slot.scale
        view.layer = root  // layer-hosting: we own the layer tree, AppKit never redraws it
        view.wantsLayer = true
        panel.contentView = view
        panel.setFrame(frame, display: false)

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        Self.populate(root, width: frame.width, cableY: cableY, sag: sag,
                      metrics: m, config: config, scale: slot.scale)
        CATransaction.commit()
    }

    func show() { panel.orderFrontRegardless() }
    func hide() { panel.orderOut(nil) }
    func close() { panel.orderOut(nil); panel.contentView = nil; panel.close() }

    // MARK: - Layer tree

    private static func populate(_ root: CALayer, width: CGFloat, cableY: CGFloat, sag: CGFloat,
                                 metrics m: BulbSprite.Metrics, config: StripConfig, scale: CGFloat) {
        let s = config.size.points
        let perSpan = 3
        let spacing = (s * 2.1).rounded()
        let span = spacing * CGFloat(perSpan)
        let spans = Int((width / span).rounded(.up))
        let x0 = ((width - CGFloat(spans) * span) / 2).rounded()
        let colors = config.palette.colors
        var rng = SplitMix(seed: 0xC0FFEE)

        // The cable: one static shape, drawn once and never animated.
        let cable = CGMutablePath()
        cable.move(to: CGPoint(x: x0, y: cableY))
        for k in 0..<spans {
            let a = x0 + CGFloat(k) * span
            cable.addQuadCurve(to: CGPoint(x: a + span, y: cableY),
                               control: CGPoint(x: a + span / 2, y: cableY - 2 * sag))
        }
        let wire = CAShapeLayer()
        wire.path = cable
        wire.fillColor = nil
        wire.strokeColor = RGB(r: 0.09, g: 0.18, b: 0.10).cg(0.95)
        wire.lineWidth = max(1, (s * 0.1).rounded())
        wire.contentsScale = scale
        wire.frame = root.bounds
        root.addSublayer(wire)

        // Bulbs: a dim base layer and a lit layer on top. Only the lit layer's
        // opacity animates, and Core Animation runs that in the render server.
        var index = 0
        for k in 0..<spans {
            for j in 0..<perSpan {
                let t = (CGFloat(j) + 0.5) / CGFloat(perSpan)
                let x = x0 + CGFloat(k) * span + t * span
                let y = cableY - 4 * sag * t * (1 - t)
                let slope = -4 * sag * (1 - 2 * t) / span
                let angle = atan(slope) * 0.5
                let color = colors[index % colors.count]

                for lit in [false, true] {
                    let layer = CALayer()
                    layer.contents = BulbSprite.image(color: color, size: s, scale: scale, lit: lit)
                    layer.contentsScale = scale
                    layer.bounds = CGRect(origin: .zero, size: m.canvas)
                    layer.anchorPoint = m.anchor
                    layer.position = CGPoint(x: x, y: y)
                    layer.setAffineTransform(CGAffineTransform(rotationAngle: angle))
                    if lit, let anim = animation(config.effect, index: index, rng: &rng) {
                        layer.add(anim, forKey: "light")
                    }
                    root.addSublayer(layer)
                }
                index += 1
            }
        }
    }

    /// Every animation steps on one shared clock of `tickHz`. Measured on this Mac:
    /// smooth per-bulb fades made WindowServer recomposite at full display rate
    /// (about +13% of a core), while stepped, grid-aligned changes only need a
    /// frame on each tick. At 12 Hz a fading bulb still reads as smooth.
    static let tickHz = 12

    private static func animation(_ effect: Effect, index i: Int, rng: inout SplitMix) -> CAAnimation? {
        switch effect {
        case .steady:
            return nil
        case .twinkle:
            // Mostly on, with an occasional soft dip at a random rhythm for each bulb.
            let ticks = Int.random(in: 3 * tickHz...7 * tickHz, using: &rng)
            return stepped(ticks: ticks, offset: Int.random(in: 0..<ticks, using: &rng)) { u in
                guard u > 0.55, u < 0.85 else { return 1 }
                return 1 - 0.78 * sin(.pi * (u - 0.55) / 0.3)
            }
        case .breathe:
            // Alternate bulbs fade in and out of phase.
            let ticks = 5 * tickHz
            return stepped(ticks: ticks, offset: i % 2 == 0 ? 0 : ticks / 2) { u in
                0.625 + 0.375 * cos(2 * .pi * u)
            }
        case .chase:
            // Every third bulb is lit, and the lit set steps to the right.
            let third = tickHz / 2
            return stepped(ticks: 3 * third, offset: ((3 - i % 3) % 3) * third) { u in
                u < 1.0 / 3 ? 1 : 0.15
            }
        }
    }

    /// A discrete opacity animation sampled once per tick. Runs of equal values
    /// are merged, so a bulb that sits at full brightness costs nothing while it waits.
    private static func stepped(ticks: Int, offset: Int, _ f: (Double) -> Double) -> CAAnimation {
        var values: [Double] = []
        var times: [Double] = []
        for t in 0..<ticks {
            let v = (f(Double(t) / Double(ticks)) * 20).rounded() / 20  // 5% brightness steps
            if values.last != v {
                values.append(v)
                times.append(Double(t) / Double(ticks))
            }
        }
        times.append(1)  // discrete mode: one more key time than values

        let tick = 1.0 / Double(tickHz)
        let a = CAKeyframeAnimation(keyPath: "opacity")
        a.calculationMode = .discrete
        a.values = values
        a.keyTimes = times.map { NSNumber(value: $0) }
        a.duration = Double(ticks) * tick
        a.timeOffset = Double(offset) * tick
        a.beginTime = AnimationClock.epoch  // shared grid with the snow
        a.repeatCount = .infinity
        a.isRemovedOnCompletion = false
        a.preferredFrameRateRange = CAFrameRateRange(minimum: 4, maximum: Float(tickHz),
                                                     preferred: Float(tickHz))
        return a
    }
}

/// Small deterministic RNG so the twinkle rhythm is stable across rebuilds.
struct SplitMix: RandomNumberGenerator {
    var state: UInt64
    init(seed: UInt64) { state = seed }
    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}

/// Owns the strips for every display and rebuilds them only when the layout or
/// the look actually changes.
@MainActor
final class LightsController {
    private var strips: [LightStrip] = []
    private var builtFor: (slots: [ScreenSlot], config: StripConfig)?

    func update(enabled: Bool, visible: Bool, config: StripConfig) {
        guard enabled else { tearDown(); return }
        let slots = ScreenSlot.current()
        if builtFor?.slots != slots || builtFor?.config != config {
            tearDown()
            strips = slots.map { LightStrip(slot: $0, config: config) }
            builtFor = (slots, config)
        }
        for strip in strips { visible ? strip.show() : strip.hide() }
    }

    private func tearDown() {
        strips.forEach { $0.close() }
        strips = []
        builtFor = nil
    }
}

/// One time origin for every stepped animation in the app, so the lights' and
/// the snow's ticks land on the same frames instead of interleaving.
@MainActor
enum AnimationClock {
    static let epoch: CFTimeInterval = CACurrentMediaTime().rounded(.down)
}
