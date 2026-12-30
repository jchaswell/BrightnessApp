import Foundation

public struct ScheduleEntry: Equatable {
    public let minuteOfDay: Int
    public let brightness: Int
    public let kelvin: Int
}

/// The same `HHMM brightness` file the Windows app reads, plus an optional third
/// column with a color temperature in kelvin.
public struct Schedule: Equatable {
    public private(set) var entries: [ScheduleEntry] = []
    /// 1-based numbers of lines that could not be read.
    public private(set) var badLines: [Int] = []

    public init(text: String) {
        for (index, rawLine) in text.components(separatedBy: .newlines).enumerated() {
            let line = rawLine.prefix { $0 != "#" }
            let parts = line.split(whereSeparator: \.isWhitespace)
            if parts.isEmpty { continue }

            guard parts.count >= 2,
                  let minute = Self.minuteOfDay(parts[0]),
                  let brightness = Int(parts[1]), (0...100).contains(brightness)
            else {
                badLines.append(index + 1)
                continue
            }

            // Windows ignores extra columns, so existing files can hold stray values
            // there. Only a plausible kelvin value counts as a color temperature.
            var kelvin = ColorTemperature.neutral
            if parts.count >= 3, let value = Int(parts[2]), value >= 1000 {
                kelvin = ColorTemperature.clamp(value)
            }
            entries.append(ScheduleEntry(minuteOfDay: minute, brightness: brightness, kelvin: kelvin))
        }
        entries.sort { $0.minuteOfDay < $1.minuteOfDay }
    }

    /// The latest entry at or before the given time, wrapping to the last entry of
    /// the previous day. Nil when the schedule is empty.
    public func entry(atMinute minute: Int) -> ScheduleEntry? {
        entries.last { $0.minuteOfDay <= minute } ?? entries.last
    }

    public func entry(at date: Date, calendar: Calendar = .current) -> ScheduleEntry? {
        let parts = calendar.dateComponents([.hour, .minute], from: date)
        return entry(atMinute: (parts.hour ?? 0) * 60 + (parts.minute ?? 0))
    }

    private static func minuteOfDay(_ text: Substring) -> Int? {
        guard text.count == 2 || text.count == 4, text.allSatisfy({ $0.isASCII && $0.isNumber }),
              let hour = Int(text.prefix(2)), (0...23).contains(hour)
        else { return nil }
        let minute = Int(text.dropFirst(2)) ?? 0
        return (0...59).contains(minute) ? hour * 60 + minute : nil
    }
}
