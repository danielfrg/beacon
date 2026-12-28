import SwiftUI

/// Lets the user move through time with the scrolling of iOS. It draws nothing: an offset of zero is now, and
/// further down is longer ago. Across, now is at the right end, and further left is longer ago.
struct TimelineScroller: UIViewRepresentable {
    var axis = Axis.vertical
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
        let view = Scroller()
        // Where now is depends on the size when it is across.
        view.onResize = { [weak view, coordinator = context.coordinator] in view.map(coordinator.resized) }
        view.delegate = context.coordinator
        view.showsVerticalScrollIndicator = false
        view.showsHorizontalScrollIndicator = false
        view.alwaysBounceVertical = axis == .vertical
        view.alwaysBounceHorizontal = axis == .horizontal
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

    final class Scroller: UIScrollView {
        var onResize: () -> Void = {}
        private var known = CGSize.zero

        override func layoutSubviews() {
            super.layoutSubviews()
            guard known != bounds.size else { return }
            known = bounds.size
            onResize()
        }
    }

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
            place(view)
        }

        func resized(_ view: UIScrollView) {
            if parent.axis == .horizontal { place(view) }
        }

        private func place(_ view: UIScrollView) {
            isUpdating = true
            zero = parent.now
            let length = max(0, zero - parent.oldest) / parent.scale
            let back = max(0, (zero - parent.at) / parent.scale)
            let size = view.bounds.size
            let isAcross = parent.axis == .horizontal
            view.contentSize = isAcross ? CGSize(width: size.width + length, height: size.height)
                                        : CGSize(width: size.width, height: size.height + length)
            let offset = isAcross ? CGPoint(x: length - back, y: 0) : CGPoint(x: 0, y: back)
            if abs(view.contentOffset.x - offset.x) + abs(view.contentOffset.y - offset.y) > 0.01 {
                view.contentOffset = offset
            }
            isUpdating = false
        }

        private func moment(_ view: UIScrollView) -> Milliseconds {
            let back = parent.axis == .horizontal
                ? view.contentSize.width - view.bounds.width - view.contentOffset.x : view.contentOffset.y
            return min(zero, max(parent.oldest, zero - back * parent.scale))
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
