import SwiftUI

/// Lets the user move through time with the scrolling of iOS. It draws nothing: an offset of zero is now, and
/// further down is longer ago.
struct TimelineScroller: UIViewRepresentable {
    let at: Milliseconds
    let now: Milliseconds
    let oldest: Milliseconds
    let scale: Milliseconds
    /// While moving, with the moment on the line.
    let onScrub: (Milliseconds) -> Void
    let onScrubEnd: (Milliseconds) -> Void
    let onZoom: (Milliseconds) -> Void
    let onTap: (CGPoint) -> Void

    func makeUIView(context: Context) -> UIScrollView {
        let view = UIScrollView()
        view.delegate = context.coordinator
        view.showsVerticalScrollIndicator = false
        view.alwaysBounceVertical = true
        view.scrollsToTop = false
        view.contentInsetAdjustmentBehavior = .never
        view.panGestureRecognizer.maximumNumberOfTouches = 1
        view.addGestureRecognizer(UITapGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.tap)))
        view.addGestureRecognizer(UIPinchGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.pinch)))
        view.isAccessibilityElement = false
        return view
    }

    func updateUIView(_ view: UIScrollView, context: Context) { context.coordinator.update(view, self) }

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    @MainActor
    final class Coordinator: NSObject, UIScrollViewDelegate {
        private var parent: TimelineScroller
        /// The moment at an offset of zero. It stays while the user scrolls.
        private var zero: Milliseconds
        private var isScrolling = false
        private var isUpdating = false

        init(_ parent: TimelineScroller) {
            self.parent = parent
            zero = parent.now
        }

        func update(_ view: UIScrollView, _ parent: TimelineScroller) {
            let isZoomed = parent.scale != self.parent.scale
            self.parent = parent
            if isScrolling, !isZoomed { return }
            isUpdating = true
            zero = parent.now
            view.contentSize = CGSize(
                width: view.bounds.width, height: view.bounds.height + max(0, zero - parent.oldest) / parent.scale)
            let offset = max(0, (zero - parent.at) / parent.scale)
            if abs(view.contentOffset.y - offset) > 0.01 { view.contentOffset = CGPoint(x: 0, y: offset) }
            isUpdating = false
        }

        private func moment(_ view: UIScrollView) -> Milliseconds {
            min(zero, max(parent.oldest, zero - view.contentOffset.y * parent.scale))
        }

        func scrollViewWillBeginDragging(_ view: UIScrollView) { isScrolling = true }

        func scrollViewDidScroll(_ view: UIScrollView) {
            if isScrolling, !isUpdating { parent.onScrub(moment(view)) }
        }

        func scrollViewDidEndDragging(_ view: UIScrollView, willDecelerate: Bool) {
            if !willDecelerate { ended(view) }
        }

        func scrollViewDidEndDecelerating(_ view: UIScrollView) { ended(view) }

        private func ended(_ view: UIScrollView) {
            guard isScrolling else { return }
            isScrolling = false
            parent.onScrubEnd(moment(view))
        }

        @objc func tap(_ gesture: UITapGestureRecognizer) { parent.onTap(gesture.location(in: gesture.view?.superview)) }

        @objc func pinch(_ gesture: UIPinchGestureRecognizer) {
            guard let view = gesture.view as? UIScrollView else { return }
            if gesture.state == .began, isScrolling {
                // A finger that was scrolling takes part in the pinch now.
                view.panGestureRecognizer.isEnabled = false
                view.panGestureRecognizer.isEnabled = true
                view.setContentOffset(view.contentOffset, animated: false)
                ended(view)
            }
            guard gesture.state == .changed, gesture.scale > 0 else { return }
            let scales = TimelineLayout.scales
            parent.onZoom(min(scales.upperBound, max(scales.lowerBound, parent.scale / gesture.scale)))
            gesture.scale = 1
        }
    }
}
