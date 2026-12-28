import AVFoundation
import Observation

/// Plays the clips of a camera as if they were one long video. While one of its two players is shown, the
/// other one gets the next clip ready.
@MainActor
@Observable
final class RecordingPlayer {
    @MainActor
    final class Screen {
        let player = AVPlayer()
        let layer: AVPlayerLayer
        fileprivate var clip: Clip?
        fileprivate var loader: RecordingLoader?

        fileprivate init() {
            layer = AVPlayerLayer(player: player)
            layer.videoGravity = .resizeAspect
            player.isMuted = true
        }
    }

    /// Seconds before a clip that doesn't load counts as broken.
    private static let patience = 12.0

    let screens = [Screen(), Screen()]
    private(set) var shown = 0
    /// Whether there is a picture of the moment to see.
    private(set) var isReady = false
    private(set) var isSeeking = false
    /// Whether nothing was recorded there. Then it shows the last picture from before.
    private(set) var isGap = false
    private(set) var problem: String?
    private(set) var isPlaying = false
    var speed: Float = 1 { didSet { if isPlaying, !isSeeking { play() } } }
    var isMuted = true { didSet { screens[shown].player.isMuted = isMuted } }

    @ObservationIgnored var clips: [Clip] = []
    /// While it plays, with the moment it shows.
    @ObservationIgnored var onTime: (Milliseconds) -> Void = { _ in }
    /// After the last clip.
    @ObservationIgnored var onEnd: () -> Void = {}

    @ObservationIgnored private let url: (Clip) -> URL
    @ObservationIgnored private var wanted: (time: Milliseconds, isExact: Bool)?
    @ObservationIgnored private var seeking: Task<Void, Never>?
    @ObservationIgnored private var observers: [(AVPlayer, Any)] = []
    @ObservationIgnored private var endings: Task<Void, Never>?

    init(url: @escaping (Clip) -> URL) { self.url = url }

    /// Goes to a moment. While it is on its way to one, only the last call counts. Close to it is enough while
    /// the user moves on, and much faster.
    func seek(to time: Milliseconds, isExact: Bool = true) {
        wanted = (time, isExact)
        guard seeking == nil else { return }
        if observers.isEmpty { observe() }
        isSeeking = true
        seeking = Task {
            while let (time, isExact) = wanted, !Task.isCancelled {
                wanted = nil
                await show(time, isExact: isExact)
            }
            if Task.isCancelled { return }
            seeking = nil
            isSeeking = false
            if isPlaying { play() }
        }
    }

    func setPlaying(_ playing: Bool) {
        isPlaying = playing
        if !playing { screens[shown].player.pause() } else if !isSeeking { play() }
    }

    /// Forgets everything, and stops loading.
    func close() {
        seeking?.cancel()
        seeking = nil
        wanted = nil
        endings?.cancel()
        endings = nil
        for (player, observer) in observers { player.removeTimeObserver(observer) }
        observers = []
        for screen in screens { unload(screen) }
        isPlaying = false
        isReady = false
        isSeeking = false
        isGap = false
        problem = nil
    }

    // MARK: private

    private func observe() {
        for (index, screen) in screens.enumerated() {
            let interval = CMTime(value: 1, timescale: 10)
            let observer = screen.player.addPeriodicTimeObserver(forInterval: interval, queue: .main) { [weak self] time in
                MainActor.assumeIsolated {
                    guard let self, self.isPlaying, !self.isSeeking, self.shown == index, let clip = screen.clip,
                          screen.player.timeControlStatus == .playing else { return }
                    self.onTime(min(clip.end, clip.start + time.seconds * 1000))
                }
            }
            observers.append((screen.player, observer))
        }
        endings = Task { [weak self] in
            for await note in NotificationCenter.default.notifications(named: AVPlayerItem.didPlayToEndTimeNotification) {
                guard let self else { return }
                if let item = note.object as? AVPlayerItem, item === self.screens[self.shown].player.currentItem,
                   self.isPlaying, !self.isSeeking { self.ended() }
            }
        }
    }

    private func show(_ time: Milliseconds, isExact: Bool) async {
        isGap = clips.isGap(time)
        guard let clip = clips.at(time) ?? clips.before(time) else {
            problem = "Nothing was recorded here"
            screens[shown].player.pause()
            return
        }
        let index = screens[shown].clip == clip ? shown : 1 - shown
        let screen = screens[index]
        load(clip, on: screen)
        do {
            guard let item = screen.player.currentItem else { return }
            try await wait(for: item) { item.status != .unknown }
            guard item.status == .readyToPlay else { throw BeaconError.invalidResponse }

            let last = max(0, item.duration.seconds - 0.1)
            let target = CMTime(seconds: isGap ? last : min((time - clip.start) / 1000, last), preferredTimescale: 90_000)
            let tolerance = isExact ? CMTime.zero : CMTime(seconds: 2, preferredTimescale: 1)
            if screen.player.currentTime() != target {
                _ = await screen.player.seek(to: target, toleranceBefore: tolerance, toleranceAfter: tolerance)
            }
            try await wait(for: item) { screen.layer.isReadyForDisplay }
            if index != shown {
                screens[shown].player.pause()
                screens[shown].player.isMuted = true
                shown = index
            }
            screen.player.isMuted = isMuted
            isReady = true
            problem = nil
        } catch {
            guard !Task.isCancelled else { return }
            unload(screen)
            problem = "This recording can't be played"
        }
    }

    /// Until it is so. Fails when that takes too long.
    private func wait(for item: AVPlayerItem, until isDone: () -> Bool) async throws {
        let deadline = Date().addingTimeInterval(Self.patience)
        while !isDone() {
            if item.status == .failed || Date() > deadline { throw BeaconError.invalidResponse }
            try await Task.sleep(for: .milliseconds(15))
        }
    }

    private func load(_ clip: Clip, on screen: Screen) {
        guard screen.clip != clip else { return }
        let loader = RecordingLoader(url: url(clip))
        let item = AVPlayerItem(asset: loader.asset())
        item.preferredForwardBufferDuration = 8
        screen.clip = clip
        screen.loader = loader
        screen.player.isMuted = true
        screen.player.replaceCurrentItem(with: item)
    }

    private func unload(_ screen: Screen) {
        screen.player.replaceCurrentItem(with: nil)
        screen.clip = nil
        screen.loader = nil
    }

    private var next: Clip? { screens[shown].clip.flatMap { clips.after($0.start) } }

    private func play() {
        guard problem == nil, !isGap, screens[shown].clip != nil else { return }
        screens[shown].player.rate = speed
        if let next { load(next, on: screens[1 - shown]) }
    }

    private func ended() {
        if let next { seek(to: next.start) } else { onEnd() }
    }
}
