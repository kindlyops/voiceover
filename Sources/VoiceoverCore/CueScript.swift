import Foundation

/// One line of a voiceover script.
public struct Cue: Equatable, Identifiable, Sendable {
    /// The position of the line in the script, from 0.
    public let id: Int
    /// The time in the video to start reading the line, in seconds.
    public let time: Double
    /// The text to read.
    public let text: String

    public init(id: Int, time: Double, text: String) {
        self.id = id
        self.time = time
        self.text = text
    }
}

/// A problem with a script file. Line numbers start at 1.
public enum CueScriptError: Error, Equatable, Sendable {
    case cannotRead(file: String, reason: String)
    case noLines
    case missingTab(line: Int)
    case badTime(line: Int, value: String)
    case missingText(line: Int)
    case outOfOrder(line: Int, time: Double, previous: Double)
}

extension CueScriptError: LocalizedError {
    public var errorDescription: String? {
        switch self {
        case .cannotRead(let file, let reason):
            "Voiceover cannot read the script \(file). \(reason)"
        case .noLines:
            "The script has no lines. Each line must have a time in seconds, a tab, and the text."
        case .missingTab(let line):
            "Line \(line) of the script has no tab. Put a tab between the time and the text."
        case .badTime(let line, let value):
            "Line \(line) of the script starts with \"\(value)\". "
                + "The time must be a number of seconds, for example 3.2."
        case .missingText(let line):
            "Line \(line) of the script has a time but no text."
        case .outOfOrder(let line, let time, let previous):
            "Line \(line) of the script starts at \(TimeText.number(time)) s, which is not after "
                + "the line before it (\(TimeText.number(previous)) s). "
                + "Put the lines in time order."
        }
    }
}

/// A voiceover script: lines of text, each with the time in the video to start reading it.
///
/// The file format is tab-separated text. Each line has the start time in seconds, a tab, and
/// the text to read. Blank lines are ignored.
public struct CueScript: Equatable, Sendable {
    /// The lines, in time order.
    public let cues: [Cue]

    /// Reads a script from text in the tab-separated format.
    ///
    /// - Throws: `CueScriptError` with the number of the first line that is not correct.
    public static func parse(_ text: String) throws(CueScriptError) -> CueScript {
        var cues: [Cue] = []
        let lines = text.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline)
        for (index, line) in lines.enumerated() {
            let content = index == 0 ? line.drop { $0 == "\u{FEFF}" } : line
            if content.allSatisfy(\.isWhitespace) {
                continue
            }
            let cue = try parseLine(content, number: index + 1, id: cues.count)
            if let previous = cues.last, cue.time <= previous.time {
                throw .outOfOrder(line: index + 1, time: cue.time, previous: previous.time)
            }
            cues.append(cue)
        }
        guard !cues.isEmpty else {
            throw .noLines
        }
        return CueScript(cues: cues)
    }

    /// Reads a script file in the tab-separated format, as UTF-8.
    public static func load(from url: URL) throws(CueScriptError) -> CueScript {
        let text: String
        do {
            text = try String(contentsOf: url, encoding: .utf8)
        } catch {
            throw .cannotRead(file: url.lastPathComponent, reason: error.localizedDescription)
        }
        return try parse(text)
    }

    private static func parseLine(
        _ line: Substring, number: Int, id: Int
    ) throws(CueScriptError) -> Cue {
        guard let tab = line.firstIndex(of: "\t") else {
            throw .missingTab(line: number)
        }
        let timeText = line[..<tab].trimmingCharacters(in: .whitespaces)
        guard let time = Double(timeText), time.isFinite, time >= 0 else {
            throw .badTime(line: number, value: timeText)
        }
        let text = line[line.index(after: tab)...].trimmingCharacters(in: .whitespaces)
        guard !text.isEmpty else {
            throw .missingText(line: number)
        }
        return Cue(id: id, time: time, text: text)
    }
}
