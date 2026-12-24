import Foundation
import Observation
import Photos

/// Gets a part of the recordings as one file, to save or send.
@MainActor
@Observable
final class VideoExport {
    enum State: Equatable {
        case loading(bytes: Int64)
        case ready(URL)
        case failed(String)
    }

    /// The longest one the server makes.
    static let longest: Milliseconds = 2 * .hour

    private(set) var state: State = .loading(bytes: 0)

    let camera: Camera
    let span: Span
    @ObservationIgnored private let api: BeaconAPI
    @ObservationIgnored private var folder: URL?

    init(camera: Camera, span: Span, api: BeaconAPI) {
        self.camera = camera
        self.span = span
        self.api = api
    }

    /// `Driveway 2026-01-31 10.30.05.mp4`
    var fileName: String {
        let time = DateFormatter()
        time.locale = Locale(identifier: "en_US_POSIX")
        time.dateFormat = "yyyy-MM-dd HH.mm.ss"
        let name = camera.name.replacingOccurrences(of: "/", with: "-")
        return "\(name) \(time.string(from: span.start.date)).mp4"
    }

    func load() async {
        remove()
        state = .loading(bytes: 0)
        let progress = Progress { [weak self] bytes in Task { @MainActor in self?.received(bytes) } }
        do {
            let (file, response) = try await api.session.download(from: api.downloadURL(camera, span), delegate: progress)
            guard let http = response as? HTTPURLResponse else { throw BeaconError.invalidResponse }
            guard http.statusCode == 200 else { throw BeaconError.badStatus(http.statusCode) }
            let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            self.folder = folder
            let named = folder.appending(path: fileName)
            try FileManager.default.moveItem(at: file, to: named)
            state = .ready(named)
        } catch BeaconError.badStatus(404) {
            state = .failed("Nothing is recorded there.")
        } catch BeaconError.badStatus(503) {
            state = .failed("The server is busy with other downloads. Try again in a moment.")
        } catch {
            if !Task.isCancelled { state = .failed("The video couldn't be downloaded.") }
        }
    }

    func saveToPhotos() async throws {
        guard case .ready(let file) = state else { return }
        try await PHPhotoLibrary.shared().performChanges {
            PHAssetChangeRequest.creationRequestForAssetFromVideo(atFileURL: file)
        }
    }

    /// The file isn't needed any more.
    func remove() {
        if let folder { try? FileManager.default.removeItem(at: folder) }
        folder = nil
    }

    private func received(_ bytes: Int64) {
        if case .loading = state { state = .loading(bytes: bytes) }
    }

    /// Async downloads don't tell how far they are, but their task knows.
    private final class Progress: NSObject, URLSessionTaskDelegate, @unchecked Sendable {
        private let received: @Sendable (Int64) -> Void
        private var observer: NSKeyValueObservation?
        init(_ received: @escaping @Sendable (Int64) -> Void) { self.received = received }
        func urlSession(_ session: URLSession, didCreateTask task: URLSessionTask) {
            observer = task.observe(\.countOfBytesReceived) { [received] task, _ in received(task.countOfBytesReceived) }
        }
    }
}
