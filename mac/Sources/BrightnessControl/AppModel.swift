import AppKit
import BrightnessCore
import ServiceManagement

@MainActor
final class AppModel: ObservableObject {
    @Published private(set) var brightness = 100
    @Published private(set) var kelvin = ColorTemperature.neutral
    @Published private(set) var status = "Running"
    @Published var overrideSchedule = false {
        didSet { if !overrideSchedule { applySchedule() } }
    }
    @Published var includeBuiltIn: Bool {
        didSet {
            UserDefaults.standard.set(includeBuiltIn, forKey: Keys.includeBuiltIn)
            if includeBuiltIn { BuiltInDisplay.setBrightness(brightness) }
        }
    }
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
    }

    private let monitors = ExternalMonitors()
    private let tint: ScreenTint
    private var shownKelvin = ColorTemperature.neutral
    private var minuteTimer: Timer?
    private var fadeTimer: Timer?
    private var sliderTimer: Timer?

    init() {
        let defaults = UserDefaults.standard
        includeBuiltIn = defaults.object(forKey: Keys.includeBuiltIn) as? Bool ?? true
        let overlay = defaults.object(forKey: Keys.useOverlay) as? Bool
            ?? ScreenTint.needsOverlay(chip: ScreenTint.chip)
        useOverlay = overlay
        tint = ScreenTint(usesOverlay: overlay)
    }

    func start() {
        applySchedule()
        let timer = Timer(timeInterval: 60, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.refresh() }
        }
        RunLoop.main.add(timer, forMode: .common)
        minuteTimer = timer
    }

    func stop() {
        minuteTimer?.invalidate()
        fadeTimer?.invalidate()
        tint.reset()
    }

    /// Runs every minute, and after waking or a change of screens.
    func refresh() {
        if overrideSchedule {
            applyBrightness()
            tint.apply(shownKelvin)
        } else {
            applySchedule()
        }
    }

    // MARK: Schedule

    func applySchedule() {
        guard let text = try? String(contentsOf: ScheduleFile.url, encoding: .utf8) else {
            status = "Can't read the schedule file"
            return
        }
        let schedule = Schedule(text: text)
        if schedule.badLines.isEmpty {
            status = schedule.entries.isEmpty ? "The schedule is empty" : "Running"
        } else {
            let lines = schedule.badLines.map(String.init).joined(separator: ", ")
            status = "Running, but can't read schedule line \(lines)"
        }
        guard let entry = schedule.entry(at: Date()) else { return }

        sliderTimer?.invalidate()
        brightness = entry.brightness
        kelvin = entry.kelvin
        applyBrightness()
        fadeTint(to: entry.kelvin)
    }

    // MARK: Sliders

    func moveBrightness(to value: Int) {
        guard value != brightness else { return }
        brightness = value
        sliderTimer?.invalidate()
        let timer = Timer(timeInterval: 0.1, repeats: false) { [weak self] _ in
            MainActor.assumeIsolated { self?.applyBrightness() }
        }
        RunLoop.main.add(timer, forMode: .common)
        sliderTimer = timer
    }

    func moveKelvin(to value: Int) {
        guard value != kelvin else { return }
        fadeTimer?.invalidate()
        kelvin = value
        shownKelvin = value
        tint.apply(value)
    }

    // MARK: Applying

    private func applyBrightness() {
        monitors.setBrightness(brightness)
        if includeBuiltIn { BuiltInDisplay.setBrightness(brightness) }
    }

    /// Scheduled color changes ease in over three seconds.
    private func fadeTint(to target: Int) {
        fadeTimer?.invalidate()
        let start = shownKelvin
        guard start != target else { return tint.apply(target) }
        let steps = 60
        var step = 0
        let timer = Timer(timeInterval: 0.05, repeats: true) { [weak self] timer in
            MainActor.assumeIsolated {
                guard let self else { return timer.invalidate() }
                step += 1
                self.shownKelvin = start + (target - start) * step / steps
                self.tint.apply(self.shownKelvin)
                if step == steps { timer.invalidate() }
            }
        }
        RunLoop.main.add(timer, forMode: .common)
        fadeTimer = timer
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

    func openScheduleFile() {
        do {
            try ScheduleFile.createIfMissing()
            NSWorkspace.shared.open(ScheduleFile.url)
        } catch {
            NSAlert(error: error).runModal()
        }
    }
}

enum ScheduleFile {
    /// Outside the app, so that installing a new version keeps the user's schedule.
    static let url = FileManager.default.homeDirectoryForCurrentUser
        .appendingPathComponent("Library/Application Support/BrightnessControl/schedule.txt")

    static func createIfMissing() throws {
        let files = FileManager.default
        guard !files.fileExists(atPath: url.path) else { return }
        guard let bundled = Bundle.main.url(forResource: "schedule", withExtension: "txt") else {
            throw CocoaError(.fileNoSuchFile)
        }
        try files.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try files.copyItem(at: bundled, to: url)
    }
}
