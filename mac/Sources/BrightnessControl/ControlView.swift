import BrightnessCore
import SwiftUI

struct ControlView: View {
    @ObservedObject var model: AppModel

    var body: some View {
        VStack(spacing: 14) {
            ChannelCard(channel: model.brightness, model: model)
            ChannelCard(channel: model.color, model: model)
            settings
        }
        .padding(20)
        .frame(width: 460)
        .background(Color(nsColor: .windowBackgroundColor))
    }

    private var settings: some View {
        VStack(spacing: 10) {
            SettingRow("Start at login", isOn: Binding(get: { model.startsAtLogin },
                                                       set: { model.setStartsAtLogin($0) }))
            Divider()
            SettingRow("Dim the MacBook's own screen", isOn: $model.includeBuiltIn)
            Divider()
            MonitorOffsetRow(brightness: model.brightness, model: model)
            if !model.needsOverlay {
                Divider()
                SettingRow("Tint with an overlay", detail: "Turn on if the colors don't change",
                           isOn: $model.useOverlay)
            }
        }
        .card()
    }
}

private struct SettingRow: View {
    let title: String
    let detail: String?
    @Binding var isOn: Bool

    init(_ title: String, detail: String? = nil, isOn: Binding<Bool>) {
        self.title = title
        self.detail = detail
        _isOn = isOn
    }

    var body: some View {
        Toggle(isOn: $isOn) {
            VStack(alignment: .leading, spacing: 1) {
                Text(title)
                if let detail { Text(detail).font(.caption).foregroundStyle(.secondary) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .toggleStyle(.switch)
        .controlSize(.small)
    }
}

private struct MonitorOffsetRow: View {
    @ObservedObject var brightness: Channel
    @ObservedObject var model: AppModel

    var body: some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 1) {
                Text("External monitor offset")
                Text("Monitors now at \(MonitorOffset.apply(model.monitorOffset, to: brightness.value))%")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }
            .fixedSize()
            Slider(value: Binding(get: { Double(model.monitorOffset) },
                                  set: { model.setMonitorOffset(Int($0.rounded())) }),
                   in: Double(MonitorOffset.range.lowerBound)...Double(MonitorOffset.range.upperBound)) {
                Text("External monitor offset")
            }
            .labelsHidden()
            .controlSize(.small)
            // The slider alone is too coarse for single steps.
            Stepper(value: Binding(get: { model.monitorOffset }, set: { model.setMonitorOffset($0) }),
                    in: MonitorOffset.range) {
                Text(MonitorOffset.format(model.monitorOffset))
                    .monospacedDigit()
                    .frame(width: 48, alignment: .trailing)
            }
            .controlSize(.small)
            .fixedSize()
        }
    }
}

// MARK: Brightness and color cards

struct ChannelCard: View {
    @ObservedObject var channel: Channel
    @ObservedObject var model: AppModel
    @State private var isEditing = false

