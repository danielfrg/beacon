import XCTest
@testable import Beacon

final class TimelineLayoutTests: XCTestCase {
    private let layout = TimelineLayout(at: 1_000_000, scale: 1000, height: 500, line: 100)

    func testTimeRunsDown() {
        XCTAssertEqual(layout.y(1_000_000), 100)
        XCTAssertEqual(layout.y(990_000), 110, "older is below")
        XCTAssertEqual(layout.time(110), 990_000)
        XCTAssertEqual(layout.top, 1_100_000)
        XCTAssertEqual(layout.bottom, 600_000)
    }

    func testSmallThingsCanBeSeen() {
        let (from, to) = layout.extent(Span(start: 1_000_000, end: 1_000_001))
        XCTAssertGreaterThanOrEqual(to - from, 3)
    }

    func testTicksAreAtRoundTimesOfTheUser() throws {
        let india = try XCTUnwrap(TimeZone(identifier: "Asia/Kolkata")) // 5:30 ahead
        let layout = TimelineLayout(at: 1_767_225_600_000, scale: 60_000, height: 1000, line: 0)
        let hours = layout.ticks(timeZone: india).filter(\.isLabeled)
        XCTAssertFalse(hours.isEmpty)
        for tick in hours { XCTAssertEqual(tick.time.truncatingRemainder(dividingBy: .hour), 30 * .minute) }
        // Midnight there is 18:30 in UTC.
        XCTAssertEqual(layout.ticks(timeZone: india).filter(\.isDay).map(\.time), [1_767_225_600_000 - 5.5 * .hour])
    }

    func testLabelsHaveRoomAtEveryZoom() {
        for scale in [100.0, 700, 4000, 25_000, 120_000] {
            let layout = TimelineLayout(at: 1_767_225_600_000, scale: scale, height: 800, line: 100)
            let ticks = layout.ticks(timeZone: .gmt)
            XCTAssertLessThan(ticks.count, 200)
            let labels = ticks.filter(\.isLabeled).map { layout.y($0.time) }
            for (a, b) in zip(labels, labels.dropFirst()) { XCTAssertGreaterThan(a - b, 44) }
        }
    }

    func testLabelsCanHaveMoreRoom() {
        for scale in [100.0, 4000, 120_000] {
            let layout = TimelineLayout(at: 1_767_225_600_000, scale: scale, height: 1100, line: 200)
            let labels = layout.ticks(timeZone: .gmt, labelSpace: 80).filter(\.isLabeled).map { layout.y($0.time) }
            for (a, b) in zip(labels, labels.dropFirst()) { XCTAssertGreaterThanOrEqual(a - b, 79) }
        }
    }

    func testZoomedOutTheLargestAmountCounts() {
        let activity = [Activity(time: 900_000, amount: 10), Activity(time: 910_000, amount: 1000),
                        Activity(time: 2_000_000, amount: 5)]
        let far = TimelineLayout(at: 1_000_000, scale: 20_000, height: 500, line: 10)
        XCTAssertEqual(far.bars(activity), [.init(start: 900_000, end: 960_000, width: 1)])
        XCTAssertEqual(layout.bars(activity).count, 2)
    }

    func testVisitsCloseTogetherShareAPicture() {
        func event(_ start: Double) -> Event {
            Event(id: "\(start)", camera: "a", label: "person", start: start, end: start + 1, score: 90, hasVideo: true)
        }
        let events = [event(0), event(500_000), event(510_000), event(520_000)]
        let groups = TimelineLayout.groups(events, scale: 1000, space: 60)
        XCTAssertEqual(groups.map(\.event.start), [520_000, 0])
        XCTAssertEqual(groups.map(\.count), [3, 1])
    }
}
