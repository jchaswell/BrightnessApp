import BrightnessCore
import CPrivateDisplay
import Foundation
import IOKit

/// Sets the backlight of external monitors over DDC/CI.
final class ExternalMonitors {
    private struct Monitor {
        let id: UInt64
        let service: CFTypeRef
    }

    // DDC is slow and each exchange needs pauses, so it all runs in order on one queue.
    private let queue = DispatchQueue(label: "BrightnessControl.ddc")
    private let lock = NSLock()
    private var pending: Int?
    private var maximums: [UInt64: Int] = [:]  // used on `queue` only

    /// Only the newest value is sent if several arrive while a write is running.
    func setBrightness(_ percent: Int) {
        lock.lock()
        let alreadyQueued = pending != nil
        pending = percent
        lock.unlock()
        if !alreadyQueued { queue.async { self.writePending() } }
    }

    private func writePending() {
        lock.lock()
        let percent = pending
        pending = nil
        lock.unlock()
        guard let percent else { return }

        for monitor in Self.monitors() {
            let maximum = maximums[monitor.id] ?? Self.readLuminance(monitor)?.maximum
            maximums[monitor.id] = maximum
            let value = Int((Double(percent * (maximum ?? 100)) / 100).rounded())
            // Monitors sometimes drop a write without an error, so send it twice.
            for _ in 0..<2 {
                _ = Self.write(DDC.setLuminance(UInt16(clamping: value)), to: monitor)
                usleep(50_000)
            }
        }
    }

    /// One line per external monitor, for `--diagnose`.
    static func describe() -> [String] {
        monitors().map { monitor in
            guard let value = readLuminance(monitor) else { return "found, but it does not answer DDC" }
            return "answers DDC, brightness \(value.current) of \(value.maximum)"
        }
    }

    private static func monitors() -> [Monitor] {
        var iterator = io_iterator_t()
        guard IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching("DCPAVServiceProxy"), &iterator)
                == KERN_SUCCESS else { return [] }
        defer { IOObjectRelease(iterator) }

        var found: [Monitor] = []
        while case let entry = IOIteratorNext(iterator), entry != 0 {
            defer { IOObjectRelease(entry) }
            let location = IORegistryEntryCreateCFProperty(entry, "Location" as CFString, kCFAllocatorDefault, 0)?
                .takeRetainedValue() as? String
            guard location == "External", let service = IOAVServiceCreateWithService(kCFAllocatorDefault, entry)
            else { continue }
            var id: UInt64 = 0
            IORegistryEntryGetRegistryEntryID(entry, &id)
            found.append(Monitor(id: id, service: service))
        }
        return found
    }

    private static func write(_ packet: [UInt8], to monitor: Monitor) -> Bool {
        var packet = packet
        return IOAVServiceWriteI2C(monitor.service, DDC.chipAddress, DDC.hostAddress, &packet, UInt32(packet.count))
            == kIOReturnSuccess
    }

    private static func readLuminance(_ monitor: Monitor) -> (current: Int, maximum: Int)? {
        for _ in 0..<4 {
            guard write(DDC.getLuminance(), to: monitor) else { usleep(50_000); continue }
            usleep(50_000)
            var reply = [UInt8](repeating: 0, count: DDC.replyLength)
            let result = IOAVServiceReadI2C(monitor.service, DDC.chipAddress, 0, &reply, UInt32(reply.count))
            usleep(50_000)
            if result == kIOReturnSuccess, let value = DDC.parseLuminance(reply) { return value }
        }
        return nil
    }
}
