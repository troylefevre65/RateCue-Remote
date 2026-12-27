// SPDX-License-Identifier: GPL-3.0-only
import Foundation

/// How a title Music reports compares with the one that was chosen.
public enum TitleMatch: String, Codable, Equatable, Sendable {
    /// The same text.
    case exact
    /// The same once case, accents, the kind of quotation mark, the spacing and pictures are set aside.
    case normalized
    case different
}

public enum Titles {
    /// The text with case, accents, the kind of quotation mark, extra spacing and pictures set aside.
    /// Nothing is cut from it: "Take Five (Live)" stays different from "Take Five". A picture inside
    /// a text is one character of it, U+FFFC, whatever it shows. Music's lists have one after the name
    /// of a track that Apple marks as clean or as explicit.
    public static func normalized(_ text: String) -> String {
        var folded = text.folding(options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive], locale: nil)
        for (from, to) in [("\u{FFFC}", " "), ("\u{2019}", "'"), ("\u{2018}", "'"), ("\u{201C}", "\""), ("\u{201D}", "\""),
                           ("\u{2010}", "-"), ("\u{2013}", "-"), ("\u{2014}", "-")] {
            folded = folded.replacingOccurrences(of: from, with: to)
        }
        return folded.split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }

    public static func compare(_ reported: String, _ chosen: String) -> TitleMatch {
        if reported == chosen { return .exact }
        return normalized(reported) == normalized(chosen) ? .normalized : .different
    }

    /// True when `shown` is what follows the name of a work in the title: all that comes after a
    /// colon and a space, or all of it but a bracket at the end.
    public static func followsTheWork(_ shown: String, in title: String) -> Bool {
        let shown = normalized(shown)
        let title = normalized(title)
        var rest = title[...]
        while let colon = rest.range(of: ": ") {
            rest = rest[colon.upperBound...]
            if rest == shown || rest.hasPrefix(shown + " (") || rest.hasPrefix(shown + " [") { return true }
        }
        return false
    }

    /// The seconds in a time as Music's lists write one, "4:21" or "1:02:03". Nil for any other text.
    public static func seconds(in text: String) -> Double? {
        let parts = text.split(separator: ":", omittingEmptySubsequences: false)
        guard (2...3).contains(parts.count), parts.allSatisfy({ (1...2).contains($0.count) && $0.allSatisfy(("0"..."9").contains) }),
              parts.dropFirst().allSatisfy({ $0.count == 2 }) else { return nil }
        return parts.reduce(0) { $0 * 60 + (Double($1) ?? 0) }
    }
}
