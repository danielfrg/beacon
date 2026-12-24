import AVFoundation
import XCTest
@testable import Beacon

/// The server sends less than was asked for, which `AVPlayer` alone doesn't take.
@MainActor
final class RecordingLoaderTests: XCTestCase {
    private nonisolated static let largest = 5000

    private func serve(_ file: Data) {
        StubURLProtocol.headers = { request in
            let (from, to) = Self.range(request, file.count)
            return ["Content-Range": "bytes \(from)-\(to)/\(file.count)", "Content-Type": "video/mp4"]
        }
        StubURLProtocol.handler = { request in
            let (from, to) = Self.range(request, file.count)
            return (206, file[from...to])
        }
    }

    private nonisolated static func range(_ request: URLRequest, _ size: Int) -> (Int, Int) {
        let parts = request.value(forHTTPHeaderField: "Range")!.dropFirst(6).split(separator: "-").compactMap { Int($0) }
        let from = parts[0]
        return (from, min(size - 1, from + largest - 1, parts.count > 1 ? parts[1] : .max))
    }

    override func tearDown() async throws { StubURLProtocol.headers = nil }

    func testPlaysARecordingThatComesInParts() async throws {
        let file = try Data(contentsOf: XCTUnwrap(Bundle(for: Self.self).url(forResource: "live", withExtension: "mp4")))
        serve(file)
        let loader = RecordingLoader(url: URL(string: "http://example.com/clip.mp4")!, session: StubURLProtocol.session())
        let asset = loader.asset()
        let duration = try await asset.load(.duration)
        XCTAssertEqual(duration.seconds, 2, accuracy: 0.2)
        let generator = AVAssetImageGenerator(asset: asset)
        let (image, _) = try await generator.image(at: CMTime(seconds: 1.5, preferredTimescale: 600))
        XCTAssertEqual(image.width, 160)
        withExtendedLifetime(loader) {}
    }

    func testAnAnswerWithoutARangeFails() async {
        StubURLProtocol.handler = { _ in (200, Data("no".utf8)) }
        let url = URL(string: "http://example.com/clip.mp4")!
        do {
            _ = try await RecordingLoader.load(0..<2, from: url, session: StubURLProtocol.session())
            XCTFail("expected a failure")
        } catch { XCTAssertEqual(error as? BeaconError, .invalidResponse) }
    }
}
