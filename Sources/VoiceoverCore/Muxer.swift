import AVFoundation

/// The part of the voice that goes into the output, and where it goes. All values are seconds.
public struct VoiceClip: Equatable, Sendable {
    /// The time in the voice file where the clip starts.
    public let sourceStart: Double
    /// The time in the output where the clip starts.
    public let outputStart: Double
    /// The length of the clip.
    public let length: Double

    /// Fits the voice into the video, moved later by `shift` seconds (earlier when negative). It
    /// is nil when no part of the voice is inside the video.
    public init?(shift: Double, voiceLength: Double, videoLength: Double) {
        sourceStart = max(0, -shift)
        outputStart = max(0, shift)
        length = min(voiceLength - sourceStart, videoLength - outputStart)
        guard length > 0 else {
            return nil
        }
    }
}

/// The files for one mux.
public struct MuxRequest: Equatable, Sendable {
    public let video: URL
    public let voice: URL
    public let output: URL
    /// Moves the voice later, in seconds. A negative value moves it earlier.
    public let voiceShift: Double

    public init(video: URL, voice: URL, output: URL, voiceShift: Double) {
        self.video = video
        self.voice = voice
        self.output = output
        self.voiceShift = voiceShift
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
public enum Muxer {
    /// Writes the output file. When the output file exists, the new file replaces it only after
    /// the write is complete.
    public static func mux(_ request: MuxRequest) async throws {
        let fileType = try fileType(for: request.output)
        let video = try await VideoInput(url: request.video)
        let voice = try await VoiceInput(url: request.voice)
        guard
            let clip = VoiceClip(
                shift: request.voiceShift,
                voiceLength: voice.length.seconds,
                videoLength: video.length.seconds
            )
        else {
            throw MuxError.voiceOutsideVideo
        }
        let folder = request.output.deletingLastPathComponent()
        let temporary = folder.appendingPathComponent(
            ".voiceover-\(UUID().uuidString).\(request.output.pathExtension)")
        do {
            try await write(video: video, voice: voice, clip: clip, to: temporary, as: fileType)
            try moveIntoPlace(temporary, at: request.output)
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

    private static func write(
        video: VideoInput, voice: VoiceInput, clip: VoiceClip, to url: URL, as fileType: AVFileType
    ) async throws {
        let composition = AVMutableComposition()
        let voiceTrack = try voice.insert(clip, into: composition)
        let writer = try AVAssetWriter(outputURL: url, fileType: fileType)
        let videoIn = AVAssetWriterInput(
            mediaType: .video, outputSettings: nil, sourceFormatHint: video.formatHint)
        videoIn.transform = video.transform
        videoIn.expectsMediaDataInRealTime = false
        let voiceIn = AVAssetWriterInput(mediaType: .audio, outputSettings: voice.aacSettings)
        voiceIn.expectsMediaDataInRealTime = false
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
        let videoPump = SamplePump(from: videoOut, to: videoIn, label: "video")
        let voicePump = SamplePump(from: voiceOut, to: voiceIn, label: "voice")
        async let videoDone: Void = videoPump.run()
        async let voiceDone: Void = voicePump.run()
        _ = await (videoDone, voiceDone)

        if videoReader.status == .failed {
            throw failure("read the video", videoReader.error)
        }
        if voiceReader.status == .failed {
            throw failure("read the voice", voiceReader.error)
        }
        writer.endSession(atSourceTime: video.length)
        await writer.finishWriting()
        guard writer.status == .completed else {
            throw failure("write \(url.lastPathComponent)", writer.error)
        }
    }

    private static func moveIntoPlace(_ temporary: URL, at output: URL) throws {
        let files = FileManager.default
        if files.fileExists(atPath: output.path) {
            _ = try files.replaceItemAt(output, withItemAt: temporary)
        } else {
            try files.moveItem(at: temporary, to: output)
        }
    }

    private static func failure(_ step: String, _ error: (any Error)?) -> MuxError {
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
        let timescale = CMTimeScale(sampleRate.rounded())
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
/// AVFoundation calls the request block on `queue` only, so the output, the input, and
/// `finished` are used from one thread at a time. That rule makes the class `@unchecked Sendable`.
private final class SamplePump: @unchecked Sendable {
    private let output: AVAssetReaderOutput
    private let input: AVAssetWriterInput
    private let queue: DispatchQueue
    private var finished = false

    init(from output: AVAssetReaderOutput, to input: AVAssetWriterInput, label: String) {
        self.output = output
        self.input = input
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
            guard let buffer = output.copyNextSampleBuffer(), input.append(buffer) else {
                finished = true
                input.markAsFinished()
                continuation.resume()
                return
            }
        }
    }
}
