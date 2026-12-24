import Foundation
import Observation

/// The address of the Beacon server, kept in UserDefaults. One given when launching, as `-serverURL`, is kept too.
@Observable
final class ServerSettings {
    private static let key = "serverURL"
    private let defaults: UserDefaults

    var baseURL: URL? {
        didSet { defaults.set(baseURL?.absoluteString, forKey: Self.key) }
    }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        baseURL = defaults.string(forKey: Self.key).flatMap(URL.init(string:))
        if let baseURL { defaults.set(baseURL.absoluteString, forKey: Self.key) }
    }
}
