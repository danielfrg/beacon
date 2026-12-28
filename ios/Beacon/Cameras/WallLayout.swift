import CoreGraphics

/// The home page on an iPad: the main camera large, the others in rows of three below it, and the events
/// beside them, or below when the window is taller than wide.
struct WallLayout: Equatable {
    static let columns = 3
    static let spacing: CGFloat = 10
    static let edge: CGFloat = 16
    static let eventsWidth: CGFloat = 270

    let isBeside: Bool
    /// Of the main camera, and of the rows below it.
    let width: CGFloat

    init(size: CGSize, cameras: Int) {
        isBeside = size.width > size.height
        let available = size.width - 2 * Self.edge
        guard isBeside else {
            width = max(0, available)
            return
        }
        // So wide that the main one fits with a row of the others. More rows scroll.
        let height = size.height - Self.edge
        let gaps = CGFloat(Self.columns - 1) * Self.spacing
        let fitting = cameras > 1
            ? ((height - Self.spacing) * 16 / 9 + gaps / CGFloat(Self.columns)) / (1 + 1 / CGFloat(Self.columns))
            : height * 16 / 9
        width = max(0, min(available - Self.edge - Self.eventsWidth, fitting))
    }
}
