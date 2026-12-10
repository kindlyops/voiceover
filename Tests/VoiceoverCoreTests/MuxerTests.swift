import AVFoundation
import Testing
import VoiceoverCore

// The mux tests call AVFoundation methods that block their thread. In series, they block only one
// thread of the concurrency pool, so the other tests and the time limit still run.
@Suite("Mux", .serialized, .timeLimit(.minutes(1)))
struct MuxerTests {
    @Test(
        "Puts the voice on the video at the time in the voice file, moved by the shift",
        arguments: [(0.0, 0.5), (0.25, 0.75), (-0.25, 0.25)])
    func placesVoice(shift: Double, expectedClick: Double) async throws {
        let folder = try TemporaryFolder()
        let files = try Fixtures.make(in: folder, videoSeconds: 2, voiceSeconds: 1.5)
        try await Muxer.mux(
            MuxRequest(
                video: files.video, voice: files.voice, output: files.output, voiceShift: shift))

        let output = AVURLAsset(url: files.output)
        #expect(try await output.loadTracks(withMediaType: .video).count == 1)
        #expect(try await output.loadTracks(withMediaType: .audio).count == 1)
        let length = try await output.load(.duration).seconds
        #expect(abs(length - 2) < 0.05)
        let click = try #require(try Fixtures.firstLoudTime(in: files.output))
        #expect(abs(click - expectedClick) < 0.01, "The click is at \(click) s.")
    }

    @Test("Cuts a voice that is longer than the video")
    func cutsLongVoice() async throws {
        let folder = try TemporaryFolder()
        let files = try Fixtures.make(in: folder, videoSeconds: 1, voiceSeconds: 3)
        try await Muxer.mux(
            MuxRequest(video: files.video, voice: files.voice, output: files.output, voiceShift: 0))
        let length = try await AVURLAsset(url: files.output).load(.duration).seconds
        #expect(abs(length - 1) < 0.05)
    }

    @Test("Replaces the output of an earlier save")
    func replacesOutput() async throws {
        let folder = try TemporaryFolder()
        let files = try Fixtures.make(in: folder, videoSeconds: 1, voiceSeconds: 1)
        try Data("old".utf8).write(to: files.output)
        try await Muxer.mux(
            MuxRequest(video: files.video, voice: files.voice, output: files.output, voiceShift: 0))
        let tracks = try await AVURLAsset(url: files.output).loadTracks(withMediaType: .video)
        #expect(tracks.count == 1)
        #expect(try folder.contents() == ["take.mp4", "video.mp4", "voice.wav"])
    }

    @Test("Reports a video file with no video track, and leaves no files")
    func rejectsAudioAsVideo() async throws {
        let folder = try TemporaryFolder()
        let files = try Fixtures.make(in: folder, videoSeconds: 1, voiceSeconds: 1)
        let request = MuxRequest(
            video: files.voice, voice: files.voice, output: files.output, voiceShift: 0)
        await #expect(throws: MuxError.noVideoTrack(file: "voice.wav")) {
            try await Muxer.mux(request)
        }
        #expect(try folder.contents() == ["video.mp4", "voice.wav"])
    }

    @Test("Reports a shift that moves all of the voice outside the video")
    func rejectsLargeShift() async throws {
        let folder = try TemporaryFolder()
        let files = try Fixtures.make(in: folder, videoSeconds: 1, voiceSeconds: 1)
        let request = MuxRequest(
            video: files.video, voice: files.voice, output: files.output, voiceShift: 1)
        await #expect(throws: MuxError.voiceOutsideVideo) {
            try await Muxer.mux(request)
        }
    }

    @Test("Reports an output file type that it cannot write")
    func rejectsOutputType() async throws {
        let folder = try TemporaryFolder()
        let files = try Fixtures.make(in: folder, videoSeconds: 1, voiceSeconds: 1)
        let output = folder.url.appendingPathComponent("take.avi")
        let request = MuxRequest(
            video: files.video, voice: files.voice, output: output, voiceShift: 0)
        await #expect(throws: MuxError.unsupportedOutput(file: "take.avi")) {
            try await Muxer.mux(request)
        }
    }
}

@Suite("Voice clip")
struct VoiceClipTests {
    @Test("Starts a later voice after video time 0")
    func later() {
        let clip = VoiceClip(shift: 0.5, voiceLength: 3, videoLength: 2)
        #expect(clip?.sourceStart == 0)
        #expect(clip?.outputStart == 0.5)
        #expect(clip?.length == 1.5)
    }

    @Test("Cuts the start of an earlier voice")
    func earlier() {
        let clip = VoiceClip(shift: -0.5, voiceLength: 1, videoLength: 2)
        #expect(clip?.sourceStart == 0.5)
        #expect(clip?.outputStart == 0)
        #expect(clip?.length == 0.5)
    }

    @Test("Is nil when no part of the voice is inside the video")
    func outside() {
        #expect(VoiceClip(shift: 2, voiceLength: 1, videoLength: 2) == nil)
        #expect(VoiceClip(shift: -1, voiceLength: 1, videoLength: 2) == nil)
    }
}
