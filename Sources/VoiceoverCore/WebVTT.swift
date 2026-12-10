import Foundation

extension CueScript {
    /// The script as WebVTT subtitles.
    ///
    /// Each line shows from its start time to the start of the next line. The last line shows
    /// until the end of the video. Lines that start at or after the end of the video are left out.
    public func webVTT(videoLength: Double) -> String {
        var output = "WEBVTT\n"
        var number = 0
        for (index, cue) in cues.enumerated() {
            let next = index + 1 < cues.count ? cues[index + 1].time : videoLength
            let end = min(next, videoLength)
            guard end > cue.time else {
                continue
            }
            number += 1
            output += "\n\(number)\n"
            output += "\(Self.timestamp(cue.time)) --> \(Self.timestamp(end))\n"
            output += "\(Self.cueText(cue.text))\n"
        }
        return output
    }

    /// A WebVTT timestamp, for example `00:01:05.250`.
    private static func timestamp(_ seconds: Double) -> String {
        let milliseconds = Int((max(0, seconds) * 1000).rounded())
        let hours = milliseconds / 3_600_000
        let minutes = milliseconds / 60_000 % 60
        let wholeSeconds = milliseconds / 1000 % 60
        return "\(padded(hours, 2)):\(padded(minutes, 2)):\(padded(wholeSeconds, 2))."
            + padded(milliseconds % 1000, 3)
    }

    private static func padded(_ value: Int, _ width: Int) -> String {
        let digits = String(value)
        return String(repeating: "0", count: max(0, width - digits.count)) + digits
    }

    /// Cue text with the characters that WebVTT reserves escaped, and with no blank lines, because
    /// a blank line ends a cue.
    private static func cueText(_ text: String) -> String {
        let escaped =
            text
            .replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
        return
            escaped
            .split(whereSeparator: \.isNewline)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
            .joined(separator: "\n")
    }
}
