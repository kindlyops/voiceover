import Testing
import VoiceoverCore

@Suite("Voice timeline")
struct VoiceTimelineTests {
    /// 1000 frames per second, so that one frame is one millisecond. Video time 0 is at host
    /// time 100 s.
    func timeline() -> VoiceTimeline {
        VoiceTimeline(zero: 100, sampleRate: 1000, toleranceSeconds: 0.005)
    }

    @Test("Drops a buffer that ends before video time 0")
    func dropsEarlyBuffer() {
        var timeline = timeline()
        #expect(timeline.place(bufferStart: 99.0, frameCount: 500) == .init(silence: 0, skip: 500))
        #expect(timeline.framesWritten == 0)
    }

    @Test("Drops the part of a buffer that is before video time 0")
    func trimsStraddlingBuffer() {
        var timeline = timeline()
        #expect(timeline.place(bufferStart: 99.9, frameCount: 500) == .init(silence: 0, skip: 100))
        #expect(timeline.framesWritten == 400)
    }

    @Test("Adds silence when the first buffer starts after video time 0")
    func padsLateStart() {
        var timeline = timeline()
        #expect(timeline.place(bufferStart: 100.002, frameCount: 10) == .init(silence: 2, skip: 0))
        #expect(timeline.framesWritten == 12)
    }

    @Test("Writes the next buffers one after the other, with jitter in the time stamps")
    func ignoresJitter() {
        var timeline = timeline()
        _ = timeline.place(bufferStart: 99.9, frameCount: 500)
        #expect(timeline.place(bufferStart: 100.403, frameCount: 100) == .init(silence: 0, skip: 0))
        #expect(timeline.place(bufferStart: 100.497, frameCount: 100) == .init(silence: 0, skip: 0))
        #expect(timeline.framesWritten == 600)
    }

    @Test("Fills a dropout with silence")
    func fillsDropout() {
        var timeline = timeline()
        _ = timeline.place(bufferStart: 100, frameCount: 100)
        #expect(timeline.place(bufferStart: 100.2, frameCount: 100) == .init(silence: 100, skip: 0))
        #expect(timeline.framesWritten == 300)
    }

    @Test("Drops frames that overlap frames already written")
    func dropsOverlap() {
        var timeline = timeline()
        _ = timeline.place(bufferStart: 100, frameCount: 100)
        #expect(timeline.place(bufferStart: 100.05, frameCount: 100) == .init(silence: 0, skip: 50))
        #expect(timeline.place(bufferStart: 100.06, frameCount: 50) == .init(silence: 0, skip: 50))
        #expect(timeline.framesWritten == 150)
    }
}
