import Foundation
import Testing
import VoiceoverCore

@Suite("Time text")
struct TimeTextTests {
    @Test(
        "Formats a cue time as minutes, seconds, and tenths",
        arguments: [
            (0.0, "0:00.0"), (3.24, "0:03.2"), (59.96, "1:00.0"), (65, "1:05.0"),
            (725.5, "12:05.5"), (-2, "0:00.0"),
        ])
    func cueTime(seconds: Double, expected: String) {
        #expect(TimeText.cueTime(seconds) == expected)
    }

    @Test(
        "Describes a change of the voice timing",
        arguments: [(0, "As recorded"), (50, "0.05 s later"), (-1000, "1.00 s earlier")])
    func shift(milliseconds: Int, expected: String) {
        #expect(TimeText.shift(milliseconds: milliseconds) == expected)
    }

    @Test("Formats seconds and numbers")
    func seconds() {
        #expect(TimeText.seconds(2.94) == "2.9 s")
        #expect(TimeText.number(3.2) == "3.2")
        #expect(TimeText.number(2) == "2")
    }
}

@Suite("Loudness")
struct LoudnessTests {
    @Test("Gives the peak level in dBFS")
    func peak() {
        #expect(Loudness.peakDecibels([0, 1, -0.5]) == 0)
        #expect(abs(Loudness.peakDecibels([0.1, -0.5]) - -6.0206) < 0.001)
    }

    @Test("Gives the floor for silence, for no samples, and for very quiet samples")
    func floor() {
        #expect(Loudness.peakDecibels([0, 0]) == Loudness.floor)
        #expect(Loudness.peakDecibels([Float]()) == Loudness.floor)
        #expect(Loudness.peakDecibels([1e-9]) == Loudness.floor)
    }
}

@Suite("Take files")
struct TakeFilesTests {
    @Test(
        "Names the files of a take after the video, in the folder of the video",
        arguments: [
            ("demo.mp4", "mp4"), ("demo.MOV", "mov"), ("demo.m4v", "m4v"), ("demo.avi", "mp4"),
        ])
    func names(video: String, outputExtension: String) {
        let files = TakeFiles(
            video: URL(fileURLWithPath: "/movies/\(video)"), id: "20261210-142233")
        #expect(files.voice.path == "/movies/demo-voiceover-20261210-142233.wav")
        #expect(files.output.path == "/movies/demo-voiceover-20261210-142233.\(outputExtension)")
    }

    @Test("Makes the take ID from the date and the time")
    func id() throws {
        let utc = try #require(TimeZone(identifier: "UTC"))
        let date = Date(timeIntervalSince1970: 1_796_912_553)
        #expect(TakeFiles.id(for: date, timeZone: utc) == "20261210-142233")
    }
}
