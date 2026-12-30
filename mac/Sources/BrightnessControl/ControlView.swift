import BrightnessCore
import SwiftUI

struct ControlView: View {
    @ObservedObject var model: AppModel

    var body: some View {
        VStack(alignment: .leading, spacing: 22) {
            Text("Status: \(model.status)")
                .foregroundStyle(model.status == "Running" ? Color.green : Color.orange)

            VStack(alignment: .leading, spacing: 4) {
                Text("Brightness: \(model.brightness)%")
                HStack(spacing: 20) {
                    Slider(value: brightness, in: 0...100).frame(width: 250)
                        .accessibilityLabel("Brightness")
                    Toggle("Override Schedule?", isOn: $model.overrideSchedule)
                }
            }

            VStack(alignment: .leading, spacing: 4) {
                Text("Color temperature: \(String(model.kelvin))K")
                HStack(spacing: 20) {
                    Slider(value: kelvin, in: Double(ColorTemperature.warmest)...Double(ColorTemperature.neutral))
                        .frame(width: 250)
                        .accessibilityLabel("Color temperature")
                    Text("Warmer to the left").foregroundStyle(.secondary)
                }
            }

            VStack(alignment: .leading, spacing: 8) {
                Toggle("Include the MacBook's own screen in brightness", isOn: $model.includeBuiltIn)
                Toggle("Start at login",
                       isOn: Binding(get: { model.startsAtLogin }, set: { model.setStartsAtLogin($0) }))
                Toggle("Tint with an overlay (use if the colors don't change)", isOn: $model.useOverlay)
            }

            Button("Open Schedule File") { model.openScheduleFile() }
        }
        .padding(24)
        .frame(width: 500, alignment: .leading)
    }

    private var brightness: Binding<Double> {
        Binding(get: { Double(model.brightness) }, set: { model.moveBrightness(to: Int($0.rounded())) })
    }

    private var kelvin: Binding<Double> {
        // Steps of 50K keep the number readable.
        Binding(get: { Double(model.kelvin) }, set: { model.moveKelvin(to: Int(($0 / 50).rounded()) * 50) })
    }
}
