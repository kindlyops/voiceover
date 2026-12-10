import Foundation

/// Levels of audio samples.
public enum Loudness {
    /// The lowest level that `peakDecibels` gives, in decibels relative to full scale.
    public static let floor: Float = -100

    /// The peak level of samples, in decibels relative to full scale (dBFS). Silence and an empty
    /// sequence give `floor`.
    public static func peakDecibels<Samples: Sequence<Float>>(_ samples: Samples) -> Float {
        var peak: Float = 0
        for sample in samples {
            peak = max(peak, abs(sample))
        }
        guard peak > 0 else {
            return floor
        }
        return max(floor, 20 * log10(peak))
    }

    /// The level for a mean of squared samples, in dBFS. Silence gives `floor`.
    public static func decibels(meanSquare: Double) -> Float {
        guard meanSquare > 0 else {
            return floor
        }
        return max(floor, Float(10 * log10(meanSquare)))
    }
}
