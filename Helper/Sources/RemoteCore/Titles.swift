// SPDX-License-Identifier: GPL-3.0-only
import Foundation

/// How a title Music reports compares with the one that was chosen.
public enum TitleMatch: String, Codable, Equatable, Sendable {
    /// The same text.
    case exact
    /// The same once case, accents, the kind of quotation mark and the spacing are set aside.
    case normalized
    case different
}

public enum Titles {
    /// The text with case, accents, the kind of quotation mark and extra spacing set aside. Nothing
    /// is cut from it: "Take Five (Live)" stays different from "Take Five".
    public static func normalized(_ text: String) -> String {
        var folded = text.folding(options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive], locale: nil)
        for (from, to) in [("\u{2019}", "'"), ("\u{2018}", "'"), ("\u{201C}", "\""), ("\u{201D}", "\""),
                           ("\u{2010}", "-"), ("\u{2013}", "-"), ("\u{2014}", "-")] {
            folded = folded.replacingOccurrences(of: from, with: to)
        }
        return folded.split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }

    public static func compare(_ reported: String, _ chosen: String) -> TitleMatch {
        if reported == chosen { return .exact }
        return normalized(reported) == normalized(chosen) ? .normalized : .different
    }
}
