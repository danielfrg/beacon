import XCTest

/// Uses the app with a real server, which has to have a recording. Without `TEST_RUNNER_BEACON_URL` they are
/// skipped. `TEST_RUNNER_SCREENSHOTS` is a folder for pictures of each step, in the simulator.
/// `TEST_RUNNER_MOVE_CAMERA` is the name of a camera that may be turned: it is, there and back.
final class FlowUITests: XCTestCase {
    private var app: XCUIApplication!

    override func setUpWithError() throws {
        continueAfterFailure = false
        let environment = ProcessInfo.processInfo.environment
        guard let server = environment["BEACON_URL"] else { throw XCTSkip("no server to test with") }
        app = XCUIApplication()
        app.launchArguments = ["-serverURL", server]
        if let look = environment["APPEARANCE"] { app.launchArguments += ["-appearance", look] }
        XCUIDevice.shared.orientation = .portrait
        app.launch()
    }

    private func snap(_ name: String) {
        let screenshot = XCUIScreen.main.screenshot()
        let attachment = XCTAttachment(screenshot: screenshot)
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
        if let folder = ProcessInfo.processInfo.environment["SCREENSHOTS"] {
            try? screenshot.pngRepresentation.write(to: URL(fileURLWithPath: folder).appendingPathComponent("\(name).png"))
        }
    }

    private func openFirstCamera() {
        let card = app.buttons.matching(NSPredicate(format: "label ENDSWITH ', live'")).firstMatch
        XCTAssertTrue(card.waitForExistence(timeout: 15))
        snap("cameras")
        card.tap()
        XCTAssertTrue(app.buttons["Pause"].waitForExistence(timeout: 10))
    }

    func testLiveAndHistory() {
        openFirstCamera()
        XCTAssertTrue(app.staticTexts["Live"].waitForExistence(timeout: 10))
        sleep(4)
        snap("live")

        app.buttons["Back 10 seconds"].tap()
        XCTAssertTrue(app.buttons["Go to live"].waitForExistence(timeout: 5))
        sleep(3)
        snap("history")

        let from = app.coordinate(withNormalizedOffset: CGVector(dx: 0.45, dy: 0.85))
        from.press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.45, dy: 0.6)))
        sleep(3)
        snap("scrolled")

        app.buttons["Save a clip"].tap()
        XCTAssertTrue(app.buttons["Save"].waitForExistence(timeout: 5))
        sleep(1)
        snap("selection")
        app.buttons["Save"].tap()
        XCTAssertTrue(app.buttons["Save to Photos"].waitForExistence(timeout: 40))
        snap("saved")
        app.buttons["Done"].tap()
        app.buttons["Cancel"].tap()

        XCUIDevice.shared.orientation = .landscapeLeft
        sleep(3)
        snap("landscape")
        XCUIDevice.shared.orientation = .portrait
        sleep(1)
        app.buttons["Go to live"].tap()
        XCTAssertTrue(app.staticTexts["Live"].waitForExistence(timeout: 10))
    }

    func testMovingTheCamera() throws {
        guard let name = ProcessInfo.processInfo.environment["MOVE_CAMERA"] else { throw XCTSkip("no camera to turn") }
        let card = app.buttons["\(name), live"]
        XCTAssertTrue(card.waitForExistence(timeout: 15))
        card.tap()
        XCTAssertTrue(app.buttons["Move the camera"].waitForExistence(timeout: 10))
        // Before it hides like the other controls. After that it stays.
        app.buttons["Move the camera"].tap()
        sleep(4)
        let video = app.descendants(matching: .any).matching(NSPredicate(format: "label == 'Video'")).firstMatch
        let (left, right) = (CGVector(dx: 0.35, dy: 0.5), CGVector(dx: 0.65, dy: 0.5))
        for (step, from, to) in [("there", left, right), ("back", right, left)] {
            snap("move-\(step)-1-before")
            video.coordinate(withNormalizedOffset: from)
                .press(forDuration: 0.05, thenDragTo: video.coordinate(withNormalizedOffset: to), withVelocity: .slow,
                       thenHoldForDuration: 0.2)
            XCTAssertTrue(app.staticTexts["Turning…"].waitForExistence(timeout: 3))
            snap("move-\(step)-2-turning")
            XCTAssertTrue(app.staticTexts["Drag or tap to turn"].waitForExistence(timeout: 20))
            snap("move-\(step)-3-there")
        }
        app.buttons["Move the camera"].tap()
        XCTAssertFalse(app.staticTexts["Drag or tap to turn"].exists)
    }

    /// Recordings are about a minute each, so at 8× it goes through some of them.
    func testPlaysOnFromClipToClip() throws {
        openFirstCamera()
        app.buttons["Back 10 seconds"].tap()
        XCTAssertTrue(app.buttons["Go to live"].waitForExistence(timeout: 5))
        let from = app.coordinate(withNormalizedOffset: CGVector(dx: 0.45, dy: 0.85))
        from.press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.45, dy: 0.6)))
        sleep(2)
        app.buttons["Speed"].tap()
        app.buttons["8×"].tap()
        let before = try shownTime()
        sleep(20)
        let passed = try shownTime().timeIntervalSince(before)
        XCTAssertGreaterThan(passed, 110)
        XCTAssertLessThan(passed, 200)
    }

    private func shownTime() throws -> Date {
        let shown = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Today, '")).firstMatch.label
        let format = DateFormatter()
        format.dateFormat = "h:mm:ss a"
        let text = shown.dropFirst("Today, ".count).replacingOccurrences(of: "\u{202F}", with: " ")
        return try XCTUnwrap(format.date(from: text), "not a time: \(shown)")
    }

    func testEventsAndSettings() {
        XCTAssertTrue(app.tabBars.buttons["Events"].waitForExistence(timeout: 10))
        app.tabBars.buttons["Events"].tap()
        sleep(4)
        snap("events")
        let event = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Person,'")).firstMatch
        if event.exists {
            event.tap()
            XCTAssertTrue(app.buttons["Go to live"].waitForExistence(timeout: 10))
            sleep(4)
            snap("event")
            app.navigationBars.buttons.firstMatch.tap()
        }
        app.tabBars.buttons["Settings"].tap()
        sleep(1)
        snap("settings")
        app.buttons["system"].tap()
        XCTAssertTrue(app.staticTexts["Running for"].waitForExistence(timeout: 10))
        snap("system")
    }
}
