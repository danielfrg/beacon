import UIKit
import Observation

/// Allows at most `limit` operations at once; extra callers wait their turn.
actor RequestLimiter {
    static let shared = RequestLimiter(limit: 4)

    private let limit: Int
    private var active = 0
    private var waiters: [CheckedContinuation<Void, Never>] = []

    init(limit: Int) { self.limit = limit }

    func run<T: Sendable>(_ operation: @Sendable () async throws -> T) async throws -> T {
        if active >= limit {
            await withCheckedContinuation { waiters.append($0) }
        } else {
            active += 1
        }
        defer { release() }
        return try await operation()
    }

    private func release() {
        if waiters.isEmpty {
            active -= 1
        } else {
            waiters.removeFirst().resume() // hand the slot straight to the next waiter
        }
    }
}

/// The last picture of each camera, to have something to show until there is video.
@MainActor
final class LatestPictures {
    static let shared = LatestPictures()
    private var pictures: [Camera: (image: UIImage, time: Date?)] = [:]

    subscript(camera: Camera) -> UIImage? { pictures[camera]?.image }
    func time(of camera: Camera) -> Milliseconds? { pictures[camera]?.time.map { $0.timeIntervalSince1970 * 1000 } }
    func set(_ image: UIImage, for camera: Camera, from time: Date?) { pictures[camera] = (image, time) }
}

/// Keeps one camera's latest snapshot fresh by polling while started.
@MainActor
@Observable
final class SnapshotModel {
    typealias Fetch = @Sendable (Camera) async throws -> UIImage
    typealias FetchLast = @Sendable (Camera) async throws -> (image: UIImage, time: Date?)

    static let freshWindow: TimeInterval = 10
    nonisolated static func interval(lowPower: Bool) -> TimeInterval { lowPower ? 10 : 2 }

    private(set) var image: UIImage?
    private(set) var lastUpdated: Date?
    private(set) var isFresh = false
    /// True while fetches are failing.
    private(set) var hasFailed = false

    private let camera: Camera
    private let fetch: Fetch
    private let fetchLast: FetchLast?
    private let now: () -> Date
    private let interval: () -> TimeInterval
    private let sleep: (TimeInterval) async -> Void
    private var task: Task<Void, Never>?

    init(camera: Camera,
         fetch: @escaping Fetch,
         fetchLast: FetchLast? = nil,
         now: @escaping () -> Date = { Date() },
         interval: @escaping () -> TimeInterval = { SnapshotModel.interval(lowPower: ProcessInfo.processInfo.isLowPowerModeEnabled) },
         sleep: @escaping (TimeInterval) async -> Void = { try? await Task.sleep(for: .seconds($0)) }) {
        self.camera = camera
        self.fetch = fetch
        self.fetchLast = fetchLast
        self.now = now
        self.interval = interval
        self.sleep = sleep
    }

    /// Production fetcher: goes through the shared request limiter.
    static func fetcher(api: BeaconAPI) -> Fetch {
        { camera in
            let data = try await RequestLimiter.shared.run { try await api.picture(camera) }
            guard let image = await EventPictures.decode(data, largestSide: 1280) else { throw BeaconError.invalidResponse }
            await MainActor.run { LatestPictures.shared.set(image, for: camera, from: Date()) }
            return image
        }
    }

    static func lastFetcher(api: BeaconAPI) -> FetchLast {
        { camera in
            let last = try await RequestLimiter.shared.run { try await api.lastPicture(camera) }
            guard let image = await EventPictures.decode(last.data, largestSide: 1280) else { throw BeaconError.invalidResponse }
            await MainActor.run { LatestPictures.shared.set(image, for: camera, from: last.time?.date) }
            return (image, last.time?.date)
        }
    }

    func start() {
        guard task == nil else { return }
        task = Task { [weak self] in
            while !Task.isCancelled {
                guard let self else { return }
                await self.tick()
                await self.sleep(self.interval())
            }
        }
    }

    func stop() {
        task?.cancel()
        task = nil
    }

    private func tick() async {
        if let fetched = try? await fetch(camera), !Task.isCancelled {
            image = fetched
            lastUpdated = now()
            hasFailed = false
        } else if !Task.isCancelled {
            hasFailed = true
            // The server can know one from before the app was opened.
            if image == nil, let last = try? await fetchLast?(camera), !Task.isCancelled {
                image = last.image
                lastUpdated = last.time
            }
        }
        isFresh = lastUpdated.map { now().timeIntervalSince($0) < Self.freshWindow } ?? false
    }
}
