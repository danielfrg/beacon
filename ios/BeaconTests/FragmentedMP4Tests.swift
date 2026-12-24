import CoreMedia
import XCTest
@testable import Beacon

/// `Fixtures/live.mp4` is two seconds of a test picture and a tone, made like the live video of the server.
final class FragmentedMP4Tests: XCTestCase {
    private func fixture() throws -> Data {
        try Data(contentsOf: XCTUnwrap(Bundle(for: Self.self).url(forResource: "live", withExtension: "mp4")))
    }

    private func check(_ frames: [FragmentedMP4.Frames], line: UInt = #line) throws {
        let video = frames.filter(\.isVideo).flatMap(\.buffers)
        XCTAssertEqual(video.count, 20, line: line)
        // The first one is longer, for what the sound starts with.
        let times = video.map(\.presentationTimeStamp.seconds)
        XCTAssertEqual(times[0], 0, line: line)
        for (a, b) in zip(times.dropFirst(), times.dropFirst(2)) { XCTAssertEqual(b - a, 0.1, accuracy: 0.001, line: line) }
        let keys = video.enumerated().filter { !($1.sampleAttachments[0][.notSync] as? Bool ?? false) }.map(\.offset)
        XCTAssertEqual(keys, [0, 10], line: line)
        let size = CMVideoFormatDescriptionGetDimensions(try XCTUnwrap(video[0].formatDescription))
        XCTAssertEqual([size.width, size.height], [160, 90], line: line)

        let sound = frames.filter { !$0.isVideo }.flatMap(\.buffers)
        XCTAssertGreaterThan(sound.count, 28, line: line)
        XCTAssertEqual(sound[0].formatDescription?.audioStreamBasicDescription?.mSampleRate, 16000, line: line)
    }

    func testAllAtOnce() throws {
        var video = FragmentedMP4()
        try check(video.append(fixture()))
        XCTAssertTrue(video.hasSound)
    }

    func testInSmallPieces() throws {
        var video = FragmentedMP4()
        let data = try fixture()
        var frames: [FragmentedMP4.Frames] = []
        for start in stride(from: 0, to: data.count, by: 333) {
            frames += try video.append(data[start..<min(start + 333, data.count)])
        }
        try check(frames)
    }

    func testTheVideoCanBeDecoded() throws {
        var video = FragmentedMP4()
        let first = try XCTUnwrap(try video.append(fixture()).first(where: \.isVideo)?.buffers.first)
        XCTAssertTrue(first.isValid)
        XCTAssertEqual(first.formatDescription?.mediaSubType, .h264)
        XCTAssertEqual(first.formatDescription?.parameterSets.count, 2)
    }

    func testBrokenDataFails() throws {
        var video = FragmentedMP4()
        XCTAssertThrowsError(try video.append(Data(repeating: 0, count: 100)))
        video = FragmentedMP4()
        XCTAssertThrowsError(try video.append(Data(repeating: 0xFF, count: 100)), "a box can't be that large")
        // Every way of cutting the header short.
        let data = try fixture()
        let moov = 28
        for length in stride(from: 8, to: 400, by: 7) {
            var cut = data[moov..<moov + length]
            cut.replaceSubrange(cut.startIndex..<cut.startIndex + 4, with: [0, 0, UInt8(length >> 8), UInt8(length & 0xFF)])
            video = FragmentedMP4()
            _ = try? video.append(Data(cut))
        }
    }
}
