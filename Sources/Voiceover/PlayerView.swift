import AVKit
import SwiftUI

/// The system video player. Its controls are hidden during a take.
struct PlayerView: NSViewRepresentable {
    let player: AVPlayer
    let showsControls: Bool
    /// When true, the player gets the keyboard focus when it shows, so that Space plays and
    /// pauses.
    var takesFocus = false

    func makeNSView(context: Context) -> AVPlayerView {
        let view = takesFocus ? FocusedPlayerView() : AVPlayerView()
        view.player = player
        view.showsFullScreenToggleButton = false
        view.controlsStyle = showsControls ? .inline : .none
        return view
    }

    func updateNSView(_ view: AVPlayerView, context: Context) {
        if view.player !== player {
            view.player = player
        }
        view.controlsStyle = showsControls ? .inline : .none
    }
}

/// A player view that becomes the first responder when it goes into a window.
private final class FocusedPlayerView: AVPlayerView {
    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        window?.makeFirstResponder(self)
    }
}