    private var style: ChannelStyle { ChannelStyle(kind: channel.kind) }
    private var isPaused: Bool { channel.kind == .color && model.nightShift != .off }
    /// All text but the Night Shift note goes grey while Night Shift has the color.
    private var textColor: Color { isPaused ? .secondary : .primary }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            header
            if isPaused { nightShiftNote }
            VStack(spacing: 14) {
                GradientSlider(title: style.title, value: channel.value, kind: channel.kind) {
                    model.moveSlider(channel, to: $0)
                }
                DayChart(schedule: channel.schedule, minute: model.minute)
            }
            .compositingGroup()
            .opacity(isPaused ? 0.35 : 1)
            .disabled(isPaused)
            HStack {
                Toggle(isOn: $channel.isOverridden) { Text("Override schedule").foregroundStyle(textColor) }
                    .toggleStyle(.switch)
                    .controlSize(.small)
                    .disabled(isPaused)
                Spacer()
                Button { isEditing = true } label: { Text("Edit Schedule…").foregroundStyle(textColor) }
            }
        }
        .card()
        .sheet(isPresented: $isEditing) {
            ScheduleEditor(schedule: channel.schedule) { try model.save($0) }
        }
    }

    private var header: some View {
        HStack(spacing: 12) {
            Image(systemName: style.symbol)
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 36, height: 36)
                .background(style.badge, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(style.title).font(.headline).foregroundStyle(textColor)
                Text(status.text).font(.caption).foregroundStyle(status.isWarning ? Color.warning : Color.secondary)
            }
            Spacer()
            Text(isPaused ? "Off" : channel.kind.format(channel.value))
                .font(.system(size: 28, weight: .semibold, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(textColor)
        }
    }

    private var status: (text: String, isWarning: Bool) {
        if isPaused { return ("Paused for Night Shift", false) }
        if let problem = channel.problem { return (problem, true) }
        if channel.isOverridden { return ("Schedule off until you turn off override", true) }
        guard let next = channel.schedule.nextChange(afterMinute: model.minute) else {
            return (channel.schedule.entries.isEmpty ? "Nothing scheduled" : "Same all day", false)
        }
        return ("\(channel.kind.format(next.value)) at \(clockTime(next.minuteOfDay))", false)
    }

    private var nightShiftNote: some View {
        HStack(spacing: 8) {
            Image(systemName: "moon.fill").foregroundStyle(.indigo).accessibilityHidden(true)
            Text(model.nightShift == .on ? "Night Shift is on and sets the color."
                                         : "Night Shift's schedule sets the color.")
                .font(.callout)
                .fixedSize(horizontal: false, vertical: true)
            Spacer()
            Button("Settings…") {
                NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.Displays-Settings.extension")!)
            }
            .controlSize(.small)
        }
        .padding(10)
        .background(Color.indigo.opacity(0.12), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
    }
}

struct ChannelStyle {
    let title: String
    let symbol: String
    let badge: LinearGradient
    /// From the lowest value to the highest.
    let scale: [Color]

    init(kind: ScheduleKind) {
        switch kind {
        case .brightness:
            title = "Brightness"
            symbol = "sun.max.fill"
            badge = LinearGradient(colors: [.yellow, .orange], startPoint: .top, endPoint: .bottom)
            scale = [Color(white: 0.25), Color(red: 1, green: 0.8, blue: 0.2)]
        case .color:
            title = "Color temperature"
            symbol = "thermometer.medium"
            badge = LinearGradient(colors: [.orange, .pink], startPoint: .top, endPoint: .bottom)
            scale = [Color(red: 1, green: 0.42, blue: 0.1), Color(red: 1, green: 0.76, blue: 0.45),
                     Color(red: 0.8, green: 0.9, blue: 1)]
        }
    }
}

func clockTime(_ minute: Int) -> String {
    clockDate(minute).formatted(date: .omitted, time: .shortened)
}

/// A date with the given time of day, on a day without a clock change.
func clockDate(_ minute: Int) -> Date {
    Calendar.current.date(from: DateComponents(year: 2001, month: 1, day: 1, hour: minute / 60, minute: minute % 60))!
}

extension Color {
    /// Orange that stays readable as small text on a light background.
    static let warning = Color(nsColor: NSColor(name: nil) { appearance in
        appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
            ? .systemOrange : NSColor(srgbRed: 0.7, green: 0.35, blue: 0, alpha: 1)
    })
}

private extension View {
    func card() -> some View {
        padding(16)
            .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Color.primary.opacity(0.08)))
    }
}

// MARK: Slider

private struct GradientSlider: View {
    let title: String
    let value: Int
    let kind: ScheduleKind
    let onChange: (Int) -> Void
    @Environment(\.isEnabled) private var isEnabled

    private let knob: CGFloat = 20
    private var step: Int { kind == .color ? 50 : 1 }
    private var fraction: Double {
        Double(value - kind.range.lowerBound) / Double(kind.range.upperBound - kind.range.lowerBound)
    }

