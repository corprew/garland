import AppKit
import ServiceManagement

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private let settings = Settings.shared
    private let power = PowerMonitor()
    private let lights = LightsController()
    private let snow = SnowController()
    private var statusItem: NSStatusItem!
    private var pendingRefresh: DispatchWorkItem?

    func applicationDidFinishLaunching(_ notification: Notification) {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        statusItem.button?.image = NSImage(systemSymbolName: "sparkles", accessibilityDescription: "Garland")
        let menu = NSMenu()
        menu.delegate = self
        statusItem.menu = menu

        settings.onChange = { [weak self] in self?.refresh() }
        power.onChange = { [weak self] in self?.refresh() }
        power.start()

        // Displays added or removed, resolution, arrangement, menu bar auto-hide.
        // These come in bursts, so coalesce them.
        NotificationCenter.default.addObserver(self, selector: #selector(layoutMayHaveChanged),
                                               name: NSApplication.didChangeScreenParametersNotification, object: nil)
        NSWorkspace.shared.notificationCenter.addObserver(self, selector: #selector(layoutMayHaveChanged),
                                                          name: NSWorkspace.activeSpaceDidChangeNotification, object: nil)
        refresh()
    }

    @objc private func layoutMayHaveChanged() {
        pendingRefresh?.cancel()
        let work = DispatchWorkItem { [weak self] in MainActor.assumeIsolated { self?.refresh() } }
        pendingRefresh = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4, execute: work)
    }

    private func refresh() {
        let visible = !power.screensAsleep && power.sessionActive && !power.locked
            && !(settings.pauseOnBattery && power.onBattery)
        let calm = power.lowPowerMode || power.runningHot || power.reduceMotion
        let config = StripConfig(palette: settings.palette,
                                 effect: calm ? .steady : settings.effect,
                                 size: settings.bulbSize,
                                 layering: settings.layering)
        // Snow first, so the lights end up in front of it. Snow is hidden, not frozen,
        // whenever the lights are held steady.
        snow.update(config: settings.snow ? SnowConfig(amount: settings.snowAmount, layering: settings.layering) : nil,
                    visible: visible && !calm)
        lights.update(enabled: settings.enabled, visible: visible, config: config)
        statusItem.button?.appearsDisabled = !settings.enabled && !settings.snow
    }

    // MARK: - Menu

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()

        menu.addItem(item("Lights On", #selector(toggleEnabled), on: settings.enabled))
        if let note = statusNote() {
            let n = NSMenuItem(title: note, action: nil, keyEquivalent: "")
            n.isEnabled = false
            menu.addItem(n)
        }
        menu.addItem(.separator())
        menu.addItem(choices("Colors", Palette.allCases, current: settings.palette, title: \.title,
                             action: #selector(pickPalette(_:))))
        menu.addItem(choices("Effect", Effect.allCases, current: settings.effect, title: \.title,
                             action: #selector(pickEffect(_:))))
        menu.addItem(choices("Bulb Size", BulbSize.allCases, current: settings.bulbSize, title: \.title,
                             action: #selector(pickSize(_:))))
        menu.addItem(.separator())
        menu.addItem(item("Snow", #selector(toggleSnow), on: settings.snow))
        menu.addItem(choices("Snowfall", SnowAmount.allCases, current: settings.snowAmount, title: \.title,
                             action: #selector(pickSnowAmount(_:))))
        menu.addItem(.separator())
        menu.addItem(choices("Show Lights & Snow", Layering.allCases, current: settings.layering, title: \.title,
                             action: #selector(pickLayering(_:))))
        menu.addItem(.separator())
        menu.addItem(item("Pause on Battery Power", #selector(toggleBattery), on: settings.pauseOnBattery))
        menu.addItem(item("Open at Login", #selector(toggleLogin), on: SMAppService.mainApp.status == .enabled))
        menu.addItem(.separator())
        menu.addItem(NSMenuItem(title: "Quit Garland", action: #selector(NSApplication.terminate(_:)),
                                keyEquivalent: "q"))
    }

    private func statusNote() -> String? {
        guard settings.enabled || settings.snow else { return nil }
        if settings.pauseOnBattery && power.onBattery { return "Paused while on battery" }
        if power.lowPowerMode { return "Low Power Mode: animation paused" }
        if power.runningHot { return "Mac is warm: animation paused" }
        if power.reduceMotion { return "Reduce Motion: animation paused" }
        return nil
    }

    private func item(_ title: String, _ action: Selector, on: Bool) -> NSMenuItem {
        let i = NSMenuItem(title: title, action: action, keyEquivalent: "")
        i.target = self
        i.state = on ? .on : .off
        return i
    }

    private func choices<T: RawRepresentable & Equatable>(
        _ title: String, _ all: [T], current: T, title label: (T) -> String, action: Selector
    ) -> NSMenuItem where T.RawValue == String {
        let sub = NSMenu()
        for option in all {
            let i = NSMenuItem(title: label(option), action: action, keyEquivalent: "")
            i.target = self
            i.representedObject = option.rawValue
            i.state = option == current ? .on : .off
            sub.addItem(i)
        }
        let parent = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        parent.submenu = sub
        return parent
    }

    private func value<T: RawRepresentable>(_ sender: NSMenuItem) -> T? where T.RawValue == String {
        guard let raw = sender.representedObject as? String else { return nil }
        return T(rawValue: raw)
    }

    @objc private func toggleEnabled() { settings.enabled.toggle() }
    @objc private func toggleBattery() { settings.pauseOnBattery.toggle() }
    @objc private func toggleSnow() { settings.snow.toggle() }
    @objc private func pickSnowAmount(_ s: NSMenuItem) { if let v: SnowAmount = value(s) { settings.snowAmount = v } }
    @objc private func pickPalette(_ s: NSMenuItem) { if let v: Palette = value(s) { settings.palette = v } }
    @objc private func pickEffect(_ s: NSMenuItem) { if let v: Effect = value(s) { settings.effect = v } }
    @objc private func pickSize(_ s: NSMenuItem) { if let v: BulbSize = value(s) { settings.bulbSize = v } }
    @objc private func pickLayering(_ s: NSMenuItem) { if let v: Layering = value(s) { settings.layering = v } }

    @objc private func toggleLogin() {
        let service = SMAppService.mainApp
        do {
            if service.status == .enabled {
                try service.unregister()
            } else {
                try service.register()
                if service.status == .requiresApproval { SMAppService.openSystemSettingsLoginItems() }
            }
        } catch {
            let alert = NSAlert()
            alert.messageText = "Couldn't change Open at Login"
            alert.informativeText = "\(error.localizedDescription)\n\nGarland needs to be in /Applications for this to work."
            NSApp.activate()
            alert.runModal()
        }
    }
}
