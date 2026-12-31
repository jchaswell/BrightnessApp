import Foundation

public enum ScheduleKind: String, Sendable {
    case brightness, color

    public var fileName: String { self == .brightness ? "schedule.txt" : "color-schedule.txt" }

    public var range: ClosedRange<Int> {
        self == .brightness ? 0...100 : ColorTemperature.warmest...ColorTemperature.neutral
    }

    /// The value to use when nothing is scheduled.
    public var defaultValue: Int { range.upperBound }

    public func format(_ value: Int) -> String { self == .brightness ? "\(value)%" : "\(value)K" }

    func parse(_ text: Substring) -> Int? {
        guard let value = Int(text) else { return nil }
        switch self {
        case .brightness: return range.contains(value) ? value : nil
        case .color: return value >= 1000 ? ColorTemperature.clamp(value) : nil
        }
    }

    var header: String {
        switch self {
        case .brightness:
            return "# Schedule format: HHMM brightness\n# Example: 0800 100 means 8:00 AM at 100% brightness\n"
        case .color:
            return "# Schedule format: HHMM color_temperature\n"
                + "# Example: 2000 3800 means 8:00 PM at 3800K. 6500 is normal, 1900 is the warmest.\n"
        }
    }
}

public struct ScheduleEntry: Equatable, Sendable {
    public var minuteOfDay: Int
    public var value: Int

    public init(minuteOfDay: Int, value: Int) {
        self.minuteOfDay = minuteOfDay
        self.value = value
    }
}

/// Times of day and the value that starts at each. Stored as `HHMM value` lines, the
/// format the Windows app reads for brightness.
public struct Schedule: Equatable, Sendable {
    public let kind: ScheduleKind
    public private(set) var entries: [ScheduleEntry]
    /// 1-based numbers of lines that could not be read.
    public private(set) var badLines: [Int] = []

    public init(kind: ScheduleKind, entries: [ScheduleEntry]) {
        self.kind = kind
        self.entries = entries.sorted { $0.minuteOfDay < $1.minuteOfDay }
    }

    public init(kind: ScheduleKind, text: String) {
        var entries: [ScheduleEntry] = []
        var badLines: [Int] = []
        for (index, parts) in Self.rows(text) {
            if parts.count >= 2, let minute = Self.minuteOfDay(parts[0]), let value = kind.parse(parts[1]) {
                entries.append(ScheduleEntry(minuteOfDay: minute, value: value))
            } else {
                badLines.append(index)
            }
        }
        self.init(kind: kind, entries: entries)
        self.badLines = badLines
    }

    /// Splits a file from version 1, which had the color temperature as a third
    /// column. Nil if the file has no such column. Smaller third values are strays
    /// that the Windows app ignores, not colors.
    public static func splitCombined(_ text: String) -> (brightness: Schedule, color: Schedule)? {
        let brightness = Schedule(kind: .brightness, text: text)
        var colors: [ScheduleEntry] = []
        for (_, parts) in rows(text) where parts.count >= 3 {
            guard let minute = minuteOfDay(parts[0]), let kelvin = ScheduleKind.color.parse(parts[2]) else { continue }
            colors.append(ScheduleEntry(minuteOfDay: minute, value: kelvin))
        }
        guard !colors.isEmpty, brightness.badLines.isEmpty else { return nil }
        return (brightness, Schedule(kind: .color, entries: colors))
    }

    public var text: String {
        kind.header + entries.map {
            String(format: "%02d%02d %d\n", $0.minuteOfDay / 60, $0.minuteOfDay % 60, $0.value)
        }.joined()
    }

    /// The latest entry at or before the given time, wrapping to the last entry of
    /// the previous day. Nil when the schedule is empty.
    public func entry(atMinute minute: Int) -> ScheduleEntry? {
        entries.last { $0.minuteOfDay <= minute } ?? entries.last
    }

    /// The next entry with a different value, wrapping to the next day.
    public func nextChange(afterMinute minute: Int) -> ScheduleEntry? {
        guard let current = entry(atMinute: minute) else { return nil }
        let upcoming = entries.filter { $0.minuteOfDay > minute } + entries.filter { $0.minuteOfDay <= minute }
        return upcoming.first { $0.value != current.value }
    }

    private static func rows(_ text: String) -> [(line: Int, parts: [Substring])] {
        // Not `.newlines`, which would count a Windows line ending as two lines.
        text.replacingOccurrences(of: "\r\n", with: "\n").components(separatedBy: "\n").enumerated()
            .compactMap { index, line in
                let parts = line.prefix { $0 != "#" }.split(whereSeparator: \.isWhitespace)
                return parts.isEmpty ? nil : (index + 1, parts)
            }
    }

    private static func minuteOfDay(_ text: Substring) -> Int? {
        guard text.count == 2 || text.count == 4, text.allSatisfy({ $0.isASCII && $0.isNumber }),
              let hour = Int(text.prefix(2)), (0...23).contains(hour)
        else { return nil }
        let minute = Int(text.dropFirst(2)) ?? 0
        return (0...59).contains(minute) ? hour * 60 + minute : nil
    }
}
