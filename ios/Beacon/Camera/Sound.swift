import AVFoundation

enum Sound {
    /// Only with sound on does it stop the music of other apps, and play when the phone is silent.
    static func set(on: Bool) {
        let session = AVAudioSession.sharedInstance()
        do {
            if on {
                try session.setCategory(.playback, mode: .moviePlayback)
                try session.setActive(true)
            } else {
                if session.category == .playback { try session.setActive(false, options: .notifyOthersOnDeactivation) }
                try session.setCategory(.ambient, options: .mixWithOthers)
            }
        } catch {
            // Then it plays without, or music stops. Neither is worth a message.
        }
    }
}
