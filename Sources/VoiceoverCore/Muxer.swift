import AVFoundation

/// The part of the voice that goes into the output, and where it goes. All values are seconds.
public struct VoiceClip: Equatable, Sendable {
    /// When the sound continues after the end of the video, the clip keeps this much of the voice
    /// after the end of the sound.
    public static let afterSoundSeconds = 0.5

    /// The time in the voice file where the clip starts.
    public let sourceStart: Double
    /// The time in the output where the clip starts.
    public let outputStart: Double
    /// The length of the clip.
    public let length: Double

    /// Fits the voice into the output, moved later by `shift` seconds (earlier when negative).
    ///
    /// The clip ends at the end of the video. When the sound of the voice continues after the end
    /// of the video, the clip ends `afterSoundSeconds` after the end of the sound. The clip is nil
    /// when no part of the voice is inside the video.
    ///
    /// - Parameters:
    ///   - shift: Moves the voice later, in seconds. A negative value moves it earlier.
    ///   - voiceLength: The seconds of the voice file to use, from its start.
    ///   - soundEnd: The time in the voice file where the last sound ends.
    ///   - videoLength: The length of the video.
    public init?(shift: Double, voiceLength: Double, soundEnd: Double, videoLength: Double) {
        sourceStart = max(0, -shift)
        outputStart = max(0, shift)
        let videoEnd = videoLength - shift
        let end = soundEnd > videoEnd ? soundEnd + Self.afterSoundSeconds : videoEnd
        length = min(voiceLength, end) - sourceStart
        guard length > 0, outputStart < videoLength else {
            return nil
        }
    }

    /// The time in the output where the clip ends.
    public var outputEnd: Double {
        outputStart + length
    }
}

/// The files for one mux.
public struct MuxRequest: Equatable, Sendable {
    public let video: URL
    public let voice: URL
    public let output: URL
    /// Moves the voice later, in seconds. A negative value moves it earlier.
    public let voiceShift: Double
    /// The seconds of the voice file to use, from its start. The mux leaves out the rest.
    public let voiceLength: Double

    public init(video: URL, voice: URL, output: URL, voiceShift: Double, voiceLength: Double) {
        self.video = video
        self.voice = voice
        self.output = output
        self.voiceShift = voiceShift
        self.voiceLength = voiceLength
    }
}

/// A problem that stops a mux.
public enum MuxError: Error, Equatable, Sendable {
    case noVideoTrack(file: String)
    case noVoiceTrack(file: String)
    case voiceOutsideVideo
    case unsupportedOutput(file: String)
    case failed(step: String, reason: String)
}

extension MuxError: LocalizedError {
    public var errorDescription: String? {
        switch self {
        case .noVideoTrack(let file):
            "\(file) has no video track."
        case .noVoiceTrack(let file):
            "The voice file \(file) has no audio track."
        case .voiceOutsideVideo:
            "The voice timing moves all of the voice outside the video. Use a smaller change."
        case .unsupportedOutput(let file):
            "Voiceover cannot write \(file). Use a .mp4, .mov, or .m4v file name."
        case .failed(let step, let reason):
            "Voiceover could not \(step). \(reason)"
        }
    }
}

/// Puts a voice on a video. The video samples are copied without a new encode. The voice is
/// encoded as AAC. The output does not keep the audio of the video.
///
/// When the sound of the voice continues after the end of the video, the output is longer than
/// the video. The last frame of the video stays on the screen until the voice ends.
public enum Muxer {
    /// Writes the output file, and gives its length in seconds. When the output file exists, the
    /// new file replaces it only after the write is complete.
    public static func mux(_ request: MuxRequest) async throws -> Double {
        let fileType = try fileType(for: request.output)
        let video = try await VideoInput(url: request.video)
        let voice = try await VoiceInput(url: request.voice)
        let voiceLength = min(voice.length.seconds, request.voiceLength)
        let soundEnd = try voice.soundEnd(within: voiceLength)
        guard
            let clip = VoiceClip(
                shift: request.voiceShift,
                voiceLength: voiceLength,
                soundEnd: soundEnd,
                videoLength: video.length.seconds
            )
        else {
            throw MuxError.voiceOutsideVideo
        }
        let folder = request.output.deletingLastPathComponent()
        let temporary = folder.appendingPathComponent(
            ".voiceover-\(UUID().uuidString).\(request.output.pathExtension)")
        do {
            let end = try await write(
                video: video, voice: voice, clip: clip, to: temporary, as: fileType)
            try moveIntoPlace(temporary, at: request.output)
            return end.seconds
        } catch {
            // The write error is the one to report. A failed delete of the temporary file is
            // less important, so it is not reported.
            try? FileManager.default.removeItem(at: temporary)
            throw error
        }
    }

