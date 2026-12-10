import Testing
import VoiceoverCore

@Suite("Prompter")
struct PrompterTests {
    let script: CueScript

    init() throws {
        script = try CueScript.sample
    }

    @Test("Shows no line before the first cue, and the first line as next")
    func beforeFirstLine() {
        let frame = script.prompterFrame(at: 0.5, videoLength: 10)
        #expect(frame.current == nil)
        #expect(frame.next?.text == "One.")
        #expect(frame.secondsToNext == 0.5)
        #expect(frame.progress == 0.5)
    }

    @Test("Changes to a line exactly at its start time")
    func atCueTime() {
        let frame = script.prompterFrame(at: 4, videoLength: 10)
        #expect(frame.current?.text == "Two.")
        #expect(frame.next?.text == "Three.")
        #expect(frame.secondsToNext == 3)
        #expect(frame.progress == 0)
    }

    @Test("Shows the part of the line's time that is used")
    func progressInsideLine() {
        let frame = script.prompterFrame(at: 2.5, videoLength: 10)
        #expect(frame.current?.text == "One.")
        #expect(frame.progress == 0.5)
    }

    @Test("Keeps the last line until the end of the video, with no next line")
    func lastLine() {
        let frame = script.prompterFrame(at: 8.5, videoLength: 10)
        #expect(frame.current?.text == "Three.")
        #expect(frame.next == nil)
        #expect(frame.secondsToNext == nil)
        #expect(frame.progress == 0.5)
        #expect(script.prompterFrame(at: 12, videoLength: 10).progress == 1)
    }

    @Test("Gives full progress when a line starts at or after the end of the video")
    func lineAfterVideoEnd() {
        #expect(script.prompterFrame(at: 7.5, videoLength: 6).progress == 1)
    }

    @Test(
        "Finds the line for a time",
        arguments: [(0.0, nil), (1.0, 0), (3.99, 0), (4.0, 1), (99, 2)])
    func cueIndex(time: Double, expected: Int?) {
        #expect(script.cueIndex(at: time) == expected)
    }

    @Test("Finds no line for a time that is not a number")
    func cueIndexNaN() {
        #expect(script.cueIndex(at: .nan) == nil)
    }

    @Test("Gives the time from each line to the next, and to the end for the last line")
    func slotLengths() {
        #expect(script.slotLength(ofCueAt: 0, videoLength: 10) == 3)
        #expect(script.slotLength(ofCueAt: 2, videoLength: 10) == 3)
        #expect(script.slotLength(ofCueAt: 2, videoLength: 5) == 0)
    }
}

extension CueScript {
    /// Lines at 1, 4, and 7 seconds.
    static var sample: CueScript {
        get throws {
            try CueScript.parse("1\tOne.\n4\tTwo.\n7\tThree.")
        }
    }
}
