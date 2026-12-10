import AppKit
import SwiftUI

/// The Finder icon of a file. You can drag it into another app, for example a chat or a browser.
struct DraggableFile: View {
    let url: URL
    let size: CGFloat

    var body: some View {
        Image(nsImage: NSWorkspace.shared.icon(forFile: url.path))
            .resizable()
            .frame(width: size, height: size)
            .onDrag {
                NSItemProvider(contentsOf: url) ?? NSItemProvider(object: url as NSURL)
            }
            .help("Drag the video into another app, for example a chat or a browser")
            .accessibilityLabel("The video file. Drag it into another app.")
    }
}

/// A button that copies the video of a take, and then shows "Copied" for 2 seconds.
struct CopyTakeButton: View {
    let studio: Studio
    let take: Take
    let title: String
    @State private var copies = 0
    @State private var showsCopied = false

    var body: some View {
        Button {
            if studio.copyTake(take) {
                copies += 1
            }
        } label: {
            Label(
                showsCopied ? "Copied" : title,
                systemImage: showsCopied ? "checkmark" : "doc.on.doc")
        }
        .task(id: copies) {
            guard copies > 0 else {
                return
            }
            showsCopied = true
            do {
                try await Task.sleep(for: .seconds(2))
            } catch {
                return
            }
            showsCopied = false
        }
    }
}

/// The last take that you kept, under the script, with the ways to share its video.
struct LastTakeBar: View {
    let studio: Studio
    let take: Take

    var body: some View {
        HStack(spacing: 10) {
            DraggableFile(url: take.files.output, size: 32)
            VStack(alignment: .leading, spacing: 2) {
                Text("Last take")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Text(take.files.output.lastPathComponent)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
            Spacer()
            CopyTakeButton(studio: studio, take: take, title: "Copy")
                .help("Copy the video of the last take, to paste it into another app (⇧⌘C)")
            ShareLink(item: take.files.output) {
                Label("Share", systemImage: "square.and.arrow.up")
            }
            .help("Send the video of the last take with AirDrop, Messages, Mail, or another app")
            Button("Show in Finder") {
                studio.revealTake(take)
            }
            .help("Show the files of the last take in the Finder")
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
    }
}
