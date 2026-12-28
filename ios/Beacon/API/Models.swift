import Foundation

// What the server answers with. `server/routes/api.blood` is the contract.

/// Milliseconds since 1970, as everything in the API.
typealias Milliseconds = Double

extension Milliseconds {
    static let second: Milliseconds = 1000
    static let minute: Milliseconds = 60 * second
    static let hour: Milliseconds = 60 * minute
    static let day: Milliseconds = 24 * hour

    static var now: Milliseconds { Date().timeIntervalSince1970 * 1000 }
    var date: Date { Date(timeIntervalSince1970: self / 1000) }
}

struct Camera: Codable, Hashable, Identifiable {
    let id: String
    let name: String
    /// Whether it can be turned.
    var canMove = false

    enum CodingKeys: String, CodingKey {
        case id, name
        case canMove = "can_move"
    }
}

extension Camera {
    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        id = try values.decode(String.self, forKey: .id)
        name = try values.decode(String.self, forKey: .name)
        // Older servers don't say.
        canMove = try values.decodeIfPresent(Bool.self, forKey: .canMove) ?? false
    }
}

/// How far to move what a camera sees, in thousandths of its picture.
struct Move: Codable, Equatable {
    let right: Int
    let down: Int
}

struct Moving: Codable {
    let isMoving: Bool

    enum CodingKeys: String, CodingKey { case isMoving = "is_moving" }
}

/// Anything that goes on from one moment to another.
protocol Stretch {
    var start: Milliseconds { get }
    var end: Milliseconds { get }
}

struct Span: Codable, Hashable, Stretch {
    var start: Milliseconds
    var end: Milliseconds
    var length: Milliseconds { end - start }
}

/// A recorded file, of about a minute.
struct Clip: Codable, Hashable, Stretch {
    let file: String
    let start: Milliseconds
    let end: Milliseconds
}

/// The most that moved in ten seconds, in hundredths of a percent of the picture.
struct Activity: Codable, Hashable {
    let time: Milliseconds
    let amount: Double
}

/// A visit of a person or an animal to a camera.
struct Event: Codable, Hashable, Stretch {
    let id: String
    let camera: String
    /// As the model calls it, like `person`.
    let label: String
    let start: Milliseconds
    /// As long as the visit goes on, it moves every minute.
    let end: Milliseconds
    /// How sure the model was, in percent.
    let score: Double
    let hasVideo: Bool

    enum CodingKeys: String, CodingKey {
        case id, camera, label, start, end, score
        case hasVideo = "has_video"
    }

    /// Ids are only unique for a camera.
    var key: String { "\(camera)/\(id)" }

    var name: String { label.prefix(1).uppercased() + label.dropFirst() }

    /// Whether it still goes on, as far as is known: the server moves `end` every minute.
    func isNow(_ now: Milliseconds = .now) -> Bool { now - end < 75 * .second }

    var symbol: String {
        switch label {
        case "person": "figure.walk"
        case "dog": "dog.fill"
        case "cat": "cat.fill"
        case "bird": "bird.fill"
        case "car", "truck": "car.fill"
        case "bicycle": "bicycle"
        case "horse", "sheep", "cow", "bear", "elephant", "zebra", "giraffe": "pawprint.fill"
        default: "viewfinder"
        }
    }
}

/// What the server does with a camera now.
struct Switches: Codable, Equatable {
    var on: Bool
    var record: Bool
    var sound: Bool
    var detect: Bool
}

struct ServerStatus: Codable {
    struct CameraState: Codable {
        let id: String
        let isConnected: Bool
        enum CodingKeys: String, CodingKey { case id, isConnected = "is_connected" }
    }
    struct Detector: Codable {
        let state: String
        let device: String
        /// How long it takes for a picture, in microseconds.
        let pictureTime: Double
        enum CodingKeys: String, CodingKey { case state, device, pictureTime = "picture_us" }
    }
    struct Process: Codable {
        let id: Int
        let name: String
        let memory: Int64
    }
    struct Storage: Codable {
        struct Disk: Codable { let size: Int64; let free: Int64 }
        struct Stored: Codable {
            let camera: String
            let bytes: Int64
            let eventBytes: Int64
            /// 0 without any recording.
            let oldest: Milliseconds
            enum CodingKeys: String, CodingKey { case camera, bytes, oldest, eventBytes = "event_bytes" }
        }
        let disk: Disk?
        let cameras: [Stored]
    }

    let now: Milliseconds
    let started: Milliseconds
    let cameras: [CameraState]
    let detector: Detector
    let processes: [Process]
    /// Nil when nothing is recorded.
    let storage: Storage?
}

struct LogLine: Codable, Hashable {
    let time: Milliseconds
    let text: String
}
