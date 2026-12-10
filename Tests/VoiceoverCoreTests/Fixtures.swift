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
    case cannotMakeVoice
}

enum Fixtures {
    static let sampleRate = 48_000.0
    static let clickTime = 0.5

    /// A copy of a gray H.264 video from the test resources, and a silent WAV voice with a 10 ms
    /// click at `clickTime`. `scripts/make-test-videos.sh` makes the videos, 1 s and 2 s long.
    static func make(
        in folder: TemporaryFolder, videoSeconds: Int, voiceSeconds: Double
    ) throws -> FixtureFiles {
        let files = FixtureFiles(
            video: folder.url.appendingPathComponent("video.mp4"),
            voice: folder.url.appendingPathComponent("voice.wav"),
            output: folder.url.appendingPathComponent("take.mp4"))
        let video = try #require(
            Bundle.module.url(
                forResource: "gray-\(videoSeconds)s", withExtension: "mp4",
                subdirectory: "Resources"),
            "There is no \(videoSeconds) s test video. Add it to scripts/make-test-videos.sh.")
        try FileManager.default.copyItem(at: video, to: files.video)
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
}
