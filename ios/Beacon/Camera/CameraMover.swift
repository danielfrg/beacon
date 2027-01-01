import CoreGraphics
import Foundation
import Observation

/// Turns the camera with continuous directional buttons, or by dragging/tapping its picture. Relative moves
/// hold the picture where it was dragged until the video catches up; continuous moves keep live video flowing.
@MainActor
@Observable
final class CameraMover {
    /// Continuous pan/tilt speed (0..1) for directional buttons.
    static let driveSpeed: CGFloat = 0.35
    /// How far the player is behind what has arrived, in seconds.
    static let playerLag = 0.8
    /// Seconds to wait for the camera at most.
    private static let patience = 20.0
    /// Refresh interval while holding a directional button, in seconds.
    private static let heartbeat = 2.0

    /// Whether the camera controls are shown.
    private(set) var isOn = false
    /// Whether dragging or tapping the video turns the camera.
    private(set) var isDragOn = false
    /// How far the picture is from its place, in parts of it.
    private(set) var shift = CGPoint.zero
    /// True while a relative drag/tap move is in flight (freezes live video during shift).
    private(set) var isTurning = false { didSet { if isTurning != oldValue { onTurning(isTurning) } } }
    /// True while a directional button is driving the camera continuously.
    private(set) var isDriving = false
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
    @ObservationIgnored private var driveTask: Task<Void, Never>?
    @ObservationIgnored private var heartbeatTask: Task<Void, Never>?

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

    /// Stops any continuous movement and hides the controls.
    func stop() {
        stopDrive()
        isOn = false
        isDragOn = false
        problem = nil
        last += 1
        finish()
    }

    func startDrive(right: CGFloat, down: CGFloat) {
        guard isOn else { return }
        problem = nil
        isDriving = true
        heartbeatTask?.cancel()
        driveTask = Task { [api, camera] in
            do {
                _ = try await api.drive(camera, right: right, down: down)
            } catch {
                if self.isDriving { self.problem = "The camera couldn't be moved." }
            }
        }
        heartbeatTask = Task { [api, camera, pause] in
            while !Task.isCancelled {
                await pause(Self.heartbeat)
                if !Task.isCancelled, self.isDriving {
                    _ = try? await api.drive(camera, right: right, down: down)
                }
            }
        }
    }

    func stopDrive() {
        heartbeatTask?.cancel()
        heartbeatTask = nil
        guard isDriving else { return }
        isDriving = false
        let pending = driveTask
        driveTask = nil
        Task { [api, camera] in
            await pending?.value
            _ = try? await api.drive(camera, right: 0, down: 0)
        }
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
