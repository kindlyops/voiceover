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
        let length = try await Muxer.mux(request(files, shift: shift, voiceLength: 1.5))

        let output = AVURLAsset(url: files.output)
        #expect(try await output.loadTracks(withMediaType: .video).count == 1)
        #expect(try await output.loadTracks(withMediaType: .audio).count == 1)
        #expect(abs(length - 2) < 0.001)
        #expect(abs(try await output.load(.duration).seconds - 2) < 0.05)
        let click = try #require(try Fixtures.firstLoudTime(in: files.output))
        #expect(abs(click - expectedClick) < 0.01, "The click is at \(click) s.")
    }

    @Test("Ends at the end of the video when the voice after it is silent")
    func cutsSilence() async throws {
        let folder = try TemporaryFolder()
        let files = try Fixtures.make(in: folder, videoSeconds: 1, voiceSeconds: 3)
        let length = try await Muxer.mux(request(files, voiceLength: 3))
        #expect(abs(length - 1) < 0.001)
        #expect(abs(try await AVURLAsset(url: files.output).load(.duration).seconds - 1) < 0.05)
    }

    @Test("Keeps a sound after the end of the video, and holds the last frame until the end")
    func keepsSoundAfterVideo() async throws {
        let folder = try TemporaryFolder()
        let files = try Fixtures.make(
            in: folder, videoSeconds: 1, voiceSeconds: 3, clickTime: 1.5)
        let length = try await Muxer.mux(request(files, voiceLength: 3))

        // The click ends in the sound window from 1.50 s to 1.55 s.
        let expected = 1.55 + VoiceClip.afterSoundSeconds
        #expect(abs(length - expected) < 0.001, "The output is \(length) s long.")
        let output = AVURLAsset(url: files.output)
        #expect(abs(try await output.load(.duration).seconds - expected) < 0.01)
        let video = try #require(try await output.loadTracks(withMediaType: .video).first)
        let videoEnd = try await video.load(.timeRange).end.seconds
        #expect(abs(videoEnd - expected) < 0.01, "The video track ends at \(videoEnd) s.")
        let click = try #require(try Fixtures.firstLoudTime(in: files.output))
        #expect(abs(click - 1.5) < 0.01, "The click is at \(click) s.")
    }

    @Test("Leaves out the voice after the voice length")
    func usesVoiceLength() async throws {
        let folder = try TemporaryFolder()
        let files = try Fixtures.make(
            in: folder, videoSeconds: 1, voiceSeconds: 3, clickTime: 1.5)
        let length = try await Muxer.mux(request(files, voiceLength: 1.2))
        #expect(abs(length - 1) < 0.001)
        #expect(try Fixtures.firstLoudTime(in: files.output) == nil)
    }

    @Test("Replaces the output of an earlier save")
    func replacesOutput() async throws {
        let folder = try TemporaryFolder()
        let files = try Fixtures.make(in: folder, videoSeconds: 1, voiceSeconds: 1)
        try Data("old".utf8).write(to: files.output)
        _ = try await Muxer.mux(request(files, voiceLength: 1))
        let tracks = try await AVURLAsset(url: files.output).loadTracks(withMediaType: .video)
        #expect(tracks.count == 1)
        #expect(try folder.contents() == ["take.mp4", "video.mp4", "voice.wav"])
    }

    @Test("Reports a video file with no video track, and leaves no files")
    func rejectsAudioAsVideo() async throws {
        let folder = try TemporaryFolder()
        let files = try Fixtures.make(in: folder, videoSeconds: 1, voiceSeconds: 1)
        let request = MuxRequest(
            video: files.voice, voice: files.voice, output: files.output, voiceShift: 0,
            voiceLength: 1)
        await #expect(throws: MuxError.noVideoTrack(file: "voice.wav")) {
            try await Muxer.mux(request)
        }
        #expect(try folder.contents() == ["video.mp4", "voice.wav"])
    }

    @Test("Reports a shift that moves all of the voice outside the video")
    func rejectsLargeShift() async throws {
        let folder = try TemporaryFolder()
        let files = try Fixtures.make(in: folder, videoSeconds: 1, voiceSeconds: 1)
        await #expect(throws: MuxError.voiceOutsideVideo) {
            try await Muxer.mux(request(files, shift: 1, voiceLength: 1))
        }
    }

    @Test("Reports an output file type that it cannot write")
    func rejectsOutputType() async throws {
        let folder = try TemporaryFolder()
        let files = try Fixtures.make(in: folder, videoSeconds: 1, voiceSeconds: 1)
        let output = folder.url.appendingPathComponent("take.avi")
        let request = MuxRequest(
            video: files.video, voice: files.voice, output: output, voiceShift: 0, voiceLength: 1)
        await #expect(throws: MuxError.unsupportedOutput(file: "take.avi")) {
            try await Muxer.mux(request)
        }
    }

    private func request(
        _ files: FixtureFiles, shift: Double = 0, voiceLength: Double
    ) -> MuxRequest {
        MuxRequest(
            video: files.video, voice: files.voice, output: files.output, voiceShift: shift,
            voiceLength: voiceLength)
    }
}

@Suite("Voice clip")
struct VoiceClipTests {
    @Test("Starts a later voice after video time 0")
    func later() {
        let clip = VoiceClip(shift: 0.5, voiceLength: 3, soundEnd: 1, videoLength: 2)
        #expect(clip?.sourceStart == 0)
        #expect(clip?.outputStart == 0.5)
        #expect(clip?.length == 1.5)
    }

    @Test("Cuts the start of an earlier voice")
    func earlier() {
        let clip = VoiceClip(shift: -0.5, voiceLength: 1, soundEnd: 1, videoLength: 2)
        #expect(clip?.sourceStart == 0.5)
        #expect(clip?.outputStart == 0)
        #expect(clip?.length == 0.5)
    }

    @Test("Ends at the end of the video when the sound ends before it")
    func endsWithVideo() {
        let clip = VoiceClip(shift: 0, voiceLength: 20, soundEnd: 9.8, videoLength: 10)
        #expect(clip?.length == 10)
        #expect(clip?.outputEnd == 10)
    }

    @Test("Continues after the video until shortly after the end of the sound")
    func continuesAfterVideo() {
        let clip = VoiceClip(shift: 0, voiceLength: 20, soundEnd: 13, videoLength: 10)
        #expect(clip?.outputEnd == 13 + VoiceClip.afterSoundSeconds)
    }

    @Test("Moves the end of a voice after the video with the shift")
    func shiftsEndAfterVideo() {
        let clip = VoiceClip(shift: 0.5, voiceLength: 20, soundEnd: 10, videoLength: 10)
        #expect(clip?.outputEnd == 10.5 + VoiceClip.afterSoundSeconds)
    }

    @Test("Ends at the end of the voice when the sound continues to the end")
    func endsWithVoice() {
        let clip = VoiceClip(shift: 0, voiceLength: 12, soundEnd: 12, videoLength: 10)
        #expect(clip?.outputEnd == 12)
    }

    @Test("Is nil when no part of the voice is inside the video")
    func outside() {
        #expect(VoiceClip(shift: 2, voiceLength: 1, soundEnd: 1, videoLength: 2) == nil)
        #expect(VoiceClip(shift: -1, voiceLength: 1, soundEnd: 1, videoLength: 2) == nil)
    }
}
