import AppKit
import BrightnessCore

/// Applies a color temperature to every screen.
///
/// The normal way is the display's color table, as f.lux does. On M5 Pro, M5 Max and
/// MacBook Neo, macOS accepts a table but does not show it (Apple forum thread 819331),
/// so there a click-through window multiplies the screen by the tint instead.
@MainActor
final class ScreenTint {
    private struct Table {
        var red, green, blue: [CGGammaValue]
    }

    private var baseTables: [CGDirectDisplayID: Table] = [:]
    private var overlays: [NSWindow] = []
    private var kelvin = ColorTemperature.neutral
    private var layout: [String] = []
    private var tablesChanged = false

    var usesOverlay: Bool {
        didSet {
            guard usesOverlay != oldValue else { return }
            reset()
            apply(kelvin)
        }
    }

    init(usesOverlay: Bool) {
        self.usesOverlay = usesOverlay
    }

    nonisolated static var chip: String {
        var size = 0
        sysctlbyname("machdep.cpu.brand_string", nil, &size, nil, 0)
        guard size > 0 else { return "unknown" }
        var name = [CChar](repeating: 0, count: size)
        sysctlbyname("machdep.cpu.brand_string", &name, &size, nil, 0)
        return String(cString: name)
    }

    nonisolated static func needsOverlay(chip: String) -> Bool {
        ["M5 Pro", "M5 Max", "A18 Pro"].contains { chip.contains($0) }
    }

    func apply(_ kelvin: Int) {
        self.kelvin = kelvin
        refreshLayout()
        // Without a tint, leave the screens alone, so that Night Shift can have them.
        guard kelvin < ColorTemperature.neutral else { return reset() }
        if usesOverlay { applyOverlay() } else { applyTables() }
    }

    func reset() {
        if tablesChanged { CGDisplayRestoreColorSyncSettings() }
        tablesChanged = false
        removeOverlays()
    }

    /// Forget per-screen state when screens were added, removed or rearranged.
    private func refreshLayout() {
        let current = NSScreen.screens.map { "\($0.displayID) \($0.frame)" }
        guard current != layout else { return }
        layout = current
        reset()
        baseTables = [:]
    }

    // MARK: Color table

    private func applyTables() {
        let gain = ColorTemperature.gain(kelvin: kelvin)
        tablesChanged = true
        for id in Displays.active() {
            // Scale the screen's own calibration rather than replace it.
            guard let base = baseTables[id] ?? Self.readTable(id) else { continue }
            baseTables[id] = base
            let red = base.red.map { $0 * Float(gain.red) }
            let green = base.green.map { $0 * Float(gain.green) }
            let blue = base.blue.map { $0 * Float(gain.blue) }
            CGSetDisplayTransferByTable(id, UInt32(red.count), red, green, blue)
        }
    }

    private static func readTable(_ id: CGDirectDisplayID) -> Table? {
        let capacity = CGDisplayGammaTableCapacity(id)
        guard capacity > 0 else { return nil }
        var table = Table(red: .init(repeating: 0, count: Int(capacity)),
                          green: .init(repeating: 0, count: Int(capacity)),
                          blue: .init(repeating: 0, count: Int(capacity)))
        var count: UInt32 = 0
        guard CGGetDisplayTransferByTable(id, capacity, &table.red, &table.green, &table.blue, &count) == .success,
              count > 0 else { return nil }
        table.red.removeLast(Int(capacity - count))
        table.green.removeLast(Int(capacity - count))
        table.blue.removeLast(Int(capacity - count))
        return table
    }

    /// The brightest output of each channel, for `--diagnose`.
    static func describeTable(_ id: CGDirectDisplayID) -> String {
        guard let table = readTable(id), let red = table.red.last, let green = table.green.last,
              let blue = table.blue.last else { return "no color table" }
        return String(format: "color table peak R %.2f G %.2f B %.2f", red, green, blue)
    }

    // MARK: Overlay

    private func applyOverlay() {
        if overlays.isEmpty { overlays = NSScreen.screens.map(Self.makeOverlay) }
        let gain = ColorTemperature.gain(kelvin: kelvin)
        let color = CGColor(srgbRed: gain.red, green: gain.green, blue: gain.blue, alpha: 1)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        for window in overlays { window.contentView?.layer?.backgroundColor = color }
        CATransaction.commit()
    }

    private func removeOverlays() {
        overlays.forEach { $0.close() }
        overlays = []
    }

    private static func makeOverlay(on screen: NSScreen) -> NSWindow {
        let window = NSWindow(contentRect: screen.frame, styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.isOpaque = false
        window.backgroundColor = .clear
        window.hasShadow = false
        window.ignoresMouseEvents = true
        window.animationBehavior = .none
        window.level = .screenSaver
        window.collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle]
        // Keep the tint out of screenshots, as it is with the color table.
        if ProcessInfo.processInfo.environment["BRIGHTNESS_CAPTURE_TINT"] == nil { window.sharingType = .none }

        let view = NSView(frame: NSRect(origin: .zero, size: screen.frame.size))
        view.wantsLayer = true
        view.layer?.compositingFilter = "multiply"
        window.contentView = view
        window.setFrame(screen.frame, display: true)
        window.orderFrontRegardless()
        return window
    }
}

extension NSScreen {
    var displayID: CGDirectDisplayID {
        (deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value ?? 0
    }
}
