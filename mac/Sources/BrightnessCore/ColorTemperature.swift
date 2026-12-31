import Foundation

public struct RGBGain: Equatable {
    public let red: Double
    public let green: Double
    public let blue: Double
}

public enum ColorTemperature {
    public static let neutral = 6500
    public static let warmest = 1900

    public static func clamp(_ kelvin: Int) -> Int {
        min(max(kelvin, warmest), neutral)
    }

    /// How much to scale each channel for a color temperature. 6500K is exactly (1, 1, 1).
    /// Uses Tanner Helland's fit of the blackbody curve, relative to its 6500K value.
    public static func gain(kelvin: Int) -> RGBGain {
        let value = channels(Double(clamp(kelvin)))
        let white = channels(Double(neutral))
        return RGBGain(red: 1, green: min(value.green / white.green, 1), blue: min(value.blue / white.blue, 1))
    }

    // Valid for 1900K...6600K, where red is always at full.
    private static func channels(_ kelvin: Double) -> (green: Double, blue: Double) {
        let t = kelvin / 100
        let green = 99.4708025861 * log(t) - 161.1195681661
        let blue = t <= 19 ? 0 : 138.5177312231 * log(t - 10) - 305.0447927307
        return (max(green, 0), max(blue, 0))
    }
}
