import CoreGraphics
import Darwin

/// Sets the backlight of the MacBook's own screen, which has no DDC. macOS offers no
/// public call for this, so it is looked up at run time and skipped if it is missing.
enum BuiltInDisplay {
    private typealias SetBrightness = @convention(c) (CGDirectDisplayID, Float) -> Int32
    private typealias GetBrightness = @convention(c) (CGDirectDisplayID, UnsafeMutablePointer<Float>) -> Int32

    private static let framework = dlopen(
        "/System/Library/PrivateFrameworks/DisplayServices.framework/DisplayServices", RTLD_NOW)
    private static let setter = dlsym(framework, "DisplayServicesSetBrightness")
        .map { unsafeBitCast($0, to: SetBrightness.self) }
    private static let getter = dlsym(framework, "DisplayServicesGetBrightness")
        .map { unsafeBitCast($0, to: GetBrightness.self) }

    static var id: CGDirectDisplayID? { Displays.active().first { CGDisplayIsBuiltin($0) != 0 } }

    static func setBrightness(_ percent: Int) {
        guard let id, let setter else { return }
        // Zero turns this backlight off completely, unlike on most monitors.
        _ = setter(id, Float(max(percent, 1)) / 100)
    }

    static func describe() -> String {
        guard let id else { return "none active" }
        var value: Float = 0
        guard let getter, setter != nil, getter(id, &value) == 0 else { return "found, brightness not adjustable" }
        return "brightness \(Int((value * 100).rounded()))%"
    }
}

enum Displays {
    static func active() -> [CGDirectDisplayID] {
        var ids = [CGDirectDisplayID](repeating: 0, count: 16)
        var count: UInt32 = 0
        guard CGGetActiveDisplayList(16, &ids, &count) == .success else { return [] }
        return Array(ids.prefix(Int(count)))
    }
}
