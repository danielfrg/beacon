import Foundation

extension Array where Element: Stretch {
    /// The parts, which are in order, with those closer than `gap` as one.
    func joined(closerThan gap: Milliseconds) -> [Span] {
        var spans: [Span] = []
        for part in self {
            if let last = spans.last, part.start - last.end < gap {
                spans[spans.count - 1].end = Swift.max(last.end, part.end)
            } else {
                spans.append(Span(start: part.start, end: part.end))
            }
        }
        return spans
    }
}

extension Array where Element == Clip {
    /// Clips closer than this follow each other: cameras take a moment between two.
    private static var seam: Milliseconds { 3 * .second }

    /// The stretches they make together.
    var spans: [Span] { joined(closerThan: Self.seam) }

    /// The clip that has a moment. The clips are in order.
    func at(_ time: Milliseconds) -> Clip? {
        guard let index = lastIndex(startingBy: time), time < self[index].end else { return nil }
        return self[index]
    }

    /// The last one that ended before a moment, where there is none at it.
    func before(_ time: Milliseconds) -> Clip? { lastIndex(startingBy: time).map { self[$0] } }

    /// Whether nothing was recorded there. The moment between two clips isn't a gap.
    func isGap(_ time: Milliseconds) -> Bool {
        at(time) == nil && (after(time)?.start ?? .infinity) - (before(time)?.end ?? -.infinity) >= Self.seam
    }

    /// The first clip that starts after a moment.
    func after(_ time: Milliseconds) -> Clip? {
        let next = lastIndex(startingBy: time).map { $0 + 1 } ?? 0
        return next < count ? self[next] : nil
    }

    /// The moment, or the closest one after it that was recorded. Nil when everything is older.
    func nearest(to time: Milliseconds) -> Milliseconds? {
        at(time) != nil ? time : after(time)?.start
    }

    private func lastIndex(startingBy time: Milliseconds) -> Int? {
        var low = 0
        var high = count
        while low < high {
            let middle = (low + high) / 2
            if self[middle].start <= time { low = middle + 1 } else { high = middle }
        }
        return low > 0 ? low - 1 : nil
    }
}

/// Days as the API wants them: in UTC, like `2026-01-31`.
enum UTCDay {
    private static let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        return calendar
    }()

    static func of(_ time: Milliseconds) -> String {
        let parts = calendar.dateComponents([.year, .month, .day], from: time.date)
        return String(format: "%04d-%02d-%02d", parts.year!, parts.month!, parts.day!)
    }

    /// The days from one moment to another, oldest first.
    static func between(_ from: Milliseconds, _ to: Milliseconds) -> [String] {
        stride(from: (from / .day).rounded(.down) * .day, through: to, by: .day).map(of)
    }
}
