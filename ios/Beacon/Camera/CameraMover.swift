import CoreGraphics
import Foundation
import Observation

/// Turns the camera with directional buttons, or by dragging/tapping its picture. A camera takes seconds
/// to turn, so the picture stays where it was moved until the video is there too.
@MainActor
@Observable
final class CameraMover {
    /// How far a directional button turns, in parts of the picture.
    static let step: CGFloat = 0.25
    /// How far the player is behind what has arrived, in seconds.
    static let playerLag = 0.8
    /// Seconds to wait for the camera at most.
    private static let patience = 20.0

    /// Whether the camera controls are shown.
    private(set) var isOn = false
    /// Whether dragging or tapping the video turns the camera.
    private(set) var isDragOn = false
    /// How far the picture is from its place, in parts of it.
    private(set) var shift = CGPoint.zero
    private(set) var isTurning = false { didSet { if isTurning != oldValue { onTurning(isTurning) } } }
    private(set) var problem: String?
    /// Whether the picture follows a finger.
    var isDragged: Bool { grabbedAt != nil }

    @ObservationIgnored var onTurning: (Bool) -> Void = { _ in }
    @ObservationIgnored private let camera: Camera
    @ObservationIgnored private let api: BeaconAPI
    @ObservationIgnored private let pause: (Double) async -> Void
    /// Where it was when it was grabbed.
    @ObservationIgnored private var grabbedAt: CGPoint?
    /// Only the last move says when all are done.
    @ObservationIgnored private var last = 0

    init(camera: Camera, api: BeaconAPI,
         pause: @escaping (Double) async -> Void = { try? await Task.sleep(for: .seconds($0)) }) {
        self.camera = camera
        self.api = api
        self.pause = pause
    }

    func toggle() { if isOn { stop() } else { isOn = camera.canMove } }

    func toggleDrag() {
        guard isOn else { return }
        isDragOn.toggle()
        if !isDragOn { cancelDrag() }
    }

    /// The camera still goes where it was sent.
    func stop() {
        isOn = false
        isDragOn = false
        problem = nil
        last += 1
        finish()
    }

    func grab() {
        guard isOn, isDragOn else { return }
        grabbedAt = shift
    }

    func drag(by part: CGPoint) {
        guard let from = grabbedAt else { return }
        shift = CGPoint(x: Self.limit(from.x + part.x), y: Self.limit(from.y + part.y))
    }

    func release() async {
        guard let from = grabbedAt else { return }
        grabbedAt = nil
        await move(right: from.x - shift.x, down: from.y - shift.y)
    }

    func cancelDrag() {
        guard let from = grabbedAt else { return }
        grabbedAt = nil
        shift = isTurning ? from : .zero
    }

    /// Moves what is seen, by parts of the picture.
    func turn(right: CGFloat, down: CGFloat) async {
        guard isOn else { return }
        let from = shift
        shift = CGPoint(x: Self.limit(from.x - right), y: Self.limit(from.y - down))
        await move(right: from.x - shift.x, down: from.y - shift.y)
    }

    private func move(right: CGFloat, down: CGFloat) async {
        last += 1
        let number = last
        problem = nil
        isTurning = true
        do {
            var isMoving = try await api.move(camera, right: right, down: down)
            var waited = 0.0
            while isMoving, number == last, waited < Self.patience {
                await pause(0.2)
                waited += 0.2
                isMoving = try await api.isMoving(camera)
            }
            if number == last { await pause(Self.playerLag) }
        } catch {
            if number == last { problem = "The camera couldn't be moved." }
        }
        if number == last { finish() }
    }

    /// The video shows what was dragged now, so both change at once.
    private func finish() {
        grabbedAt = nil
        shift = .zero
        isTurning = false
    }

    private static func limit(_ part: CGFloat) -> CGFloat { max(-1, min(1, part)) }
}
