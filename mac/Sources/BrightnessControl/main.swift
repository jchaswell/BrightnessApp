import AppKit

if CommandLine.arguments.contains("--diagnose") {
    let chip = ScreenTint.chip
    print("Chip: \(chip)")
    print("macOS: \(ProcessInfo.processInfo.operatingSystemVersionString)")
    print("Default tint: \(ScreenTint.needsOverlay(chip: chip) ? "overlay" : "color table")")
    print("Built-in screen: \(BuiltInDisplay.describe())")
    for id in Displays.active() {
        print("Display \(id): \(MainActor.assumeIsolated { ScreenTint.describeTable(id) })")
    }
    let monitors = ExternalMonitors.describe()
    print("External monitors with a DDC channel: \(monitors.count)")
    for line in monitors { print("- \(line)") }
    exit(0)
}

let app = NSApplication.shared
let delegate = MainActor.assumeIsolated { AppDelegate() }
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
