import AVFoundation
import Observation
import UIKit
import VideoToolbox

/// Shows a camera's live video, about a second behind, and connects again when it is lost.
@MainActor
@Observable
final class LivePlayer {
    enum State: Equatable { case stopped, connecting, playing }

    /// How far behind the newest frame it starts, in seconds. Cameras send in bursts, up to half a second apart.
    private static let startLag = 0.8
    /// The most it may fall behind.
    private static let maxLag = 2.5

    private(set) var state: State = .stopped
    /// Why there is no video, while it tries again.
    private(set) var problem: String?
    /// Whether the server is there, but doesn't get a picture from the camera.
    private(set) var isGone = false

    @ObservationIgnored let layer = AVSampleBufferDisplayLayer()
    @ObservationIgnored private let sound = AVSampleBufferAudioRenderer()
    @ObservationIgnored private let clock = AVSampleBufferRenderSynchronizer()
    @ObservationIgnored private var task: Task<Void, Never>?
    /// Of the frames of this connection, in seconds.
    @ObservationIgnored private var oldest: Double?
    @ObservationIgnored private var newest = 0.0

    var isMuted = true {
        didSet { if isMuted != oldValue { sound.flush() } }
    }

    /// The picture it was frozen at, to show over the video, which goes on.
    private(set) var still: UIImage?
    var isFrozen = false {
        didSet {
            guard isFrozen != oldValue else { return }
            still = isFrozen && state == .playing ? picture() : nil
        }
    }
    /// Of the picture, in pixels.
    private(set) var size = CGSize(width: 16, height: 9)

    init() {
        layer.videoGravity = .resizeAspect
        clock.delaysRateChangeUntilHasSufficientMediaData = false
        clock.addRenderer(layer.sampleBufferRenderer)
        clock.addRenderer(sound)
    }

    func start(_ url: URL) {
        stop()
        state = .connecting
        task = Task { [weak self] in
            var wait = 1.0
            while !Task.isCancelled {
                do {
                    for try await frames in LiveStream.open(url) {
                        guard let self, !Task.isCancelled else { return }
                        self.show(frames)
                        wait = 1
                    }
                    if Task.isCancelled { return }
                } catch {
                    if Task.isCancelled { return }
                    if case BeaconError.badStatus = error { self?.isGone = true } else { self?.isGone = false }
                    self?.problem = BeaconError.message(for: error is BeaconError ? error : BeaconError.unreachable)
                }
                self?.reset()
                self?.state = .connecting
                try? await Task.sleep(for: .seconds(wait))
                wait = min(8, wait * 2)
            }
        }
    }

    func stop() {
        task?.cancel()
        task = nil
        reset()
        state = .stopped
        problem = nil
        isGone = false
    }

    /// The last picture stays.
    private func reset() {
        clock.rate = 0
        layer.sampleBufferRenderer.flush()
        sound.flush()
        oldest = nil
    }

    private func show(_ frames: FragmentedMP4.Frames) {
        guard frames.isVideo else {
            // Without sound nothing goes there: it would stop the music of other apps.
            if !isMuted, state == .playing { frames.buffers.forEach(sound.enqueue) }
            return
        }
        let renderer = layer.sampleBufferRenderer
        if renderer.status == .failed || renderer.requiresFlushToResumeDecoding { renderer.flush() }
        if let format = frames.buffers.first?.formatDescription {
            let pixels = CMVideoFormatDescriptionGetDimensions(format)
            let found = CGSize(width: Int(pixels.width), height: Int(pixels.height))
            if found != size, found.width > 0, found.height > 0 { size = found }
        }
        for frame in frames.buffers {
            let time = frame.presentationTimeStamp.seconds
            if oldest == nil {
                oldest = time
                newest = time
                clock.setRate(0, time: frame.presentationTimeStamp)
            }
            newest = max(newest, time + frame.duration.seconds)
            renderer.enqueue(frame)
        }
        keepUp()
    }

    /// Stays close to the newest frame.
    private func keepUp() {
        guard let oldest, newest - oldest >= Self.startLag else { return }
        let lag = newest - clock.currentTime().seconds
        guard state != .playing || lag < 0 || lag > Self.maxLag else { return }
        if state == .playing { sound.flush() }
        clock.setRate(1, time: CMTime(seconds: newest - Self.startLag, preferredTimescale: 90_000))
        state = .playing
        problem = nil
        isGone = false
    }

    /// What it shows now.
    private func picture() -> UIImage? {
        // It is only given while the clock stands.
        clock.rate = 0
        defer { clock.rate = 1 }
        guard let pixels = layer.sampleBufferRenderer.displayedPixelBuffer() else { return nil }
        var image: CGImage?
        VTCreateCGImageFromCVPixelBuffer(pixels, options: nil, imageOut: &image)
        return image.map { UIImage(cgImage: $0) }
    }
}
