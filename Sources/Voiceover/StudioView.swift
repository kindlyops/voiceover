import SwiftUI
import VoiceoverCore

/// The main window: the video on one side, and the script, the prompter, or the take on the
/// other side.
struct StudioView: View {
    @Bindable var studio: Studio

    var body: some View {
        GeometryReader { geometry in
            let aspectRatio = studio.video?.aspectRatio ?? 0.5
            if aspectRatio < 1 {
                HStack(spacing: 0) {
                    videoPane
                        .frame(
                            width: min(geometry.size.height * aspectRatio, geometry.size.width / 2))
                    Divider()
                    sidePane
                }
            } else {
                VStack(spacing: 0) {
                    videoPane
                        .frame(
                            height: min(
                                geometry.size.width / aspectRatio, geometry.size.height * 0.55))
                    Divider()
                    sidePane
                }
            }
        }
        .frame(minWidth: 820, minHeight: 560)
        .toolbar {
            StudioToolbar(studio: studio)
        }
        .dropDestination(for: URL.self) { urls, _ in
            Task {
                await studio.open(urls)
            }
            return !urls.isEmpty
        }
        .alert(
            studio.notice?.title ?? "",
            isPresented: Binding(
                get: { studio.notice != nil },
                set: { isPresented in
                    if !isPresented {
                        studio.notice = nil
                    }
                }),
            presenting: studio.notice
        ) { _ in
            Button("OK") {}
        } message: { notice in
            Text(notice.detail)
        }
        .task {
            await studio.start()
        }
    }

    @ViewBuilder private var videoPane: some View {
        if studio.video != nil {
            PlayerView(player: studio.visiblePlayer, showsControls: !studio.isRecording)
                .allowsHitTesting(!studio.isRecording)
        } else {
            ContentUnavailableView {
                Label("No Video", systemImage: "film")
            } description: {
                Text("Drop a video here, or choose File > Open.")
            }
        }
    }

    @ViewBuilder private var sidePane: some View {
        switch studio.phase {
        case .recording(let recording):
            if let script = studio.script, let video = studio.video {
                PrompterView(script: script, zero: recording.zero, videoLength: video.length)
            }
        case .saving:
            ProgressView("Saving the take…")
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        case .reviewing(let take):
            VStack(spacing: 0) {
                TakeReviewView(studio: studio, take: take)
                Divider()
                ScriptPane(studio: studio)
            }
        case .idle:
            ScriptPane(studio: studio)
        }
    }
}

struct StudioToolbar: ToolbarContent {
    @Bindable var studio: Studio

    var body: some ToolbarContent {
        ToolbarItem(placement: .navigation) {
            Button {
                studio.showOpenPanel()
            } label: {
                Label("Open", systemImage: "folder")
            }
            .help("Open a video and a script")
            .disabled(studio.isBusy)
        }
        ToolbarItem(placement: .primaryAction) {
            HStack(spacing: 12) {
                MicrophonePicker(studio: studio)
                LevelMeter(studio: studio)
            }
            .padding(.horizontal, 10)
        }
        ToolbarItem(placement: .primaryAction) {
            RecordButton(studio: studio)
                .padding(.leading, 8)
        }
    }
}

struct MicrophonePicker: View {
    @Bindable var studio: Studio

    var body: some View {
        if studio.microphoneAccess == .denied {
            Button("Allow Microphone Access…") {
                studio.openMicrophoneSettings()
            }
            .help("Voiceover needs microphone access to record. Then restart Voiceover.")
        } else {
            Picker(
                "Microphone",
                selection: Binding(
                    get: { studio.microphoneID },
                    set: { id in
                        Task {
                            await studio.pickMicrophone(id)
                        }
                    })
            ) {
                if studio.microphoneID == nil {
                    Text("No microphone").tag(String?.none)
                }
                ForEach(studio.microphones) { microphone in
                    Text(microphone.name).tag(String?.some(microphone.id))
                }
            }
            .frame(width: 240)
            .disabled(studio.isBusy || studio.microphones.isEmpty)
            .help("The microphone for the voice")
        }
    }
}

struct RecordButton: View {
    let studio: Studio

    var body: some View {
        if studio.isRecording {
            Button {
                Task {
                    await studio.stop()
                }
            } label: {
                Label("Stop", systemImage: "stop.fill")
                    .labelStyle(.titleAndIcon)
            }
            .buttonStyle(.borderedProminent)
            .keyboardShortcut(.cancelAction)
            .help("Stop the take (Esc)")
        } else {
            Button {
                studio.record()
            } label: {
                Label("Record", systemImage: "record.circle")
                    .labelStyle(.titleAndIcon)
            }
            .buttonStyle(.borderedProminent)
            .tint(.red)
            .disabled(!studio.canRecord)
            .help(studio.recordBlocker ?? "Record a take (⌘R)")
        }
    }
}

/// The level of the microphone, from -60 dBFS to 0 dBFS.
struct LevelMeter: View {
    let studio: Studio

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: "mic.fill")
                .foregroundStyle(.secondary)
            TimelineView(.periodic(from: .now, by: 0.05)) { _ in
                let fraction = CGFloat(min(max((studio.microphoneLevel + 60) / 60, 0), 1))
                GeometryReader { geometry in
                    ZStack(alignment: .leading) {
                        Capsule().fill(.quaternary)
                        Capsule()
                            .fill(fraction > 0.95 ? Color.red : fraction > 0.8 ? .yellow : .green)
                            .frame(width: geometry.size.width * fraction)
                    }
                }
            }
            .frame(width: 90, height: 6)
        }
        .help("The microphone level. Speak, and make sure that the bar moves.")
        .accessibilityLabel("Microphone level")
    }
}
