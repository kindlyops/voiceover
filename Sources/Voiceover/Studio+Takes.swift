import AVFoundation
import AppKit
import VoiceoverCore

extension Studio {
    /// Starts a take: a countdown, then the video plays and the microphone records.
    func record() {
        guard canRecord, let video else {
            return
        }
        closeTake()
        let files = TakeFiles(video: video.url, id: TakeFiles.id(for: .now))
        let zero = HostClock.now() + Self.countdownSeconds
        do {
            try recorder.beginTake(writingTo: files.voice, zero: zero)
        } catch {
            notice = Notice(
                title: "Voiceover cannot start the take", detail: error.localizedDescription)
            return
        }
        let recording = Recording(zero: zero, files: files)
        phase = .recording(recording)
        sourcePlayer.pause()
        sourcePlayer.isMuted = true
        Task {
            await sourcePlayer.seek(to: .zero, toleranceBefore: .zero, toleranceAfter: .zero)
            guard phase == .recording(recording) else {
                return
            }
            sourcePlayer.setRate(1, time: .zero, atHostTime: HostClock.time(atSeconds: zero))
        }
        let end = zero + video.length + Self.extraSeconds
        stopTask = Task { [weak self] in
            do {
                try await Task.sleep(for: .seconds(max(0, end - HostClock.now())))
            } catch {
                return
            }
            await self?.stop()
        }
    }

    /// Stops the take and saves it. A take that stops during the countdown, or right after it, is
    /// not kept.
    func stop() async {
        guard case .recording(let recording) = phase else {
            return
        }
        stopTask?.cancel()
        stopTask = nil
        sourcePlayer.pause()
        sourcePlayer.isMuted = false
        let voice: RecordedVoice
        do {
            voice = try recorder.endTake()
        } catch {
            phase = .idle
            notice = Notice(title: "The take failed", detail: error.localizedDescription)
            return
        }
        let voiceSeconds = voice.seconds - Self.stopSoundSeconds
        guard voiceSeconds > 0 else {
            phase = .idle
            removeShortVoice(recording.files.voice)
            return
        }
        let take = Take(
            files: recording.files, voiceSeconds: voiceSeconds,
            peakDecibels: voice.peakDecibels, savedShiftMilliseconds: 0, outputSeconds: 0)
        await save(take, shiftMilliseconds: 0)
    }

    /// Saves the take under review again, with the voice timing in `shiftMilliseconds`.
    func saveShift() async {
        guard case .reviewing(let take) = phase else {
            return
        }
        await save(take, shiftMilliseconds: shiftMilliseconds)
    }

    /// Keeps the take under review, and closes the take sheet. The take becomes the last take.
    func closeTake() {
        guard case .reviewing(let take) = phase else {
            return
        }
        endReview()
        lastTake = take
    }

    /// Shows the files of a take in the Finder.
    func revealTake(_ take: Take) {
        takePlayer.pause()
        NSWorkspace.shared.activateFileViewerSelecting([take.files.output, take.files.voice])
    }

    /// Opens the video with the voice of a take in the default app for videos, for example
    /// QuickTime Player.
    func openTake(_ take: Take) {
        takePlayer.pause()
        if !NSWorkspace.shared.open(take.files.output) {
            notice = Notice(
                title: "Voiceover cannot open \(take.files.output.lastPathComponent)",
                detail: "No app on this Mac opens this type of video. Click Show in Finder, and "
                    + "open the video from there.")
        }
    }

    /// Puts the video with the voice of a take on the clipboard as a file, as the Finder does.
    /// Then you can paste the video into a chat, a mail, or a folder. Gives true when the copy
    /// worked.
    @discardableResult
    func copyTake(_ take: Take) -> Bool {
        let url = take.files.output
        guard FileManager.default.fileExists(atPath: url.path) else {
            notice = Notice(
                title: "Voiceover cannot find \(url.lastPathComponent)",
                detail: "The video is not in \(url.deletingLastPathComponent().path) now. "
                    + "Somebody moved it or deleted it.")
            if lastTake == take {
                lastTake = nil
            }
            return false
        }
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        guard pasteboard.writeObjects([url as NSURL]) else {
            notice = Notice(
                title: "Voiceover cannot copy \(url.lastPathComponent)",
                detail: "The clipboard did not accept the video. Click Show in Finder, and copy "
                    + "the video from there.")
            return false
        }
        return true
    }

    /// Moves the files of the take under review to the Trash.
    func trashTake() {
        guard case .reviewing(let take) = phase else {
            return
        }
        endReview()
        do {
            for url in [take.files.output, take.files.voice] {
                try FileManager.default.trashItem(at: url, resultingItemURL: nil)
            }
        } catch {
            notice = Notice(
                title: "Voiceover cannot move the take to the Trash",
                detail: error.localizedDescription)
        }
    }

    private func endReview() {
        takePlayer.pause()
        takePlayer.replaceCurrentItem(with: nil)
        shiftMilliseconds = 0
        phase = .idle
    }

    private func save(_ take: Take, shiftMilliseconds shift: Int) async {
        phase = .saving(take)
        takePlayer.replaceCurrentItem(with: nil)
        let request = MuxRequest(
            video: take.files.video, voice: take.files.voice, output: take.files.output,
            voiceShift: Double(shift) / 1000, voiceLength: take.voiceSeconds)
        let outputSeconds: Double
        do {
            outputSeconds = try await Muxer.mux(request)
        } catch {
            notice = Notice(
                title: "Voiceover cannot save the video with the voice",
                detail: "\(error.localizedDescription) The voice is in "
                    + "\(take.files.voice.lastPathComponent).")
            if FileManager.default.fileExists(atPath: take.files.output.path) {
                show(take)
            } else {
                phase = .idle
            }
            return
        }
        var saved = take
        saved.savedShiftMilliseconds = shift
        saved.outputSeconds = outputSeconds
        show(saved)
    }

    /// Puts the take in the take player. The take plays only when you start it.
    private func show(_ take: Take) {
        shiftMilliseconds = take.savedShiftMilliseconds
        phase = .reviewing(take)
        takePlayer.replaceCurrentItem(with: AVPlayerItem(url: take.files.output))
    }

    private func removeShortVoice(_ url: URL) {
        do {
            try FileManager.default.removeItem(at: url)
        } catch {
            notice = Notice(
                title: "Voiceover cannot delete the short voice file \(url.lastPathComponent)",
                detail: error.localizedDescription)
        }
    }
}
