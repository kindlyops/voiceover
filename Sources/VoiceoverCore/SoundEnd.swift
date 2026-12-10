/// Finds the end of the last sound in a voice, so that the silence after it can be cut.
///
/// The voice is cut into windows of `windowSeconds`. A window is sound when its RMS level is
/// `marginDecibels` above the noise floor. The noise floor is the level of the quietest tenth of
/// the windows. The threshold stays between `lowestThreshold` and `highestThreshold`, for voices
/// with no noise and for voices with no pauses.
public struct SoundEnd: Sendable {
    public static let windowSeconds = 0.05
    static let marginDecibels: Float = 12
    static let lowestThreshold: Float = -55
    static let highestThreshold: Float = -30
    /// The part of the windows that is quieter than the noise floor.
    static let noiseQuantile = 0.1

    private let sampleRate: Double
    private let framesPerWindow: Int
    private var levels: [Float] = []
    private var sumOfSquares = 0.0
    private var framesInWindow = 0
    private var frames = 0

    public init(sampleRate: Double) {
        self.sampleRate = sampleRate
        framesPerWindow = max(1, Int((sampleRate * Self.windowSeconds).rounded()))
    }

    /// Adds the next samples of the voice.
    public mutating func add<Samples: Sequence<Float>>(_ samples: Samples) {
        for sample in samples {
            sumOfSquares += Double(sample * sample)
            framesInWindow += 1
            frames += 1
            if framesInWindow == framesPerWindow {
                levels.append(Loudness.decibels(meanSquare: sumOfSquares / Double(framesInWindow)))
                sumOfSquares = 0
                framesInWindow = 0
            }
        }
    }

    /// The time of the end of the last sound, in seconds from the start of the voice. It is 0
    /// when the voice has no sound.
    public var seconds: Double {
        var all = levels
        if framesInWindow > 0 {
            all.append(Loudness.decibels(meanSquare: sumOfSquares / Double(framesInWindow)))
        }
        let threshold = Self.threshold(for: all)
        guard let last = all.lastIndex(where: { $0 >= threshold }) else {
            return 0
        }
        return Double(min((last + 1) * framesPerWindow, frames)) / sampleRate
    }

    static func threshold(for levels: [Float]) -> Float {
        let sorted = levels.sorted()
        guard !sorted.isEmpty else {
            return highestThreshold
        }
        let noise = sorted[Int(Double(sorted.count - 1) * noiseQuantile)]
        return min(max(noise + marginDecibels, lowestThreshold), highestThreshold)
    }
}
