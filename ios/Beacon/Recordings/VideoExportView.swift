import SwiftUI

struct VideoExportRequest: Identifiable {
    let id = UUID()
    let camera: Camera
    let span: Span
}

/// Gets a part of the recordings, and then offers to save or send it.
struct VideoExportView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var export: VideoExport
    @State private var isSaved = false
    @State private var problem: String?

    init(_ request: VideoExportRequest, api: BeaconAPI) {
        _export = State(initialValue: VideoExport(camera: request.camera, span: request.span, api: api))
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 20) {
                VStack(spacing: 4) {
                    Text(export.camera.name).font(.headline)
                    Text("\(Format.day(export.span.start)), \(Format.time(export.span.start)) – \(Format.time(export.span.end))")
                        .font(.subheadline).foregroundStyle(.secondary)
                }
                .multilineTextAlignment(.center)
                content
            }
            .padding(24)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .navigationTitle("Save clip")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }
        .presentationDetents([.height(320)])
        .task { await export.load() }
        .onDisappear { export.remove() }
    }

    @ViewBuilder private var content: some View {
        switch export.state {
        case .loading(let bytes):
            ProgressView()
            Text(bytes > 0 ? "Downloading… \(Format.bytes(bytes))" : "Preparing…")
                .font(.subheadline.monospacedDigit()).foregroundStyle(.secondary)
        case .failed(let message):
            Text(message).foregroundStyle(.secondary).multilineTextAlignment(.center)
            Button("Try Again") { Task { await export.load() } }.buttonStyle(.bordered)
        case .ready(let file):
            VStack(spacing: 10) {
                Button {
                    Task {
                        do {
                            try await export.saveToPhotos()
                            isSaved = true
                        } catch { problem = "It couldn't be saved. Allow Beacon to add photos in the Settings app." }
                    }
                } label: {
                    Label(isSaved ? "Saved" : "Save to Photos", systemImage: isSaved ? "checkmark" : "photo.badge.plus")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .foregroundStyle(Color.onBeacon)
                .disabled(isSaved)
                ShareLink(item: file) { Label("Share…", systemImage: "square.and.arrow.up").frame(maxWidth: .infinity) }
                    .buttonStyle(.bordered)
                if let problem { Text(problem).font(.footnote).foregroundStyle(.red) }
            }
            .controlSize(.large)
            .frame(maxWidth: 360)
        }
    }
}
