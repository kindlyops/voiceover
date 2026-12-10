import Foundation
import Testing
import VoiceoverCore

@Suite("Script parsing")
struct CueScriptTests {
    @Test("Reads each line as a time and a text")
    func readsLines() throws {
        let script = try CueScript.parse("0.3\tHere are my sessions.\n3.2\tI open one.\n")
        #expect(
            script.cues == [
                Cue(id: 0, time: 0.3, text: "Here are my sessions."),
                Cue(id: 1, time: 3.2, text: "I open one."),
            ])
    }

    @Test("Ignores blank lines, Windows line ends, a byte order mark, and spaces")
    func toleratesFormatting() throws {
        let text = "\u{FEFF} 1 \t  First.  \r\n\r\n   \n2\tSecond.\r\n"
        let script = try CueScript.parse(text)
        #expect(script.cues.map(\.text) == ["First.", "Second."])
        #expect(script.cues.map(\.time) == [1, 2])
        #expect(script.cues.map(\.id) == [0, 1])
    }

    @Test("Keeps a tab in the text after the first tab")
    func keepsLaterTabs() throws {
        let script = try CueScript.parse("1\tOne\ttwo")
        #expect(script.cues.first?.text == "One\ttwo")
    }

    @Test(
        "Gives the line number of the first problem",
        arguments: [
            ("", CueScriptError.noLines),
            ("\n  \n", .noLines),
            ("1\tOne.\n2 Two.", .missingTab(line: 2)),
            ("abc\tOne.", .badTime(line: 1, value: "abc")),
            ("-1\tOne.", .badTime(line: 1, value: "-1")),
            ("inf\tOne.", .badTime(line: 1, value: "inf")),
            ("nan\tOne.", .badTime(line: 1, value: "nan")),
            ("\tOne.", .badTime(line: 1, value: "")),
            ("1\t  ", .missingText(line: 1)),
            ("2\tTwo.\n\n1\tOne.", .outOfOrder(line: 3, time: 1, previous: 2)),
            ("2\tTwo.\n2\tAgain.", .outOfOrder(line: 2, time: 2, previous: 2)),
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
                == "Line 3 of the script starts at 1 s, which is not after the line before it "
                + "(2.5 s). Put the lines in time order.")
    }

    @Test("Reads a file, and reports a file that it cannot read")
    func loadsFiles() throws {
        let folder = try TemporaryFolder()
        let url = folder.url.appendingPathComponent("cues.tsv")
        try Data("0.5\tHello.\n".utf8).write(to: url)
        #expect(try CueScript.load(from: url).cues.map(\.text) == ["Hello."])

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
