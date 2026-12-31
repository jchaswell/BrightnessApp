/// DDC/CI packets for the luminance control (VCP code 0x10).
public enum DDC {
    public static let chipAddress: UInt32 = 0x37
    public static let hostAddress: UInt32 = 0x51
    public static let replyLength = 11
    static let luminance: UInt8 = 0x10

    public static func setLuminance(_ value: UInt16) -> [UInt8] {
        let body: [UInt8] = [0x84, 0x03, luminance, UInt8(value >> 8), UInt8(value & 0xFF)]
        return body + [body.reduce(0x6E ^ 0x51, ^)]
    }

    public static func getLuminance() -> [UInt8] {
        let body: [UInt8] = [0x82, 0x01, luminance]
        // On Apple Silicon the checksum of a read request leaves out the host address.
        return body + [body.reduce(0x6E, ^)]
    }

    /// Current and maximum luminance, or nil when the reply is not a valid one.
    public static func parseLuminance(_ reply: [UInt8]) -> (current: Int, maximum: Int)? {
        guard reply.count == replyLength,
              reply.dropLast().reduce(0x50, ^) == reply[10],
              reply[2] == 0x02, reply[3] == 0x00, reply[4] == luminance
        else { return nil }
        let maximum = Int(reply[6]) << 8 | Int(reply[7])
        let current = Int(reply[8]) << 8 | Int(reply[9])
        return maximum > 0 ? (current, maximum) : nil
    }
}
