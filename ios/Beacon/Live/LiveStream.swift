import CoreMedia
import Foundation

/// The frames of an endless MP4, as they arrive. Ends when the connection does.
enum LiveStream {
    /// Seconds without anything before the connection counts as lost.
    private static let patience: TimeInterval = 15

    static func open(_ url: URL) -> AsyncThrowingStream<FragmentedMP4.Frames, Error> {
        AsyncThrowingStream { continuation in
            let configuration = URLSessionConfiguration.ephemeral
            configuration.timeoutIntervalForRequest = patience
            configuration.timeoutIntervalForResource = .infinity
            configuration.urlCache = nil
            let session = URLSession(configuration: configuration, delegate: Receiver(continuation), delegateQueue: nil)
            session.dataTask(with: url).resume()
            continuation.onTermination = { _ in session.invalidateAndCancel() }
        }
    }

    /// URLSession calls it from one queue, one call at a time.
    private final class Receiver: NSObject, URLSessionDataDelegate, @unchecked Sendable {
        private let continuation: AsyncThrowingStream<FragmentedMP4.Frames, Error>.Continuation
        private var video = FragmentedMP4()

        init(_ continuation: AsyncThrowingStream<FragmentedMP4.Frames, Error>.Continuation) {
            self.continuation = continuation
        }

        func urlSession(_ session: URLSession, dataTask: URLSessionDataTask,
                        didReceive response: URLResponse) async -> URLSession.ResponseDisposition {
            let status = (response as? HTTPURLResponse)?.statusCode ?? 0
            if status == 200 { return .allow }
            continuation.finish(throwing: BeaconError.badStatus(status))
            return .cancel
        }

        func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive data: Data) {
            do {
                for frames in try video.append(data) { continuation.yield(frames) }
            } catch {
                continuation.finish(throwing: error)
            }
        }

        func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
            continuation.finish(throwing: error == nil ? nil : BeaconError.unreachable)
        }
    }
}
