import ImageIO
import SwiftUI

/// The best picture of a visit. The server never changes it once it is there, only while a visit goes on.
struct EventPicture: View {
    let event: Event
    let api: BeaconAPI
    @State private var image: UIImage?

    var body: some View {
        Color(.secondarySystemBackground)
            .overlay {
                if let image = image ?? EventPictures.shared.cached(event) {
                    Image(uiImage: image).resizable().scaledToFill()
                } else {
                    Image(systemName: event.symbol).foregroundStyle(.tertiary)
                }
            }
            .clipped()
            .task(id: event) { image = await EventPictures.shared.picture(event, api: api) }
            .accessibilityHidden(true)
    }
}

/// The last ones, small, so that scrolling back and forth doesn't load them again.
@MainActor
final class EventPictures {
    static let shared = EventPictures()
    private let cache = NSCache<NSString, UIImage>()
    private static let largestSide = 640

    init() { cache.totalCostLimit = 48 << 20 }

    /// While a visit goes on, a better picture can follow.
    private func key(_ event: Event) -> NSString { "\(event.key) \(Int(event.end))" as NSString }

    func cached(_ event: Event) -> UIImage? { cache.object(forKey: key(event)) }

    func picture(_ event: Event, api: BeaconAPI) async -> UIImage? {
        if let known = cached(event) { return known }
        guard let data = try? await RequestLimiter.shared.run({ try await api.eventPicture(event) }),
              let image = await Self.decode(data, largestSide: Self.largestSide) else { return nil }
        cache.setObject(image, forKey: key(event), cost: Int(image.size.width * image.size.height * 4))
        return image
    }

    /// Off the main thread, and no larger than needed.
    nonisolated static func decode(_ data: Data, largestSide: Int) async -> UIImage? {
        await Task.detached {
            guard let source = CGImageSourceCreateWithData(data as CFData, nil),
                  let image = CGImageSourceCreateThumbnailAtIndex(source, 0, [
                      kCGImageSourceCreateThumbnailFromImageAlways: true,
                      kCGImageSourceShouldCacheImmediately: true,
                      kCGImageSourceThumbnailMaxPixelSize: largestSide,
                  ] as CFDictionary) else { return nil }
            return UIImage(cgImage: image)
        }.value
    }
}
