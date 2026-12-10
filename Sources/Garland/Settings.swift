import CoreGraphics
import Foundation

struct RGB: Hashable, Sendable {
    let r: CGFloat, g: CGFloat, b: CGFloat

    init(r: CGFloat, g: CGFloat, b: CGFloat) { self.r = r; self.g = g; self.b = b }

    init(_ hex: UInt32) {
        r = CGFloat((hex >> 16) & 0xFF) / 255
        g = CGFloat((hex >> 8) & 0xFF) / 255
        b = CGFloat(hex & 0xFF) / 255
    }

    func mixed(with o: RGB, _ t: CGFloat) -> RGB {
        RGB(r: r + (o.r - r) * t, g: g + (o.g - g) * t, b: b + (o.b - b) * t)
    }

    func scaled(_ k: CGFloat) -> RGB { RGB(r: r * k, g: g * k, b: b * k) }

    func cg(_ alpha: CGFloat = 1) -> CGColor { CGColor(srgbRed: r, green: g, blue: b, alpha: alpha) }

    static let white = RGB(r: 1, g: 1, b: 1)
}

enum Palette: String, CaseIterable {
    case classic, warmWhite, coolWhite, redGreen, blueWhite, rainbow

    var title: String {
        switch self {
        case .classic: "Classic"
        case .warmWhite: "Warm White"
        case .coolWhite: "Cool White"
        case .redGreen: "Red & Green"
        case .blueWhite: "Blue & White"
        case .rainbow: "Rainbow"
        }
    }

    var colors: [RGB] {
        switch self {
        case .classic: [0xE82A2A, 0x22B24C, 0x2E6BFF, 0xFFB81C, 0xE8459C].map(RGB.init)
        case .warmWhite: [RGB(0xFFD9A0)]
        case .coolWhite: [RGB(0xE6F0FF)]
        case .redGreen: [0xE82A2A, 0x22B24C].map(RGB.init)
        case .blueWhite: [0x2E6BFF, 0xE6F0FF].map(RGB.init)
        case .rainbow: [0xFF3B3B, 0xFF9F1C, 0xFFE11C, 0x3BD16F, 0x2EA8FF, 0x8E5CFF].map(RGB.init)
        }
    }
}

enum Effect: String, CaseIterable {
    case twinkle, chase, breathe, steady

    var title: String {
        switch self {
        case .twinkle: "Twinkle"
        case .chase: "Chase"
        case .breathe: "Slow Fade"
        case .steady: "Steady (no animation)"
        }
    }
}

enum BulbSize: String, CaseIterable {
    case small, medium, large

    var title: String { rawValue.capitalized }
    var points: CGFloat {
        switch self {
        case .small: 9
        case .medium: 12
        case .large: 16
        }
    }
}

enum Layering: String, CaseIterable {
    case aboveWindows, desktopOnly

    var title: String {
        switch self {
        case .aboveWindows: "Above Windows"
        case .desktopOnly: "On Desktop Only"
        }
    }
}

/// User preferences, persisted in UserDefaults. Any change calls `onChange`.
@MainActor
final class Settings {
    static let shared = Settings()

    var onChange: (() -> Void)?
    private let defaults = UserDefaults.standard

    var enabled: Bool {
        get { defaults.object(forKey: "enabled") as? Bool ?? true }
        set { store(newValue, "enabled") }
    }

    var palette: Palette {
        get { Palette(rawValue: defaults.string(forKey: "palette") ?? "") ?? .classic }
        set { store(newValue.rawValue, "palette") }
    }

    var effect: Effect {
        get { Effect(rawValue: defaults.string(forKey: "effect") ?? "") ?? .twinkle }
        set { store(newValue.rawValue, "effect") }
    }

    var bulbSize: BulbSize {
        get { BulbSize(rawValue: defaults.string(forKey: "bulbSize") ?? "") ?? .medium }
        set { store(newValue.rawValue, "bulbSize") }
    }

    var layering: Layering {
        get { Layering(rawValue: defaults.string(forKey: "layering") ?? "") ?? .aboveWindows }
        set { store(newValue.rawValue, "layering") }
    }

    var snow: Bool {
        get { defaults.bool(forKey: "snow") }
        set { store(newValue, "snow") }
    }

    var snowAmount: SnowAmount {
        get { SnowAmount(rawValue: defaults.string(forKey: "snowAmount") ?? "") ?? .light }
        set { store(newValue.rawValue, "snowAmount") }
    }

    var pauseOnBattery: Bool {
        get { defaults.bool(forKey: "pauseOnBattery") }
        set { store(newValue, "pauseOnBattery") }
    }

    private func store(_ value: Any, _ key: String) {
        defaults.set(value, forKey: key)
        onChange?()
    }
}
