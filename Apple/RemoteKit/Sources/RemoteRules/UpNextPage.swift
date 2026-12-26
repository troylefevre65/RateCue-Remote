// SPDX-License-Identifier: GPL-3.0-only

/// One row of the opened list.
public enum UpNextRow: Equatable, Sendable {
    /// Words over the lines, about all of them.
    case note(String)
    /// The heading over the lines of one part, and what there is to say of that part.
    case title(String, reason: String? = nil)
    /// One track that comes.
    case line(UpNextLine)
    /// Words after the last line.
    case last(String)
}

/// What stands in the list's place while it has no line.
public struct UpNextInstead: Equatable, Sendable {
    public var words: String
    /// What is to be typed in Music, under the words and large.
    public var digits: String?
    /// Under the digits: what not to do in Music once they are typed, and how long they count.
    public var after: String?
    /// What a button under the words says. It asks for such digits.
    public var offer: String?

    public init(_ words: String, digits: String? = nil, after: String? = nil, offer: String? = nil) {
        self.words = words
        self.digits = digits
        self.after = after
        self.offer = offer
    }
}

/// What the opened list shows, and in which order.
public enum UpNextPage {
    /// The rows of a list, in the order the helper gave its lines. A heading stands where a part
    /// begins. What simply follows has one only where tracks were put before it: a list with nothing
    /// put next begins with its first track. Empty when there is no line to show, and `instead` then
    /// has the words for the list's place.
    public static func rows(_ listing: UpNextListing?, repeats: MusicRepeat? = nil) -> [UpNextRow] {
        guard let listing, !listing.lines.isEmpty else { return [] }
        var rows: [UpNextRow] = []
        if repeats == .one { rows.append(.note(Says.oneRepeats)) }
        if !listing.fromMusic { rows.append(.note(Says.helpersAccount)) }
        var before: UpNextPart?
        for line in listing.lines {
            if line.part != before {
                switch line.part {
                case .putNext: rows.append(.title(Says.putNext))
                case .follows: if before != nil { rows.append(.title(Says.afterThose)) }
                case .autoplay: rows.append(.title(Says.autoplay, reason: Says.autoplayWhy))
                }
                before = line.part
            }
            rows.append(.line(line))
        }
        if listing.more { rows.append(.last(Says.moreUpNext)) }
        return rows
    }

    /// What stands in the list's place when it has no line. Nil when it has one. `passcode` is how it
    /// stands with the passcode while Music does not know the helper, and nil otherwise.
    public static func instead(
        _ listing: UpNextListing?, said: String?, repeats: MusicRepeat? = nil, passcode: PasscodeWatch.Shown? = nil
    ) -> UpNextInstead? {
        guard let listing else {
            return switch passcode {
            case nil: UpNextInstead(said ?? Says.asking)
            case .nothing?: UpNextInstead(Says.musicDoesNotKnow, offer: Says.showPasscode)
            case .asked?: UpNextInstead(Says.asking)
            case let .digits(digits, name, minutes)?: UpNextInstead(Says.typeIt(name), digits: digits, after: Says.onceTyped(minutes))
            case .ranOut?: UpNextInstead(Says.passcodeRanOut, offer: Says.showAnotherPasscode)
            case let .failed(words)?: UpNextInstead(words, offer: Says.showPasscode)
            }
        }
        guard listing.lines.isEmpty else { return nil }
        return UpNextInstead(repeats == .one ? Says.nothingButThis : Says.nothingUpNext)
    }
}