    /// The file type for an output file name.
    public static func fileType(for output: URL) throws(MuxError) -> AVFileType {
        switch output.pathExtension.lowercased() {
        case "mp4": .mp4
        case "mov": .mov
        case "m4v": .m4v
        default: throw .unsupportedOutput(file: output.lastPathComponent)
        }
    }

    /// Writes the output, and gives the time where it ends.
    private static func write(
        video: VideoInput, voice: VoiceInput, clip: VoiceClip, to url: URL, as fileType: AVFileType
    ) async throws -> CMTime {
        let end = max(
            video.length, CMTime(seconds: clip.outputEnd, preferredTimescale: voice.timescale))
        let composition = AVMutableComposition()
        let voiceTrack = try voice.insert(clip, into: composition)
        let writer = try AVAssetWriter(outputURL: url, fileType: fileType)
        let videoIn = AVAssetWriterInput(
            mediaType: .video, outputSettings: nil, sourceFormatHint: video.formatHint)
        videoIn.transform = video.transform
        let voiceIn = AVAssetWriterInput(mediaType: .audio, outputSettings: voice.aacSettings)
        guard writer.canAdd(videoIn), writer.canAdd(voiceIn) else {
            throw MuxError.unsupportedOutput(file: url.lastPathComponent)
        }
        writer.add(videoIn)
        writer.add(voiceIn)

        let videoReader = try AVAssetReader(asset: video.asset)
        let videoOut = AVAssetReaderTrackOutput(track: video.track, outputSettings: nil)
        videoOut.alwaysCopiesSampleData = false
        videoReader.add(videoOut)
        let voiceReader = try AVAssetReader(asset: composition)
        let voiceOut = AVAssetReaderTrackOutput(track: voiceTrack, outputSettings: pcmSettings)
        voiceReader.add(voiceOut)

        guard videoReader.startReading() else {
            throw failure("read the video", videoReader.error)
        }
        guard voiceReader.startReading() else {
            throw failure("read the voice", voiceReader.error)
        }
        guard writer.startWriting() else {
            throw failure("start \(url.lastPathComponent)", writer.error)
        }
        writer.startSession(atSourceTime: .zero)
        let videoPump = SamplePump(
            from: videoOut, to: videoIn, label: "video", lengthensLastBy: end - video.length)
        let voicePump = SamplePump(from: voiceOut, to: voiceIn, label: "voice")
        async let videoDone: Void = videoPump.run()
        async let voiceDone: Void = voicePump.run()
        _ = await (videoDone, voiceDone)

        if videoReader.status == .failed {
            throw failure("read the video", videoReader.error)
        }
        if let problem = videoPump.problem {
            throw MuxError.failed(step: "hold the last frame of the video", reason: problem)
        }
        if voiceReader.status == .failed {
            throw failure("read the voice", voiceReader.error)
        }
        writer.endSession(atSourceTime: end)
        await writer.finishWriting()
        guard writer.status == .completed else {
            throw failure("write \(url.lastPathComponent)", writer.error)
        }
        return end
    }

    private static func moveIntoPlace(_ temporary: URL, at output: URL) throws {
        let files = FileManager.default
        if files.fileExists(atPath: output.path) {
            _ = try files.replaceItemAt(output, withItemAt: temporary)
        } else {
            try files.moveItem(at: temporary, to: output)
        }
    }

    fileprivate static func failure(_ step: String, _ error: (any Error)?) -> MuxError {
        .failed(step: step, reason: error?.localizedDescription ?? "AVFoundation gave no reason.")
    }

