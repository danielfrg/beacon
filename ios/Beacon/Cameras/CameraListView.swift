import SwiftUI

struct CameraListView: View {
    @Environment(ServerSettings.self) private var settings
    @Environment(CamerasModel.self) private var model
    @Environment(EventsStore.self) private var events
    @Environment(\.horizontalSizeClass) private var sizeClass
    @State private var settingsOf: Camera?
    @State private var width: CGFloat = 0
    let openSettings: () -> Void

    private var grid: GridLayout { GridLayout(isRegular: sizeClass == .regular, width: width) }

    var body: some View {
        content
            .navigationTitle("Cameras")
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
                cameras(api)
            }
        }
    }

    private func cameras(_ api: BeaconAPI) -> some View {
        ScrollView {
            if let error = model.refreshError {
                Label(error, systemImage: "exclamationmark.triangle.fill")
                    .font(.footnote)
                    .padding(12)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .padding(.horizontal, 16)
                    .accessibilityLabel("Couldn't refresh. \(error)")
            }
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: grid.spacing), count: grid.columns),
                      spacing: grid.spacing) {
                ForEach(model.visible) { camera in
                    NavigationLink(value: CameraDestination(camera: camera)) {
                        CameraCard(camera: camera, lastEvent: events.last(of: camera), api: api)
                    }
                    .buttonStyle(.plain)
                    .contextMenu {
                        Button { settingsOf = camera } label: { Label("Camera settings", systemImage: "slider.horizontal.3") }
                    }
                    .overlay(alignment: .bottomTrailing) {
                        if let event = events.last(of: camera) {
                            NavigationLink(value: CameraDestination(camera: camera, at: event.start - CameraModel.before)) {
                                LastEventChip(event: event)
                            }
                            .buttonStyle(.plain)
                            .padding(10)
                        }
                    }
                }
            }
            .padding(.horizontal, grid.spacing)
            .padding(.bottom, grid.spacing)
        }
        .refreshable { await reload() }
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
    }
}
