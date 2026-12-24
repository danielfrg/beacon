import SwiftUI

@main
struct BeaconApp: App {
    @State private var settings = ServerSettings()
    @State private var cameras = CamerasModel()
    @State private var events = EventsStore()

    init() { Sound.set(on: false) }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(settings)
                .environment(cameras)
                .environment(events)
        }
    }
}
