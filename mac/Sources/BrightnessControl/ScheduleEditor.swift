import BrightnessCore
import SwiftUI

struct ScheduleEditor: View {
    private struct Row: Identifiable {
        let id = UUID()
        var entry: ScheduleEntry
    }

    let kind: ScheduleKind
    let onSave: (Schedule) throws -> Void
    @State private var rows: [Row]
    @State private var error: String?
    @Environment(\.dismiss) private var dismiss

    init(schedule: Schedule, onSave: @escaping (Schedule) throws -> Void) {
        kind = schedule.kind
        self.onSave = onSave
        _rows = State(initialValue: schedule.entries.map { Row(entry: $0) })
    }

    private var hasDuplicates: Bool { Set(rows.map(\.entry.minuteOfDay)).count < rows.count }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 3) {
                Text("\(ChannelStyle(kind: kind).title) schedule").font(.headline)
                Text("Each setting lasts until the next time in the list.").font(.callout).foregroundStyle(.secondary)
            }
            ScrollView {
                VStack(spacing: 8) {
                    ForEach($rows) { $row in editorRow($row) }
                }
                .padding(.vertical, 2)
            }
            .frame(height: min(CGFloat(max(rows.count, 1)) * 34, 340))
            Button { addRow() } label: { Label("Add Time", systemImage: "plus") }
            if let message = error ?? (hasDuplicates ? "Two settings have the same time." : nil) {
                Text(message).font(.callout).foregroundStyle(Color.warning)
            }
            Divider()
            HStack {
                Button("Open as Text File") {
                    NSWorkspace.shared.open(ScheduleFile.url(kind))
                    dismiss()
                }
                Spacer()
                Button("Cancel", role: .cancel) { dismiss() }.keyboardShortcut(.cancelAction)
                Button("Save") { save() }
                    .keyboardShortcut(.defaultAction)
                    .disabled(rows.isEmpty || hasDuplicates)
            }
        }
        .padding(20)
        .frame(width: 420)
    }

    private func editorRow(_ row: Binding<Row>) -> some View {
        let entry = row.wrappedValue.entry
        return HStack(spacing: 12) {
            DatePicker("Time", selection: time(row), displayedComponents: .hourAndMinute)
                .labelsHidden()
                .fixedSize()
            Slider(value: value(row), in: Double(kind.range.lowerBound)...Double(kind.range.upperBound)) {
                Text("Value at \(clockTime(entry.minuteOfDay))")
            }
            .labelsHidden()
            Text(kind.format(entry.value)).monospacedDigit().frame(width: 52, alignment: .trailing)
            Button { rows.removeAll { $0.id == row.wrappedValue.id } } label: {
                Image(systemName: "minus.circle.fill").foregroundStyle(.secondary)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Remove \(clockTime(entry.minuteOfDay))")
        }
        .frame(height: 26)
    }

    private func time(_ row: Binding<Row>) -> Binding<Date> {
        Binding(get: { clockDate(row.wrappedValue.entry.minuteOfDay) }, set: { date in
            let parts = Calendar.current.dateComponents([.hour, .minute], from: date)
            row.wrappedValue.entry.minuteOfDay = (parts.hour ?? 0) * 60 + (parts.minute ?? 0)
        })
    }

    private func value(_ row: Binding<Row>) -> Binding<Double> {
        let step = kind == .color ? 50.0 : 1.0
        return Binding(get: { Double(row.wrappedValue.entry.value) },
                       set: { row.wrappedValue.entry.value = Int(($0 / step).rounded() * step) })
    }

    /// Adds an hour after the last one, at the first time that is still free.
    private func addRow() {
        let used = Set(rows.map(\.entry.minuteOfDay))
        let last = rows.last?.entry ?? ScheduleEntry(minuteOfDay: 7 * 60, value: kind.defaultValue)
        var minute = (last.minuteOfDay + 60) % 1440
        while used.contains(minute) { minute = (minute + 15) % 1440 }
        rows.append(Row(entry: ScheduleEntry(minuteOfDay: minute, value: last.value)))
    }

    private func save() {
        do {
            try onSave(Schedule(kind: kind, entries: rows.map(\.entry)))
            dismiss()
        } catch {
            self.error = error.localizedDescription
        }
    }
}
