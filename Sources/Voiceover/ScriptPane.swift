import AVFoundation
import SwiftUI
import VoiceoverCore

/// The script, with the start time of each line and the time until the next line.
struct ScriptPane: View {
    let studio: Studio

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
            Divider()
            content
        }
    }

    private var header: some View {
        HStack {
            Text(studio.scriptURL?.lastPathComponent ?? "No script")
                .font(.headline)
                .lineLimit(1)
                .truncationMode(.middle)
            Spacer()
            if let script = studio.script {
                Text("\(script.cues.count) lines")
                    .foregroundStyle(.secondary)
            }
            Button {
                studio.reloadScript()
            } label: {
                Label("Reload", systemImage: "arrow.clockwise")
            }
            .disabled(studio.scriptURL == nil || studio.isBusy)
            .help("Read the script file again (⇧⌘R)")
            Button {
                studio.exportSubtitles()
            } label: {
                Label("Export WebVTT", systemImage: "captions.bubble")
            }
            .disabled(!studio.canExportSubtitles)
            .help("Save the script as WebVTT subtitles for the video (⇧⌘E)")
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
    }

    @ViewBuilder private var content: some View {
        if let error = studio.scriptError {
            ContentUnavailableView {
                Label("The Script Has a Problem", systemImage: "exclamationmark.triangle")
            } description: {
                Text(error)
            }
        } else if let script = studio.script {
            ScriptList(
                script: script, videoLength: studio.video?.length ?? .infinity,
                player: studio.visiblePlayer)
        } else {
            ContentUnavailableView {
                Label("No Script", systemImage: "text.alignleft")
            } description: {
                Text(
                    "Drop a script here: a text file with a time and the text on each line, or "
                        + "a CSV file with a time column and a text column.")
            }
        }
    }
}

/// The lines of the script. The line for the time of the player has a highlight. A click on a
/// line moves the player to the start of the line.
private struct ScriptList: View {
    let script: CueScript
    let videoLength: Double
    let player: AVPlayer

    var body: some View {
        TimelineView(.periodic(from: .now, by: 0.1)) { _ in
            let time = player.currentTime().seconds
            let current = time.isFinite ? script.cueIndex(at: time) : nil
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 2) {
                    ForEach(script.cues) { cue in
                        Button {
                            player.seek(
                                to: CMTime(seconds: cue.time, preferredTimescale: 600),
                                toleranceBefore: .zero, toleranceAfter: .zero)
                        } label: {
                            CueRow(
                                cue: cue,
                                slot: script.slotLength(ofCueAt: cue.id, videoLength: videoLength),
                                isCurrent: cue.id == current,
                                isAfterEnd: cue.time >= videoLength)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(8)
            }
        }
    }
}

private struct CueRow: View {
    let cue: Cue
    let slot: Double
    let isCurrent: Bool
    let isAfterEnd: Bool

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            VStack(alignment: .trailing, spacing: 2) {
                Text(TimeText.cueTime(cue.time))
                    .font(.body.monospacedDigit().weight(.semibold))
                Text(slot.isFinite ? TimeText.seconds(slot) : "")
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)
            }
            .frame(width: 64, alignment: .trailing)
            Text(cue.text)
                .foregroundStyle(isAfterEnd ? .secondary : .primary)
            Spacer(minLength: 0)
        }
        .padding(.vertical, 6)
        .padding(.horizontal, 8)
        .background(
            isCurrent ? Color.accentColor.opacity(0.18) : .clear,
            in: RoundedRectangle(cornerRadius: 6)
        )
        .contentShape(Rectangle())
        .help(
            isAfterEnd
                ? "This line starts after the end of the video."
                : "Go to \(TimeText.cueTime(cue.time))")
    }
}
