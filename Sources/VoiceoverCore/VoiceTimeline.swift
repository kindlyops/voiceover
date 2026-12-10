/// Puts microphone buffers on the video timeline, so that frame 0 of the voice file is at video
/// time 0.
///
/// Each buffer has the host time of its first frame. The timeline drops the frames from before
/// video time 0. After that, it writes the buffers one after the other. When a buffer starts
/// later or earlier than the frames written so far, by more than `tolerance` frames, the
/// timeline adds silence or drops frames, so that the voice stays in sync after a dropout.
public struct VoiceTimeline: Equatable, Sendable {
    /// What to do with one buffer.
    public struct Placement: Equatable, Sendable {
        /// The frames of silence to write before the buffer.
        public let silence: Int
        /// The frames to drop from the start of the buffer.
        public let skip: Int

        public init(silence: Int, skip: Int) {
            self.silence = silence
            self.skip = skip
        }
    }

    /// The host time of video time 0, in seconds.
    public let zero: Double
    /// The frames per second of the voice.
    public let sampleRate: Double
    /// The difference in frames, from clock jitter, that the timeline ignores.
    public let tolerance: Int
    /// The frames in the voice file.
    public private(set) var framesWritten = 0

    public init(zero: Double, sampleRate: Double, toleranceSeconds: Double = 0.005) {
        self.zero = zero
        self.sampleRate = sampleRate
        self.tolerance = Int((toleranceSeconds * sampleRate).rounded())
    }

    /// Places a buffer that starts at a host time, in seconds.
    public mutating func place(bufferStart: Double, frameCount: Int) -> Placement {
        let position = Int(((bufferStart - zero) * sampleRate).rounded())
        let drift = position - framesWritten
        var silence = 0
        var skip = 0
        if framesWritten == 0 || abs(drift) > tolerance {
            if drift > 0 {
                silence = drift
            } else {
                skip = min(-drift, frameCount)
            }
        }
        framesWritten += silence + frameCount - skip
        return Placement(silence: silence, skip: skip)
    }
}
