import Foundation
import Observation

/// The visits to all cameras, newest first. Older days are loaded as they are needed.
@MainActor
@Observable
final class EventsStore {
    enum State: Equatable { case idle, loading, failed(String) }

    /// How many days without any are passed before the user has to ask for more.
    private static let emptyDays = 14

    private(set) var state: State = .idle
    private(set) var events: [Event] = []
    /// Whether everything there is was loaded.
    private(set) var isComplete = false

    @ObservationIgnored private var api: BeaconAPI?
    @ObservationIgnored private var days: [String: [Event]] = [:]
    /// The start of the oldest loaded day.
    @ObservationIgnored private var oldestLoaded: Milliseconds?

    /// Another server starts from the beginning.
    func use(_ api: BeaconAPI?) {
        guard api?.baseURL != self.api?.baseURL else { return }
        self.api = api
        days = [:]
        events = []
        oldestLoaded = nil
        isComplete = false
        state = .idle
    }

    /// The newest event of a camera, of those that are loaded.
    func last(of camera: Camera) -> Event? { events.first { $0.camera == camera.id } }

    /// Looks for new ones. They belong to the day they started on, so that can be yesterday.
    func refresh(now: Milliseconds = .now) async {
        guard let api else { return }
        do {
            let recent = UTCDay.between(now - .day, now)
            var loaded: [String: [Event]] = [:]
            for day in recent { loaded[day] = try await api.events(day: day) }
            guard api.baseURL == self.api?.baseURL else { return }
            days.merge(loaded) { $1 }
            if oldestLoaded == nil { oldestLoaded = ((now - .day) / .day).rounded(.down) * .day }
            if case .failed = state { state = .idle }
            sort()
        } catch is CancellationError {
        } catch {
            if events.isEmpty { state = .failed(BeaconError.message(for: error)) }
        }
    }

    /// Goes back in time until there is something new.
    func loadOlder() async {
        guard let api, state != .loading, !isComplete, var day = oldestLoaded else { return }
        state = .loading
        do {
            let stored = try await api.status().storage?.cameras.map(\.oldest).filter { $0 > 0 } ?? []
            let end = stored.min() ?? .infinity
            for _ in 0..<Self.emptyDays {
                if day <= end { isComplete = true; break }
                day -= .day
                let name = UTCDay.of(day)
                let found = try await api.events(day: name)
                guard api.baseURL == self.api?.baseURL else { return }
                days[name] = found
                oldestLoaded = day
                if !found.isEmpty { break }
            }
            state = .idle
            sort()
        } catch is CancellationError {
            state = .idle
        } catch {
            state = .failed(BeaconError.message(for: error))
        }
    }

    private func sort() {
        let sorted = days.values.joined().sorted { $0.start > $1.start }
        if sorted != events { events = sorted }
    }
}
