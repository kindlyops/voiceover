import AVFoundation

/// A microphone that the user can pick.
struct Microphone: Hashable, Identifiable, Sendable {
    /// The unique ID of the capture device.
    let id: String
    let name: String
}

enum Microphones {
    /// The microphones that are connected now.
    static func available() -> [Microphone] {
        let discovery = AVCaptureDevice.DiscoverySession(
            deviceTypes: [.microphone], mediaType: .audio, position: .unspecified)
        return discovery.devices.map { Microphone(id: $0.uniqueID, name: $0.localizedName) }
    }

    /// The input device in System Settings > Sound.
    static func systemDefaultID() -> String? {
        AVCaptureDevice.default(for: .audio)?.uniqueID
    }
}
