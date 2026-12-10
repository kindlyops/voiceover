import Foundation

/// The files of one take. They go in the folder of the video.
public struct TakeFiles: Equatable, Sendable {
    /// The video that the take is for.
    public let video: URL
    /// The take ID, from the date and time of the take.
    public let id: String
    /// The voice only, as WAV. Frame 0 is at video time 0.
    public let voice: URL
    /// The video with the voice.
    public let output: URL

    /// The files for a take of a video, for example `demo-voiceover-20261210-142233.wav` and
    /// `demo-voiceover-20261210-142233.mp4` for `demo.mp4`.
    public init(video: URL, id: String) {
        self.video = video
        self.id = id
        let folder = video.deletingLastPathComponent()
        let name = "\(video.deletingPathExtension().lastPathComponent)-voiceover-\(id)"
        voice = folder.appendingPathComponent(name).appendingPathExtension("wav")
        output = folder.appendingPathComponent(name)
            .appendingPathExtension(Self.outputExtension(for: video))
    }

    /// The file extension for the output: the same container as the video when Voiceover can
    /// write it, or `mp4`.
    public static func outputExtension(for video: URL) -> String {
        switch video.pathExtension.lowercased() {
        case "mov": "mov"
        case "m4v": "m4v"
        default: "mp4"
        }
    }

    /// A take ID from a date and time, for example `20261210-142233`.
    public static func id(for date: Date, timeZone: TimeZone = .current) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = timeZone
        formatter.dateFormat = "yyyyMMdd-HHmmss"
        return formatter.string(from: date)
    }
}
