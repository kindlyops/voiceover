import AVFoundation
import AppKit
import Observation
import UniformTypeIdentifiers
import VoiceoverCore

/// The video that the takes are for.
struct VideoSource: Equatable {
    let url: URL
    let length: Double
    /// The width divided by the height, as the video shows on the screen.
    let aspectRatio: Double
}

/// A take that is recording. Video time 0 is at host time `zero`.
struct Recording: Equatable {
    let zero: Double
    let files: TakeFiles
}

/// A take on disk: the voice as WAV, and the video with the voice.
struct Take: Equatable {
    let files: TakeFiles
    /// The seconds of the voice file that the video with the voice can use. It does not include
    /// the end of the take, where the sound of the stop can be.
    let voiceSeconds: Double
    let peakDecibels: Float
    /// The voice timing in the output file, in milliseconds. Positive is later.
    var savedShiftMilliseconds: Int
    /// The length of the output file, in seconds. It is 0 until the first save.
    var outputSeconds: Double
}

enum Phase: Equatable {
    /// No take is in progress.
    case idle
    case recording(Recording)
    /// The take sheet shows that the video with the voice saves.
    case saving(Take)
    /// The take sheet shows the video with the voice of the take.
    case reviewing(Take)
}

enum MicrophoneAccess {
    case unknown
    case granted
    case denied
}

/// A message about a problem, for an alert.
struct Notice: Identifiable {
    let id = UUID()
    let title: String
    let detail: String
}

/// The state of the app: the video, the script, the microphone, and the takes.
@MainActor
@Observable
final class Studio {
    static let countdownSeconds = 3.0
    /// The recording continues for this long after the end of the video, so that you can say
    /// more.
    static let extraSeconds = 10.0
    /// The video with the voice leaves out this much of the end of each take. That part can have
    /// the sound of the key or the click that stopped the take.
    static let stopSoundSeconds = 0.3
    /// A take with a peak below this level recorded almost nothing.
    static let quietDecibels: Float = -45
    static let microphoneKey = "microphoneID"

    private(set) var video: VideoSource?
    private(set) var script: CueScript?
    private(set) var scriptURL: URL?
    private(set) var scriptError: String?
    var phase = Phase.idle
    var microphones: [Microphone] = []
    var microphoneID: String?
    var microphoneAccess = MicrophoneAccess.unknown
    /// The voice timing for the next save of the take under review, in milliseconds.
    var shiftMilliseconds = 0
    /// The last take that you kept for the video. The bar under the script shows it, so that you
    /// can share it.
    var lastTake: Take?
    var notice: Notice?

    @ObservationIgnored let sourcePlayer = AVPlayer()
    @ObservationIgnored let takePlayer = AVPlayer()
    @ObservationIgnored let recorder = VoiceRecorder()
    @ObservationIgnored var stopTask: Task<Void, Never>?
    @ObservationIgnored private var started = false

    init() {
        sourcePlayer.automaticallyWaitsToMinimizeStalling = false
    }

    var isRecording: Bool {
        if case .recording = phase { true } else { false }
    }

    /// True while a take records or saves. The video, the script, and the microphone cannot
    /// change then.
    var isBusy: Bool {
        switch phase {
        case .recording, .saving: true
        case .idle, .reviewing: false
        }
    }

    /// The take that saves or that is under review. The take sheet shows it.
    var currentTake: Take? {
        switch phase {
        case .saving(let take), .reviewing(let take): take
        case .idle, .recording: nil
        }
    }

    /// Why a take cannot start now, or nil when it can.
    var recordBlocker: String? {
        if isBusy {
            return "A take is in progress."
        }
        if video == nil {
            return "Open a video first."
        }
        if script == nil {
            return "Open a script first."
        }
        switch microphoneAccess {
        case .unknown: return "Voiceover is waiting for microphone access."
        case .denied: return "Allow microphone access for Voiceover in System Settings."
        case .granted: break
        }
        return microphoneID == nil ? "Connect a microphone." : nil
    }

    var canRecord: Bool {
        recordBlocker == nil
    }

