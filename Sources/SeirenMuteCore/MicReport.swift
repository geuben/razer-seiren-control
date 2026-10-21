/// USB identity of the Razer Seiren V3 Mini.
public enum SeirenDevice {
    public static let vendorID = 0x1532
    public static let productID = 0x056a
}

/// Decodes the mic's vendor HID reports.
///
/// Observed without Synapse running: every tap of the mute button sends
/// input report 5 as `05 11 <state> 00 …`, where state 01 = muted and
/// 00 = unmuted. The report carries the new state, not a key press.
public enum MicReport {
    static let muteStatusReportID: UInt32 = 5
    static let muteStatusTag: UInt8 = 0x11

    /// Returns the mute state carried by a report, or nil for reports that
    /// are not mute-status reports. `bytes` includes the leading report ID.
    public static func muteState(reportID: UInt32, bytes: [UInt8]) -> Bool? {
        guard reportID == muteStatusReportID,
              bytes.count >= 3,
              bytes[1] == muteStatusTag
        else { return nil }
        switch bytes[2] {
        case 0x00: return false
        case 0x01: return true
        default: return nil
        }
    }
}
