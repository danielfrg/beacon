import Foundation

enum BeaconError: Error, Equatable {
    case badStatus(Int)
    case unreachable
    case invalidResponse
    /// iOS refused a plain HTTP connection, for example to a hostname with dots.
    case insecureConnectionBlocked

    /// What to tell the user.
    static func message(for error: Error) -> String {
        switch error as? BeaconError {
        case .unreachable: "Can't reach the server. Check the address and that you're on the same network."
        case .insecureConnectionBlocked:
            "iOS blocked this plain HTTP address. Use an IP address, a .local name or an https:// address."
        case .badStatus(let code): "The server answered with an error (\(code))."
        default: "The server's answer couldn't be read. Is this a Beacon server?"
        }
    }
}

/// The server's JSON API.
struct BeaconAPI {
    /// Seconds before a request gives up, so that a wrong address fails fast.
    static let requestTimeout: TimeInterval = 10

    let baseURL: URL
    var session: URLSession = .shared

    /// Turns what the user typed, like " 192.0.2.10:8080/ ", into `http://192.0.2.10:8080`. Keeps a path,
    /// but no query or fragment.
    static func normalize(_ input: String) -> URL? {
        var text = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return nil }
        if !text.contains("://") { text = "http://" + text }
        guard var parts = URLComponents(string: text), let host = parts.host, !host.isEmpty else { return nil }
        parts.scheme = parts.scheme?.lowercased()
        parts.query = nil
        parts.fragment = nil
        var path = parts.percentEncodedPath
        while path.hasSuffix("/") { path.removeLast() }
        parts.percentEncodedPath = path
        return parts.url
    }

    func cameras() async throws -> [Camera] { try await get(["cameras"]) }
    func recordings(_ camera: Camera) async throws -> [Clip] { try await get(["cameras", camera.id, "recordings"]) }
    func motion(_ camera: Camera) async throws -> [Span] { try await get(["cameras", camera.id, "motion"]) }
    func status() async throws -> ServerStatus { try await get(["status"]) }
    func logs() async throws -> [LogLine] { try await get(["logs"]) }

    /// `day` is one in UTC, see `UTCDay`.
    func activity(_ camera: Camera, day: String) async throws -> [Activity] {
        try await get(["cameras", camera.id, "activity", day])
    }

    /// The events of all cameras that started on a day in UTC.
    func events(day: String) async throws -> [Event] { try await get(["events", day]) }

    func switches(_ camera: Camera) async throws -> Switches { try await get(["cameras", camera.id, "switches"]) }

    /// Returns how it is after that.
    func set(_ switches: Switches, for camera: Camera) async throws -> Switches {
        try await send("PUT", switches, to: ["cameras", camera.id, "switches"])
    }

    /// Moves what it sees, by parts of its picture. Returns whether it is moving.
    func move(_ camera: Camera, right: Double, down: Double) async throws -> Bool {
        let move = Move(right: Int((right * 1000).rounded()), down: Int((down * 1000).rounded()))
        let answer: Moving = try await send("POST", move, to: ["cameras", camera.id, "move"])
        return answer.isMoving
    }

    /// Starts turning continuously at a speed (-1..1), or stops when both are 0.
    func drive(_ camera: Camera, right: Double, down: Double) async throws -> Bool {
        let move = Move(right: Int((right * 1000).rounded()), down: Int((down * 1000).rounded()))
        let answer: Moving = try await send("PUT", move, to: ["cameras", camera.id, "move"])
        return answer.isMoving
    }

    /// Until its live video shows that it is there.
    func isMoving(_ camera: Camera) async throws -> Bool {
        let answer: Moving = try await get(["cameras", camera.id, "move"])
        return answer.isMoving
    }

    /// The newest picture, as a JPEG.
    func picture(_ camera: Camera) async throws -> Data {
        var request = URLRequest(url: url(["cameras", camera.id, "picture"]))
        request.cachePolicy = .reloadIgnoringLocalCacheData
        return try await send(request)
    }

    /// The last picture there was, and when that was, for a camera that sends none now.
    func lastPicture(_ camera: Camera) async throws -> (data: Data, time: Milliseconds?) {
        var request = URLRequest(url: url(["cameras", camera.id, "last-picture"]))
        request.cachePolicy = .reloadIgnoringLocalCacheData
        let (data, response) = try await answer(to: request)
        return (data, response.value(forHTTPHeaderField: "Beacon-Time").flatMap(Milliseconds.init))
    }

    func eventPicture(_ event: Event) async throws -> Data {
        try await send(URLRequest(url: url(["cameras", event.camera, "events", event.id, "picture"])))
    }

    func liveURL(_ camera: Camera) -> URL { url(["cameras", camera.id, "live"]) }

    func recordingURL(_ camera: Camera, _ clip: Clip) -> URL { url(["cameras", camera.id, "recordings", clip.file]) }

    func downloadURL(_ camera: Camera, _ span: Span) -> URL {
        url(["cameras", camera.id, "download"], query: [
            URLQueryItem(name: "from", value: String(Int64(span.start.rounded(.down)))),
            URLQueryItem(name: "to", value: String(Int64(span.end.rounded(.up)))),
        ])
    }

    // MARK: private

    private static let segmentAllowed = CharacterSet.urlPathAllowed.subtracting(CharacterSet(charactersIn: "/?#"))

    /// Each part is encoded on its own, so that a "/" in one can't split it.
    private func url(_ path: [String], query: [URLQueryItem] = []) -> URL {
        var parts = URLComponents(url: baseURL, resolvingAgainstBaseURL: false)!
        let encoded = (["api"] + path).map { $0.addingPercentEncoding(withAllowedCharacters: Self.segmentAllowed) ?? $0 }
        parts.percentEncodedPath += "/" + encoded.joined(separator: "/")
        if !query.isEmpty { parts.queryItems = query }
        return parts.url!
    }

    private func get<T: Decodable>(_ path: [String]) async throws -> T {
        try decode(await send(URLRequest(url: url(path))))
    }

    private func send<T: Decodable>(_ method: String, _ body: some Encodable, to path: [String]) async throws -> T {
        var request = URLRequest(url: url(path))
        request.httpMethod = method
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONEncoder().encode(body)
        return try decode(await send(request))
    }

    private func decode<T: Decodable>(_ data: Data) throws -> T {
        do { return try JSONDecoder().decode(T.self, from: data) } catch { throw BeaconError.invalidResponse }
    }

    private func send(_ request: URLRequest) async throws -> Data { try await answer(to: request).0 }

    private func answer(to original: URLRequest) async throws -> (Data, HTTPURLResponse) {
        var request = original
        request.timeoutInterval = Self.requestTimeout
        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await session.data(for: request)
        } catch is CancellationError {
            throw CancellationError()
        } catch let error as URLError where error.code == .cancelled {
            throw CancellationError()
        } catch let error as URLError where error.code == .appTransportSecurityRequiresSecureConnection {
            throw BeaconError.insecureConnectionBlocked
        } catch {
            throw BeaconError.unreachable
        }
        guard let http = response as? HTTPURLResponse else { throw BeaconError.invalidResponse }
        guard (200..<300).contains(http.statusCode) else { throw BeaconError.badStatus(http.statusCode) }
        return (data, http)
    }
}
