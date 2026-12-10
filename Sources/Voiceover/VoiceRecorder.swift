import AVFoundation
import VoiceoverCore
import os

/// What one take recorded.
struct RecordedVoice: Sendable {
    /// The frames in the voice file.
    let frames: Int
    /// The loudest point of the voice, in dBFS.
    let peakDecibels: Float

    var seconds: Double {
        Double(frames) / VoiceRecorder.sampleRate
    }
}

/// A problem with the microphone or the voice file.
enum RecorderError: Error, LocalizedError {
    case microphoneNotFound
    case cannotUseMicrophone(name: String, reason: String)
    case cannotWriteVoice(file: String, reason: String)
    case noTake

    var errorDescription: String? {
        switch self {
        case .microphoneNotFound:
            "The microphone is not connected. Pick another microphone."
        case .cannotUseMicrophone(let name, let reason):
            "Voiceover cannot use the microphone \(name). \(reason)"
        case .cannotWriteVoice(let file, let reason):
            "Voiceover cannot write the voice file \(file). \(reason)"
        case .noTake:
            "No take is recording."
        }
    }
}

/// Runs the microphone, measures its level, and writes takes to WAV files.
///
/// The capture session and the take are used on `queue` only. That rule makes the class safe to
/// use from more than one thread, so it is `@unchecked Sendable`. The level is behind a lock.
final class VoiceRecorder: NSObject, @unchecked Sendable {
    static let sampleRate = 48_000.0

    private let queue = DispatchQueue(label: "voiceover.microphone")
    private let session = AVCaptureSession()
    private let output = AVCaptureAudioDataOutput()
    private let format: AVAudioFormat
    private var input: AVCaptureDeviceInput?
    private var take: TakeWriter?
    private let levelLock = OSAllocatedUnfairLock(initialState: Loudness.floor)

    override init() {
        guard
            let format = AVAudioFormat(
                commonFormat: .pcmFormatFloat32, sampleRate: Self.sampleRate, channels: 1,
                interleaved: false)
        else {
            fatalError("AVFoundation does not accept mono 32-bit float audio at 48 kHz.")
        }
        self.format = format
        super.init()
        output.audioSettings = Self.captureSettings
        output.setSampleBufferDelegate(self, queue: queue)
        if session.canAddOutput(output) {
            session.addOutput(output)
        }
    }

    /// The level of the last microphone buffer, in dBFS.
    var level: Float {
        levelLock.withLock { $0 }
    }

    /// Starts the microphone with a device, or changes to that device.
    func use(deviceID: String) async throws {
        try await withCheckedThrowingContinuation {
            (continuation: CheckedContinuation<Void, any Error>) in
            queue.async {
                do {
                    try self.switchInput(to: deviceID)
                    continuation.resume()
                } catch {
                    continuation.resume(throwing: error)
                }
            }
        }
    }

    /// Opens a voice file. From now on, the recorder writes the audio from host time `zero`.
    func beginTake(writingTo url: URL, zero: Double) throws {
        try queue.sync {
            let file: AVAudioFile
            do {
                file = try AVAudioFile(
                    forWriting: url, settings: Self.fileSettings, commonFormat: .pcmFormatFloat32,
                    interleaved: false)
            } catch {
                throw RecorderError.cannotWriteVoice(
                    file: url.lastPathComponent, reason: error.localizedDescription)
            }
            let timeline = VoiceTimeline(zero: zero, sampleRate: Self.sampleRate)
            take = TakeWriter(file: file, format: format, timeline: timeline)
        }
    }

    /// Closes the voice file of the take.
    func endTake() throws -> RecordedVoice {
        try queue.sync {
            guard let take else {
                throw RecorderError.noTake
            }
            self.take = nil
            take.close()
            if let reason = take.error {
                throw RecorderError.cannotWriteVoice(
                    file: take.file.url.lastPathComponent, reason: reason)
            }
            return RecordedVoice(frames: take.timeline.framesWritten, peakDecibels: take.peak)
        }
    }

    private func switchInput(to deviceID: String) throws {
        guard let device = AVCaptureDevice(uniqueID: deviceID) else {
            throw RecorderError.microphoneNotFound
        }
        let newInput: AVCaptureDeviceInput
        do {
            newInput = try AVCaptureDeviceInput(device: device)
        } catch {
            throw RecorderError.cannotUseMicrophone(
                name: device.localizedName, reason: error.localizedDescription)
        }
        session.beginConfiguration()
        if let input {
            session.removeInput(input)
        }
        guard session.canAddInput(newInput) else {
            if let input {
                session.addInput(input)
            }
            session.commitConfiguration()
            throw RecorderError.cannotUseMicrophone(
                name: device.localizedName, reason: "The capture session does not accept it.")
        }
        session.addInput(newInput)
        input = newInput
        session.commitConfiguration()
        levelLock.withLock { $0 = Loudness.floor }
        if !session.isRunning {
            session.startRunning()
        }
    }

