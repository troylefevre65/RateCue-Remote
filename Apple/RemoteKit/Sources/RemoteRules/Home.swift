// SPDX-License-Identifier: GPL-3.0-only

/// What a line of Home is. A kind this build does not know is left out of its section.
public enum HomeKind: String, Sendable { case album, playlist, station }

/// One line of Apple Music's Home, as the helper gives it: an album, a playlist or a station that
/// Apple Music has picked for the listener whose account it is, or a station kept at the Mac.
///
/// It has a reference when the helper plays what it names, and none when it does not. Without one the
/// line is shown and not offered: a remote does not build a reference. With one, an album is opened
/// as an album found by a search is, and anything else is played at a tap.
public struct HomeLine: Hashable, Sendable {
    public var kind: HomeKind
    public var title: String
    /// An album's artist, or whose a playlist is. Empty where the helper gives none.
    public var by: String
    public var trackCount: Int?
    public var item: ItemReference?

    public init(kind: HomeKind, title: String, by: String = "", trackCount: Int? = nil, item: ItemReference? = nil) {
        self.kind = kind
        self.title = title
        self.by = by
        self.trackCount = trackCount
        self.item = item
    }

    /// True for a line the listener can choose.
    public var offered: Bool { item != nil }

    /// True for a line a tap opens, which is an album. What else is offered plays at a tap.
    public var opens: Bool { offered && kind == .album }

    /// The line as an album found by a search, for the screen that lists an album's tracks. Nil for
    /// anything else.
    public var album: Entry? {
        guard kind == .album, let item else { return nil }
        return Entry(kind: .album, title: title, artist: by, trackCount: trackCount, item: item)
    }

    /// Reads one line. Nil for a line with no title, or of a kind this build does not know.
    init?(_ fields: JSONObject) {
        guard let kind = fields.text("kind").flatMap(HomeKind.init(rawValue:)), let title = fields.text("title"), !title.isBlank else { return nil }
        self.init(
            kind: kind, title: title, by: fields.text("artist") ?? "", trackCount: fields.whole("trackCount").flatMap { $0 >= 0 ? $0 : nil },
            item: fields.part("item").map(ItemReference.init)
        )
    }
}

/// One part of Home, under the title Apple Music gives it. `reason` is what Apple Music says under a
/// title, where it says anything. Both are Apple Music's own words, passed on.
public struct HomeSection: Equatable, Sendable {
    public var title: String
    public var reason: String?
    public var lines: [HomeLine]

    public init(title: String, reason: String? = nil, lines: [HomeLine]) {
        self.title = title
        self.reason = reason
        self.lines = lines
    }
}

/// Home as the reply to `home` gives it: its sections, in the order the helper has them, and in
/// `note` what the helper says of the whole, where it says anything.
///
/// A helper that Apple gives no Home may still have a section of its own to give, such as the
/// stations kept at the Mac. It then says in `note` why Apple's part is missing.
public struct HomeListing: Equatable, Sendable {
    public var sections: [HomeSection]
    public var note: String?

    public init(sections: [HomeSection], note: String? = nil) {
        self.sections = sections
        self.note = note
    }

    /// How many lines there are, and how many of them the listener can choose.
    public var lines: Int { sections.reduce(0) { $0 + $1.lines.count } }
    public var offered: Int { sections.reduce(0) { $0 + $1.lines.filter(\.offered).count } }

    /// Nil when the answer has no list of sections. A section with no line this build can read is left
    /// out: a title over nothing says nothing.
    init?(_ fields: JSONObject) {
        guard let sent = fields.list("sections") else { return nil }
        self.init(sections: sent.compactMap { one in
            guard let section = one.asObject else { return nil }
            let lines = (section.list("items") ?? []).compactMap { $0.asObject.flatMap(HomeLine.init) }
            return lines.isEmpty ? nil : HomeSection(title: (section.text("title") ?? "").trimmed, reason: section.words("reason"), lines: lines)
        }, note: fields.words("note"))
    }
}
