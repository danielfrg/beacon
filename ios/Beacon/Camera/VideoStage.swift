import AVFoundation
import SwiftUI

/// Where the video is: live, or one of the two players of the recordings. Pinch or tap twice to look closer.
/// While the camera can be moved, a drag or a tap turns it.
struct VideoStage: UIViewRepresentable {
    let model: CameraModel
    let poster: UIImage?
    let onTap: () -> Void

    func makeUIView(context: Context) -> StageView {
        StageView(live: model.live.layer, recordings: model.recording.screens.map(\.layer))
    }

    func updateUIView(_ view: StageView, context: Context) {
        view.onTap = onTap
        view.mover = model.mover
        view.videoSize = model.live.size
        view.turns(model.mover.isOn && model.mover.isDragOn)
        view.shift(model.mover.shift, isAnimated: model.mover.isTurning && !model.mover.isDragged)
        view.poster.image = poster
        view.still.image = model.live.still
        view.still.isHidden = model.live.still == nil
        // The last picture stays until there is one of the other.
        if model.mode == .history, model.recording.isReady {
            view.show(recording: model.recording.shown)
        } else if model.mode == .live {
            view.show(recording: nil)
        }
        view.poster.isHidden = model.mode == .live ? model.live.state == .playing : model.recording.isReady
    }

    final class StageView: UIScrollView, UIScrollViewDelegate, UIGestureRecognizerDelegate {
        var onTap: () -> Void = {}
        let poster = UIImageView()
        /// The live video, while the camera turns.
        let still = UIImageView()
        weak var mover: CameraMover?
        var videoSize = CGSize(width: 16, height: 9)
        private let content = UIView()
        /// What is dragged, in the content that zooms.
        private let picture = UIView()
        private var shift = CGPoint.zero
        private let turnDrag = UIPanGestureRecognizer()
        private let twice = UITapGestureRecognizer()
        private let live: CALayer
        private let recordings: [CALayer]

        init(live: CALayer, recordings: [CALayer]) {
            self.live = live
            self.recordings = recordings
            super.init(frame: .zero)
            delegate = self
            minimumZoomScale = 1
            maximumZoomScale = 6
            bouncesZoom = true
            showsVerticalScrollIndicator = false
            showsHorizontalScrollIndicator = false
            contentInsetAdjustmentBehavior = .never
            backgroundColor = .black
            poster.contentMode = .scaleAspectFit
            still.contentMode = .scaleAspectFit
            addSubview(content)
            content.addSubview(picture)
            for layer in [live] + recordings { picture.layer.addSublayer(layer) }
            picture.addSubview(poster)
            picture.addSubview(still)

            turnDrag.addTarget(self, action: #selector(dragged))
            turnDrag.maximumNumberOfTouches = 1
            turnDrag.delegate = self
            turnDrag.isEnabled = false
            addGestureRecognizer(turnDrag)
            panGestureRecognizer.require(toFail: turnDrag)
            twice.addTarget(self, action: #selector(tappedTwice))
            twice.numberOfTapsRequired = 2
            let once = UITapGestureRecognizer(target: self, action: #selector(tapped))
            once.require(toFail: twice)
            addGestureRecognizer(twice)
            addGestureRecognizer(once)
            isAccessibilityElement = true
            accessibilityLabel = "Video"
        }

        required init?(coder: NSCoder) { nil }

        func show(recording: Int?) {
            withoutAnimation {
                live.isHidden = recording != nil
                for (index, layer) in recordings.enumerated() { layer.isHidden = index != recording }
            }
        }

        /// Whether a drag and a tap turn the camera.
        func turns(_ isOn: Bool) {
            guard turnDrag.isEnabled != isOn else { return }
            turnDrag.isEnabled = isOn
            // Otherwise a tap waits for a second one.
            twice.isEnabled = !isOn
            accessibilityHint = isOn ? "Drag it, or tap what should be in the middle, to turn the camera." : nil
            accessibilityCustomActions = !isOn ? nil : [
                turning("Turn left", right: -0.25), turning("Turn right", right: 0.25),
                turning("Turn up", down: -0.25), turning("Turn down", down: 0.25),
            ]
        }

        private func turning(_ name: String, right: CGFloat = 0, down: CGFloat = 0) -> UIAccessibilityCustomAction {
            UIAccessibilityCustomAction(name: name) { [weak self] _ in
                guard let mover = self?.mover else { return false }
                Task { await mover.turn(right: right, down: down) }
                return true
            }
        }

        /// By parts of the picture.
        func shift(_ new: CGPoint, isAnimated: Bool) {
            guard new != shift else { return }
            shift = new
            UIView.animate(withDuration: isAnimated ? 0.25 : 0, delay: 0,
                           options: [.beginFromCurrentState, .curveEaseOut]) { self.place() }
        }

        private func place() {
            picture.transform = CGAffineTransform(translationX: shift.x * video.width, y: shift.y * video.height)
        }

        /// Where the video is in the content, which can have another shape.
        private var video: CGRect { AVMakeRect(aspectRatio: videoSize, insideRect: content.bounds) }

        override func layoutSubviews() {
            super.layoutSubviews()
            guard content.bounds.size != bounds.size else { return }
            zoomScale = 1
            contentSize = bounds.size
            content.frame = CGRect(origin: .zero, size: bounds.size)
            picture.bounds = content.bounds
            picture.center = CGPoint(x: content.bounds.midX, y: content.bounds.midY)
            poster.frame = picture.bounds
            still.frame = picture.bounds
            withoutAnimation { for layer in [live] + recordings { layer.frame = picture.bounds } }
            place()
        }

        private func withoutAnimation(_ change: () -> Void) {
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            change()
            CATransaction.commit()
        }

        func viewForZooming(in scrollView: UIScrollView) -> UIView? { content }

        /// Closer up, a drag looks around in the picture.
        override func gestureRecognizerShouldBegin(_ gesture: UIGestureRecognizer) -> Bool {
            if gesture === turnDrag { return zoomScale <= 1 }
            return super.gestureRecognizerShouldBegin(gesture)
        }

        @objc private func dragged(_ gesture: UIPanGestureRecognizer) {
            guard let mover, !video.isEmpty else { return }
            switch gesture.state {
            case .began: mover.grab()
            case .changed:
                let by = gesture.translation(in: self)
                mover.drag(by: CGPoint(x: by.x / video.width, y: by.y / video.height))
            case .ended: Task { await mover.release() }
            default: mover.cancelDrag()
            }
        }

        @objc private func tapped(_ gesture: UITapGestureRecognizer) {
            guard let mover, mover.isOn, mover.isDragOn else { return onTap() }
            let point = gesture.location(in: content)
            guard video.contains(point) else { return }
            let (right, down) = ((point.x - video.midX) / video.width, (point.y - video.midY) / video.height)
            Task { await mover.turn(right: right, down: down) }
        }

        @objc private func tappedTwice(_ gesture: UITapGestureRecognizer) {
            if zoomScale > 1 { return setZoomScale(1, animated: true) }
            let point = gesture.location(in: content)
            let size = CGSize(width: bounds.width / 3, height: bounds.height / 3)
            zoom(to: CGRect(x: point.x - size.width / 2, y: point.y - size.height / 2, width: size.width,
                            height: size.height), animated: true)
        }
    }
}
