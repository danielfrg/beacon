import XCTest
@testable import Beacon

final class BeaconAPITests: XCTestCase {
    private let api = BeaconAPI(baseURL: URL(string: "http://example.com:8080/nvr")!, session: StubURLProtocol.session())
    private let camera = Camera(id: "a/b", name: "Front door")

    func testNormalize() {
        XCTAssertEqual(BeaconAPI.normalize(" 192.0.2.10:8080/ ")?.absoluteString, "http://192.0.2.10:8080")
        XCTAssertEqual(BeaconAPI.normalize("HTTPS://beacon.example.com/nvr/?a=1#b")?.absoluteString,
                       "https://beacon.example.com/nvr")
        XCTAssertNil(BeaconAPI.normalize("  "))
        XCTAssertNil(BeaconAPI.normalize("http://"))
    }

    func testURLsKeepThePathOfTheServerAndEncodeIds() {
        XCTAssertEqual(api.liveURL(camera).absoluteString, "http://example.com:8080/nvr/api/cameras/a%2Fb/live")
        XCTAssertEqual(api.downloadURL(camera, Span(start: 1000.4, end: 2000.4)).absoluteString,
                       "http://example.com:8080/nvr/api/cameras/a%2Fb/download?from=1000&to=2001")
    }

    func testEvents() async throws {
        let json = #"""
        [{"id":"1798123920000-person","camera":"front","label":"person","start":1798123920000,"end":1798123980441,
          "score":81,"area":{"left":1,"top":2,"right":3,"bottom":4},"has_video":true}]
        """#
        StubURLProtocol.handler = { _ in (200, Data(json.utf8)) }
        let events = try await api.events(day: "2026-12-24")
        XCTAssertEqual(StubURLProtocol.lastRequest?.url?.path(), "/nvr/api/events/2026-12-24")
        XCTAssertEqual(events.first?.name, "Person")
        XCTAssertEqual(events.first?.end, 1_798_123_980_441)
        XCTAssertEqual(events.first?.hasVideo, true)
    }

    func testStatusWithoutRecordings() async throws {
        let json = #"""
        {"now":2000,"started":1000,"cameras":[{"id":"front","is_connected":true}],
         "detector":{"state":"off","device":"","pictures":0,"picture_us":0},
         "processes":[{"id":1,"name":"beacon","cpu_ms":5,"memory":100}],"machine":null,"storage":null}
        """#
        StubURLProtocol.handler = { _ in (200, Data(json.utf8)) }
        let status = try await api.status()
        XCTAssertNil(status.storage)
        XCTAssertTrue(status.cameras[0].isConnected)
    }

    func testAVisitGoesOnUntilTheServerStopsMovingItsEnd() {
        let event = Event(id: "1", camera: "front", label: "person", start: 0, end: 60_000, score: 80, hasVideo: true)
        XCTAssertTrue(event.isNow(100_000))
        XCTAssertFalse(event.isNow(140_000))
    }

    func testSetSwitchesReturnsWhatTheServerDid() async throws {
        StubURLProtocol.handler = { _ in (200, Data(#"{"on":true,"record":false,"sound":true,"detect":false}"#.utf8)) }
        let result = try await api.set(Switches(on: true, record: true, sound: true, detect: false), for: camera)
        XCTAssertFalse(result.record)
        XCTAssertEqual(StubURLProtocol.lastRequest?.httpMethod, "PUT")
        let sent = try JSONDecoder().decode(Switches.self, from: XCTUnwrap(StubURLProtocol.lastBody))
        XCTAssertTrue(sent.record)
    }

    func testCamerasOfAnOlderServerCannotMove() async throws {
        StubURLProtocol.handler = { _ in
            (200, Data(#"[{"id":"a","name":"A"},{"id":"b","name":"B","can_move":true}]"#.utf8))
        }
        let cameras = try await api.cameras()
        XCTAssertEqual(cameras.map(\.canMove), [false, true])
    }

    func testMoveSendsThousandths() async throws {
        StubURLProtocol.handler = { _ in (200, Data(#"{"is_moving":true}"#.utf8)) }
        let isMoving = try await api.move(camera, right: 0.25, down: -0.1004)
        XCTAssertTrue(isMoving)
        XCTAssertEqual(StubURLProtocol.lastRequest?.httpMethod, "POST")
        let sent = try JSONDecoder().decode(Move.self, from: XCTUnwrap(StubURLProtocol.lastBody))
        XCTAssertEqual(sent, Move(right: 250, down: -100))
    }

    func testProblems() async {
        let answers: [(Int, String, BeaconError)] = [(500, "", .badStatus(500)), (200, "<html>", .invalidResponse)]
        for (status, body, expected) in answers {
            StubURLProtocol.handler = { _ in (status, Data(body.utf8)) }
            do {
                _ = try await api.cameras()
                XCTFail("expected \(expected)")
            } catch { XCTAssertEqual(error as? BeaconError, expected) }
        }
    }
}
