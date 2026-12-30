// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "BrightnessControl",
    platforms: [.macOS(.v13)],
    targets: [
        // Pure logic, no display access: schedule, color math, DDC packets.
        .target(name: "BrightnessCore"),
        // The private macOS calls for DDC on Apple Silicon and for Night Shift.
        .target(name: "CPrivateDisplay", linkerSettings: [.linkedFramework("IOKit")]),
        .executableTarget(name: "BrightnessControl", dependencies: ["BrightnessCore", "CPrivateDisplay"]),
        .testTarget(name: "BrightnessCoreTests", dependencies: ["BrightnessCore"]),
    ]
)
