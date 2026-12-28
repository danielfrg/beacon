import XCTest
@testable import Beacon

final class SpansTests: XCTestCase {
    private func clip(_ start: Double, _ end: Double) -> Clip { Clip(file: "\(Int(start)).mp4", start: start, end: end) }
    private var clips: [Clip] { [clip(0, 60_000), clip(60_500, 120_000), clip(300_000, 360_000)] }

    func testClipsThatFollowEachOtherAreOneSpan() {
        XCTAssertEqual(clips.spans, [Span(start: 0, end: 120_000), Span(start: 300_000, end: 360_000)])
        XCTAssertEqual([Clip]().spans, [])
    }

    func testAnOverlappingShorterPartDoesNotShortenTheSpan() {
        let parts = [Span(start: 0, end: 100), Span(start: 10, end: 20)]
        XCTAssertEqual(parts.joined(closerThan: 1), [Span(start: 0, end: 100)])
    }

    func testFindingClips() {
        XCTAssertEqual(clips.at(0), clips[0])
        XCTAssertEqual(clips.at(60_500), clips[1])
        XCTAssertNil(clips.at(60_200), "between two")
        XCTAssertNil(clips.at(-1))
        XCTAssertNil(clips.at(360_000), "the end isn't part of it")
        XCTAssertEqual(clips.after(0), clips[1])
        XCTAssertNil(clips.after(300_000))
    }

    func testGaps() {
        XCTAssertFalse(clips.isGap(5))
        XCTAssertFalse(clips.isGap(60_200), "cameras take a moment between two")
        XCTAssertTrue(clips.isGap(200_000))
        XCTAssertEqual(clips.before(200_000), clips[1])
        XCTAssertTrue(clips.isGap(-1))
        XCTAssertNil(clips.before(-1))
        XCTAssertTrue([Clip]().isGap(1))
    }

    func testNearest() {
        XCTAssertEqual(clips.nearest(to: 5), 5)
        XCTAssertEqual(clips.nearest(to: -100), 0)
        XCTAssertEqual(clips.nearest(to: 200_000), 300_000)
        XCTAssertNil(clips.nearest(to: 400_000), "after everything there is only live video")
    }

    func testDaysAreInUTC() {
        let newYear: Milliseconds = 1_767_225_600_000 // 2026-01-01T00:00:00Z
        XCTAssertEqual(UTCDay.of(newYear), "2026-01-01")
        XCTAssertEqual(UTCDay.between(newYear - 1, newYear), ["2025-12-31", "2026-01-01"])
        XCTAssertEqual(UTCDay.between(newYear, newYear), ["2026-01-01"])
    }
}
