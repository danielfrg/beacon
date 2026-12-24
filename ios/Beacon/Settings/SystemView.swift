import SwiftUI

/// How the server is doing, and what it uses.
struct SystemView: View {
    let api: BeaconAPI
    @Environment(CamerasModel.self) private var cameras
    @State private var status: ServerStatus?
    @State private var problem: String?

    var body: some View {
        List {
            if let problem { Text(problem).foregroundStyle(.secondary) }
            if let status {
                Section("Cameras") {
                    ForEach(status.cameras, id: \.id) { camera in
                        LabeledContent(name(camera.id)) {
                            Label(camera.isConnected ? "Connected" : "No signal", systemImage: "circle.fill")
                                .labelStyle(StateLabel(color: camera.isConnected ? .green : .red))
                        }
                    }
                }
                Section("Server") {
                    LabeledContent("Running for", value: Format.length(status.now - status.started))
                    LabeledContent("Memory", value: Format.bytes(status.processes.reduce(0) { $0 + $1.memory }))
                    LabeledContent("Detector", value: detector(status.detector))
                }
                if let storage = status.storage {
                    Section("Recordings") {
                        ForEach(storage.cameras, id: \.camera) { stored in
                            LabeledContent {
                                Text(Format.bytes(stored.bytes + stored.eventBytes))
                            } label: {
                                Text(name(stored.camera))
                                if stored.oldest > 0 {
                                    Text("Since \(Format.day(stored.oldest)), \(Format.shortTime(stored.oldest))")
                                }
                            }
                        }
                        if let disk = storage.disk {
                            LabeledContent("Free", value: "\(Format.bytes(disk.free)) of \(Format.bytes(disk.size))")
                        }
                    }
                }
            } else if problem == nil {
                ProgressView().frame(maxWidth: .infinity)
            }
        }
        .monospacedDigit()
        .navigationTitle("System")
        .navigationBarTitleDisplayMode(.inline)
        .task {
            while !Task.isCancelled {
                do {
                    status = try await api.status()
                    problem = nil
                } catch is CancellationError { return } catch { problem = BeaconError.message(for: error) }
                try? await Task.sleep(for: .seconds(5))
            }
        }
    }

    private func name(_ id: String) -> String { cameras.cameras.first { $0.id == id }?.name ?? id }

    private func detector(_ detector: ServerStatus.Detector) -> String {
        guard detector.state == "running" else { return detector.state.capitalized }
        return "\(detector.device == "coral" ? "Coral" : "Processor"), \(Int((detector.pictureTime / 1000).rounded())) ms"
    }

    private struct StateLabel: LabelStyle {
        let color: Color
        func makeBody(configuration: Configuration) -> some View {
            HStack(spacing: 6) {
                configuration.icon.font(.system(size: 8)).foregroundStyle(color)
                configuration.title
            }
        }
    }
}

/// The last things the server said, newest first.
struct LogsView: View {
    let api: BeaconAPI
    @State private var lines: [LogLine]?
    @State private var problem: String?

    var body: some View {
        List {
            if let problem { Text(problem).foregroundStyle(.secondary) }
            ForEach(Array((lines ?? []).enumerated().reversed()), id: \.offset) { _, line in
                VStack(alignment: .leading, spacing: 2) {
                    Text("\(Format.day(line.time)), \(Format.time(line.time))").font(.caption2).foregroundStyle(.secondary)
                    Text(line.text).font(.caption.monospaced()).textSelection(.enabled)
                }
            }
        }
        .listStyle(.plain)
        .overlay { if lines == nil, problem == nil { ProgressView() } }
        .navigationTitle("Logs")
        .navigationBarTitleDisplayMode(.inline)
        .task {
            while !Task.isCancelled {
                do {
                    lines = try await api.logs()
                    problem = nil
                } catch is CancellationError { return } catch { problem = BeaconError.message(for: error) }
                try? await Task.sleep(for: .seconds(5))
            }
        }
    }
}
