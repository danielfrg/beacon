import SwiftUI

/// A visit in a list: its picture, who it was, something about it, and when.
struct EventRow: View {
    let event: Event
    let detail: String
    let api: BeaconAPI
    /// Whether it is the one on the screen.
    var isShown = false

    var body: some View {
        let isNow = event.isNow()
        let day = Format.day(event.start)
        HStack(spacing: 10) {
            EventPicture(event: event, api: api)
                .frame(width: 80, height: 45)
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 5) {
                    Image(systemName: event.symbol).font(.caption).foregroundStyle(Color.seen)
                    Text(event.name).font(.subheadline.weight(.semibold))
                }
                Text(detail).font(.caption).foregroundStyle(.secondary)
            }
            .lineLimit(1)
            Spacer(minLength: 0)
            VStack(alignment: .trailing, spacing: 2) {
                Text(isNow ? "Now" : Format.shortTime(event.start))
                if !isNow, day != "Today" { Text(day).font(.caption2) }
            }
            .font(.caption.monospacedDigit()).foregroundStyle(.secondary).lineLimit(1).fixedSize()
        }
        .padding(6)
        .background(isShown ? Color(.secondarySystemFill) : .clear, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .contentShape(Rectangle())
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
        .accessibilityElement(children: .ignore)
        .accessibilityAddTraits(isShown ? [.isButton, .isSelected] : .isButton)
        .accessibilityLabel("\(event.name), \(detail), \(day), \(Format.shortTime(event.start))")
    }
}
