import AVFoundation
import SwiftUI

/// Where the video is: live, or one of the two players of the recordings. Pinch or tap twice to look closer.
struct VideoStage: UIViewRepresentable {
    let model: CameraModel
    let poster: UIImage?
    let onTap: () -> Void

    func makeUIView(context: Context) -> StageView {
        StageView(live: model.live.layer, recordings: model.recording.screens.map(\.layer))
    }

    func updateUIView(_ view: StageView, context: Context) {
        view.onTap = onTap
        view.poster.image = poster
        // The last picture stays until there is one of the other.
        if model.mode == .history, model.recording.isReady {
            view.show(recording: model.recording.shown)
        } else if model.mode == .live {
            view.show(recording: nil)
        }
        view.poster.isHidden = model.mode == .live ? model.live.state == .playing : model.recording.isReady
    }

    final class StageView: UIScrollView, UIScrollViewDelegate {
        var onTap: () -> Void = {}
        let poster = UIImageView()
        private let content = UIView()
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
            addSubview(content)
            for layer in [live] + recordings { content.layer.addSublayer(layer) }
            content.addSubview(poster)

            let twice = UITapGestureRecognizer(target: self, action: #selector(tappedTwice))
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

        override func layoutSubviews() {
            super.layoutSubviews()
            guard content.bounds.size != bounds.size else { return }
            zoomScale = 1
            contentSize = bounds.size
            content.frame = CGRect(origin: .zero, size: bounds.size)
            poster.frame = content.bounds
            withoutAnimation { for layer in [live] + recordings { layer.frame = content.bounds } }
        }

        private func withoutAnimation(_ change: () -> Void) {
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            change()
            CATransaction.commit()
        }

        func viewForZooming(in scrollView: UIScrollView) -> UIView? { content }

        @objc private func tapped() { onTap() }

        @objc private func tappedTwice(_ gesture: UITapGestureRecognizer) {
            if zoomScale > 1 { return setZoomScale(1, animated: true) }
            let point = gesture.location(in: content)
            let size = CGSize(width: bounds.width / 3, height: bounds.height / 3)
            zoom(to: CGRect(x: point.x - size.width / 2, y: point.y - size.height / 2, width: size.width,
                            height: size.height), animated: true)
        }
    }
}
