import SwiftUI

struct RootView: View {
    private enum Page: Hashable { case cameras, events, settings }

    @Environment(ServerSettings.self) private var settings
    @Environment(CamerasModel.self) private var cameras
    @Environment(EventsStore.self) private var events
    @Environment(\.scenePhase) private var scenePhase
    @AppStorage(Appearance.storageKey) private var appearance = Appearance.default.rawValue
    @State private var page = Page.cameras

    var body: some View {
        TabView(selection: $page) {
            Tab("Cameras", systemImage: "video.fill", value: Page.cameras) {
                stack { CameraListView(openSettings: { page = .settings }, openEvents: { page = .events }) }
            }
            Tab("Events", systemImage: "figure.walk.motion", value: Page.events) {
                stack { EventsView() }
            }
            Tab("Settings", systemImage: "gearshape.fill", value: Page.settings) {
                NavigationStack { SettingsView() }
            }
        }
        .tint(.beacon)
        .preferredColorScheme(Appearance(storedValue: appearance).colorScheme)
        // Again when coming back: the server's cameras can be others by then.
        .task(id: Watching(server: settings.baseURL, isActive: scenePhase == .active)) {
            guard scenePhase == .active else { return }
            await cameras.load(baseURL: settings.baseURL)
        }
        // New events show up on their own.
        .task(id: Watching(server: settings.baseURL, isActive: scenePhase == .active)) {
            events.use(settings.baseURL.map { BeaconAPI(baseURL: $0) })
            guard scenePhase == .active else { return }
            while !Task.isCancelled {
                await events.refresh()
                try? await Task.sleep(for: .seconds(15))
            }
        }
    }

    private struct Watching: Equatable { let server: URL?; let isActive: Bool }

    private func stack(@ViewBuilder _ content: () -> some View) -> some View {
        NavigationStack {
            content().navigationDestination(for: CameraDestination.self) { destination in
                if let api = cameras.api { CameraScreen(destination, api: api) }
            }
        }
    }
}
