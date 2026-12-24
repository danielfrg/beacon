import SwiftUI

/// A camera's latest picture, its name, and who was there last.
struct CameraCard: View {
    let camera: Camera
    let lastEvent: Event?
    @State private var snapshot: SnapshotModel
    @Environment(\.scenePhase) private var scenePhase

    init(camera: Camera, lastEvent: Event?, api: BeaconAPI) {
        self.camera = camera
        self.lastEvent = lastEvent
        _snapshot = State(initialValue: SnapshotModel(camera: camera, fetch: SnapshotModel.fetcher(api: api)))
    }

    var body: some View {
        Color(.secondarySystemBackground)
            .aspectRatio(16.0 / 9.0, contentMode: .fit)
            .overlay { picture }
            .overlay(alignment: .bottom) { caption }
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            .accessibilityElement(children: .combine)
            .accessibilityLabel("\(camera.name), \(snapshot.isFresh ? "live" : "no signal")")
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
        } else {
            VStack(spacing: 6) {
                Image(systemName: "wifi.exclamationmark").font(.title)
                Text("No signal").font(.caption)
            }
            .foregroundStyle(.secondary)
        }
    }

    private var caption: some View {
        HStack(spacing: 6) {
            Circle().fill(snapshot.isFresh ? Color.green : Color.gray).frame(width: 8, height: 8)
            Text(camera.name).font(.headline).lineLimit(1)
            Spacer(minLength: 8)
            if let lastEvent {
                Label(Format.shortTime(lastEvent.start), systemImage: lastEvent.symbol)
                    .font(.caption.weight(.medium)).lineLimit(1).fixedSize()
                    .accessibilityLabel("\(lastEvent.name) at \(Format.shortTime(lastEvent.start))")
            }
        }
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge) // cards keep their shape with very large text
        .foregroundStyle(.white)
        .padding(12)
        .background(LinearGradient(colors: [.clear, .black.opacity(0.65)], startPoint: .top, endPoint: .bottom))
    }
}
