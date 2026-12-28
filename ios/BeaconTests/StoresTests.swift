import XCTest
@testable import Beacon

@MainActor
final class StoresTests: XCTestCase {
    private let api = BeaconAPI(baseURL: URL(string: "http://example.com")!, session: StubURLProtocol.session())
    private let camera = Camera(id: "front", name: "Front")
    /// 2026-01-10T12:00:00Z
    private nonisolated static let noon: Milliseconds = 1_768_046_400_000

    private nonisolated static func event(_ id: String, _ camera: String, _ start: Milliseconds) -> String {
        #"{"id":"\#(id)","camera":"\#(camera)","label":"person","start":\#(Int(start)),"end":\#(Int(start) + 5000),"score":80,"has_video":true}"#
    }

    /// Each path, and how often it was asked for.
    private final class Asked: @unchecked Sendable { var paths: [String] = [] }

    private func serve(_ answers: [String: String]) -> Asked {
        let asked = Asked()
        StubURLProtocol.handler = { request in
            let path = String(request.url!.path().dropFirst(5))
            asked.paths.append(path)
            return answers[path].map { (200, Data($0.utf8)) } ?? (200, Data("[]".utf8))
        }
        return asked
    }

    func testHistoryOnlyHasTheEventsOfItsCameraAndKeepsDaysThatAreOver() async {
        let asked = serve([
            "events/2026-01-09": "[\(Self.event("1", "front", Self.noon - .day)),\(Self.event("2", "back", Self.noon - .day))]",
            "events/2026-01-10": "[\(Self.event("3", "front", Self.noon - .hour))]",
            "cameras/front/activity/2026-01-10": #"[{"time":1,"amount":2}]"#,
        ])
        let store = HistoryStore(camera: camera, api: api)
        let days = ["2026-01-09", "2026-01-10"]
        await store.refresh(days: days, now: Self.noon)
        XCTAssertEqual(store.events.map(\.id), ["1", "3"])
        XCTAssertEqual(store.activity.count, 1)
        await store.refresh(days: days, now: Self.noon)
        XCTAssertEqual(asked.paths.filter { $0 == "events/2026-01-09" }.count, 1)
        XCTAssertEqual(asked.paths.filter { $0 == "events/2026-01-10" }.count, 2)
    }

    func testEventsGoBackUntilTheOldestRecording() async {
        let status = #"""
        {"now":0,"started":0,"cameras":[],"detector":{"state":"off","device":"","picture_us":0},"processes":[],
         "storage":{"disk":null,"cameras":[{"camera":"front","bytes":1,"event_bytes":1,"oldest":\#(Int(Self.noon - 4 * .day))}]}}
        """#
        _ = serve([
            "status": status,
            "events/2026-01-10": "[\(Self.event("new", "front", Self.noon - .hour))]",
            "events/2026-01-07": "[\(Self.event("old", "front", Self.noon - 3 * .day))]",
        ])
        let store = EventsStore()
        store.use(api)
        await store.refresh(now: Self.noon)
        XCTAssertEqual(store.events.map(\.id), ["new"])
        await store.loadOlder()
        XCTAssertEqual(store.events.map(\.id), ["new", "old"], "passes the empty day between them")
        XCTAssertFalse(store.isComplete)
        await store.loadOlder()
        XCTAssertTrue(store.isComplete)
        XCTAssertEqual(store.last(of: camera)?.id, "new")
    }
}

@MainActor
final class CameraModelTests: XCTestCase {
    private let camera = Camera(id: "front", name: "Front")

    private nonisolated static let clips = #"[{"file":"a.mp4","start":0,"end":60000},{"file":"b.mp4","start":60000,"end":120000}]"#

    private func model(at: Milliseconds? = nil, clips: String = clips) async -> CameraModel {
        StubURLProtocol.handler = { request in
            let path = request.url!.path()
            if path.hasSuffix("/recordings") {
                return (200, Data(clips.utf8))
            }
            return path.hasSuffix("/motion") ? (200, Data("[]".utf8)) : (404, Data())
        }
        let api = BeaconAPI(baseURL: URL(string: "http://example.com")!, session: StubURLProtocol.session())
        let model = CameraModel(camera: camera, api: api, at: at)
        model.tick(200_000)
        await model.history.refresh()
        model.loaded()
        return model
    }

    func testStartsLiveAndFollowsTheTime() async {
        let model = await model()
        XCTAssertEqual(model.mode, .live)
        XCTAssertEqual(model.at, 200_000)
        model.tick(201_000)
        XCTAssertEqual(model.at, 201_000)
    }

    func testStartsAtAMoment() async {
        let model = await model(at: 30_000)
        XCTAssertEqual(model.mode, .history)
        XCTAssertEqual(model.at, 30_000)
        XCTAssertTrue(model.recording.isPlaying)
        model.tick(300_000)
        XCTAssertEqual(model.at, 30_000)
        model.close()
    }

    func testAMomentThatIsNotRecordedYetIsLive() async {
        let model = await model(at: 190_000)
        XCTAssertEqual(model.mode, .live)
        XCTAssertEqual(model.at, 200_000)
        model.close()
    }

    func testScrubbing() async {
        let model = await model()
        model.scrub(150_000)
        XCTAssertEqual(model.mode, .live, "there is nothing else to see yet")
        XCTAssertEqual(model.at, 150_000)
        model.tick(200_500)
        XCTAssertEqual(model.at, 150_000, "time doesn't pull it back")
        model.scrub(100_000)
        XCTAssertEqual(model.mode, .history)
        model.scrubEnd(90_000)
        XCTAssertEqual(model.at, 90_000)
        XCTAssertTrue(model.recording.isPlaying)
        model.scrub(150_000)
        model.scrubEnd(150_000)
        XCTAssertEqual(model.mode, .live, "after the last recording")
        model.close()
    }

    func testAGapShowsSinceWhenThereIsNoPicture() async {
        let model = await model(clips: #"[{"file":"a.mp4","start":0,"end":60000},{"file":"b.mp4","start":100000,"end":160000}]"#)
        model.scrub(80_000)
        model.scrubEnd(80_000)
        XCTAssertEqual(model.mode, .history)
        XCTAssertEqual(model.at, 80_000, "it stays there")
        XCTAssertEqual(model.gone, NoPicture(since: 60_000))
        XCTAssertFalse(model.recording.isPlaying)
        model.togglePlaying()
        XCTAssertEqual(model.at, 100_000, "and goes on with what comes after")
        XCTAssertNil(model.gone)
        model.close()
    }

    func testBackFromLiveIsTheEndOfWhatIsRecorded() async {
        let model = await model()
        model.skip(-10_000)
        XCTAssertEqual(model.at, 110_000)
        model.close()
    }

    func testTheSelectionStaysInsideWhatIsRecorded() async throws {
        let model = await model()
        model.startSelection()
        var span = try XCTUnwrap(model.selection)
        XCTAssertEqual(span.end, 120_000)
        XCTAssertGreaterThanOrEqual(span.start, 0)
        model.move(.end, to: 500_000)
        model.move(.start, to: -500)
        XCTAssertEqual(model.selection, Span(start: 0, end: 120_000))
        model.move(.end, to: -10)
        span = try XCTUnwrap(model.selection)
        XCTAssertEqual(span.length, 1000, "never empty")
        XCTAssertTrue(model.isSelectionRecorded)
        model.close()
    }
}
