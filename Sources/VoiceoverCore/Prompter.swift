/// What the prompter shows at one time in the video.
public struct PrompterFrame: Equatable, Sendable {
    /// The line to read now. It is nil before the first line starts.
    public let current: Cue?
    /// The line after the current one. It is nil when the current line is the last one.
    public let next: Cue?
    /// The seconds until the next line starts.
    public let secondsToNext: Double?
    /// The part of the current line's time that is used, from 0 to 1. The time of a line ends
    /// when the next line starts, or at the end of the video.
    public let progress: Double
}

extension CueScript {
    /// The index of the line to read at a time in the video. It is nil before the first line.
    public func cueIndex(at time: Double) -> Int? {
        cues.lastIndex { $0.time <= time }
    }

    /// The seconds from the start of a line to the start of the next line, or to the end of the
    /// video for the last line.
    public func slotLength(ofCueAt index: Int, videoLength: Double) -> Double {
        let end = index + 1 < cues.count ? cues[index + 1].time : videoLength
        return max(0, end - cues[index].time)
    }

    /// The prompter contents at a time in the video, in seconds.
    public func prompterFrame(at time: Double, videoLength: Double) -> PrompterFrame {
        let index = cueIndex(at: time)
        let nextIndex = index.map { $0 + 1 } ?? 0
        let current = index.map { cues[$0] }
        let next = nextIndex < cues.count ? cues[nextIndex] : nil
        let start = current?.time ?? 0
        let end = next?.time ?? videoLength
        let progress = end > start ? min(max((time - start) / (end - start), 0), 1) : 1
        return PrompterFrame(
            current: current,
            next: next,
            secondsToNext: next.map { max(0, $0.time - time) },
            progress: progress
        )
    }
}