    private static var pcmSettings: [String: Any] {
        [
            AVFormatIDKey: kAudioFormatLinearPCM,
            AVLinearPCMBitDepthKey: 32,
            AVLinearPCMIsFloatKey: true,
            AVLinearPCMIsBigEndianKey: false,
            AVLinearPCMIsNonInterleaved: false,
        ]
    }
}

/// The video track of the source video.
private struct VideoInput {
    let asset: AVURLAsset
    let track: AVAssetTrack
    let length: CMTime
    let formatHint: CMFormatDescription?
    let transform: CGAffineTransform

    init(url: URL) async throws {
        asset = AVURLAsset(url: url)
        guard let track = try await asset.loadTracks(withMediaType: .video).first else {
            throw MuxError.noVideoTrack(file: url.lastPathComponent)
        }
        self.track = track
        length = try await asset.load(.duration)
        let (descriptions, transform) = try await track.load(
            .formatDescriptions, .preferredTransform)
        formatHint = descriptions.first
        self.transform = transform
    }
}

/// The audio track of the voice file.
private struct VoiceInput {
    let asset: AVURLAsset
    let track: AVAssetTrack
    let length: CMTime
    let sampleRate: Double
    let channels: Int

    init(url: URL) async throws {
        asset = AVURLAsset(url: url)
        guard let track = try await asset.loadTracks(withMediaType: .audio).first else {
            throw MuxError.noVoiceTrack(file: url.lastPathComponent)
        }
        self.track = track
        length = try await asset.load(.duration)
        let descriptions = try await track.load(.formatDescriptions)
        guard
            let description = descriptions.first,
            let format = CMAudioFormatDescriptionGetStreamBasicDescription(description)?.pointee
        else {
            throw MuxError.noVoiceTrack(file: url.lastPathComponent)
        }
        sampleRate = format.mSampleRate
        channels = Int(format.mChannelsPerFrame)
    }

    var aacSettings: [String: Any] {
        [
            AVFormatIDKey: kAudioFormatMPEG4AAC,
            AVSampleRateKey: sampleRate,
            AVNumberOfChannelsKey: channels,
            AVEncoderBitRateKey: 160_000,
        ]
    }

    /// A time scale with one step for each sample.
    var timescale: CMTimeScale {
        CMTimeScale(sampleRate.rounded())
    }

    /// The end of the last sound in the first `length` seconds of the voice, in its first
    /// channel.
    func soundEnd(within length: Double) throws -> Double {
        let file: AVAudioFile
        do {
            file = try AVAudioFile(forReading: asset.url)
        } catch {
            throw Muxer.failure("read the voice", error)
        }
        let format = file.processingFormat
        guard
            let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 48_000),
            let samples = buffer.floatChannelData?[0]
        else {
            throw Muxer.failure("read the voice", nil)
        }
        let limit = min(file.length, AVAudioFramePosition(length * format.sampleRate))
        var finder = SoundEnd(sampleRate: format.sampleRate)
        while file.framePosition < limit {
            let count = min(AVAudioFramePosition(buffer.frameCapacity), limit - file.framePosition)
            do {
                try file.read(into: buffer, frameCount: AVAudioFrameCount(count))
            } catch {
                throw Muxer.failure("read the voice", error)
            }
            guard buffer.frameLength > 0 else {
                break
            }
            finder.add(UnsafeBufferPointer(start: samples, count: Int(buffer.frameLength)))
        }
        return finder.seconds
    }

    /// Adds the clip to a new audio track of the composition.
    func insert(
        _ clip: VoiceClip, into composition: AVMutableComposition
    ) throws -> AVMutableCompositionTrack {
        guard
            let compositionTrack = composition.addMutableTrack(
                withMediaType: .audio, preferredTrackID: kCMPersistentTrackID_Invalid)
        else {
            throw MuxError.failed(
                step: "add the voice track", reason: "AVFoundation gave no reason.")
        }
        let range = CMTimeRange(
            start: CMTime(seconds: clip.sourceStart, preferredTimescale: timescale),
            duration: CMTime(seconds: clip.length, preferredTimescale: timescale))
        try compositionTrack.insertTimeRange(
            range, of: track, at: CMTime(seconds: clip.outputStart, preferredTimescale: timescale))
        return compositionTrack
    }
}

