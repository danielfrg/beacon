import SwiftUI

/// The timeline of a wide window: the same as `Timeline`, but time runs from left to right, the newest.
struct TimelineAcross: View {
    let model: CameraModel
    /// Whether the visits have their pictures below it.
    let showsPictures: Bool

    private static let picture = CGSize(width: 104, height: 58)
    /// Where the labels end, where the bars stand and where the pictures start.
    private static let labels: CGFloat = 22
    private static let base: CGFloat = 66
    private static let below: CGFloat = 86
    private static let space = "across"

    static func height(showsPictures: Bool) -> CGFloat { showsPictures ? below + picture.height : below }

    /// `TimelineLayout` measures from the newest, which is at the right here.
    private struct Across {
        let layout: TimelineLayout
        let width: CGFloat

        func x(_ time: Milliseconds) -> CGFloat { width - layout.y(time) }
        func time(_ x: CGFloat) -> Milliseconds { layout.time(width - x) }
        func extent(_ part: some Stretch) -> (from: CGFloat, to: CGFloat) {
            let (from, to) = layout.extent(part)
            return (width - to, width - from)
        }
    }

    var body: some View {
        GeometryReader { geometry in
            let width = geometry.size.width
            let across = Across(layout: TimelineLayout(at: model.at, scale: model.scale, height: width,
                                                       line: min(200, (width * 0.24).rounded())), width: width)
            ZStack(alignment: .topLeading) {
                Canvas { context, size in draw(across, in: &context, size: size) }
                    .accessibilityElement()
                    .accessibilityLabel("Time")
                    .accessibilityValue("\(Format.day(model.at)), \(Format.time(model.at))")
                    .accessibilityAdjustableAction { model.skip($0 == .increment ? 10 * .second : -10 * .second) }
                if showsPictures { pictures(across) }
                TimelineScroller(
                    axis: .horizontal, at: model.at, now: model.now, oldest: model.oldest, scale: model.scale,
                    onScrub: model.scrub, onScrubEnd: model.scrubEnd, onZoom: { model.scale = $0 },
                    onTap: { tapped($0, across) })
                if model.selection != nil {
                    handle(.end, across)
                    handle(.start, across)
                }
            }
            .coordinateSpace(.named(Self.space))
        }
        .frame(height: Self.height(showsPictures: showsPictures))
        .clipped()
    }

    // MARK: drawing

