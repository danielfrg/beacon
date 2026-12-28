import CoreGraphics
import Foundation

/// Where things are on the timeline: time runs from the top, the newest, to the bottom. The line stays where
/// it is, and time moves below it.
struct TimelineLayout: Equatable {
    /// The moment on the line.
    var at: Milliseconds
    /// Milliseconds in a point.
    var scale: Milliseconds
    var height: CGFloat
    /// How far the line is from the top.
    var line: CGFloat

    /// Zoomed in and out as far as possible.
    static let scales: ClosedRange<Milliseconds> = 100...120_000

    var top: Milliseconds { at + Milliseconds(line) * scale }
    var bottom: Milliseconds { at - Milliseconds(height - line) * scale }

    func y(_ time: Milliseconds) -> CGFloat { line + CGFloat((at - time) / scale) }
    func time(_ y: CGFloat) -> Milliseconds { at + Milliseconds(line - y) * scale }

    func isVisible(_ part: some Stretch) -> Bool { part.end > bottom && part.start < top }

    /// From where to where to draw something, at least so tall that it can be seen.
    func extent(_ part: some Stretch, atLeast least: CGFloat = 3) -> (from: CGFloat, to: CGFloat) {
        let from = max(-10, y(part.end))
        return (from, max(from + least, min(height + 10, y(part.start))))
    }

    // MARK: the ruler

    struct Tick: Equatable {
        let time: Milliseconds
        let isLabeled: Bool
        /// Midnight, where the user is.
        let isDay: Bool
    }

    /// How far the labels can be apart, and in how many parts the ruler divides that.
    private static let steps: [(Milliseconds, Double)] = [
        (10 * .second, 10), (30 * .second, 6), (.minute, 6), (5 * .minute, 5), (10 * .minute, 10),
        (30 * .minute, 6), (.hour, 6), (3 * .hour, 6), (6 * .hour, 6),
    ]

    /// Labels are at least `labelSpace` apart.
    func ticks(timeZone: TimeZone = .current, labelSpace: Double = 48) -> [Tick] {
        let (step, parts) = Self.steps.first { $0.0 / scale >= labelSpace } ?? Self.steps.last!
        let part = step / parts
        // Hours start where they do for the user, also where time zones are half an hour apart.
        let offset = Milliseconds(timeZone.secondsFromGMT(for: at.date)) * 1000
        let first = ((bottom + offset) / part).rounded(.up) * part
        return stride(from: first, to: top + offset, by: part).map { local in
            Tick(time: local - offset, isLabeled: local.remainder(dividingBy: step) == 0,
                 isDay: local.remainder(dividingBy: .day) == 0)
        }
    }

    // MARK: how much moved

    struct Bar: Equatable {
        let start: Milliseconds
        let end: Milliseconds
        /// Of the widest one, up to 1.
        let width: Double
    }

    /// The amount with the widest bar: a tenth of the picture.
    private static let fullAmount = 1000.0

    /// A bar for each ten seconds, or for more of them when zoomed out: then the largest counts.
    func bars(_ activity: [Activity]) -> [Bar] {
        let step = max(1, (3 * scale / (10 * .second)).rounded(.up)) * 10 * .second
        var bars: [Bar] = []
        for part in activity where part.time > bottom - step && part.time < top {
            let start = (part.time / step).rounded(.down) * step
            // By the root, or a person far away would be too narrow to see next to a car.
            let width = min(1, (part.amount / Self.fullAmount).squareRoot())
            if let last = bars.last, last.start == start {
                bars[bars.count - 1] = Bar(start: start, end: start + step, width: max(last.width, width))
            } else {
                bars.append(Bar(start: start, end: start + step, width: width))
            }
        }
        return bars
    }

    // MARK: visits

    /// Visits too close together for each to have its own picture. The newest one has it.
    struct Group: Equatable, Identifiable {
        let event: Event
        var count: Int
        var id: String { event.key }
    }

    /// Newest first. They depend on the zoom only, so that they stay as they are while time moves.
    static func groups(_ events: [Event], scale: Milliseconds, space: CGFloat) -> [Group] {
        var groups: [Group] = []
        for event in events.reversed() {
            if let last = groups.last, last.event.start - event.start < Milliseconds(space) * scale {
                groups[groups.count - 1].count += 1
            } else {
                groups.append(Group(event: event, count: 1))
            }
        }
        return groups
    }
}
