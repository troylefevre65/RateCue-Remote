// SPDX-License-Identifier: GPL-3.0-only

/// The protocol's times: ISO 8601 in UTC, with or without a fraction of a second.
public enum Stamp {
    /// Milliseconds since 1970 in UTC, or nil when `text` is not a time in the protocol's form.
    public static func millis(_ text: String?) -> Int? {
        guard let bytes = text.map({ Array($0.utf8) }), bytes.count >= 20, bytes.last == UInt8(ascii: "Z") else { return nil }
        func digits(_ from: Int, _ count: Int) -> Int? {
            var value = 0
            for byte in bytes[from..<from + count] {
                guard byte >= UInt8(ascii: "0"), byte <= UInt8(ascii: "9") else { return nil }
                value = value * 10 + Int(byte - UInt8(ascii: "0"))
            }
            return value
        }
        for (place, mark) in [(4, "-"), (7, "-"), (10, "T"), (13, ":"), (16, ":")] where bytes[place] != mark.utf8.first { return nil }
        guard let year = digits(0, 4), let month = digits(5, 2), let day = digits(8, 2), let hour = digits(11, 2),
              let minute = digits(14, 2), let second = digits(17, 2),
              (1...12).contains(month), (1...31).contains(day), hour <= 23, minute <= 59, second <= 60 else { return nil }
        var thousandths = 0
        if bytes.count > 20 {
            let count = bytes.count - 21
            guard bytes[19] == UInt8(ascii: "."), (1...9).contains(count), digits(20, count) != nil else { return nil }
            for place in 0..<3 { thousandths = thousandths * 10 + (place < count ? Int(bytes[20 + place] - UInt8(ascii: "0")) : 0) }
        }

        // Days since 1970-01-01, counted in 400-year eras that begin on March 1.
        let shifted = month <= 2 ? year - 1 : year
        let era = shifted / 400
        let yearOfEra = shifted - era * 400
        let dayOfYear = (153 * (month + (month > 2 ? -3 : 9)) + 2) / 5 + day - 1
        let dayOfEra = yearOfEra * 365 + yearOfEra / 4 - yearOfEra / 100 + dayOfYear
        let days = era * 146_097 + dayOfEra - 719_468
        return ((days * 24 + hour) * 60 + minute) * 60_000 + second * 1_000 + thousandths
    }
}
