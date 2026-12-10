import Foundation

/// Text for times and time changes, as the app shows them.
public enum TimeText {
    /// Minutes, seconds, and tenths, for example `0:03.2`.
    public static func cueTime(_ seconds: Double) -> String {
        let tenths = Int((max(0, seconds) * 10).rounded())
        let minutes = tenths / 600
        let rest = tenths % 600
        let wholeSeconds = rest / 10
        let padding = wholeSeconds < 10 ? "0" : ""
        return "\(minutes):\(padding)\(wholeSeconds).\(rest % 10)"
    }

    /// Seconds with one decimal, for example `2.9 s`.
    public static func seconds(_ seconds: Double) -> String {
        String(format: "%.1f s", seconds)
    }

    /// A change of the voice timing, for example `0.05 s later`.
    public static func shift(milliseconds: Int) -> String {
        if milliseconds == 0 {
            return "As recorded"
        }
        let amount = String(format: "%.2f s", Double(abs(milliseconds)) / 1000)
        return milliseconds > 0 ? "\(amount) later" : "\(amount) earlier"
    }

    /// A number of seconds as short as possible, for example `3.2` or `2`.
    public static func number(_ seconds: Double) -> String {
        String(format: "%g", seconds)
    }
}
