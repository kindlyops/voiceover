/// One row of a CSV file.
struct CSVRow: Equatable {
    /// The line where the row starts, from 1.
    let line: Int
    let cells: [String]
}

/// Reads comma-separated values as RFC 4180 describes them. A cell that starts with a double
/// quote can have commas, line breaks, and doubled double quotes (`""`) in it.
struct CSVReader {
    private var rows: [CSVRow] = []
    private var cells: [String] = []
    private var cell = ""
    private var isQuoted = false
    private var line = 1
    private var rowLine = 1

    /// The rows of a CSV text.
    static func rows(in text: String) throws(CueScriptError) -> [CSVRow] {
        var reader = CSVReader()
        let characters = Array(text)
        var index = 0
        while index < characters.count {
            let next = index + 1 < characters.count ? characters[index + 1] : nil
            index += reader.read(characters[index], next: next)
        }
        if reader.isQuoted {
            throw .unclosedQuote(line: reader.rowLine)
        }
        reader.endRow()
        return reader.rows
    }

    /// Reads one character, and gives the number of characters that it used.
    private mutating func read(_ character: Character, next: Character?) -> Int {
        if isQuoted {
            return readQuoted(character, next: next)
        }
        switch character {
        case "\"" where cell.isEmpty:
            isQuoted = true
        case ",":
            endCell()
        case _ where character.isNewline:
            endRow()
            line += 1
            rowLine = line
        default:
            cell.append(character)
        }
        return 1
    }

    private mutating func readQuoted(_ character: Character, next: Character?) -> Int {
        if character == "\"" {
            if next == "\"" {
                cell.append("\"")
                return 2
            }
            isQuoted = false
            return 1
        }
        if character.isNewline {
            line += 1
        }
        cell.append(character)
        return 1
    }

    private mutating func endCell() {
        cells.append(cell)
        cell = ""
    }

    private mutating func endRow() {
        endCell()
        if cells != [""] {
            rows.append(CSVRow(line: rowLine, cells: cells))
        }
        cells = []
    }
}
