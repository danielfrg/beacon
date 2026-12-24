import SwiftUI

/// Time from top (newest) to bottom, with what was recorded, how much moved, and who was there.
struct Timeline: View {
    let model: CameraModel

    /// Where the ruler ends and the video starts.
    private static let ruler: CGFloat = 72
    private static let barWidth: CGFloat = 56
    private static let picture = CGSize(width: 104, height: 58)
    private static let handles = "timeline"

    var body: some View {
        GeometryReader { geometry in
            let layout = TimelineLayout(
                at: model.at, scale: model.scale, height: geometry.size.height,
                line: min(120, (geometry.size.height * 0.24).rounded()))
            ZStack(alignment: .topLeading) {
                Canvas { context, size in draw(layout, in: &context, size: size) }
                    .accessibilityElement()
                    .accessibilityLabel("Time")
                    .accessibilityValue("\(Format.day(model.at)), \(Format.time(model.at))")
                    .accessibilityAdjustableAction { model.skip($0 == .increment ? 10 * .second : -10 * .second) }
                pictures(layout, width: geometry.size.width)
                TimelineScroller(
                    at: model.at, now: model.now, oldest: model.oldest, scale: model.scale,
                    onScrub: model.scrub, onScrubEnd: model.scrubEnd, onZoom: { model.scale = $0 },
                    onTap: { tapped($0, layout, width: geometry.size.width) })
                if model.selection != nil {
                    handle(.end, layout)
                    handle(.start, layout)
                }
            }
            .coordinateSpace(.named(Self.handles))
        }
        .clipped()
    }

    // MARK: drawing

    private func draw(_ layout: TimelineLayout, in context: inout GraphicsContext, size: CGSize) {
        let history = model.history
        let ruler = Self.ruler

        for tick in layout.ticks() {
            let y = layout.y(tick.time)
            let isFuture = tick.time > model.now
            let length: CGFloat = tick.isLabeled ? 9 : 5
            context.fill(Path(CGRect(x: ruler - length, y: y, width: length, height: 1)),
                         with: .color(.secondary.opacity(isFuture ? 0.15 : tick.isLabeled ? 0.8 : 0.35)))
            // Not behind the time on the line.
            guard tick.isLabeled, abs(y - layout.line) > 20 else { continue }
            let text = Text(tick.isDay ? tick.time.date.formatted(.dateTime.month(.abbreviated).day())
                                       : Format.shortTime(tick.time))
                .font(.caption2.monospacedDigit().weight(tick.isDay ? .bold : .regular))
                .foregroundStyle(tick.isDay ? .primary : .secondary)
            context.opacity = isFuture ? 0.4 : 1
            context.draw(text, at: CGPoint(x: ruler - 13, y: y), anchor: .trailing)
            context.opacity = 1
        }

        func track(_ from: CGFloat, _ to: CGFloat, _ color: Color, x: CGFloat = ruler + 6, width: CGFloat = 8) {
            let shape = CGRect(x: x, y: from, width: width, height: to - from)
            context.fill(Path(roundedRect: shape, cornerRadius: width / 2), with: .color(color))
        }
        track(max(-10, layout.y(model.now)), size.height + 10, .recordedTrack)
        for span in history.spans where layout.isVisible(span) {
            let (from, to) = layout.extent(span)
            track(from, to, .recorded)
        }
        // Zoomed out, a day can have thousands of them: those that touch are drawn as one.
        for span in history.motion.filter(layout.isVisible).joined(closerThan: 3 * layout.scale) {
            let (from, to) = layout.extent(span)
            track(from, to, .motion)
        }

        var bars = Path()
        for bar in layout.bars(history.activity) {
            let (from, to) = (layout.y(bar.end), layout.y(bar.start))
            let gap = min(1, (to - from) / 4)
            bars.addRect(CGRect(x: ruler + 18, y: from + gap / 2, width: max(2, Self.barWidth * bar.width),
                                height: to - from - gap))
        }
        context.fill(bars, with: .color(.motion))

        for span in history.events.filter(layout.isVisible).joined(closerThan: 3 * layout.scale) {
            let (from, to) = layout.extent(span)
            track(from, to, .seen, x: ruler + 22 + Self.barWidth, width: 3)
        }

        if let selection = model.selection {
            let (from, to) = (layout.y(selection.end), layout.y(selection.start))
            context.fill(Path(CGRect(x: 0, y: from, width: size.width, height: to - from)),
                         with: .color(.beacon.opacity(0.18)))
        }

        // The line, with its time.
        context.fill(Path(CGRect(x: ruler - 4, y: layout.line - 0.75, width: size.width, height: 1.5)), with: .color(.beacon))
        let time = context.resolve(Text(Format.time(model.at)).font(.caption2.monospacedDigit().bold()).foregroundStyle(Color.onBeacon))
        let measured = time.measure(in: size)
        let pill = CGRect(x: 4, y: layout.line - 10, width: max(ruler - 6, measured.width + 12), height: 20)
        context.fill(Path(roundedRect: pill, cornerRadius: 10), with: .color(.beacon))
        context.draw(time, at: CGPoint(x: pill.midX, y: pill.midY))
    }