    /// Asks for microphone access, and starts the microphone. Calls after the first do nothing.
    func start() async {
        guard !started else {
            return
        }
        started = true
        observeDevices()
        microphoneAccess = await Self.requestMicrophoneAccess()
        await refreshMicrophones()
    }

    /// Asks the user for a video and a script.
    func showOpenPanel() {
        let panel = NSOpenPanel()
        panel.allowsMultipleSelection = true
        panel.canChooseDirectories = false
        panel.allowedContentTypes = [
            .movie, .commaSeparatedText, .tabSeparatedText, .plainText,
        ]
        panel.message = "Choose a video, a script, or both."
        guard panel.runModal() == .OK else {
            return
        }
        let urls = panel.urls
        Task {
            await open(urls)
        }
    }

    /// Opens videos and scripts. The type of each file comes from its file name extension.
    func open(_ urls: [URL]) async {
        guard !isBusy else {
            notice = Notice(
                title: "Wait for the take to finish",
                detail: "Voiceover cannot open files while a take records or saves.")
            return
        }
        for url in urls {
            let type = UTType(filenameExtension: url.pathExtension)
            if type?.conforms(to: .movie) == true {
                await loadVideo(url)
            } else if type?.conforms(to: .text) == true {
                loadScript(url)
            } else {
                notice = Notice(
                    title: "Voiceover cannot open \(url.lastPathComponent)",
                    detail: "Open a video (.mp4, .mov, or .m4v) and a script (.txt, .tsv, or .csv)."
                )
            }
        }
    }

    /// Reads the script file again, for example after a change in a text editor.
    func reloadScript() {
        if let scriptURL {
            loadScript(scriptURL)
        }
    }

    /// True when the script can be exported as subtitles. The export needs the video, because the
    /// last line ends at the end of the video.
    var canExportSubtitles: Bool {
        script != nil && video != nil && !isBusy
    }

    /// Asks for a file name, and writes the script there as WebVTT subtitles. The default name is
    /// the name of the video with `.vtt`, in the folder of the video, so that video players find
    /// the subtitles.
    func exportSubtitles() {
        guard canExportSubtitles, let script, let video else {
            return
        }
        let panel = NSSavePanel()
        panel.allowedContentTypes = [UTType(filenameExtension: "vtt") ?? .plainText]
        panel.directoryURL = video.url.deletingLastPathComponent()
        panel.nameFieldStringValue =
            video.url.deletingPathExtension().appendingPathExtension("vtt").lastPathComponent
        panel.message = "Save the script as WebVTT subtitles."
        guard panel.runModal() == .OK, let url = panel.url else {
            return
        }
        do {
            try script.webVTT(videoLength: video.length)
                .write(to: url, atomically: true, encoding: .utf8)
        } catch {
            notice = Notice(
                title: "Voiceover cannot save \(url.lastPathComponent)",
                detail: error.localizedDescription)
        }
    }

    private func loadScript(_ url: URL) {
        scriptURL = url
        do {
            script = try CueScript.load(from: url)
            scriptError = nil
        } catch {
            script = nil
            scriptError = error.localizedDescription
        }
    }

    private func loadVideo(_ url: URL) async {
        let asset = AVURLAsset(url: url)
        do {
            guard let track = try await asset.loadTracks(withMediaType: .video).first else {
                notice = Notice(
                    title: "\(url.lastPathComponent) has no video",
                    detail: "Open a file that has a video track.")
                return
            }
            let (size, transform) = try await track.load(.naturalSize, .preferredTransform)
            let length = try await asset.load(.duration).seconds
            let shown = size.applying(transform)
            let aspectRatio = shown.height == 0 ? 1 : abs(shown.width / shown.height)
            closeTake()
            lastTake = nil
            video = VideoSource(url: url, length: length, aspectRatio: aspectRatio)
            sourcePlayer.replaceCurrentItem(with: AVPlayerItem(asset: asset))
        } catch {
            notice = Notice(
                title: "Voiceover cannot open \(url.lastPathComponent)",
                detail: error.localizedDescription)
        }
    }
}
