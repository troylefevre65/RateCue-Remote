// SPDX-License-Identifier: GPL-3.0-only
import Foundation

/// What Music has lined up after the track that plays, the next one first. It is Music's own list,
/// and the helper adds nothing to it: a track that was put next is in it when Music has it there.
public struct UpNext: Equatable, Sendable {
    /// One track that is lined up. Its title is always there, though empty when Music gives none,
    /// and the rest where Music gives it.
    public struct Line: Equatable, Sendable {
        public var title: String
        public var artist: String
        public var album: String
        public var duration: Double?
        /// The name to ask `artwork` for its cover by, where the helper has one.
        public var artwork: String?
        /// Where Music has the track from. Nil where Music does not say, and it is not sent.
        public var origin: Origin?
        /// True for a track somebody put in Music's queue by itself, from a handset or at the Mac,
        /// and not with the album or the playlist it is from. Music does not say who did.
        public var putNext: Bool
        /// True for a track Music picked itself, to play when what was chosen has ended.
        public var autoplay: Bool

        public init(
            title: String, artist: String = "", album: String = "", duration: Double? = nil, artwork: String? = nil,
            origin: Origin? = nil, putNext: Bool = false, autoplay: Bool = false
        ) {
            self.title = title
            self.artist = artist
            self.album = album
            self.duration = duration
            self.artwork = artwork
            self.origin = origin
            self.putNext = putNext
            self.autoplay = autoplay
        }

        public var json: [String: Any] {
            var fields: [String: Any] = ["title": title]
            if !artist.isEmpty { fields["artist"] = artist }
            if !album.isEmpty { fields["album"] = album }
            if let duration { fields["duration"] = duration }
            if let artwork { fields["artwork"] = artwork }
            if putNext { fields["putNext"] = true }
            if autoplay { fields["autoplay"] = true }
            return fields
        }
    }

    /// Where the track of a line is from, by the numbers Music gives with it.
    public enum Origin: Equatable, Sendable {
        /// Apple Music's catalog: a track that is in no database of Music's, as a station's are.
        case catalog
        /// The library, by its database's number and the track's number there. `LibraryNumbers` has
        /// what Music knows of the track by them.
        case library(database: Int64, item: Int64)

        /// Reads what Music gives with a track, 16 bytes that hold four numbers. In the source of
        /// OwnTone, an open server that answers Apple's Remote app, they are a database, a list in
        /// it, a place there, and the track. In December 2026 Music 1.7.3 gave 0 for the first three
        /// with the tracks of a station and with those of an album of the catalog, and the fourth
        /// was a count: 1000 to 1007 for eight lines. A track of the library was not seen yet, so
        /// that nobody goes by this alone: `LibraryNumbers.has` looks at the words as well. Nil for
        /// anything that is neither of the two.
        init?(_ bytes: Data) {
            guard bytes.count == 16 else { return nil }
            let numbers = stride(from: 0, to: 16, by: 4).map { bytes.dropFirst($0).prefix(4).reduce(Int64(0)) { $0 << 8 | Int64($1) } }
            if numbers[0] > 0, numbers[3] > 0 {
                self = .library(database: numbers[0], item: numbers[3])
            } else if numbers[3] > 0, numbers[..<3].allSatisfy({ $0 == 0 }) {
                self = .catalog
            } else {
                return nil
            }
        }
    }

    /// The most lines a handset is given.
    public static let most = 50

    public var lines: [Line]
    /// True when Music has more lined up than is here.
    public var more: Bool

    /// Keeps the first `most` of `lines`, and says that there is more when there was.
    public init(lines: [Line], more: Bool = false) {
        self.lines = Array(lines.prefix(Self.most))
        self.more = more || lines.count > Self.most
    }

    /// `from` says whose list it is. It is Music's own, and a helper that could give only its own
    /// account of what it had Music line up would say so there.
    public var json: [String: Any] {
        ["from": "music", "more": more, "tracks": lines.map(\.json)]
    }
}

/// What reads Music's list of what comes next.
///
/// Music's scripting has none, so this is a way of its own to Music. It is asked on a queue of its
/// own, and changes nothing.
public protocol UpNextReading {
    func upNext() throws -> UpNext
}

/// What has Music go straight to a track further on in what it has lined up.
///
/// Music's scripting goes on by one track at a time, and plays a track of a playlist with nothing
/// after it. Apple's Remote app plays any line of Up Next, and Music goes on from there. So this is
/// Music's own Remote service again, and the one thing the helper has it do.
public protocol LinedUpPlaying {
    /// Whether Music takes that from the helper now. It is a question, and changes nothing.
    func canPlayFurtherOn() -> Bool
    /// Has Music play the track that stands `places` after the one that plays, 1 for the next one.
    /// What comes after that track stays lined up behind it. True when Music says that it takes it,
    /// and false when it says that it does not. It throws an `UpNextFailure` where there is no way
    /// to Music, or Music says nothing: `noAnswer`, after which it may have taken it all the same.
    func play(furtherOnBy places: Int) throws -> Bool
}

