import AppKit
import IOKit.ps

/// Watches the system for reasons to hide or calm the lights. Everything is
/// event-driven: no polling timers.
@MainActor
final class PowerMonitor {
    var onChange: (() -> Void)?

    private(set) var screensAsleep = false
    private(set) var sessionActive = true
    private(set) var locked = false
    private(set) var onBattery = false

    var lowPowerMode: Bool { ProcessInfo.processInfo.isLowPowerModeEnabled }
    var runningHot: Bool {
        let s = ProcessInfo.processInfo.thermalState
        return s == .serious || s == .critical
    }
    var reduceMotion: Bool { NSWorkspace.shared.accessibilityDisplayShouldReduceMotion }

    private var tokens: [(NotificationCenter, NSObjectProtocol)] = []
    private var powerSource: CFRunLoopSource?

    func start() {
        let ws = NSWorkspace.shared.notificationCenter
        observe(ws, NSWorkspace.screensDidSleepNotification) { $0.screensAsleep = true }
        observe(ws, NSWorkspace.screensDidWakeNotification) { $0.screensAsleep = false }
        observe(ws, NSWorkspace.sessionDidResignActiveNotification) { $0.sessionActive = false }
        observe(ws, NSWorkspace.sessionDidBecomeActiveNotification) { $0.sessionActive = true }
        observe(ws, NSWorkspace.accessibilityDisplayOptionsDidChangeNotification) { _ in }

        let nc = NotificationCenter.default
        observe(nc, .NSProcessInfoPowerStateDidChange) { _ in }
        observe(nc, ProcessInfo.thermalStateDidChangeNotification) { _ in }

        // There is no public screen-lock API. These distributed notifications are
        // undocumented but long-standing; sleep and session events cover us if they go away.
        let dnc = DistributedNotificationCenter.default()
        observe(dnc, Notification.Name("com.apple.screenIsLocked")) { $0.locked = true }
        observe(dnc, Notification.Name("com.apple.screenIsUnlocked")) { $0.locked = false }

        onBattery = Self.readOnBattery()
        let context = Unmanaged.passUnretained(self).toOpaque()
        if let source = IOPSNotificationCreateRunLoopSource({ ctx in
            guard let ctx else { return }
            let monitor = Unmanaged<PowerMonitor>.fromOpaque(ctx).takeUnretainedValue()
            MainActor.assumeIsolated {
                monitor.onBattery = PowerMonitor.readOnBattery()
                monitor.onChange?()
            }
        }, context)?.takeRetainedValue() {
            CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
            powerSource = source
        }
    }

    private static func readOnBattery() -> Bool {
        guard let type = IOPSGetProvidingPowerSourceType(nil)?.takeUnretainedValue() else { return false }
        return (type as String) == kIOPMBatteryPowerKey
    }

    private func observe(_ center: NotificationCenter, _ name: Notification.Name,
                         _ update: @escaping @MainActor @Sendable (PowerMonitor) -> Void) {
        let token = center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                update(self)
                self.onChange?()
            }
        }
        tokens.append((center, token))
    }
}
