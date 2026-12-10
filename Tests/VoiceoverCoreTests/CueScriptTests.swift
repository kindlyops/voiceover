import Foundation
import Testing
import VoiceoverCore

@Suite("Cue times")
struct CueTimeTests {
    @Test(
        "Reads seconds, minutes and seconds, and hours, minutes, and seconds",
        arguments: [
            ("3.2", 3.2), ("3", 3), (".5", 0.5), ("0:03.2", 3.2), ("1:05", 65),
            ("75:00", 4500), ("1:00:00.5", 3600.5), ("0:00:03", 3),
        ])
    func reads(text: String, expected: Double) {
        #expect(CueTime.parse(text) == expected)
    }

    @Test(
        "Reads no time from other text",
        arguments: [
            "", ".", "1.2.3", "-1", "+1", "1e3", "inf", "nan", "0x1p3", "0:60", "1:60:00",
            ":5", "1:", "1:2:3:4", "a", "3,2", " 3",
        ])
    func rejects(text: String) {
        #expect(CueTime.parse(text) == nil)
    }
}

@Suite("Text scripts")
struct TextScriptTests {
    @Test("Reads a time, spaces or a tab, and the text on each line")
    func readsLines() throws {
        let script = try CueScript.parse("0.3 Here are my sessions.\n0:03.2\t\tI open one.\n")
        #expect(
            script.cues == [
                Cue(id: 0, time: 0.3, text: "Here are my sessions."),
                Cue(id: 1, time: 3.2, text: "I open one."),
            ])
    }

    @Test("Skips blank lines and comments, and allows Windows line ends and a byte order mark")
    func skipsFormatting() throws {
        let text = "\u{FEFF}# Demo script\r\n 1   First.  \r\n\r\n   \n  # A note\n2\tSecond.\r\n"
        let script = try CueScript.parse(text)
        #expect(script.cues.map(\.text) == ["First.", "Second."])
        #expect(script.cues.map(\.time) == [1, 2])
        #expect(script.cues.map(\.id) == [0, 1])
    }

    @Test("Keeps the spaces and tabs inside the text")
    func keepsInnerSpace() throws {
        let script = try CueScript.parse("1 10 people\tjoined.")
        #expect(script.cues.first?.text == "10 people\tjoined.")
    }

    @Test(
        "Gives the line number of the first problem",
        arguments: [
            ("", CueScriptError.noLines),
            ("\n  \n# only a comment", .noLines),
            ("1 One.\nTwo.", .badTime(line: 2, value: "Two.")),
            ("abc One.", .badTime(line: 1, value: "abc")),
            ("-1 One.", .badTime(line: 1, value: "-1")),
            ("1:75 One.", .badTime(line: 1, value: "1:75")),
            ("1", .missingText(line: 1)),
            ("1\t  ", .missingText(line: 1)),
            ("2 Two.\n\n1 One.", .outOfOrder(line: 3, time: 1, previous: 2)),
            ("2 Two.\n0:02 Again.", .outOfOrder(line: 2, time: 2, previous: 2)),
        ])
    func reportsProblems(text: String, expected: CueScriptError) {
        #expect(throws: expected) {
            try CueScript.parse(text)
        }
    }

    @Test("Explains a problem in words")
    func describesProblems() {
        let error = CueScriptError.outOfOrder(line: 3, time: 1, previous: 2.5)
        #expect(
            error.localizedDescription
                == "Line 3 of the script starts at 0:01.0, which is not after the line before "
                + "it (0:02.5). Put the lines in time order.")
    }
}

@Suite("CSV scripts")
struct CSVScriptTests {
    @Test("Reads the time and the text columns, after a header row")
    func readsRows() throws {
        let csv = "Time,Text,Notes\n0:00.3,Here are my sessions.,wide shot\n3.2,I open one.\n"
        let script = try CueScript.parse(csv, format: .csv)
        #expect(
            script.cues == [
                Cue(id: 0, time: 0.3, text: "Here are my sessions."),
                Cue(id: 1, time: 3.2, text: "I open one."),
            ])
    }

    @Test("Reads rows with no header row")
    func readsWithoutHeader() throws {
        let script = try CueScript.parse("1,One.\r\n2,Two.", format: .csv)
        #expect(script.cues.map(\.text) == ["One.", "Two."])
    }

    @Test("Reads quoted text with commas, quotes, and line breaks")
    func readsQuotedText() throws {
        let csv = "1,\"First, then \"\"second\"\".\"\n2,\"Two\nlines.\"\n3,Three."
        let script = try CueScript.parse(csv, format: .csv)
        #expect(script.cues.map(\.text) == ["First, then \"second\".", "Two\nlines.", "Three."])
    }

    @Test("Skips empty rows, and trims spaces in cells")
    func skipsEmptyRows() throws {
        let script = try CueScript.parse("time,text\n,,\n 1 , One. \n\n,\n", format: .csv)
        #expect(script.cues == [Cue(id: 0, time: 1, text: "One.")])
    }

    @Test("Reads a file with a byte order mark, as spreadsheets save it")
    func readsByteOrderMark() throws {
        let script = try CueScript.parse("\u{FEFF}time,text\n1,One.", format: .csv)
        #expect(script.cues.map(\.text) == ["One."])
    }

    @Test(
        "Gives the line where the row with the problem starts",
        arguments: [
            ("time,text", CueScriptError.noLines),
            ("1,\"Two\nlines.\"\nabc,Three.", .badTime(line: 3, value: "abc")),
            ("1,One.\ntime,text", .badTime(line: 2, value: "time")),
            ("1,One.\n2", .missingText(line: 2)),
            ("1,One.\n2,  ", .missingText(line: 2)),
            ("2,Two.\n1,One.", .outOfOrder(line: 2, time: 1, previous: 2)),
            ("1,One.\n2,\"Two.\n3,Three.", .unclosedQuote(line: 2)),
        ])
    func reportsProblems(csv: String, expected: CueScriptError) {
        #expect(throws: expected) {
            try CueScript.parse(csv, format: .csv)
        }
    }
}

@Suite("Script files")
struct ScriptFileTests {
    @Test(
        "Picks the format from the file name extension",
        arguments: [
            ("cues.csv", ScriptFormat.csv), ("cues.CSV", .csv), ("cues.tsv", .text),
            ("cues.txt", .text), ("cues", .text),
        ])
    func format(name: String, expected: ScriptFormat) {
        #expect(ScriptFormat(for: URL(fileURLWithPath: "/scripts/\(name)")) == expected)
    }

    @Test("Reads text and CSV files, and reports a file that it cannot read")
    func loadsFiles() throws {
        let folder = try TemporaryFolder()
        let text = folder.url.appendingPathComponent("cues.tsv")
        try Data("0.5\tHello.\n".utf8).write(to: text)
        #expect(try CueScript.load(from: text).cues.map(\.text) == ["Hello."])

        let csv = folder.url.appendingPathComponent("cues.csv")
        try Data("time,text\n0.5,\"Hello, again.\"\n".utf8).write(to: csv)
        #expect(try CueScript.load(from: csv).cues.map(\.text) == ["Hello, again."])

        let missing = folder.url.appendingPathComponent("missing.tsv")
        #expect {
            try CueScript.load(from: missing)
        } throws: { error in
            guard case .cannotRead(let file, _) = error as? CueScriptError else {
                return false
            }
            return file == "missing.tsv"
        }
    }
}