    var body: some View {
        GeometryReader { space in
            let travel = space.size.width - knob
            ZStack(alignment: .leading) {
                Capsule()
                    .fill(LinearGradient(colors: ChannelStyle(kind: kind).scale, startPoint: .leading, endPoint: .trailing))
                    .overlay(Capsule().strokeBorder(Color.primary.opacity(0.1)))
                    .frame(height: 10)
                Circle()
                    .fill(.white)
                    .shadow(color: .black.opacity(0.35), radius: 2, y: 1)
                    .frame(width: knob, height: knob)
                    .offset(x: travel * fraction)
            }
            .frame(height: knob)
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0).onChanged { drag in
                guard isEnabled else { return }
                let position = min(max((drag.location.x - knob / 2) / travel, 0), 1)
                let raw = Double(kind.range.lowerBound) + position * Double(kind.range.upperBound - kind.range.lowerBound)
                onChange(Int((raw / Double(step)).rounded()) * step)
            })
        }
        .frame(height: knob)
        .accessibilityRepresentation {
            Slider(value: Binding(get: { Double(value) }, set: { onChange(Int($0)) }),
                   in: Double(kind.range.lowerBound)...Double(kind.range.upperBound)) { Text(title) }
        }
    }
}

// MARK: Chart of the day

private struct DayChart: View {
    let schedule: Schedule
    let minute: Int

    var body: some View {
        VStack(spacing: 4) {
            GeometryReader { space in
                let steps = StepShape(schedule: schedule)
                let colors = ChannelStyle(kind: schedule.kind).scale
                let x = space.size.width * CGFloat(minute) / 1440
                ZStack(alignment: .topLeading) {
                    steps.fill(LinearGradient(colors: colors, startPoint: .bottom, endPoint: .top)).opacity(0.75)
                    Rectangle().fill(Color.primary).frame(width: 1.5).offset(x: x - 0.75)
                    Circle().fill(Color.primary).frame(width: 7, height: 7).offset(x: x - 3.5, y: -3)
                }
            }
            .frame(height: 48)
            .background(alignment: .bottom) { Rectangle().fill(Color.primary.opacity(0.15)).frame(height: 1) }
            GeometryReader { space in
                ForEach([0, 6, 12, 18, 24], id: \.self) { hour in
                    let width: CGFloat = 50
                    let center = space.size.width * CGFloat(hour) / 24
                    // The outer labels line up with the edges, the others with their time.
                    Text(clockDate(hour % 24 * 60).formatted(.dateTime.hour()))
                        .frame(width: width, alignment: hour == 0 ? .leading : hour == 24 ? .trailing : .center)
                        .offset(x: hour == 0 ? 0 : hour == 24 ? center - width : center - width / 2)
                }
            }
            .frame(height: 13)
            .font(.caption2)
            .foregroundStyle(.secondary)
        }
        .accessibilityHidden(true)
    }
}

private struct StepShape: Shape {
    let schedule: Schedule

    func path(in rect: CGRect) -> Path {
        guard let first = schedule.entry(atMinute: 0) else { return Path() }
        let range = schedule.kind.range
        // A floor keeps the lowest values visible.
        func y(_ value: Int) -> CGFloat {
            let fraction = CGFloat(value - range.lowerBound) / CGFloat(range.upperBound - range.lowerBound)
            return rect.maxY - rect.height * (0.04 + 0.96 * fraction)
        }
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.minX, y: y(first.value)))
        var level = y(first.value)
        for entry in schedule.entries {
            let x = rect.minX + rect.width * CGFloat(entry.minuteOfDay) / 1440
            path.addLine(to: CGPoint(x: x, y: level))
            level = y(entry.value)
            path.addLine(to: CGPoint(x: x, y: level))
        }
        path.addLine(to: CGPoint(x: rect.maxX, y: level))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        path.closeSubpath()
        return path
    }
}