    private func pcmBuffer(from sampleBuffer: CMSampleBuffer) -> AVAudioPCMBuffer? {
        let frames = sampleBuffer.numSamples
        guard
            frames > 0,
            let buffer = AVAudioPCMBuffer(
                pcmFormat: format, frameCapacity: AVAudioFrameCount(frames))
        else {
            return nil
        }
        buffer.frameLength = AVAudioFrameCount(frames)
        let status = CMSampleBufferCopyPCMDataIntoAudioBufferList(
            sampleBuffer, at: 0, frameCount: Int32(frames), into: buffer.mutableAudioBufferList)
        return status == noErr ? buffer : nil
    }

    private func hostSeconds(of time: CMTime) -> Double {
        guard let clock = session.synchronizationClock else {
            return time.seconds
        }
        return CMSyncConvertTime(time, from: clock, to: CMClockGetHostTimeClock()).seconds
    }

    private static var captureSettings: [String: Any] {
        [
            AVFormatIDKey: kAudioFormatLinearPCM,
            AVSampleRateKey: sampleRate,
            AVNumberOfChannelsKey: 1,
            AVLinearPCMBitDepthKey: 32,
            AVLinearPCMIsFloatKey: true,
            AVLinearPCMIsBigEndianKey: false,
            AVLinearPCMIsNonInterleaved: true,
        ]
    }

    private static var fileSettings: [String: Any] {
        [
            AVFormatIDKey: kAudioFormatLinearPCM,
            AVSampleRateKey: sampleRate,
            AVNumberOfChannelsKey: 1,
            AVLinearPCMBitDepthKey: 24,
            AVLinearPCMIsFloatKey: false,
            AVLinearPCMIsBigEndianKey: false,
            AVLinearPCMIsNonInterleaved: false,
        ]
    }
}

extension VoiceRecorder: AVCaptureAudioDataOutputSampleBufferDelegate {
    func captureOutput(
        _ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer,
        from connection: AVCaptureConnection
    ) {
        guard let buffer = pcmBuffer(from: sampleBuffer) else {
            take?.fail("The microphone sent audio in a format that Voiceover cannot read.")
            return
        }
        let peak = TakeWriter.peak(of: buffer, from: 0)
        levelLock.withLock { $0 = peak }
        take?.append(buffer, startingAt: hostSeconds(of: sampleBuffer.presentationTimeStamp))
    }
}

/// Writes one take. It is used on the microphone queue only.
private final class TakeWriter {
    let file: AVAudioFile
    let format: AVAudioFormat
    private(set) var timeline: VoiceTimeline
    private(set) var peak = Loudness.floor
    private(set) var error: String?

    init(file: AVAudioFile, format: AVAudioFormat, timeline: VoiceTimeline) {
        self.file = file
        self.format = format
        self.timeline = timeline
    }

    func append(_ buffer: AVAudioPCMBuffer, startingAt start: Double) {
        guard error == nil else {
            return
        }
        let frames = Int(buffer.frameLength)
        let placement = timeline.place(bufferStart: start, frameCount: frames)
        do {
            if placement.silence > 0, let silence = makeBuffer(frames: placement.silence) {
                try file.write(from: silence)
            }
            guard frames > placement.skip else {
                return
            }
            peak = max(peak, Self.peak(of: buffer, from: placement.skip))
            if placement.skip == 0 {
                try file.write(from: buffer)
            } else if let tail = tail(of: buffer, from: placement.skip) {
                try file.write(from: tail)
            }
        } catch {
            fail(error.localizedDescription)
        }
    }

    func fail(_ reason: String) {
        if error == nil {
            error = reason
        }
    }

    /// Closes the file, so that the WAV header has the final length.
    func close() {
        if #available(macOS 15, *) {
            file.close()
        }
    }

    static func peak(of buffer: AVAudioPCMBuffer, from start: Int) -> Float {
        guard let samples = buffer.floatChannelData?[0], Int(buffer.frameLength) > start else {
            return Loudness.floor
        }
        let count = Int(buffer.frameLength) - start
        return Loudness.peakDecibels(UnsafeBufferPointer(start: samples + start, count: count))
    }

    private func makeBuffer(frames: Int) -> AVAudioPCMBuffer? {
        guard
            let buffer = AVAudioPCMBuffer(
                pcmFormat: format, frameCapacity: AVAudioFrameCount(frames)),
            let samples = buffer.floatChannelData?[0]
        else {
            fail("Voiceover could not make a buffer of \(frames) frames.")
            return nil
        }
        buffer.frameLength = AVAudioFrameCount(frames)
        samples.update(repeating: 0, count: frames)
        return buffer
    }

    private func tail(of buffer: AVAudioPCMBuffer, from start: Int) -> AVAudioPCMBuffer? {
        let count = Int(buffer.frameLength) - start
        guard
            let source = buffer.floatChannelData?[0],
            let tail = makeBuffer(frames: count),
            let target = tail.floatChannelData?[0]
        else {
            return nil
        }
        target.update(from: source + start, count: count)
        return tail
    }
}
