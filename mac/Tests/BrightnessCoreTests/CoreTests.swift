import XCTest
@testable import BrightnessCore

final class ScheduleTests: XCTestCase {
    func testWindowsFileKeepsOnePercent() {
        let schedule = Schedule(kind: .brightness, text: "# comment\r\n2100 20\r\n2200 1 0\r\n2300 0\r\n")
        XCTAssertEqual(schedule.badLines, [])
        XCTAssertEqual(schedule.entry(atMinute: 22 * 60 + 30), ScheduleEntry(minuteOfDay: 1320, value: 1))
        XCTAssertNil(Schedule.splitCombined("2200 1 0\n2300 0"))
    }

    func testLookupBoundariesAndWrap() {
        let schedule = Schedule(kind: .color, text: "2300 2300\n0500 6500\n17 5000")
        XCTAssertEqual(schedule.entry(atMinute: 299)?.value, 2300)
        XCTAssertEqual(schedule.entry(atMinute: 300)?.value, 6500)
        XCTAssertEqual(schedule.entry(atMinute: 1020)?.value, 5000)
        XCTAssertEqual(schedule.entry(atMinute: 1439)?.value, 2300)
        XCTAssertNil(Schedule(kind: .color, text: "").entry(atMinute: 0))
    }

    func testBadLinesAreReportedAndSkipped() {
        let text = "0500 100 # morning\n2500 10\n0560 10\n0600 101\nabcd 5\n0700\n0800 50"
        let schedule = Schedule(kind: .brightness, text: text)
        XCTAssertEqual(schedule.badLines, [2, 3, 4, 5, 6])
        XCTAssertEqual(schedule.entries.map(\.value), [100, 50])
        XCTAssertEqual(Schedule(kind: .color, text: "0800 50\n0900 900000").badLines, [1])
        XCTAssertEqual(Schedule(kind: .color, text: "0900 900000").entries.map(\.value), [6500])
    }

    func testNextChangeSkipsEqualValuesAndWraps() {
        let schedule = Schedule(kind: .brightness, text: "0500 100\n0900 100\n1700 90\n2300 0")
        XCTAssertEqual(schedule.nextChange(afterMinute: 400)?.minuteOfDay, 1020)
        XCTAssertEqual(schedule.nextChange(afterMinute: 1400)?.minuteOfDay, 300)
        XCTAssertNil(Schedule(kind: .brightness, text: "0500 100").nextChange(afterMinute: 0))
    }

    func testCombinedFileSplitsIntoTwoSchedules() throws {
        let split = try XCTUnwrap(Schedule.splitCombined("0500 100 6500\n2200 1 2700\n2300 0 2300"))
        XCTAssertEqual(split.brightness.entries.map(\.value), [100, 1, 0])
        XCTAssertEqual(split.color.entries.map(\.value), [6500, 2700, 2300])
    }

    func testSavedTextReadsBackTheSame() {
        for kind in [ScheduleKind.brightness, .color] {
            let schedule = Schedule(kind: kind, entries: [.init(minuteOfDay: 1325, value: kind.range.lowerBound),
                                                          .init(minuteOfDay: 5, value: kind.range.upperBound)])
            XCTAssertEqual(Schedule(kind: kind, text: schedule.text), schedule)
        }
    }
}

final class MonitorOffsetTests: XCTestCase {
    func testOffsetStaysWithinBrightnessRange() {
        XCTAssertEqual(MonitorOffset.apply(-20, to: 60), 40)
        XCTAssertEqual(MonitorOffset.apply(-20, to: 1), 1)
        XCTAssertEqual(MonitorOffset.apply(-30, to: 30), 1)
        XCTAssertEqual(MonitorOffset.apply(-30, to: 0), 0)
        XCTAssertEqual(MonitorOffset.apply(20, to: 90), 100)
        XCTAssertEqual(MonitorOffset.apply(0, to: 1), 1)
    }
}

final class ColorTemperatureTests: XCTestCase {
    func testNeutralIsUntouched() {
        XCTAssertEqual(ColorTemperature.gain(kelvin: 6500), RGBGain(red: 1, green: 1, blue: 1))
    }

    func testWarmerAlwaysMeansLessBlueAndGreen() {
        var previous = ColorTemperature.gain(kelvin: 6500)
        for kelvin in stride(from: 6400, through: 1900, by: -100) {
            let gain = ColorTemperature.gain(kelvin: kelvin)
            XCTAssertLessThan(gain.blue, previous.blue)
            XCTAssertLessThan(gain.green, previous.green)
            XCTAssertLessThanOrEqual(gain.blue, gain.green)
            XCTAssertGreaterThanOrEqual(gain.blue, 0)
            previous = gain
        }
    }
}

final class DDCTests: XCTestCase {
    func testPackets() {
        XCTAssertEqual(DDC.setLuminance(50), [0x84, 0x03, 0x10, 0x00, 0x32, 0x9A])
        XCTAssertEqual(DDC.getLuminance(), [0x82, 0x01, 0x10, 0xFD])
    }

    func testReply() {
        var reply: [UInt8] = [0x6E, 0x88, 0x02, 0x00, 0x10, 0x00, 0x00, 0x64, 0x00, 0x32]
        reply.append(reply.reduce(0x50, ^))
        XCTAssertEqual(DDC.parseLuminance(reply)?.current, 50)
        XCTAssertEqual(DDC.parseLuminance(reply)?.maximum, 100)
        reply[9] = 0x33
        XCTAssertNil(DDC.parseLuminance(reply))
    }
}
