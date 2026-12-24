import AVFoundation
import UniformTypeIdentifiers

/// Gets recordings for `AVPlayer`, which doesn't take it when a server sends less than it asked for. Beacon
/// never sends more than a megabyte at once.
final class RecordingLoader: NSObject, AVAssetResourceLoaderDelegate, @unchecked Sendable {
    private static let scheme = "beacon-recording"
    /// One for all, so that connections are used again. Recordings are too large to keep.
    private static let session: URLSession = {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.urlCache = nil
        configuration.timeoutIntervalForRequest = BeaconAPI.requestTimeout
        return URLSession(configuration: configuration)
    }()

    private let url: URL
    private let session: URLSession
    /// Only used on `queue`.
    private var tasks: [ObjectIdentifier: Task<Void, Never>] = [:]
    private let queue = DispatchQueue(label: "recording")

    init(url: URL, session: URLSession = RecordingLoader.session) {
        self.url = url
        self.session = session
    }

    deinit { tasks.values.forEach { $0.cancel() } }

    /// The loader has to be kept as long as this.
    func asset() -> AVURLAsset {
        // With a scheme it doesn't know, the player asks the delegate.
        var parts = URLComponents(url: url, resolvingAgainstBaseURL: false)!
        parts.scheme = Self.scheme
        let asset = AVURLAsset(url: parts.url!)
        asset.resourceLoader.setDelegate(self, queue: queue)
        return asset
    }

    func resourceLoader(_ loader: AVAssetResourceLoader,
                        shouldWaitForLoadingOfRequestedResource request: AVAssetResourceLoadingRequest) -> Bool {
        let (url, session) = (url, session)
        tasks[ObjectIdentifier(request)] = Task { [weak self] in
            do {
                try await Self.answer(request, from: url, session: session)
                if !Task.isCancelled { request.finishLoading() }
            } catch {
                if !Task.isCancelled { request.finishLoading(with: error) }
            }
            self?.queue.async { self?.tasks[ObjectIdentifier(request)] = nil }
        }
        return true
    }

    func resourceLoader(_ loader: AVAssetResourceLoader, didCancel request: AVAssetResourceLoadingRequest) {
        tasks.removeValue(forKey: ObjectIdentifier(request))?.cancel()
    }

    private static func answer(_ request: AVAssetResourceLoadingRequest, from url: URL,
                               session: URLSession) async throws {
        if let info = request.contentInformationRequest {
            let part = try await load(0..<2, from: url, session: session)
            info.contentType = UTType.mpeg4Movie.identifier
            info.contentLength = part.total
            info.isByteRangeAccessSupported = true
        }
        guard let wanted = request.dataRequest else { return }
        var position = wanted.currentOffset
        var end = wanted.requestsAllDataToEndOfResource
            ? Int64.max : wanted.requestedOffset + Int64(wanted.requestedLength)
        while position < end {
            let part = try await load(position..<end, from: url, session: session)
            try Task.checkCancellation()
            guard !part.data.isEmpty else { throw BeaconError.invalidResponse }
            wanted.respond(with: part.data)
            position += Int64(part.data.count)
            end = min(end, part.total)
        }
    }

    /// The start of a range, or all of it, and how long the whole file is.
    static func load(_ range: Range<Int64>, from url: URL,
                     session: URLSession) async throws -> (data: Data, total: Int64) {
        var request = URLRequest(url: url)
        let last = range.upperBound == .max ? "" : String(range.upperBound - 1)
        request.setValue("bytes=\(range.lowerBound)-\(last)", forHTTPHeaderField: "Range")
        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse, http.statusCode == 206,
              let total = http.value(forHTTPHeaderField: "Content-Range")?.split(separator: "/").last.flatMap({ Int64($0) })
        else { throw BeaconError.invalidResponse }
        return (data, total)
    }
}
