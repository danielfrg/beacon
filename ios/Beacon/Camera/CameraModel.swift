import Foundation
import Observation

/// One camera: live, or at a moment of its recordings.
@MainActor
@Observable
final class CameraModel {
    enum Mode { case live, history }
    enum Edge { case start, end }

    let camera: Camera
    @ObservationIgnored let api: BeaconAPI
    let history: HistoryStore
    let live = LivePlayer()
    let recording: RecordingPlayer
    let mover: CameraMover

    private(set) var mode: Mode = .live
    /// The moment that is shown, or now while live.
    private(set) var at: Milliseconds
    private(set) var now: Milliseconds = .now
    /// Milliseconds in a point of the timeline.
    var scale: Milliseconds = 4000
    /// The part to save.
    private(set) var selection: Span?

    var isMuted = true {
        didSet {
            Sound.set(on: !isMuted)
            live.isMuted = isMuted
            recording.isMuted = isMuted
        }
    }
    var speed: Float = 1 { didSet { recording.speed = speed } }

    /// Where to go as soon as it is known what was recorded.
    @ObservationIgnored private var pending: Milliseconds?
    @ObservationIgnored private var isScrubbing = false
    @ObservationIgnored private var wasPlaying = true
    @ObservationIgnored private var isVisible = false

    /// Seconds of video before an event, to see where it comes from.
    static let before: Milliseconds = 3 * .second

    /// Live, or at a moment.
    init(camera: Camera, api: BeaconAPI, at: Milliseconds? = nil) {
        self.camera = camera
        self.api = api
        self.at = at ?? .now
        pending = at
        if at != nil { mode = .history }
        history = HistoryStore(camera: camera, api: api)
        mover = CameraMover(camera: camera, api: api)
        recording = RecordingPlayer { api.recordingURL(camera, $0) }
        recording.onTime = { [weak self] in self?.at = $0 }
        mover.onTurning = { [live] in live.isFrozen = $0 }
        recording.onEnd = { [weak self] in self?.goLive() }
    }

    // MARK: while it is on the screen

    func appear() {
        guard !isVisible else { return }
        isVisible = true
        Sound.set(on: !isMuted)
        now = .now
        if mode == .live {
            at = now
            live.start(api.liveURL(camera))
        } else if pending == nil {
            // Back from the background.
            recording.seek(to: at)
        }
    }

    func disappear() {
        isVisible = false
        mover.stop()
        live.stop()
        recording.setPlaying(false)
    }

    func close() {
        disappear()
        recording.close()
        Sound.set(on: false)
    }

    func tick(_ time: Milliseconds = .now) {
        now = time
        if mode == .live, !isScrubbing { at = time }
    }

    /// There can be new clips.
    func loaded() {
        recording.clips = history.clips
        guard let pending, history.state == .ready else { return }
        self.pending = nil
        go(to: pending)
    }

    /// Oldest moment on the timeline.
    var oldest: Milliseconds { min(history.clips.first?.start ?? now, now) }
    /// After it there is only live video.
    var newest: Milliseconds { history.clips.last?.end ?? 0 }

    /// The days in UTC around the moment, however tall the timeline is.
    var days: [String] { UTCDay.between(at - 1500 * scale, min(now, at + 200 * scale)) }

    /// Set where nothing was recorded.
    var gone: NoPicture? {
        guard mode == .history, history.state == .ready, history.clips.isGap(at) else { return nil }
        return NoPicture(since: history.clips.before(at)?.end)
    }

    // MARK: moving

    /// Goes to a moment, or to the closest one after it that was recorded. After the last one, that is live.
    func go(to time: Milliseconds) {
        guard history.state == .ready else { return pending = time }
        guard let found = history.clips.nearest(to: time) else { return goLive() }
        enterHistory()
        at = found
        recording.setPlaying(true)
        recording.seek(to: found)
    }

    func go(to event: Event) { go(to: max(event.start - Self.before, oldest)) }

    func goLive() {
        pending = nil
        recording.setPlaying(false)
        at = now
        guard mode != .live || live.state == .stopped else { return }
        mode = .live
        if isVisible { live.start(api.liveURL(camera)) }
    }

    func skip(_ length: Milliseconds) {
        // The last minute isn't there yet, so back from live is to the end of what is.
        go(to: min(at, newest) + length)
    }

    func togglePlaying() {
        // Where nothing was recorded, it goes on with what comes after.
        if gone != nil { return go(to: at) }
        recording.setPlaying(!recording.isPlaying)
    }

    func scrub(_ time: Milliseconds) {
        if !isScrubbing {
            isScrubbing = true
            wasPlaying = mode == .live || recording.isPlaying
            recording.setPlaying(false)
        }
        at = time
        // Live video goes on until there is something else to see.
        guard mode == .history || history.clips.at(time) != nil else { return }
        enterHistory()
        recording.seek(to: time, isExact: false)
    }

    /// Where nothing was recorded, it stays there.
    func scrubEnd(_ time: Milliseconds) {
        isScrubbing = false
        guard time <= newest else { return goLive() }
        enterHistory()
        at = time
        recording.setPlaying(wasPlaying && !history.clips.isGap(time))
        recording.seek(to: time)
    }

    private func enterHistory() {
        guard mode == .live else { return }
        mode = .history
        mover.stop()
        live.stop()
    }

    // MARK: visits

    /// Room for where `go(to:)` an event ends up before it.
    private static let near: Milliseconds = before + .second

    var previousEvent: Event? { history.events.last { $0.start < at - Self.near } }
    var nextEvent: Event? { mode == .live ? nil : history.events.first { $0.start > at + Self.near } }

    /// Whether the moment is in a visit, or in the video before it.
    func isShowing(_ event: Event) -> Bool {
        mode == .history && event.start - Self.near <= at && at <= event.end
    }

    // MARK: choosing a part

    /// Starts with a minute, or more when that would be too small to grab.
    func startSelection() {
        guard let first = history.spans.first?.start, newest > first else { return }
        let half = min(max(30 * .second, 50 * scale), VideoExport.longest / 2)
        let start = max(first, min(at, newest - half) - half)
        selection = Span(start: start, end: min(newest, start + 2 * half))
        if mode == .live { go(to: max(first, start)) }
        recording.setPlaying(false)
    }

    func endSelection() { selection = nil }

    /// Moves an end of it, as far as the other one lets it.
    func move(_ edge: Edge, to time: Milliseconds) {
        guard var span = selection else { return }
        switch edge {
        case .start: span.start = max(oldest, span.end - VideoExport.longest, min(time, span.end - .second))
        case .end: span.end = min(newest, span.start + VideoExport.longest, max(time, span.start + .second))
        }
        selection = span
    }

    var isSelectionRecorded: Bool {
        guard let selection else { return false }
        return history.spans.contains { $0.start < selection.end && $0.end > selection.start }
    }
}
