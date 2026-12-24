import Foundation

/// Per-server camera order and visibility, stored on the device and keyed by camera id.
struct CameraPreferences {
    private let defaults: UserDefaults
    private let orderKey: String
    private let hiddenKey: String
    private var order: [String]
    private var hidden: Set<String>

    init(defaults: UserDefaults = .standard, server: URL) {
        self.defaults = defaults
        orderKey = "cameraOrder.\(server.absoluteString)"
        hiddenKey = "cameraHidden.\(server.absoluteString)"
        order = defaults.stringArray(forKey: orderKey) ?? []
        hidden = Set(defaults.stringArray(forKey: hiddenKey) ?? [])
    }

    /// Visible cameras in saved order; unknown (new) cameras are appended in their given order.
    func arranged(_ cameras: [Camera]) -> [Camera] {
        allArranged(cameras).filter { !$0.hidden }.map(\.camera)
    }

    /// Every current camera in saved order, with its hidden flag.
    func allArranged(_ cameras: [Camera]) -> [(camera: Camera, hidden: Bool)] {
        let byId = Dictionary(cameras.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let known = order.compactMap { byId[$0] }
        let knownIds = Set(known.map(\.id))
        let added = cameras.filter { !knownIds.contains($0.id) }
        return (known + added).map { ($0, hidden.contains($0.id)) }
    }

    /// Moves within the full (including hidden) list and persists the result.
    mutating func move(from source: IndexSet, to destination: Int, in cameras: [Camera]) {
        var ids = allArranged(cameras).map(\.camera.id)
        let moving = source.sorted().map { ids[$0] }
        let offset = source.filter { $0 < destination }.count
        for index in source.sorted(by: >) { ids.remove(at: index) }
        ids.insert(contentsOf: moving, at: destination - offset)
        order = ids
        defaults.set(order, forKey: orderKey)
    }

    mutating func setHidden(_ id: String, _ isHidden: Bool) {
        if isHidden { hidden.insert(id) } else { hidden.remove(id) }
        defaults.set(Array(hidden).sorted(), forKey: hiddenKey)
    }
}
