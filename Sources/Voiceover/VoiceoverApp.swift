import AppKit
import SwiftUI

@main
struct VoiceoverApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    var body: some Scene {
        Window("Voiceover", id: "studio") {
            StudioView(studio: appDelegate.studio)
        }
        .defaultSize(width: 1100, height: 760)
        .commands {
            StudioCommands(studio: appDelegate.studio)
        }
    }
}

/// Opens the files from the Finder and from the `open` command.
@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    let studio = Studio()

    func application(_ application: NSApplication, open urls: [URL]) {
        Task {
            await studio.open(urls)
        }
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        true
    }
}

struct StudioCommands: Commands {
    let studio: Studio

    var body: some Commands {
        CommandGroup(replacing: .newItem) {
            Button("Open…") {
                studio.showOpenPanel()
            }
            .keyboardShortcut("o")
            .disabled(studio.isBusy)
        }
        CommandGroup(replacing: .importExport) {
            Button("Export Subtitles (WebVTT)…") {
                studio.exportSubtitles()
            }
            .keyboardShortcut("e", modifiers: [.command, .shift])
            .disabled(!studio.canExportSubtitles)
        }
        CommandMenu("Take") {
            Button("Record") {
                studio.record()
            }
            .keyboardShortcut("r")
            .disabled(!studio.canRecord)
            Button("Stop") {
                Task {
                    await studio.stop()
                }
            }
            .keyboardShortcut(".")
            .disabled(!studio.isRecording)
            Button("Copy Last Take") {
                if let take = studio.lastTake {
                    studio.copyTake(take)
                }
            }
            .keyboardShortcut("c", modifiers: [.command, .shift])
            .disabled(studio.lastTake == nil)
            Divider()
            Button("Reload Script") {
                studio.reloadScript()
            }
            .keyboardShortcut("r", modifiers: [.command, .shift])
            .disabled(studio.scriptURL == nil || studio.isBusy)
        }
    }
}