    // MARK: pictures of visits

    /// Where each picture is, newest first.
    private func placed(_ layout: TimelineLayout) -> [(group: TimelineLayout.Group, y: CGFloat)] {
        TimelineLayout.groups(model.history.events, scale: layout.scale, space: Self.picture.height + 6)
            .map { ($0, layout.y($0.event.start)) }
            .filter { $0.1 > -Self.picture.height && $0.1 < layout.height + Self.picture.height }
    }

    private func pictureLeft(_ width: CGFloat) -> CGFloat { width - Self.picture.width - 12 }

    private func pictures(_ layout: TimelineLayout, width: CGFloat) -> some View {
        ForEach(placed(layout), id: \.group.id) { group, y in
            let left = pictureLeft(width)
            let from = Self.ruler + 26 + Self.barWidth
            Rectangle().fill(Color.seen.opacity(0.5))
                .frame(width: max(0, left - from), height: 1)
                .offset(x: from, y: y)
            EventPicture(event: group.event, api: model.api)
                .frame(width: Self.picture.width, height: Self.picture.height)
                .overlay(alignment: .bottomLeading) {
                    HStack(spacing: 3) {
                        Image(systemName: group.event.symbol)
                        if group.count > 1 { Text("+\(group.count - 1)") }
                    }
                    .font(.caption2.bold())
                    .foregroundStyle(.white)
                    .padding(.horizontal, 5).padding(.vertical, 2)
                    .background(.black.opacity(0.55), in: Capsule())
                    .padding(4)
                }
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                .offset(x: left, y: y - Self.picture.height / 2)
        }
        .allowsHitTesting(false)
    }

    private func tapped(_ point: CGPoint, _ layout: TimelineLayout, width: CGFloat) {
        if point.x >= pictureLeft(width),
           let hit = placed(layout).first(where: { abs($0.y - point.y) <= Self.picture.height / 2 }) {
            model.go(to: hit.group.event)
        } else {
            model.go(to: layout.time(point.y))
        }
    }

    // MARK: choosing a part

    private func handle(_ edge: CameraModel.Edge, _ layout: TimelineLayout) -> some View {
        let time = edge == .start ? model.selection?.start ?? 0 : model.selection?.end ?? 0
        return ZStack {
            Rectangle().fill(Color.beacon).frame(height: 2)
            Label(Format.time(time), systemImage: "line.3.horizontal")
                .font(.caption2.monospacedDigit().bold())
                .foregroundStyle(Color.onBeacon)
                .padding(.horizontal, 10).padding(.vertical, 5)
                .background(Color.beacon, in: Capsule())
        }
        .frame(height: 44)
        .contentShape(Rectangle())
        .gesture(DragGesture(minimumDistance: 0, coordinateSpace: .named(Self.handles))
            .onChanged { model.move(edge, to: layout.time($0.location.y)) })
        .offset(y: layout.y(time) - 22)
        .accessibilityElement()
        .accessibilityLabel(edge == .start ? "Start of the clip" : "End of the clip")
        .accessibilityValue(Format.time(time))
        .accessibilityAdjustableAction { direction in
            model.move(edge, to: time + (direction == .increment ? .second : -.second))
        }
    }
}
