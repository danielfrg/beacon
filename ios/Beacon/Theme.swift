import SwiftUI

extension Color {
    /// Different in light and in dark.
    init(light: UInt32, dark: UInt32) {
        self.init(UIColor { UIColor(rgb: $0.userInterfaceStyle == .dark ? dark : light) })
    }

    /// What is chosen, and the line on the timeline.
    static let beacon = Color(light: 0xA87400, dark: 0xE5BB56)
    /// Behind text on that color.
    static let onBeacon = Color(light: 0xFFFFFF, dark: 0x141414)
    /// Where there is video to watch.
    static let recorded = Color(light: 0xB5DFB8, dark: 0x2F5A33)
    static let recordedTrack = Color(light: 0xE4E4E6, dark: 0x1F1F1F)
    /// Where something moved in it.
    static let motion = Color(light: 0x2C9A35, dark: 0x7BE081)
    /// What the detector saw.
    static let seen = Color(light: 0x2563C9, dark: 0x7DB4FF)
}

private extension UIColor {
    convenience init(rgb: UInt32) {
        self.init(red: CGFloat(rgb >> 16 & 0xFF) / 255, green: CGFloat(rgb >> 8 & 0xFF) / 255,
                  blue: CGFloat(rgb & 0xFF) / 255, alpha: 1)
    }
}

/// How moments and lengths are written, as the user's settings want it.
enum Format {
    /// `10:30:05 AM`
    static func time(_ at: Milliseconds) -> String { at.date.formatted(date: .omitted, time: .standard) }
    /// `10:30 AM`
    static func shortTime(_ at: Milliseconds) -> String { at.date.formatted(date: .omitted, time: .shortened) }

    /// `Today`, `Yesterday` or `Tue, Jan 6`
    static func day(_ at: Milliseconds) -> String {
        if Calendar.current.isDateInToday(at.date) { return "Today" }
        if Calendar.current.isDateInYesterday(at.date) { return "Yesterday" }
        return at.date.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day())
    }

    /// `45 sec` or `1 hr, 5 min`
    static func length(_ length: Milliseconds) -> String {
        Duration.seconds(max(1, (length / 1000).rounded()))
            .formatted(.units(allowed: [.days, .hours, .minutes, .seconds], width: .abbreviated, maximumUnitCount: 2))
    }

    static func bytes(_ bytes: Int64) -> String { bytes.formatted(.byteCount(style: .file)) }
}