/// Copies the samples of a reader output to a writer input.
///
/// AVFoundation calls the request block on `queue` only, so the output, the input, and the
/// state of the pump are used from one thread at a time. That rule makes the class
/// `@unchecked Sendable`. Read `problem` only after `run()` returns.
private final class SamplePump: @unchecked Sendable {
    private let output: AVAssetReaderOutput
    private let input: AVAssetWriterInput
    private let queue: DispatchQueue
    /// The last frame lasts this much longer, so that the video shows it until the end of the
    /// output.
    private let lengthensLastBy: CMTime
    /// The newest sample with a frame, and the empty marker samples after it. The pump keeps them
    /// until it knows if the frame is the last one.
    private var held: [CMSampleBuffer] = []
    /// The samples that can go to the writer, in order.
    private var ready: [CMSampleBuffer] = []
    private var finished = false
    /// Why the pump cannot make the last sample longer.
    private(set) var problem: String?

    init(
        from output: AVAssetReaderOutput, to input: AVAssetWriterInput, label: String,
        lengthensLastBy: CMTime = .zero
    ) {
        self.output = output
        self.input = input
        self.lengthensLastBy = lengthensLastBy
        queue = DispatchQueue(label: "voiceover.mux.\(label)")
    }

    /// Returns when all samples are copied, or when the writer stops taking samples.
    func run() async {
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            input.requestMediaDataWhenReady(on: queue) {
                self.copyAvailable(then: continuation)
            }
        }
    }

    private func copyAvailable(then continuation: CheckedContinuation<Void, Never>) {
        guard !finished else {
            return
        }
        while input.isReadyForMoreMediaData {
            guard let buffer = nextBuffer(), input.append(buffer) else {
                finished = true
                input.markAsFinished()
                continuation.resume()
                return
            }
        }
    }

    /// The next sample, or nil after the last sample or after a problem.
    private func nextBuffer() -> CMSampleBuffer? {
        guard lengthensLastBy > .zero else {
            return output.copyNextSampleBuffer()
        }
        while ready.isEmpty {
            guard let buffer = output.copyNextSampleBuffer() else {
                guard !held.isEmpty, let last = lengthenedHeld() else {
                    return nil
                }
                ready = last
                held = []
                break
            }
            if buffer.numSamples > 0 {
                ready = held
                held = [buffer]
            } else if held.isEmpty {
                ready = [buffer]
            } else {
                held.append(buffer)
            }
        }
        return ready.removeFirst()
    }

    /// The held samples, with changed times: the last frame lasts `lengthensLastBy` longer, and
    /// the markers after it move that much later. A marker such as the start of the empty media
    /// at the end of the track must move, or the track ends at the old time. It is nil after a
    /// problem.
    private func lengthenedHeld() -> [CMSampleBuffer]? {
        do {
            var samples: [CMSampleBuffer] = []
            for (index, buffer) in held.enumerated() {
                samples.append(try retimed(buffer, isLastFrame: index == 0))
            }
            return samples
        } catch {
            problem = error.localizedDescription
            return nil
        }
    }

    private func retimed(_ buffer: CMSampleBuffer, isLastFrame: Bool) throws -> CMSampleBuffer {
        var entries: CMItemCount = 0
        CMSampleBufferGetSampleTimingInfoArray(
            buffer, entryCount: 0, arrayToFill: nil, entriesNeededOut: &entries)
        guard entries > 0 else {
            return buffer
        }
        var timing = try buffer.sampleTimingInfos()
        if isLastFrame {
            guard buffer.numSamples == 1, timing.count == 1, timing[0].duration.isNumeric else {
                throw PumpError.lastFrameHasNoLength
            }
            timing[0].duration = timing[0].duration + lengthensLastBy
        } else {
            for index in timing.indices {
                let entry = timing[index]
                timing[index].presentationTimeStamp = entry.presentationTimeStamp + lengthensLastBy
                if entry.decodeTimeStamp.isNumeric {
                    timing[index].decodeTimeStamp = entry.decodeTimeStamp + lengthensLastBy
                }
            }
        }
        return try CMSampleBuffer(copying: buffer, withNewTiming: timing)
    }
}

private enum PumpError: Error, LocalizedError {
    case lastFrameHasNoLength

    var errorDescription: String? {
        "The last sample of the video does not have one frame with a length."
    }
}
