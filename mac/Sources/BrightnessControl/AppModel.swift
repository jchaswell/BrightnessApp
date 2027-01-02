import AppKit
import BrightnessCore
import CPrivateDisplay
import ServiceManagement

@MainActor
final class AppModel: ObservableObject {
    enum NightShift {
        case off, scheduled, on

        /// Scheduled counts too: Night Shift would otherwise start on top of our tint.
        static func current() -> NightShift {
            let state = NightShiftRead()
            return state.on ? .on : state.scheduled ? .scheduled : .off
        }
    }

    let brightness = Channel(kind: .brightness)
    let color = Channel(kind: .color)
    @Published var nightShift = NightShift.off
    @Published var minute = 0
    @Published var includeBuiltIn: Bool {
        didSet {
            UserDefaults.standard.set(includeBuiltIn, forKey: Keys.includeBuiltIn)
            if includeBuiltIn { BuiltInDisplay.setBrightness(brightness.value) }
        }
    }
    @Published private(set) var monitorOffset: Int
    @Published var useOverlay: Bool {
        didSet {
            UserDefaults.standard.set(useOverlay, forKey: Keys.useOverlay)
            tint.usesOverlay = useOverlay
        }
    }
    @Published private(set) var startsAtLogin = SMAppService.mainApp.status == .enabled

    private enum Keys {
        static let includeBuiltIn = "includeBuiltInScreen"
        static let useOverlay = "useOverlayTint"
        static let monitorOffset = "externalMonitorOffset"
    }

    /// This Mac ignores color tables, so the overlay is the only tint and not a choice.
    let needsOverlay: Bool
    private let monitors = ExternalMonitors()
    private let tint: ScreenTint
    private var shownKelvin = ColorTemperature.neutral
    private var minuteTimer: Timer?
    private var fadeTimer: Timer?
    private var sliderTimer: Timer?

    init() {
        let defaults = UserDefaults.standard
        includeBuiltIn = defaults.object(forKey: Keys.includeBuiltIn) as? Bool ?? true
        monitorOffset = MonitorOffset.clamp(defaults.integer(forKey: Keys.monitorOffset))
        let needsOverlay = ScreenTint.needsOverlay(chip: ScreenTint.chip)
        self.needsOverlay = needsOverlay
        let overlay = needsOverlay || defaults.bool(forKey: Keys.useOverlay)
        useOverlay = overlay
        tint = ScreenTint(usesOverlay: overlay)
    }

    func start() {
        brightness.onOverrideChange = { [weak self] in self?.refresh() }
        color.onOverrideChange = { [weak self] in self?.refresh() }
        NightShiftObserve { [weak self] in
            DispatchQueue.main.async { self?.applyColor() }
        }
        refresh()
        minuteTimer = schedule(every: 60) { [weak self] _ in self?.refresh() }
    }

    func stop() {
        minuteTimer?.invalidate()
        fadeTimer?.invalidate()
        tint.reset()
    }

    /// Runs every minute, and after waking or a change of screens.
    func refresh() {
        let time = Calendar.current.dateComponents([.hour, .minute], from: Date())
        minute = (time.hour ?? 0) * 60 + (time.minute ?? 0)
        brightness.update(minute: minute)
        color.update(minute: minute)
        sliderTimer?.invalidate()
        applyBrightness()
        applyColor()
    }

    // MARK: Changes from the window

    func moveSlider(_ channel: Channel, to value: Int) {
        guard value != channel.value else { return }
        channel.setValue(value)
        if channel === color { return applyColor(fading: false) }
        applyBrightnessSoon()
    }

    func setMonitorOffset(_ offset: Int) {
        let offset = MonitorOffset.clamp(offset)
        guard offset != monitorOffset else { return }
        monitorOffset = offset
        UserDefaults.standard.set(offset, forKey: Keys.monitorOffset)
        applyBrightnessSoon()
    }

    func save(_ schedule: Schedule) throws {
        try ScheduleFile.save(schedule)
        refresh()
    }

    // MARK: Applying

    /// Waits for a pause in the dragging, because monitors are slow to respond.
    private func applyBrightnessSoon() {
        sliderTimer?.invalidate()
        sliderTimer = schedule(every: 0.1, repeats: false) { [weak self] _ in self?.applyBrightness() }
    }

    private func applyBrightness() {
        monitors.setBrightness(MonitorOffset.apply(monitorOffset, to: brightness.value))
        if includeBuiltIn { BuiltInDisplay.setBrightness(brightness.value) }
    }

    /// Every color change comes through here, so Night Shift is checked before each one.
    private func applyColor(fading: Bool = true) {
        let current = NightShift.current()
        if current != nightShift { nightShift = current }
        let target = current == .off ? color.value : ColorTemperature.neutral

        fadeTimer?.invalidate()
        let start = shownKelvin
        guard fading, start != target else {
            shownKelvin = target
            return tint.apply(target)
        }
        // Scheduled changes ease in over three seconds.
        let steps = 60
        var step = 0
        fadeTimer = schedule(every: 0.05) { [weak self] timer in
            guard let self else { return timer.invalidate() }
            step += 1
            self.shownKelvin = start + (target - start) * step / steps
            self.tint.apply(self.shownKelvin)
            if step == steps { timer.invalidate() }
        }
    }

    private func schedule(every interval: TimeInterval, repeats: Bool = true,
                          _ action: @escaping @MainActor (Timer) -> Void) -> Timer {
        let timer = Timer(timeInterval: interval, repeats: repeats) { timer in
            MainActor.assumeIsolated { action(timer) }
        }
        // Keeps running while a menu is open or a slider is dragged.
        RunLoop.main.add(timer, forMode: .common)
        return timer
    }

    // MARK: Settings

    func setStartsAtLogin(_ enabled: Bool) {
        do {
            if enabled { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
        } catch {
            NSAlert(error: error).runModal()
        }
        startsAtLogin = SMAppService.mainApp.status == .enabled
        if SMAppService.mainApp.status == .requiresApproval { SMAppService.openSystemSettingsLoginItems() }
    }
}