    private func draw(_ across: Across, in context: inout GraphicsContext, size: CGSize) {
        let history = model.history
        let layout = across.layout
        let line = across.x(model.at)

        for tick in layout.ticks(labelSpace: 80) {
            let x = across.x(tick.time)
            let isFuture = tick.time > model.now
            let length: CGFloat = tick.isLabeled ? 7 : 4
            context.fill(Path(CGRect(x: x, y: Self.labels - length, width: 1, height: length)),
                         with: .color(.secondary.opacity(isFuture ? 0.15 : tick.isLabeled ? 0.8 : 0.35)))
            // Not behind the time on the line.
            guard tick.isLabeled, abs(x - line) > 72 else { continue }
            let text = Text(tick.isDay ? tick.time.date.formatted(.dateTime.month(.abbreviated).day())
                                       : Format.shortTime(tick.time))
                .font(.caption2.monospacedDigit().weight(tick.isDay ? .bold : .regular))
                .foregroundStyle(tick.isDay ? .primary : .secondary)
            context.opacity = isFuture ? 0.4 : 1
            context.draw(text, at: CGPoint(x: x, y: 7))
            context.opacity = 1
        }

        func track(_ from: CGFloat, _ to: CGFloat, _ color: Color, y: CGFloat = Self.base + 2, height: CGFloat = 8) {
            let shape = CGRect(x: from, y: y, width: to - from, height: height)
            context.fill(Path(roundedRect: shape, cornerRadius: height / 2), with: .color(color))
        }
        track(-10, min(size.width + 10, across.x(model.now)), .recordedTrack)
        for span in history.spans where layout.isVisible(span) {
            let (from, to) = across.extent(span)
            track(from, to, .recorded)
        }
        // Zoomed out, a day can have thousands of them: those that touch are drawn as one.
        for span in history.motion.filter(layout.isVisible).joined(closerThan: 3 * layout.scale) {
            let (from, to) = across.extent(span)
            track(from, to, .motion)
        }

        var bars = Path()
        let tallest = Self.base - Self.labels - 4
        for bar in layout.bars(history.activity) {
            let (from, to) = (across.x(bar.start), across.x(bar.end))
            let gap = min(1, (to - from) / 4)
            let height = max(2, tallest * bar.width)
            bars.addRect(CGRect(x: from + gap / 2, y: Self.base - height, width: to - from - gap, height: height))
        }
        context.fill(bars, with: .color(.motion))

        for span in history.events.filter(layout.isVisible).joined(closerThan: 3 * layout.scale) {
            let (from, to) = across.extent(span)
            track(from, to, .seen, y: Self.base + 13, height: 3)
        }

        if let selection = model.selection {
            let (from, to) = (across.x(selection.start), across.x(selection.end))
            context.fill(Path(CGRect(x: from, y: Self.labels, width: to - from, height: size.height - Self.labels)),
                         with: .color(.beacon.opacity(0.18)))
        }

        // The line, with its time.
        context.fill(Path(CGRect(x: line - 0.75, y: 12, width: 1.5, height: Self.base + 4)), with: .color(.beacon))
        let time = context.resolve(Text(Format.time(model.at)).font(.caption2.monospacedDigit().bold()).foregroundStyle(Color.onBeacon))
        let width = time.measure(in: size).width + 14
        let pill = CGRect(x: line - width / 2, y: 0, width: width, height: 18)
        context.fill(Path(roundedRect: pill, cornerRadius: 9), with: .color(.beacon))
        context.draw(time, at: CGPoint(x: pill.midX, y: pill.midY))
    }

    // MARK: pictures of visits

    /// Where each picture starts, newest first.
    private func placed(_ across: Across) -> [(group: TimelineLayout.Group, x: CGFloat)] {
        TimelineLayout.groups(model.history.events, scale: across.layout.scale, space: Self.picture.width + 6)
            .map { ($0, across.x($0.event.start)) }
            .filter { $0.1 > -Self.picture.width && $0.1 < across.width }
    }

    private func pictures(_ across: Across) -> some View {
        ForEach(placed(across), id: \.group.id) { group, x in
            Rectangle().fill(Color.seen.opacity(0.5))
                .frame(width: 1, height: Self.below - Self.base - 14)
                .offset(x: x, y: Self.base + 14)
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
                .offset(x: x, y: Self.below)
        }
        .allowsHitTesting(false)
    }

    private func tapped(_ point: CGPoint, _ across: Across) {
        if showsPictures, point.y >= Self.below,
           let hit = placed(across).first(where: { $0.x <= point.x && point.x <= $0.x + Self.picture.width }) {
            model.go(to: hit.group.event)
        } else {
            model.go(to: across.time(point.x))
        }
    }

    // MARK: choosing a part

    private func handle(_ edge: CameraModel.Edge, _ across: Across) -> some View {
        let time = edge == .start ? model.selection?.start ?? 0 : model.selection?.end ?? 0
        return ZStack {
            Rectangle().fill(Color.beacon).frame(width: 2)
            Image(systemName: edge == .start ? "chevron.left" : "chevron.right")
                .font(.caption.bold())
                .foregroundStyle(Color.onBeacon)
                .frame(width: 18, height: 34)
                .background(Color.beacon, in: Capsule())
        }
        .frame(width: 44, height: Self.below - Self.labels)
        .contentShape(Rectangle())
        .gesture(DragGesture(minimumDistance: 0, coordinateSpace: .named(Self.space))
            .onChanged { model.move(edge, to: across.time($0.location.x)) })
        .offset(x: across.x(time) - 22, y: Self.labels)
        .accessibilityElement()
        .accessibilityLabel(edge == .start ? "Start of the clip" : "End of the clip")
        .accessibilityValue(Format.time(time))
        .accessibilityAdjustableAction { direction in
            model.move(edge, to: time + (direction == .increment ? .second : -.second))
        }
    }
}
