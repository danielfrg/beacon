import SwiftUI

/// A camera's latest picture and its name. Someone who is there now shows around it.
struct CameraCard: View {
    let camera: Camera
    let lastEvent: Event?
    /// One of three in a row.
    let isSmall: Bool
    @State private var snapshot: SnapshotModel
    @Environment(\.scenePhase) private var scenePhase

    init(camera: Camera, lastEvent: Event?, isSmall: Bool = false, api: BeaconAPI) {
        self.isSmall = isSmall
        self.camera = camera
        self.lastEvent = lastEvent
        _snapshot = State(initialValue: SnapshotModel(camera: camera, fetch: SnapshotModel.fetcher(api: api),
                                                       fetchLast: SnapshotModel.lastFetcher(api: api)))
    }

    var body: some View {
        Color(.secondarySystemBackground)
            .aspectRatio(16.0 / 9.0, contentMode: .fit)
            .overlay { picture }
            .overlay { if snapshot.hasFailed, !snapshot.isFresh { Gone(since: since) } }
            .overlay(alignment: .bottom) { caption }
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay {
                if let lastEvent, lastEvent.isNow() {
                    RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Color.seen, lineWidth: 3)
                }
            }
            .accessibilityElement(children: .combine)
            .accessibilityLabel("\(camera.name), \(snapshot.isFresh ? "live" : "no picture")")
            .onAppear { if scenePhase == .active { snapshot.start() } }
            .onDisappear { snapshot.stop() }
            .onChange(of: scenePhase) { _, phase in
                if phase == .active { snapshot.start() } else { snapshot.stop() }
            }
    }

    @ViewBuilder private var picture: some View {
        if let image = snapshot.image {
            Image(uiImage: image).resizable().scaledToFill()
        } else if !snapshot.hasFailed {
            ProgressView()
        }
    }

    private var since: Milliseconds? { snapshot.lastUpdated.map { $0.timeIntervalSince1970 * 1000 } }

    private var caption: some View {
        HStack(spacing: 6) {
            Circle().fill(snapshot.isFresh ? Color.green : Color.gray).frame(width: 8, height: 8)
            Text(camera.name).font(isSmall ? .subheadline.weight(.semibold) : .headline).lineLimit(1)
            Spacer(minLength: isSmall ? 92 : 120) // for who was there last
        }
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge) // cards keep their shape with very large text
        .foregroundStyle(.white)
        .padding(12)
        .background(LinearGradient(colors: [.clear, .black.opacity(0.65)], startPoint: .top, endPoint: .bottom))
    }
}

/// Who was there last, on the card of the camera.
struct LastEventChip: View {
    let event: Event
    /// Only the symbol says who.
    var isSmall = false

    var body: some View {
        let isNow = event.isNow()
        let time = isNow ? "now" : Format.shortTime(event.start)
        Label(isSmall ? (isNow ? "Now" : time) : isNow ? "\(event.name), now" : "\(event.name) \(time)", systemImage: event.symbol)
            .font(.caption.weight(.semibold).monospacedDigit()).lineLimit(1).fixedSize()
            .foregroundStyle(isNow ? Color(white: 0.08) : .white)
            .padding(.horizontal, 10).padding(.vertical, 6)
            .background(isNow ? AnyShapeStyle(Color(red: 0.49, green: 0.71, blue: 1)) : AnyShapeStyle(.ultraThinMaterial), in: Capsule())
            .environment(\.colorScheme, .dark)
            .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
            .contentShape(Capsule().inset(by: -8))
            .accessibilityLabel("\(event.name), \(time)")
            .accessibilityHint("Shows it on the timeline")
    }
}
