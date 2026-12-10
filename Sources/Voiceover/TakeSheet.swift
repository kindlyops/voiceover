import AppKit
import SwiftUI
import VoiceoverCore

/// The sheet for a take after it stops. It shows the video with the voice, and three choices:
/// keep the take, record another take, or discard the take. The video plays only when you
/// start it.
struct TakeSheet: View {
    @Bindable var studio: Studio
    let playerSize: CGSize
    /// The take that the sheet shows. It stays while the sheet closes, so that the sheet does not
    /// change as it goes away.
    @State private var take: Take?

    init(studio: Studio, playerSize: CGSize) {
        self.studio = studio
        self.playerSize = playerSize
        _take = State(initialValue: studio.currentTake)
    }

    private var isSaving: Bool {
        if case .saving = studio.phase { true } else { false }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            if let take {
                header(take)
                player
                details(take)
                Divider()
                choices
            }
        }
        .padding(20)
        .frame(minWidth: 760)
        .interactiveDismissDisabled(isSaving)
        .noticeAlert(studio)
        .onChange(of: studio.currentTake) { _, newTake in
            if let newTake {
                take = newTake
            }
        }
    }

    private func header(_ take: Take) -> some View {
        HStack(spacing: 12) {
            DraggableFile(url: take.files.output, size: 40)
            VStack(alignment: .leading, spacing: 4) {
                Text("Listen to Your Take")
                    .font(.title2.weight(.semibold))
                Text(take.files.output.lastPathComponent)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
            Spacer()
            CopyTakeButton(studio: studio, take: take, title: "Copy Video")
                .keyboardShortcut("c")
                .help("Copy the video with your voice, to paste it into another app (⌘C)")
            ShareLink(item: take.files.output) {
                Label("Share", systemImage: "square.and.arrow.up")
            }
            .help("Send the video with your voice with AirDrop, Messages, Mail, or another app")
        }
        .disabled(isSaving)
    }

    private var player: some View {
        ZStack {
            Color.black
            if isSaving {
                ProgressView("Saving the video with your voice…")
                    .environment(\.colorScheme, .dark)
            } else {
                PlayerView(player: studio.takePlayer, showsControls: true, takesFocus: true)
            }
        }
        .frame(width: playerSize.width, height: playerSize.height)
        .clipShape(.rect(cornerRadius: 8))
        .frame(maxWidth: .infinity)
    }

    private func details(_ take: Take) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(
                "Press Space to play and pause. \(lengthText(take)) "
                    + "Loudest point: \(Int(take.peakDecibels.rounded())) dB."
            )
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
            if take.peakDecibels < Studio.quietDecibels {
                Label(
                    "The microphone recorded almost nothing. Check the microphone and its level.",
                    systemImage: "exclamationmark.triangle"
                )
                .foregroundStyle(.orange)
            }
            HStack {
                Stepper(value: $studio.shiftMilliseconds, in: -1000...1000, step: 50) {
                    Text("Voice timing: \(TimeText.shift(milliseconds: studio.shiftMilliseconds))")
                        .monospacedDigit()
                }
                .help("Move the voice earlier or later, then save the take again")
                Button("Save With This Timing") {
                    Task {
                        await studio.saveShift()
                    }
                }
                .disabled(studio.shiftMilliseconds == take.savedShiftMilliseconds)
                Spacer()
                Button(openTitle(for: take)) {
                    studio.openTake(take)
                }
                .help("Open the video with your voice in another app")
                Button("Show in Finder") {
                    studio.revealTake(take)
                }
                .help("Show the video with your voice and the voice file in the Finder")
            }
        }
        .disabled(isSaving)
    }

    private var choices: some View {
        HStack {
            Button("Discard Take", role: .destructive) {
                studio.trashTake()
            }
            .keyboardShortcut(.delete)
            .help("Move the files of this take to the Trash (⌘⌫)")
            Spacer()
            Button("Record Another Take") {
                studio.record()
            }
            .keyboardShortcut("r")
            .disabled(!studio.canRecord)
            .help(studio.recordBlocker ?? "Keep this take, and record a new take (⌘R)")
            Button("Keep Take") {
                studio.closeTake()
            }
            .keyboardShortcut(.defaultAction)
            .help("Keep this take, and go back to the video (Return or Esc)")
        }
        .disabled(isSaving)
    }

    /// The length of the video with the voice, and the part of it after the end of the video.
    private func lengthText(_ take: Take) -> String {
        let length = "Length: \(TimeText.cueTime(take.outputSeconds))."
        let extra = take.outputSeconds - (studio.video?.length ?? take.outputSeconds)
        guard extra >= 0.05 else {
            return length
        }
        return "\(length) Your voice continues for \(TimeText.seconds(extra)) after the end of "
            + "the video."
    }

    /// The title of the button that opens the take, with the name of the default app for it.
    private func openTitle(for take: Take) -> String {
        guard let app = NSWorkspace.shared.urlForApplication(toOpen: take.files.output) else {
            return "Open"
        }
        return "Open in \(app.deletingPathExtension().lastPathComponent)"
    }
}
