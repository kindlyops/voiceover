import SwiftUI
import VoiceoverCore

/// The prompter for a take: a countdown, then the line to read in large text, with the next line
/// below it. After the end of the video, it counts down the extra time.
struct PrompterView: View {
    let script: CueScript
    /// The host time of video time 0, in seconds.
    let zero: Double
    let videoLength: Double
    /// The seconds that the recording continues after the end of the video.
    let extraSeconds: Double

    var body: some View {
        TimelineView(.animation) { _ in
            let time = HostClock.now() - zero
            GeometryReader { geometry in
                let size = min(72, max(30, geometry.size.width / 13))
                Group {
                    if time < 0 {
                        Countdown(
                            secondsLeft: -time, firstLine: script.cues.first?.text, size: size)
                    } else if time < videoLength {
                        Reading(
                            frame: script.prompterFrame(at: time, videoLength: videoLength),
                            time: time, videoLength: videoLength, size: size)
                    } else {
                        ExtraTime(
                            secondsLeft: videoLength + extraSeconds - time,
                            extraSeconds: extraSeconds, size: size)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .padding(32)
        .background(Color.black)
        .foregroundStyle(.white)
        .environment(\.colorScheme, .dark)
    }
}

private struct Countdown: View {
    let secondsLeft: Double
    let firstLine: String?
    let size: CGFloat

    var body: some View {
        VStack(spacing: size * 0.4) {
            Text("Recording starts in")
                .font(.system(size: size * 0.45, weight: .medium))
                .foregroundStyle(.secondary)
            Text("\(Int(secondsLeft.rounded(.up)))")
                .font(.system(size: size * 2.5, weight: .bold, design: .rounded))
                .monospacedDigit()
            if let firstLine {
                Text("First line: \(firstLine)")
                    .font(.system(size: size * 0.5))
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }
        }
    }
}

private struct Reading: View {
    let frame: PrompterFrame
    let time: Double
    let videoLength: Double
    let size: CGFloat

    var body: some View {
        VStack(alignment: .leading, spacing: size * 0.4) {
            HStack {
                Label("REC", systemImage: "record.circle.fill")
                    .foregroundStyle(.red)
                Spacer()
                Text("\(TimeText.cueTime(time)) / \(TimeText.cueTime(videoLength))")
                    .monospacedDigit()
            }
            .font(.system(size: 18, weight: .semibold))
            ProgressView(value: frame.progress)
                .tint(.white)
                .help("The part of the time for this line that is used")
            Spacer(minLength: 0)
            Text(frame.current?.text ?? "Get ready")
                .font(.system(size: size, weight: .semibold, design: .rounded))
                .foregroundStyle(frame.current == nil ? .secondary : .primary)
                .lineSpacing(size * 0.15)
                .minimumScaleFactor(0.5)
                .frame(maxWidth: .infinity, alignment: .leading)
                .animation(.easeOut(duration: 0.15), value: frame.current?.id)
            Spacer(minLength: 0)
            if let next = frame.next {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Next, in \(TimeText.seconds(frame.secondsToNext ?? 0))")
                        .font(.system(size: 16, weight: .medium))
                    Text(next.text)
                        .font(.system(size: size * 0.5))
                }
                .foregroundStyle(.secondary)
            } else {
                Text("Last line")
                    .font(.system(size: 16, weight: .medium))
                    .foregroundStyle(.secondary)
            }
        }
    }
}

/// The prompter after the end of the video. You can say more until the countdown ends.
private struct ExtraTime: View {
    let secondsLeft: Double
    let extraSeconds: Double
    let size: CGFloat

    var body: some View {
        VStack(alignment: .leading, spacing: size * 0.4) {
            HStack {
                Label("REC", systemImage: "record.circle.fill")
                    .foregroundStyle(.red)
                Spacer()
                Text("Extra time")
            }
            .font(.system(size: 18, weight: .semibold))
            ProgressView(value: min(max(1 - secondsLeft / extraSeconds, 0), 1))
                .tint(.white)
                .help("The part of the extra time that is used")
            Spacer(minLength: 0)
            Text("The video ended. Keep talking to add more.")
                .font(.system(size: size, weight: .semibold, design: .rounded))
                .lineSpacing(size * 0.15)
                .minimumScaleFactor(0.5)
            Text("Press Esc to stop. Voiceover cuts the silence at the end.")
                .font(.system(size: size * 0.5))
                .foregroundStyle(.secondary)
            Spacer(minLength: 0)
            VStack(spacing: size * 0.2) {
                Text("Recording stops in")
                    .font(.system(size: size * 0.45, weight: .medium))
                    .foregroundStyle(.secondary)
                Text("\(Int(max(0, secondsLeft).rounded(.up)))")
                    .font(.system(size: size * 1.6, weight: .bold, design: .rounded))
                    .monospacedDigit()
            }
            .frame(maxWidth: .infinity)
        }
    }
}
