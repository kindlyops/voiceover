/// Reads the start time of a script line.
public enum CueTime {
    /// Reads seconds (`3.2`), minutes and seconds (`0:03.2`), or hours, minutes, and seconds
    /// (`0:00:03.2`). The seconds can have a decimal part. After a colon, the seconds must be less
    /// than 60, and the minutes too when there are hours. It is nil for any other text.
    public static func parse(_ text: some StringProtocol) -> Double? {
        let parts = text.split(separator: ":", omittingEmptySubsequences: false)
        guard (1...3).contains(parts.count), let last = parts.last, let seconds = decimal(last)
        else {
            return nil
        }
        if parts.count > 1, seconds >= 60 {
            return nil
        }
        var total = seconds
        var unit = 60.0
        for (position, part) in parts.dropLast().reversed().enumerated() {
            guard let value = whole(part) else {
                return nil
            }
            let isMinutesBelowHours = position == 0 && parts.count == 3
            if isMinutesBelowHours, value >= 60 {
                return nil
            }
            total += Double(value) * unit
            unit *= 60
        }
        return total
    }

    /// Digits with one optional decimal point, for example `3`, `3.25`, or `.5`.
    private static func decimal(_ text: some StringProtocol) -> Double? {
        let points = text.filter { $0 == "." }.count
        guard points <= 1, text.contains(where: \.isASCIIDigit),
            text.allSatisfy({ $0.isASCIIDigit || $0 == "." })
        else {
            return nil
        }
        return Double(String(text))
    }

    private static func whole(_ text: some StringProtocol) -> Int? {
        guard !text.isEmpty, text.allSatisfy(\.isASCIIDigit) else {
            return nil
        }
        return Int(String(text))
    }
}

extension Character {
    var isASCIIDigit: Bool {
        isASCII && isNumber
    }
}
