import SwiftUI

/// There is none, and since when. Nil when there was none before either.
struct NoPicture: Equatable { let since: Milliseconds? }

/// Over the last picture of a camera that sends none: dark, black and white, and from when it is.
struct Gone: View {
    /// Nil when there was none.
    let since: Milliseconds?
    var isLarge = false

    var body: some View {
        ZStack {
            Color.black.blendMode(.saturation)
            Color.black.opacity(0.6)
            VStack(spacing: 2) {
                Text("No picture").font(isLarge ? .title2.weight(.semibold) : .headline)
                if let since {
                    Text("Last one from \(Self.moment(since))").font(isLarge ? .subheadline : .footnote)
                }
            }
            .foregroundStyle(.white)
            .multilineTextAlignment(.center)
        }
        .allowsHitTesting(false)
        .accessibilityElement(children: .combine)
    }

    static func moment(_ time: Milliseconds) -> String {
        let day = Format.day(time)
        if day == "Today" { return Format.shortTime(time) }
        return "\(day == "Yesterday" ? "yesterday" : day), \(Format.shortTime(time))"
    }
}
