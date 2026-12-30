import BrightnessCore
import Foundation

/// Brightness or color temperature: its schedule, and the value in use now.
@MainActor
final class Channel: ObservableObject {
    let kind: ScheduleKind
    @Published private(set) var value: Int
    @Published private(set) var schedule: Schedule
    @Published private(set) var problem: String?
    @Published var isOverridden = false {
        didSet { if isOverridden != oldValue { onOverrideChange() } }
    }
    var onOverrideChange: () -> Void = {}

    init(kind: ScheduleKind) {
        self.kind = kind
        value = kind.defaultValue
        schedule = Schedule(kind: kind, entries: [])
    }

    /// Reads the schedule again, in case the file was edited, and follows it unless overridden.
    func update(minute: Int) {
        do {
            use(try ScheduleFile.load(kind), minute: minute)
        } catch {
            problem = "Can't read \(kind.fileName)"
        }
    }

    func use(_ schedule: Schedule, minute: Int) {
        if schedule != self.schedule { self.schedule = schedule }
        let lines = schedule.badLines.map(String.init).joined(separator: ", ")
        problem = lines.isEmpty ? nil : "Can't read line \(lines) of \(kind.fileName)"
        if !isOverridden, let entry = schedule.entry(atMinute: minute) { value = entry.value }
    }

    func setValue(_ value: Int) {
        self.value = min(max(value, kind.range.lowerBound), kind.range.upperBound)
    }
}
