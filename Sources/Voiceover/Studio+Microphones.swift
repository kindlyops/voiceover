import AVFoundation
import AppKit

extension Studio {
    /// The level of the microphone now, in dBFS.
    var microphoneLevel: Float {
        recorder.level
    }

    /// Uses the microphone that the user picked, and keeps it for the next start of the app.
    func pickMicrophone(_ id: String?) async {
        guard let id, id != microphoneID, !isBusy else {
            return
        }
        UserDefaults.standard.set(id, forKey: Self.microphoneKey)
        await useMicrophone(id)
    }

    /// Opens the microphone page of System Settings > Privacy & Security.
    func openMicrophoneSettings() {
        let page = "x-apple.systempreferences:com.apple.preference.security?Privacy_Microphone"
        if let url = URL(string: page) {
            NSWorkspace.shared.open(url)
        }
    }

    static func requestMicrophoneAccess() async -> MicrophoneAccess {
        switch AVCaptureDevice.authorizationStatus(for: .audio) {
        case .authorized:
            return .granted
        case .notDetermined:
            return await AVCaptureDevice.requestAccess(for: .audio) ? .granted : .denied
        case .denied, .restricted:
            return .denied
        @unknown default:
            return .denied
        }
    }

    func observeDevices() {
        let center = NotificationCenter.default
        let names = [
            AVCaptureDevice.wasConnectedNotification, AVCaptureDevice.wasDisconnectedNotification,
        ]
        for name in names {
            center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated {
                    guard let self else {
                        return
                    }
                    Task {
                        await self.refreshMicrophones()
                    }
                }
            }
        }
        center.addObserver(
            forName: AVCaptureSession.runtimeErrorNotification, object: nil, queue: .main
        ) { [weak self] notification in
            let error = notification.userInfo?[AVCaptureSessionErrorKey] as? any Error
            let reason = error?.localizedDescription ?? "AVFoundation gave no reason."
            MainActor.assumeIsolated {
                guard let self else {
                    return
                }
                Task {
                    await self.microphoneFailed(reason)
                }
            }
        }
    }

    /// Reads the list of microphones again. When the microphone in use is gone, the studio stops
    /// the take and changes to the saved microphone, the system default, or the first one.
    func refreshMicrophones() async {
        microphones = Microphones.available()
        let ids = Set(microphones.map(\.id))
        if let microphoneID, ids.contains(microphoneID) {
            return
        }
        if microphoneID != nil, isRecording {
            await stop()
            notice = Notice(
                title: "The microphone disconnected",
                detail: "The take stopped. Voiceover saved the part that it recorded.")
        }
        let candidates = [
            UserDefaults.standard.string(forKey: Self.microphoneKey),
            Microphones.systemDefaultID(),
            microphones.first?.id,
        ]
        await useMicrophone(candidates.compactMap { $0 }.first { ids.contains($0) })
    }

    private func useMicrophone(_ id: String?) async {
        microphoneID = id
        guard let id, microphoneAccess == .granted else {
            return
        }
        do {
            try await recorder.use(deviceID: id)
        } catch {
            microphoneID = nil
            notice = Notice(
                title: "Voiceover cannot use the microphone", detail: error.localizedDescription)
        }
    }

    private func microphoneFailed(_ reason: String) async {
        if isRecording {
            await stop()
        }
        notice = Notice(title: "The microphone stopped", detail: reason)
    }
}
