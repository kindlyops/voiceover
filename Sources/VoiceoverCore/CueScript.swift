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

/// A problem with a script file. Line numbers start at 1. For CSV, the line number is the
/// line where the row starts.
public enum CueScriptError: Error, Equatable, Sendable {
    case cannotRead(file: String, reason: String)
    case noLines
    case badTime(line: Int, value: String)
    case missingText(line: Int)
    case outOfOrder(line: Int, time: Double, previous: Double)
    case unclosedQuote(line: Int)
}

extension CueScriptError: LocalizedError {
    public var errorDescription: String? {
        switch self {
        case .cannotRead(let file, let reason):
            "Voiceover cannot read the script \(file). \(reason)"
        case .noLines:
            "The script has no lines. Each line must have a start time and the text to read."
        case .badTime(let line, let value):
            "Line \(line) of the script starts with \"\(value)\", which is not a time. Use "
                + "seconds (3.2), or minutes and seconds (0:03.2)."
        case .missingText(let line):
            "Line \(line) of the script has a time but no text."
        case .outOfOrder(let line, let time, let previous):
            "Line \(line) of the script starts at \(TimeText.cueTime(time)), which is not after "
                + "the line before it (\(TimeText.cueTime(previous))). "
                + "Put the lines in time order."
        case .unclosedQuote(let line):
            "The quoted text that starts on line \(line) of the script has no closing quote."
        }
    }
}

/// The file formats of a script.
public enum ScriptFormat: Equatable, Sendable {
    /// One line for each cue: a time, one or more spaces or tabs, and the text. Blank lines and
    /// lines that start with `#` are skipped.
    case text
    /// Comma-separated values: the time in the first column and the text in the second. Other
    /// columns are ignored. The first row is a header when its time cell has no digits.
    case csv

    /// The format for a file name: `csv` for a `.csv` file, and `text` for all other files.
    public init(for url: URL) {
        self = url.pathExtension.lowercased() == "csv" ? .csv : .text
    }
}

/// A voiceover script: lines of text, each with the time in the video to start reading it.
public struct CueScript: Equatable, Sendable {
    /// The lines, in time order.
    public let cues: [Cue]

    /// Reads a script from text.
    ///
    /// - Throws: `CueScriptError` with the number of the first line that is not correct.
    public static func parse(
        _ text: String, format: ScriptFormat = .text
    ) throws(CueScriptError) -> CueScript {
        let content = text.hasPrefix("\u{FEFF}") ? String(text.dropFirst()) : text
        var list = CueList()
        switch format {
        case .text:
            try parseLines(content, into: &list)
        case .csv:
            try parseCSV(content, into: &list)
        }
        guard !list.cues.isEmpty else {
            throw .noLines
        }
        return CueScript(cues: list.cues)
    }

    /// Reads a script file as UTF-8, in the format for its file name.
    public static func load(from url: URL) throws(CueScriptError) -> CueScript {
        let text: String
        do {
            text = try String(contentsOf: url, encoding: .utf8)
        } catch {
            throw .cannotRead(file: url.lastPathComponent, reason: error.localizedDescription)
        }
        return try parse(text, format: ScriptFormat(for: url))
    }

    private static func parseLines(_ text: String, into list: inout CueList) throws(CueScriptError)
    {
        let lines = text.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline)
        for (index, rawLine) in lines.enumerated() {
            let line = rawLine.trimmingCharacters(in: .whitespaces)
            if line.isEmpty || line.hasPrefix("#") {
                continue
            }
            let separator = line.firstIndex(where: \.isWhitespace) ?? line.endIndex
            let text = line[separator...].trimmingCharacters(in: .whitespaces)
            try list.add(time: String(line[..<separator]), text: text, line: index + 1)
        }
    }

    private static func parseCSV(_ text: String, into list: inout CueList) throws(CueScriptError) {
        var isFirstRow = true
        for row in try CSVReader.rows(in: text) {
            let cells = row.cells.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            if cells.allSatisfy(\.isEmpty) {
                continue
            }
            defer { isFirstRow = false }
            let time = cells[0]
            if isFirstRow, !time.contains(where: \.isASCIIDigit) {
                continue
            }
            try list.add(time: time, text: cells.count > 1 ? cells[1] : "", line: row.line)
        }
    }
}

/// The cues of a script while it is read. It checks each time and the time order.
private struct CueList {
    private(set) var cues: [Cue] = []

    mutating func add(time timeText: String, text: String, line: Int) throws(CueScriptError) {
        guard let time = CueTime.parse(timeText) else {
            throw .badTime(line: line, value: timeText)
        }
        guard !text.isEmpty else {
            throw .missingText(line: line)
        }
        if let previous = cues.last, time <= previous.time {
            throw .outOfOrder(line: line, time: time, previous: previous.time)
        }
        cues.append(Cue(id: cues.count, time: time, text: text))
    }
}
