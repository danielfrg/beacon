import SwiftUI

struct CameraListView: View {
    @Environment(ServerSettings.self) private var settings
    @Environment(CamerasModel.self) private var model
    @Environment(EventsStore.self) private var events
    @Environment(\.horizontalSizeClass) private var sizeClass
    @State private var settingsOf: Camera?
    let openSettings: () -> Void
    let openEvents: () -> Void

    var body: some View {
        content
            .navigationTitle("Cameras")
            .navigationBarTitleDisplayMode(sizeClass == .regular ? .inline : .automatic)
            .sheet(item: $settingsOf) { camera in
                if let api = model.api { CameraSettingsView(camera: camera, api: api) }
            }
    }

    private func reload() async { await model.load(baseURL: settings.baseURL) }

    @ViewBuilder private var content: some View {
        switch model.state {
        case .noServer:
            ContentUnavailableView {
                Label("Add your Beacon server", systemImage: "video.badge.plus")
            } description: {
                Text("Enter its address to see your cameras.")
            } actions: {
                Button("Open Settings", action: openSettings).buttonStyle(.borderedProminent)
                    .foregroundStyle(Color.onBeacon)
            }
        case .failed(let message) where model.visible.isEmpty:
            ContentUnavailableView {
                Label("Can't load cameras", systemImage: "exclamationmark.triangle")
            } description: {
                Text(message)
            } actions: {
                Button("Try Again") { Task { await reload() } }.buttonStyle(.borderedProminent)
                    .foregroundStyle(Color.onBeacon)
            }
        case .idle, .loading:
            ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
        default:
            if model.visible.isEmpty {
                ContentUnavailableView("No cameras", systemImage: "video.slash",
                                       description: Text("No cameras are shown. Check Manage Cameras in Settings."))
            } else if let api = model.api {
                if sizeClass == .regular { wall(api) } else { cameras(api) }
            }
        }
    }

    /// One below the other, on phones and in narrow windows.
    private func cameras(_ api: BeaconAPI) -> some View {
        ScrollView {
            refreshError
            LazyVStack(spacing: 16) {
                ForEach(model.visible) { card($0, api) }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 16)
        }
        .refreshable { await reload() }
    }

    /// The main camera large, the others below it, and who was there.
    private func wall(_ api: BeaconAPI) -> some View {
        GeometryReader { geometry in
            let layout = WallLayout(size: geometry.size, cameras: model.visible.count)
            if layout.isBeside {
                HStack(alignment: .top, spacing: WallLayout.edge) {
                    ScrollView {
                        refreshError
                        tiles(api).padding(.bottom, WallLayout.edge)
                    }
                    .refreshable { await reload() }
                    .frame(width: layout.width)
                    VStack(spacing: 4) {
                        eventsHeader
                        ScrollView { latest(api, columns: 1).padding(.bottom, WallLayout.edge) }
                    }
                }
                .padding(.horizontal, WallLayout.edge)
            } else {
                ScrollView {
                    refreshError
                    VStack(spacing: 4) {
                        tiles(api).padding(.bottom, 12)
                        eventsHeader
                        latest(api, columns: 2)
                    }
                    .padding(.horizontal, WallLayout.edge)
                    .padding(.bottom, WallLayout.edge)
                }
                .refreshable { await reload() }
            }
        }
    }

    private func tiles(_ api: BeaconAPI) -> some View {
        VStack(spacing: WallLayout.spacing) {
            if let main = model.visible.first { card(main, api) }
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: WallLayout.spacing), count: WallLayout.columns),
                      spacing: WallLayout.spacing) {
                ForEach(model.visible.dropFirst()) { card($0, api, isSmall: true) }
            }
        }
    }

    private var eventsHeader: some View {
        HStack(alignment: .firstTextBaseline) {
            Text("Events").font(.title3.bold()).accessibilityAddTraits(.isHeader)
            Spacer()
            Button("All events", action: openEvents).font(.subheadline)
        }
        .padding(.horizontal, 6)
    }

    @ViewBuilder private func latest(_ api: BeaconAPI, columns: Int) -> some View {
        let byId = Dictionary(model.visible.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let found = Array(events.events.lazy.filter { byId[$0.camera] != nil }.prefix(40))
        if found.isEmpty {
            Text("Nobody was there lately.").font(.subheadline).foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, alignment: .leading).padding(6)
        }
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 12), count: columns), spacing: 2) {
            ForEach(found, id: \.key) { event in
                if let camera = byId[event.camera] {
                    NavigationLink(value: CameraDestination(camera: camera, at: event.start - CameraModel.before)) {
                        EventRow(event: event, detail: camera.name, api: api)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private func card(_ camera: Camera, _ api: BeaconAPI, isSmall: Bool = false) -> some View {
        NavigationLink(value: CameraDestination(camera: camera)) {
            CameraCard(camera: camera, lastEvent: events.last(of: camera), isSmall: isSmall, api: api)
        }
        .buttonStyle(.plain)
        .contextMenu {
            Button { settingsOf = camera } label: { Label("Camera settings", systemImage: "slider.horizontal.3") }
        }
        .overlay(alignment: .bottomTrailing) {
            if let event = events.last(of: camera) {
                NavigationLink(value: CameraDestination(camera: camera, at: event.start - CameraModel.before)) {
                    LastEventChip(event: event, isSmall: isSmall)
                }
                .buttonStyle(.plain)
                .padding(isSmall ? 8 : 10)
            }
        }
    }

    @ViewBuilder private var refreshError: some View {
        if let error = model.refreshError {
            Label(error, systemImage: "exclamationmark.triangle.fill")
                .font(.footnote)
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                .padding(.horizontal, 16)
                .accessibilityLabel("Couldn't refresh. \(error)")
        }
    }
}