/// What makes the helper one of Music's remotes. Music tells what it plays next to those alone. It
/// lists the helper, and somebody at the Mac types the helper's passcode there.
public protocol MusicPairing: AnyObject {
    /// The four digits to type in Music. Each time it is opened they are others than the time before.
    var passcode: String { get }
    /// The name Music lists the helper under.
    var name: String { get }
    /// Makes the helper known to Music. `ended` is called once, from any queue: with true when
    /// Music was given the key it knows the helper by from then on, and with false when it came to
    /// nothing. It can be opened again once it was taken back.
    func open(ended: @escaping (Bool) -> Void) throws
    /// Takes it back, as soon as Music can bear that. `ended` is not called after it, and to take it
    /// back again does nothing.
    func close()
}

/// Why there is no list to give.
public enum UpNextFailure: Error, Equatable, Sendable {
    /// This helper was started with no way to Music's list.
    case notInThisHelper
    /// Music is not open at the Mac.
    case musicNotOpen
    /// Music does not take the helper for a remote of its own: they were not paired at that Mac, or
    /// Music has forgotten it.
    case notPaired
    /// Music gave no answer, or none that is known. The words are for the helper's log.
    case noAnswer(String)
}

extension RemoteError {
    /// What a failure to have Music's list is called on the wire, in words for a handset's screen.
    public init(_ failure: UpNextFailure) {
        switch failure {
        case .notInThisHelper:
            self.init(.upNextUnavailable, "This helper was started with no way to what Music plays next.")
        case .musicNotOpen:
            self.init(.musicNotRunning, "Music is not open on the Mac.")
        case .notPaired:
            self.init(.musicNotPaired, "Music at the Mac does not know the helper as a remote yet, so it does not say what plays next. The helper's setup at the Mac adds it.")
        case .noAnswer:
            self.init(.upNextUnavailable, "Music did not say what plays next.")
        }
    }
}

extension UpNext {
    /// Reads the answer of Music's Remote service to `playqueue-contents`. Nil when it is no such answer.
    ///
    /// The answer, `ceQR`, has one listing, `mlcl`. In it are the parts of the queue, under `ceQS`,
    /// and then the tracks. A part has its kind, `ceQk`, the place of its first track, `ceQi`, and
    /// how many it has, `ceQm`. The one that plays is at 0, those after it higher and those before it
    /// lower. A track has its place as well, `ceQI`, and there Music counts from one: the next track
    /// has 2 where its part begins at 1. So Music 1.7.3 answered at the Hi-Fi Mac on Dec 25, 2026. A
    /// track's title is `ceQn`, its artist `ceQr` and its album `ceQa`, and `astm` is how long it is,
    /// in thousandths of a second. `ceQs` says which track it is: `Origin` reads it.
    ///
    /// For a moment after something was chosen Music gives one track with no words at all, at a
    /// place that none of its parts has: for 0.7 seconds at the development Mac on Dec 25, 2026.
    /// It is no track that comes, and is left out.
    public init?(playQueueContents data: Data) {
        guard let answer = DMAP.items(in: data)?["ceQR"]?.items, let listing = answer["mlcl"]?.items else { return nil }
        let parts = (listing["ceQS"]?.items ?? []).compactMap { $0.code == "mlit" ? Part($0) : nil }
        var placed: [(place: Int64, line: Line)] = []
        for track in listing where track.code == "mlit" {
            guard let fields = track.items, let counted = fields["ceQI"]?.number, counted > 1 else { continue }
            let place = counted - 1
            let kind = parts.first { $0.holds(place) }?.kind
            let (title, artist, album) = (fields["ceQn"]?.text ?? "", fields["ceQr"]?.text ?? "", fields["ceQa"]?.text ?? "")
            // One that Music gives no title is kept where it has anything else, or a part of the
            // queue to be in, since it has its place in the order.
            if kind == nil, title.isEmpty, artist.isEmpty, album.isEmpty { continue }
            let duration = fields["astm"]?.number.flatMap { $0 > 0 ? Double($0) / 1_000 : nil }
            placed.append((place, Line(
                title: title, artist: artist, album: album, duration: duration, origin: fields["ceQs"].flatMap { Origin($0.body) },
                putNext: kind == Part.byHand, autoplay: kind == Part.pickedByMusic
            )))
        }
        placed.sort { $0.place < $1.place }
        let last = parts.filter { $0.first > 0 }.map { $0.first + $0.count - 1 }.max() ?? 0
        self.init(lines: placed.map(\.line), more: last > placed.last?.place ?? 0)
    }

    /// One part of Music's queue: a run of places, and what put the tracks there.
    ///
    /// Music 1.7.3 has six names for them in its program file: `hist` and `hiss` for what was played,
    /// `curr` for what plays, `manu` for what somebody put there by itself, `main` for what follows in
    /// what was chosen, and `auto` for what Music picks. They play in this order. `manu` was seen in
    /// an answer at the development Mac on Dec 25, 2026, with the track put there last as its first.
    /// A Music that is stopped gives no `curr`, and the rest as before.
    private struct Part {
        static let byHand = "manu"
        static let pickedByMusic = "auto"

        let kind: String
        let first: Int64
        let count: Int64

        init?(_ item: DMAP.Item) {
            guard let fields = item.items, let kind = fields["ceQk"]?.text, let first = fields["ceQi"]?.number,
                  let count = fields["ceQm"]?.number, count >= 0 else { return nil }
            self.kind = kind
            self.first = first
            self.count = count
        }

        func holds(_ place: Int64) -> Bool { place >= first && place < first + count }
    }
}
