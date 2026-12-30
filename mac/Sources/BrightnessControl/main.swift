import AppKit
import CPrivateDisplay

if CommandLine.arguments.contains("--diagnose") {
    let chip = ScreenTint.chip
    print("Chip: \(chip)")
    print("macOS: \(ProcessInfo.processInfo.operatingSystemVersionString)")
    print("Default tint: \(ScreenTint.needsOverlay(chip: chip) ? "overlay" : "color table")")
    print("Built-in screen: \(BuiltInDisplay.describe())")
    for id in Displays.active() {
        print("Display \(id): \(MainActor.assumeIsolated { ScreenTint.describeTable(id) })")
    }
    let nightShift = NightShiftRead()
    print("Night Shift: " + (nightShift.readable ? "on \(nightShift.on), scheduled \(nightShift.scheduled)" : "can't be read"))
    let monitors = ExternalMonitors.describe()
    print("External monitors with a DDC channel: \(monitors.count)")
    for line in monitors { print("- \(line)") }
    exit(0)
}

let app = NSApplication.shared
if let flag = CommandLine.arguments.firstIndex(of: "--snapshot"), flag + 1 < CommandLine.arguments.count {
    let folder = URL(fileURLWithPath: CommandLine.arguments[flag + 1])
    try MainActor.assumeIsolated { try Snapshots.write(to: folder) }
    exit(0)
}
let delegate = MainActor.assumeIsolated { AppDelegate() }
app.delegate = delegate
app.setActivationPolicy(.regular)
app.run()
