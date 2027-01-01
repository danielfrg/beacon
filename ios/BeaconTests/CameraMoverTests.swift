import XCTest
@testable import Beacon

@MainActor
final class CameraMoverTests: XCTestCase {
    private let api = BeaconAPI(baseURL: URL(string: "http://example.com")!, session: StubURLProtocol.session())

    private func mover(canMove: Bool = true) -> CameraMover {
        CameraMover(camera: Camera(id: "porch", name: "Porch", canMove: canMove), api: api) { _ in }
    }

    private func sent() throws -> Move {
        try JSONDecoder().decode(Move.self, from: XCTUnwrap(StubURLProtocol.lastBody))
    }

    func testADragMovesTheOtherWayAndThePictureStaysUntilItIsThere() async throws {
        var polls = 0
        StubURLProtocol.handler = { request in
            if request.httpMethod == "GET" { polls += 1 }
            return (200, Data(#"{"is_moving":\#(polls < 3)}"#.utf8))
        }
        let mover = mover()
        var turning: [(Bool, CGPoint)] = []
        mover.onTurning = { [unowned mover] in turning.append(($0, mover.shift)) }
        mover.toggle()
        mover.toggleDrag()
        mover.grab()
        mover.drag(by: CGPoint(x: 0.25, y: -0.5))
        XCTAssertEqual(mover.shift, CGPoint(x: 0.25, y: -0.5))
        await mover.release()
        XCTAssertEqual(polls, 3)
        XCTAssertEqual(turning.map(\.0), [true, false])
        XCTAssertEqual(turning.first?.1, CGPoint(x: 0.25, y: -0.5))
        XCTAssertEqual(mover.shift, .zero)
    }

    func testATapBringsItToTheMiddle() async throws {
        StubURLProtocol.handler = { _ in (200, Data(#"{"is_moving":false}"#.utf8)) }
        let mover = mover()
        mover.toggle()
        await mover.turn(right: 0.3, down: -0.2)
        XCTAssertEqual(try sent(), Move(right: 300, down: -200))
    }

    func testAProblemPutsThePictureBack() async {
        StubURLProtocol.handler = { _ in (500, Data()) }
        let mover = mover()
        mover.toggle()
        await mover.turn(right: 0.3, down: 0)
        XCTAssertNotNil(mover.problem)
        XCTAssertEqual(mover.shift, .zero)
        XCTAssertFalse(mover.isTurning)
    }

    func testOnlyWhenOnAndOnlyWithACameraThatCan() {
        let fixed = mover(canMove: false)
        fixed.toggle()
        XCTAssertFalse(fixed.isOn)
        let mover = mover()
        mover.grab()
        mover.drag(by: CGPoint(x: 0.5, y: 0))
        XCTAssertEqual(mover.shift, .zero)
    }

    func testDragStaysOffUntilToggledOn() async throws {
        var sentMoves: [(String, Move)] = []
        StubURLProtocol.handler = { request in
            if let body = StubURLProtocol.lastBody, let move = try? JSONDecoder().decode(Move.self, from: body) {
                sentMoves.append((request.httpMethod ?? "", move))
            }
            return (200, Data(#"{"is_moving":true}"#.utf8))
        }
        let mover = mover()
        mover.toggle()
        XCTAssertFalse(mover.isDragOn)
        mover.grab()
        mover.drag(by: CGPoint(x: 0.5, y: 0))
        XCTAssertEqual(mover.shift, .zero)
        // Continuous drive works with drag mode off and sends PUT start then PUT stop.
        mover.startDrive(right: CameraMover.driveSpeed, down: 0)
        XCTAssertTrue(mover.isDriving)
        XCTAssertFalse(mover.isTurning)
        mover.stopDrive()
        XCTAssertFalse(mover.isDriving)
        try await Task.sleep(for: .milliseconds(50))
        XCTAssertEqual(sentMoves.first?.0, "PUT")
        XCTAssertEqual(sentMoves.first?.1, Move(right: 350, down: 0))
        XCTAssertEqual(sentMoves.last?.0, "PUT")
        XCTAssertEqual(sentMoves.last?.1, Move(right: 0, down: 0))
    }

    func testStoppingPutsThePictureBack() {
        let mover = mover()
        mover.toggle()
        mover.toggleDrag()
        mover.grab()
        mover.drag(by: CGPoint(x: 3, y: 0))
        XCTAssertEqual(mover.shift.x, 1)
        mover.stop()
        XCTAssertEqual(mover.shift, .zero)
        XCTAssertFalse(mover.isDragged)
        XCTAssertFalse(mover.isDragOn)
    }
}
