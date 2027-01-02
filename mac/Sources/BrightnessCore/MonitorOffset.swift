/// How much brighter or dimmer external monitors are than the scheduled brightness, in
/// percentage points, because the same percentage looks different on different screens.
public enum MonitorOffset {
    public static let range = -100...100

    public static func clamp(_ offset: Int) -> Int { min(max(offset, range.lowerBound), range.upperBound) }

    /// The offset stops at 1%. Only a brightness that is 0% itself gives 0%.
    public static func apply(_ offset: Int, to brightness: Int) -> Int {
        min(max(brightness + offset, min(brightness, 1)), ScheduleKind.brightness.range.upperBound)
    }

    public static func format(_ offset: Int) -> String {
        offset > 0 ? "+\(offset)%" : offset < 0 ? "\u{2212}\(-offset)%" : "0%"
    }
}
