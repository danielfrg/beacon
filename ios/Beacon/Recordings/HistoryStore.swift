import Foundation
import Observation

/// What there is to see on a camera's timeline, kept up to date while `run` runs.
@MainActor
@Observable
final class HistoryStore {
    enum State: Equatable { case loading, ready, failed(String) }

    private static let interval = Duration.seconds(15)

    private(set) var state: State = .loading
    /// Oldest first. A new one is there every minute.
    private(set) var clips: [Clip] = []
    /// The stretches they make together.
    private(set) var spans: [Span] = []
    private(set) var motion: [Span] = []
    /// Of the days in `days`.
    private(set) var activity: [Activity] = []
    private(set) var events: [Event] = []

    private struct Day { let activity: [Activity]; let events: [Event] }

    @ObservationIgnored let camera: Camera
    @ObservationIgnored private let api: BeaconAPI
    /// Days that are over don't have to be loaded again while they are on the timeline.
    @ObservationIgnored private var complete: [String: Day] = [:]

    init(camera: Camera, api: BeaconAPI) {
        self.camera = camera
        self.api = api
    }

    /// Loads the recordings again and again, until it is cancelled.
    func run() async {
        while !Task.isCancelled {
            await refresh()
            try? await Task.sleep(for: Self.interval)
        }
    }

    /// The same for what is known of some days in UTC.
    func run(days: [String]) async {
        // Moving fast through the days doesn't load each of them.
        try? await Task.sleep(for: .milliseconds(150))
        while !Task.isCancelled {
            await refresh(days: days)
            try? await Task.sleep(for: Self.interval)
        }
    }

    func refresh() async {
        do {
            async let clips = api.recordings(camera)
            async let motion = api.motion(camera)
            let loaded = try await (clips, motion)
            if loaded.0 != self.clips {
                self.clips = loaded.0
                spans = loaded.0.spans
            }
            if loaded.1 != self.motion { self.motion = loaded.1 }
            state = .ready
        } catch is CancellationError {
        } catch {
            if clips.isEmpty { state = .failed(BeaconError.message(for: error)) }
        }
    }

    func refresh(days: [String], now: Milliseconds = .now) async {
        // The last ten seconds of a day are saved just after it.
        let today = UTCDay.of(now - .minute)
        var loaded: [String: Day] = [:]
        do {
            for day in days {
                if let known = complete[day] { loaded[day] = known; continue }
                async let activity = api.activity(camera, day: day)
                async let events = api.events(day: day)
                loaded[day] = Day(activity: try await activity, events: try await events.filter { $0.camera == camera.id })
            }
        } catch { return }
        complete = loaded.filter { $0.key < today }
        let inOrder = days.sorted().compactMap { loaded[$0] }
        activity = inOrder.flatMap(\.activity)
        events = inOrder.flatMap(\.events)
    }
}
