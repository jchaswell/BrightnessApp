import XCTest
@testable import BrightnessCore

final class ScheduleTests: XCTestCase {
    func testWindowsFileWithStrayColumnKeepsOnePercentAndNeutralColor() {
        let schedule = Schedule(text: "# comment\n2100 20\n2200 1 0\r\n2300 0\n")
        XCTAssertEqual(schedule.badLines, [])
        XCTAssertEqual(schedule.entry(atMinute: 22 * 60 + 30),
                       ScheduleEntry(minuteOfDay: 1320, brightness: 1, kelvin: 6500))
    }

    func testLookupBoundariesAndWrap() {
        let schedule = Schedule(text: "2300 0 2300\n0500 100 6500\n17 90")
        XCTAssertEqual(schedule.entry(atMinute: 299)?.brightness, 0)
        XCTAssertEqual(schedule.entry(atMinute: 299)?.kelvin, 2300)
        XCTAssertEqual(schedule.entry(atMinute: 300)?.brightness, 100)
        XCTAssertEqual(schedule.entry(atMinute: 1020)?.brightness, 90)
        XCTAssertEqual(schedule.entry(atMinute: 1439)?.brightness, 0)
        XCTAssertNil(Schedule(text: "").entry(atMinute: 0))
    }

    func testBadLinesAreReportedAndSkipped() {
        let schedule = Schedule(text: "0500 100 # morning\n2500 10\n0560 10\n0600 101\nabcd 5\n0700\n0800 50 900000")
        XCTAssertEqual(schedule.badLines, [2, 3, 4, 5, 6])
        XCTAssertEqual(schedule.entries.map(\.brightness), [100, 50])
        XCTAssertEqual(schedule.entries.last?.kelvin, 6500)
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
