import Testing
import VoiceoverCore

@Suite("WebVTT export")
struct WebVTTTests {
    @Test("Shows each line until the next line, and the last line until the end of the video")
    func exportsCues() throws {
        let script = try CueScript.parse("0.3 Here are my sessions.\n3.25 I open one.")
        #expect(
            script.webVTT(videoLength: 6)
                == """
                WEBVTT

                1
                00:00:00.300 --> 00:00:03.250
                Here are my sessions.

                2
                00:00:03.250 --> 00:00:06.000
                I open one.

                """)
    }

    @Test("Leaves out lines that start at or after the end of the video")
    func dropsLinesAfterEnd() throws {
        let script = try CueScript.parse("1 One.\n5 Two.\n7 Three.")
        let subtitles = script.webVTT(videoLength: 5)
        #expect(subtitles.contains("00:00:01.000 --> 00:00:05.000\nOne."))
        #expect(!subtitles.contains("Two."))
        #expect(!subtitles.contains("Three."))
    }

    @Test("Escapes the characters that WebVTT reserves, and removes blank lines in the text")
    func escapesText() throws {
        let script = try CueScript.parse("1,\"Q&A: a <b> --> c\n\nnext\"", format: .csv)
        #expect(script.webVTT(videoLength: 2).hasSuffix("\nQ&amp;A: a &lt;b&gt; --&gt; c\nnext\n"))
    }

    @Test("Writes hours, and rounds to milliseconds")
    func formatsLongTimes() throws {
        let script = try CueScript.parse("1:01:05.2504 Late line.")
        #expect(
            script.webVTT(videoLength: 3700).contains("01:01:05.250 --> 01:01:40.000\nLate line."))
    }
}
