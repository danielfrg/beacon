import SwiftUI

/// What the server does with a camera. It forgets changes when it starts again.
struct CameraSettingsView: View {
    @Environment(\.dismiss) private var dismiss
    let camera: Camera
    let api: BeaconAPI
    @State private var switches: Switches?
    @State private var isSaving = false
    @State private var problem: String?

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    toggle("Enabled", "video", \.on)
                    toggle("Record", "record.circle", \.record).disabled(switches?.on != true)
                    toggle("Sound", "waveform", \.sound).disabled(switches?.on != true)
                    toggle("Detect", "figure.walk.motion", \.detect).disabled(switches?.on != true)
                } footer: {
                    if let problem {
                        Text(problem).foregroundStyle(.red)
                    } else {
                        Text("This changes your server for everyone, until it starts again. Then its configuration file counts.")
                    }
                }
                .disabled(switches == nil || isSaving)
            }
            .navigationTitle(camera.name)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
            .task {
                do { switches = try await api.switches(camera) } catch { problem = BeaconError.message(for: error) }
            }
        }
        .presentationDetents([.medium, .large])
    }

    private func toggle(_ title: String, _ symbol: String, _ key: WritableKeyPath<Switches, Bool>) -> some View {
        Toggle(isOn: Binding(get: { switches?[keyPath: key] ?? false }, set: { change(key, title, to: $0) })) {
            Label(title, systemImage: symbol)
        }
    }

    private func change(_ key: WritableKeyPath<Switches, Bool>, _ title: String, to value: Bool) {
        guard let before = switches else { return }
        var wanted = before
        wanted[keyPath: key] = value
        switches = wanted
        problem = nil
        isSaving = true
        Task {
            defer { isSaving = false }
            do {
                let result = try await api.set(wanted, for: camera)
                switches = result
                if result[keyPath: key] != value {
                    problem = "The server's configuration file doesn't allow that: it has no [recordings]."
                }
            } catch {
                switches = before
                problem = "\(title) couldn't be changed. \(BeaconError.message(for: error))"
            }
        }
    }
}
