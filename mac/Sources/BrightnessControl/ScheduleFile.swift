import BrightnessCore
import Foundation

enum ScheduleFile {
    /// Outside the app, so that installing a new version keeps the user's schedules.
    static let folder = FileManager.default.homeDirectoryForCurrentUser
        .appendingPathComponent("Library/Application Support/BrightnessControl")

    static func url(_ kind: ScheduleKind) -> URL { folder.appendingPathComponent(kind.fileName) }

    static func load(_ kind: ScheduleKind) throws -> Schedule {
        Schedule(kind: kind, text: try String(contentsOf: url(kind), encoding: .utf8))
    }

    static func save(_ schedule: Schedule) throws {
        try schedule.text.write(to: url(schedule.kind), atomically: true, encoding: .utf8)
    }

    static func bundled(_ kind: ScheduleKind) throws -> Schedule {
        guard let url = Bundle.main.url(forResource: kind.fileName, withExtension: nil) else {
            throw CocoaError(.fileNoSuchFile)
        }
        return Schedule(kind: kind, text: try String(contentsOf: url, encoding: .utf8))
    }

    /// Splits a version 1 file in two, and fills in the default for any missing schedule.
    static func prepare() throws {
        let files = FileManager.default
        try files.createDirectory(at: folder, withIntermediateDirectories: true)
        let brightness = url(.brightness)
        if !files.fileExists(atPath: url(.color).path), files.fileExists(atPath: brightness.path),
           let split = Schedule.splitCombined(try String(contentsOf: brightness, encoding: .utf8)) {
            let backup = folder.appendingPathComponent("schedule-version-1.txt")
            if !files.fileExists(atPath: backup.path) { try files.copyItem(at: brightness, to: backup) }
            try save(split.color)
            try save(split.brightness)
        }
        for kind in [ScheduleKind.brightness, .color] where !files.fileExists(atPath: url(kind).path) {
            try save(bundled(kind))
        }
    }
}
