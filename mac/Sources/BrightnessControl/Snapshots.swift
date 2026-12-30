import AppKit
import BrightnessCore
import SwiftUI

/// Draws the window to PNG files without showing it or touching the screens, to check the
/// design: `BrightnessControl --snapshot <folder>`.
@MainActor
enum Snapshots {
    static func write(to folder: URL) throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let model = AppModel()
        model.minute = 20 * 60 + 30
        model.brightness.use(try ScheduleFile.bundled(.brightness), minute: model.minute)
        model.color.use(try ScheduleFile.bundled(.color), minute: model.minute)

        try draw(ControlView(model: model), .darkAqua, to: folder.appendingPathComponent("window-dark.png"))
        try draw(ScheduleEditor(schedule: model.color.schedule) { _ in }, .darkAqua,
                 to: folder.appendingPathComponent("editor-dark.png"))
        model.nightShift = .scheduled
        model.brightness.isOverridden = true
        try draw(ControlView(model: model), .darkAqua, to: folder.appendingPathComponent("window-dark-night-shift.png"))
        try draw(ControlView(model: model), .aqua, to: folder.appendingPathComponent("window-light-night-shift.png"))
    }

    private static func draw(_ content: some View, _ appearance: NSAppearance.Name, to url: URL) throws {
        let view = NSHostingView(rootView: content.background(Color(nsColor: .windowBackgroundColor)))
        let window = NSWindow(contentRect: NSRect(origin: .zero, size: view.fittingSize), styleMask: .borderless,
                              backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.appearance = NSAppearance(named: appearance)
        window.contentView = view
        RunLoop.main.run(until: Date().addingTimeInterval(0.5))
        guard let bitmap = view.bitmapImageRepForCachingDisplay(in: view.bounds) else {
            throw CocoaError(.fileWriteUnknown)
        }
        view.cacheDisplay(in: view.bounds, to: bitmap)
        try bitmap.representation(using: .png, properties: [:])?.write(to: url)
    }
}
