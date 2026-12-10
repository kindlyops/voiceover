import Foundation
import Testing
import VoiceoverCore

@Suite("Sound end")
struct SoundEndTests {
    static let rate = 48_000.0

    /// A 440 Hz tone. Its RMS level is the amplitude in dBFS minus 3 dB.
    static func tone(amplitude: Float, seconds: Double) -> [Float] {
        (0..<Int(seconds * rate)).map { index in
            amplitude * Float(sin(2 * Double.pi * 440 * Double(index) / rate))
        }
    }

    static func soundEnd(of samples: [Float]) -> Double {
        var finder = SoundEnd(sampleRate: rate)
        finder.add(samples)
        return finder.seconds
    }

    @Test("Is 0 for silence and for no samples")
    func silence() {
        #expect(Self.soundEnd(of: [Float](repeating: 0, count: 48_000)) == 0)
        #expect(Self.soundEnd(of: []) == 0)
    }

    @Test("Is 0 for noise with no sound in it")
    func noiseOnly() {
        #expect(Self.soundEnd(of: Self.tone(amplitude: 0.0014, seconds: 3)) == 0)
    }

    @Test(
        "Finds the end of a voice over the noise of a quiet room and of a loud room",
        arguments: [Float(0.0014), 0.014])
    func voiceOverNoise(noise: Float) {
        let samples =
            Self.tone(amplitude: noise, seconds: 1) + Self.tone(amplitude: 0.3, seconds: 1)
            + Self.tone(amplitude: noise, seconds: 3)
        #expect(abs(Self.soundEnd(of: samples) - 2) <= SoundEnd.windowSeconds)
    }

    @Test("Finds a quiet voice after digital silence")
    func quietVoice() {
        let samples =
            [Float](repeating: 0, count: 48_000) + Self.tone(amplitude: 0.0045, seconds: 1)
            + [Float](repeating: 0, count: 96_000)
        #expect(abs(Self.soundEnd(of: samples) - 2) <= SoundEnd.windowSeconds)
    }

    @Test("Ends at the last sample when the sound continues to the end")
    func soundToTheEnd() {
        let samples =
            [Float](repeating: 0, count: 48_000) + Self.tone(amplitude: 0.3, seconds: 0.517)
        #expect(Self.soundEnd(of: samples) == Double(samples.count) / Self.rate)
    }

    @Test("Gives the same end when the samples come in parts")
    func parts() {
        let samples =
            Self.tone(amplitude: 0.0014, seconds: 1) + Self.tone(amplitude: 0.3, seconds: 0.73)
            + Self.tone(amplitude: 0.0014, seconds: 2)
        var finder = SoundEnd(sampleRate: Self.rate)
        var start = 0
        while start < samples.count {
            let end = min(start + 1_000, samples.count)
            finder.add(samples[start..<end])
            start = end
        }
        #expect(finder.seconds == Self.soundEnd(of: samples))
    }
}
