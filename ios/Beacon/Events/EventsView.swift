import SwiftUI

/// Everyone who was seen, day by day.
struct EventsView: View {
    @Environment(CamerasModel.self) private var cameras
    @Environment(EventsStore.self) private var store
    @State private var camera: Camera?
    @State private var label: String?
    @State private var export: VideoExportRequest?

    private struct Day: Identifiable { let id: Date; let events: [Event] }

    private var found: [Event] {
        let shown = Set(cameras.visible.map(\.id))
        return store.events.filter {
            shown.contains($0.camera) && (camera == nil || $0.camera == camera?.id) && (label == nil || $0.label == label)
        }
    }

    private var days: [Day] {
        Dictionary(grouping: found) { Calendar.current.startOfDay(for: $0.start.date) }
            .map { Day(id: $0.key, events: $0.value) }.sorted { $0.id > $1.id }
    }

    private var labels: [String] { Set(store.events.map(\.label)).sorted() }

    var body: some View {
        let days = days
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 12, pinnedViews: []) {
                ForEach(days) { day in
                    Text(Format.day(day.events[0].start)).font(.title3.bold()).padding(.top, 8)
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 160, maximum: 280), spacing: 12)], spacing: 16) {
                        ForEach(day.events, id: \.key) { event in card(event) }
                    }
                }
                footer(isEmpty: days.isEmpty)
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 24)
        }
        .navigationTitle("Events")
        .toolbar { ToolbarItem(placement: .topBarTrailing) { filter } }
        .refreshable { await store.refresh() }
        .sheet(item: $export) { if let api = cameras.api { VideoExportView($0, api: api) } }
    }

    @ViewBuilder private func card(_ event: Event) -> some View {
        if let api = cameras.api, let from = cameras.cameras.first(where: { $0.id == event.camera }) {
            NavigationLink(value: CameraDestination(camera: from, at: event.start - CameraModel.before)) {
                EventCard(event: event, camera: from, api: api)
            }
            .buttonStyle(.plain)
            .contextMenu {
                if event.hasVideo {
                    Button { export = VideoExportRequest(camera: from, span: event.withRoom) } label: {
                        Label("Save clip", systemImage: "square.and.arrow.down")
                    }
                }
            }
        }
    }

    @ViewBuilder private func footer(isEmpty: Bool) -> some View {
        Group {
            if case .failed(let message) = store.state {
                VStack(spacing: 8) {
                    Text(message).foregroundStyle(.secondary).multilineTextAlignment(.center)
                    Button("Try Again") { Task { await store.refresh(); await store.loadOlder() } }
                }
            } else if store.isComplete {
                if isEmpty {
                    ContentUnavailableView(
                        store.events.isEmpty ? "Nobody was there yet" : "No events like that", systemImage: "figure.walk",
                        description: Text(store.events.isEmpty ? "When the server sees a person or an animal, the visit shows up here."
                                                               : "Try another camera or kind of event."))
                }
            } else {
                // Shows up at the end of the list, and each time there is more below what is loaded.
                ProgressView().task(id: found.count) { await store.loadOlder() }
                    .id(store.events.count)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 24)
    }

    private var filter: some View {
        Menu {
            Picker("Camera", selection: $camera) {
                Text("All cameras").tag(Camera?.none)
                ForEach(cameras.visible) { Text($0.name).tag(Optional($0)) }
            }
            Picker("Kind", selection: $label) {
                Text("Everything").tag(String?.none)
                ForEach(labels, id: \.self) { Text($0.capitalized).tag(Optional($0)) }
            }
        } label: {
            Label("Filter", systemImage: camera == nil && label == nil
                ? "line.3.horizontal.decrease.circle" : "line.3.horizontal.decrease.circle.fill")
        }
    }
}

private struct EventCard: View {
    let event: Event
    let camera: Camera
    let api: BeaconAPI

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            EventPicture(event: event, api: api)
                .aspectRatio(16 / 9, contentMode: .fit)
                .overlay(alignment: .bottomTrailing) {
                    Text(Format.length(event.end - event.start))
                        .font(.caption2.weight(.semibold).monospacedDigit()).foregroundStyle(.white)
                        .padding(.horizontal, 6).padding(.vertical, 2)
                        .background(.black.opacity(0.55), in: Capsule()).padding(6)
                }
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            HStack(spacing: 5) {
                Image(systemName: event.symbol).font(.caption).foregroundStyle(Color.seen)
                Text(event.name).font(.subheadline.weight(.semibold))
                Spacer(minLength: 0)
                Text(Format.shortTime(event.start)).font(.caption.monospacedDigit()).foregroundStyle(.secondary)
            }
            .lineLimit(1)
            Text(camera.name).font(.caption).foregroundStyle(.secondary).lineLimit(1)
        }
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(event.name), \(camera.name), \(Format.day(event.start)), \(Format.shortTime(event.start))")
    }
}

extension Event {
    /// With some video from before and after it.
    var withRoom: Span { Span(start: start - 5 * .second, end: end + 5 * .second) }
}
