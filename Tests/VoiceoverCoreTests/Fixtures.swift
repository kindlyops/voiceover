import AVFoundation
import Foundation
import Testing

/// A new empty folder in the temporary directory. It is deleted when the test ends.
final class TemporaryFolder {
    let url: URL

    init() throws {
        url = FileManager.default.temporaryDirectory
            .appendingPathComponent("voiceover-tests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
    }

    deinit {
        // A folder that stays in the temporary directory does no harm, so a failed clean up
        // does not fail the test.
        try? FileManager.default.removeItem(at: url)
    }

    /// The names of the files in the folder, also hidden files, in order.
    func contents() throws -> [String] {
        try FileManager.default.contentsOfDirectory(atPath: url.path).sorted()
    }
}

/// The input files for a mux test, and the output file name.
struct FixtureFiles {
    let video: URL
    let voice: URL
    let output: URL
}

enum FixtureError: Error {
    case cannotMakeVideo(String)
    case cannotMakeVoice
}

enum Fixtures {
    static let sampleRate = 48_000.0
    static let clickTime = 0.5

    /// A gray H.264 video, and a silent WAV voice with a 10 ms click at `clickTime`.
    static func make(
        in folder: TemporaryFolder, videoSeconds: Double, voiceSeconds: Double
    ) async throws -> FixtureFiles {
        let files = FixtureFiles(
            video: folder.url.appendingPathComponent("video.mp4"),
            voice: folder.url.appendingPathComponent("voice.wav"),
            output: folder.url.appendingPathComponent("take.mp4"))
        try await makeVideo(at: files.video, seconds: videoSeconds)
        try makeVoice(at: files.voice, seconds: voiceSeconds)
        return files
    }

    /// The time of the first sample louder than `threshold` in the audio track of a file.
    static func firstLoudTime(in url: URL, threshold: Float = 0.3) async throws -> Double? {
        let asset = AVURLAsset(url: url)
        let track = try #require(try await asset.loadTracks(withMediaType: .audio).first)
        let reader = try AVAssetReader(asset: asset)
        let output = AVAssetReaderTrackOutput(
            track: track,
            outputSettings: [
                AVFormatIDKey: kAudioFormatLinearPCM, AVLinearPCMBitDepthKey: 32,
                AVLinearPCMIsFloatKey: true, AVLinearPCMIsBigEndianKey: false,
                AVLinearPCMIsNonInterleaved: false, AVNumberOfChannelsKey: 1,
            ])
        reader.add(output)
        #expect(reader.startReading())
        while let buffer = output.copyNextSampleBuffer() {
            let samples = try floats(in: buffer)
            let rate = buffer.formatDescription?.audioStreamBasicDescription?.mSampleRate ?? 1
            if let index = samples.firstIndex(where: { abs($0) > threshold }) {
                return buffer.presentationTimeStamp.seconds + Double(index) / rate
            }
        }
        return nil
    }

    private static func floats(in buffer: CMSampleBuffer) throws -> [Float] {
        let block = try #require(buffer.dataBuffer)
        let count = block.dataLength / MemoryLayout<Float>.size
        var samples = [Float](repeating: 0, count: count)
        let status = samples.withUnsafeMutableBytes { bytes in
            guard let base = bytes.baseAddress else {
                return kCMBlockBufferBadPointerParameterErr
            }
            return CMBlockBufferCopyDataBytes(
                block, atOffset: 0, dataLength: block.dataLength, destination: base)
        }
        #expect(status == noErr)
        return samples
    }

    private static func makeVoice(at url: URL, seconds: Double) throws {
        let settings: [String: Any] = [
            AVFormatIDKey: kAudioFormatLinearPCM, AVSampleRateKey: sampleRate,
            AVNumberOfChannelsKey: 1, AVLinearPCMBitDepthKey: 24, AVLinearPCMIsFloatKey: false,
            AVLinearPCMIsBigEndianKey: false, AVLinearPCMIsNonInterleaved: false,
        ]
        let file = try AVAudioFile(
            forWriting: url, settings: settings, commonFormat: .pcmFormatFloat32,
            interleaved: false)
        let frames = Int(seconds * sampleRate)
        guard
            let buffer = AVAudioPCMBuffer(
                pcmFormat: file.processingFormat, frameCapacity: AVAudioFrameCount(frames)),
            let samples = buffer.floatChannelData?[0]
        else {
            throw FixtureError.cannotMakeVoice
        }
        buffer.frameLength = AVAudioFrameCount(frames)
        samples.update(repeating: 0, count: frames)
        let click = Int(clickTime * sampleRate)
        for index in click..<min(frames, click + 480) {
            samples[index] = 0.8
        }
        try file.write(from: buffer)
    }

    private static func makeVideo(at url: URL, seconds: Double) async throws {
        let size = 64
        let framesPerSecond: Int32 = 10
        let writer = try AVAssetWriter(outputURL: url, fileType: .mp4)
        let input = AVAssetWriterInput(
            mediaType: .video,
            outputSettings: [
                AVVideoCodecKey: AVVideoCodecType.h264, AVVideoWidthKey: size,
                AVVideoHeightKey: size,
            ])
        let adaptor = AVAssetWriterInputPixelBufferAdaptor(
            assetWriterInput: input,
            sourcePixelBufferAttributes: [
                kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
                kCVPixelBufferWidthKey as String: size, kCVPixelBufferHeightKey as String: size,
            ])
        writer.add(input)
        guard writer.startWriting() else {
            throw FixtureError.cannotMakeVideo(writer.error?.localizedDescription ?? "")
        }
        writer.startSession(atSourceTime: .zero)
        let frameCount = Int((seconds * Double(framesPerSecond)).rounded())
        let deadline = ContinuousClock.now + .seconds(20)
        for index in 0..<frameCount {
            while !input.isReadyForMoreMediaData {
                guard writer.status == .writing, ContinuousClock.now < deadline else {
                    throw FixtureError.cannotMakeVideo(
                        "The H.264 writer stopped at frame \(index), with status "
                            + "\(writer.status.rawValue). \(writer.error?.localizedDescription ?? "")"
                    )
                }
                try await Task.sleep(for: .milliseconds(2))
            }
            let pixels = try grayFrame(from: adaptor)
            let time = CMTime(value: CMTimeValue(index), timescale: framesPerSecond)
            guard adaptor.append(pixels, withPresentationTime: time) else {
                throw FixtureError.cannotMakeVideo(writer.error?.localizedDescription ?? "")
            }
        }
        input.markAsFinished()
        writer.endSession(atSourceTime: CMTime(seconds: seconds, preferredTimescale: 600))
        await writer.finishWriting()
        guard writer.status == .completed else {
            throw FixtureError.cannotMakeVideo(writer.error?.localizedDescription ?? "")
        }
    }

    private static func grayFrame(
        from adaptor: AVAssetWriterInputPixelBufferAdaptor
    ) throws -> CVPixelBuffer {
        let pool = try #require(adaptor.pixelBufferPool)
        var pixels: CVPixelBuffer?
        CVPixelBufferPoolCreatePixelBuffer(nil, pool, &pixels)
        let buffer = try #require(pixels)
        CVPixelBufferLockBaseAddress(buffer, [])
        if let base = CVPixelBufferGetBaseAddress(buffer) {
            memset(base, 0x80, CVPixelBufferGetDataSize(buffer))
        }
        CVPixelBufferUnlockBaseAddress(buffer, [])
        return buffer
    }
}
