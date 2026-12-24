import Foundation

enum ConnectionResult: Equatable {
    case ok(URL, cameraCount: Int)
    case invalid
    case failed(String)
}

/// Normalizes the typed address and confirms a Beacon server answers there.
func checkConnection(_ input: String, session: URLSession = .shared) async -> ConnectionResult {
    if input.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return .invalid }
    guard let url = BeaconAPI.normalize(input) else {
        return .failed("That doesn't look like a valid address. Use something like https://beacon.example.com.")
    }
    do {
        let cameras = try await BeaconAPI(baseURL: url, session: session).cameras()
        return .ok(url, cameraCount: cameras.count)
    } catch {
        return .failed(BeaconError.message(for: error))
    }
}
