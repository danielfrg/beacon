import XCTest
@testable import Beacon

final class WallLayoutTests: XCTestCase {
    /// How tall the main camera is with a row of the others.
    private func height(_ width: CGFloat) -> CGFloat {
        let small = (width - 2 * WallLayout.spacing) / 3
        return (width + small) * 9 / 16 + WallLayout.spacing
    }

    func testEventsAreBesideOnlyWhenWide() {
        XCTAssertTrue(WallLayout(size: CGSize(width: 1133, height: 650), cameras: 4).isBeside)
        XCTAssertFalse(WallLayout(size: CGSize(width: 744, height: 1040), cameras: 4).isBeside)
    }

    func testUprightUsesTheWidth() {
        XCTAssertEqual(WallLayout(size: CGSize(width: 744, height: 1040), cameras: 4).width, 712)
    }

    func testBesideLeavesRoomForEventsAndFitsARow() {
        for size in [CGSize(width: 1133, height: 650), CGSize(width: 1376, height: 940), CGSize(width: 1100, height: 400)] {
            let width = WallLayout(size: size, cameras: 4).width
            XCTAssertLessThanOrEqual(width + WallLayout.eventsWidth + 3 * WallLayout.edge, size.width)
            XCTAssertLessThanOrEqual(height(width), size.height - WallLayout.edge + 0.01)
        }
    }

    func testASingleCameraFitsTheHeight() {
        XCTAssertEqual(WallLayout(size: CGSize(width: 1376, height: 466), cameras: 1).width, 800)
    }
}
