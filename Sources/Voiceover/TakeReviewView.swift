import SwiftUI
import VoiceoverCore

/// The take after it is saved: its files, its level, and the control for the voice timing.
struct TakeReviewView: View {
    @Bindable var studio: Studio
    let take: Take

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(take.files.output.lastPathComponent)
                .font(.headline)
                .textSelection(.enabled)
            Text(
                "Voice: \(TimeText.seconds(take.voiceSeconds)). "
                    + "Loudest point: \(Int(take.peakDecibels.rounded())) dB."
            )
            .foregroundStyle(.secondary)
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
            }
            HStack {
                Button("Show in Finder") {
                    studio.revealTake()
                }
                Button("Move Take to Trash", role: .destructive) {
                    studio.trashTake()
                }
                Spacer()
                Button("Back to the Video") {
                    studio.closeTake()
                }
            }
        }
        .padding(16)
    }
}
