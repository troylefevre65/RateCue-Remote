// SPDX-License-Identifier: GPL-3.0-only

/// Which part of what is queued a line of Up Next stands in.
public enum UpNextPart: Sendable {
    /// A track that Play Next put there, from this remote, from another or at the Mac. It plays before
    /// the rest goes on.
    case putNext
    /// What follows in the album, the playlist or whatever else Music was handed.
    case follows
    /// What Music picks by itself, for when the rest has played.
    case autoplay
}

/// One track that comes after the playing one, as the helper gives it. Of a line only the title is
/// sure to be there. It has no reference, so it is shown and not offered: a tap on it plays nothing.
public struct UpNextLine: Hashable, Sendable {
    public var title: String
    public var artist: String
    public var album: String?
    public var duration: Double?
    /// The helper's name for the line's cover, as a line of a list has one, where the helper has it.
    public var artwork: String?
    public var part: UpNextPart

    public init(title: String, artist: String = "", album: String? = nil, duration: Double? = nil, artwork: String? = nil, part: UpNextPart = .follows) {
        self.title = title
        self.artist = artist
        self.album = album
        self.duration = duration
        self.artwork = artwork
        self.part = part
    }

    /// Reads one line. One with no title is kept, since it takes a place in the order.
    init(_ fields: JSONObject) {
        self.init(
            title: fields.text("title") ?? "", artist: fields.text("artist") ?? "",
            album: fields.text("album").flatMap { $0.isBlank ? nil : $0 },
            duration: fields.number("duration").flatMap { $0 > 0 ? $0 : nil },
            artwork: Entry.coverName(fields),
            part: fields.flag("autoplay") == true ? .autoplay : fields.flag("putNext") == true ? .putNext : .follows
        )
    }

    /// True for a line with these names. Capitals and spaces do not count, and neither does an artist
    /// that one of the two does not name.
    func isNamed(_ title: String, by artist: String) -> Bool {
        guard self.title.plain == title.plain else { return false }
        let (mine, theirs) = (self.artist.plain, artist.plain)
        return mine == theirs || mine.isEmpty || theirs.isEmpty
    }
}

extension String {
    /// The words as they are held against others. Two that say the same are then the same, whichever way each
    /// came: from Music's state, from a line of Apple Music or from Up Next. Capitals do not count, and spaces
    /// of any kind and number are one plain space. A letter with its accent is one letter, whether it came as
    /// one character or as two, by the way Swift compares text.
    var plain: String { lowercased().split(whereSeparator: \.isWhitespace).joined(separator: " ") }
}

/// What comes after the playing track, the next one first, as the reply to `upNext` gives it.
///
/// `fromMusic` is true for Music's own list. It is false for the helper's account of what it had
/// Music line up, which a change made at the Mac makes wrong, and it is said which of the two is
/// shown. A word this build does not know is taken as the lesser of the two.
public struct UpNextListing: Equatable, Sendable {
    public var lines: [UpNextLine]
    public var more: Bool
    public var fromMusic: Bool

    /// The helper sends no more lines than this. What one sends beyond it is left out, and said to be
    /// there.
    public static let most = 50

    public init(lines: [UpNextLine], more: Bool = false, fromMusic: Bool = true) {
        self.lines = lines
        self.more = more
        self.fromMusic = fromMusic
    }

    /// Nil when the answer has no list of tracks.
    init?(_ fields: JSONObject) {
        guard let sent = fields.list("tracks") else { return nil }
        let lines = sent.compactMap { $0.asObject.map(UpNextLine.init) }
        self.init(lines: Array(lines.prefix(Self.most)), more: fields.flag("more") == true || lines.count > Self.most, fromMusic: fields.text("from") == "music")
    }

    /// The place of the first line with these names, counted from 1. Nil when no line has them.
    public func place(of title: String, by artist: String) -> Int? { lines.firstIndex { $0.isNamed(title, by: artist) }.map { $0 + 1 } }

    /// The list without its first line, once that is what plays. Nil when it had no other line. That is
    /// not to say that nothing comes: Music lines up some lists one track at a time, and has the next
    /// one when it is asked again.
    func withoutFirst() -> UpNextListing? {
        lines.count > 1 ? UpNextListing(lines: Array(lines.dropFirst()), more: more, fromMusic: fromMusic) : nil
    }
}

/// How it stands with the passcode that makes the helper one of Music's remotes, as the reply to
/// `musicPairing` gives it.
public struct Passcode: Equatable, Sendable {
    /// True while the helper waits for somebody to type the digits in Music.
    public var open: Bool
    /// True once Music has taken the helper by the passcode made last.
    public var added: Bool
    /// What to type, while it is open.
    public var digits: String?
    /// What Music lists the helper as, below Devices in its sidebar.
    public var name: String?
    /// For how many seconds more the digits count.
    public var seconds: Int?

    public init(open: Bool, added: Bool = false, digits: String? = nil, name: String? = nil, seconds: Int? = nil) {
        self.open = open
        self.added = added
        self.digits = digits
        self.name = name
        self.seconds = seconds
    }

    /// Nil when the answer does not say how it stands, or waits for digits that it does not have.
    init?(_ fields: JSONObject) {
        guard let open = fields.flag("open") else { return nil }
        let digits = fields.words("passcode")
        if open, digits == nil { return nil }
        self.init(open: open, added: fields.flag("added") == true, digits: digits, name: fields.words("name"), seconds: fields.whole("seconds"))
    }
}

/// What a look at Music's list after Play next has found.
public enum UpNextFound: Equatable, Sendable {
    /// Music's list has the track at this place, counted from 1.
    case at(Int)
    /// Music's list was read, three times over, and has no line with its names.
    case missing
    /// Music's list was not read, or it was the helper's own account, which says nothing of what Music
    /// did.
    case notRead
}
