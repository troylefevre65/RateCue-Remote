// SPDX-License-Identifier: GPL-3.0-only

/// Which picture goes with the playing track, and when the helper is asked for it.
///
/// The helper names the picture in the state, and the name changes when the track does. That is not
/// all there is to it. Music may have no picture yet for a track it streams, and it can give the
/// helper the picture of a track played before, under the new track's name, and go on giving it. So a
/// new track's picture is asked for again after a moment, and once more after that. A picture is
/// known by what is in it and not by its name alone. And the picture last shown is not shown for
/// another album: no picture is better than the wrong one.
///
/// The helper's state can also come without its track for a quarter of a second, when Music is slow
/// to answer the helper, and with the track back after it. A track that is gone and back has its
/// picture back with it, and is not asked about from the start: on one connection a track with a
/// picture is asked about three times and no more, however often it comes and goes.
///
/// And the helper can have no picture at all for a track that was already playing when the remote
/// connected, as it is when the device is woken in the middle of a track. Two things are done about
/// that. A track of the album whose picture was last shown, by the same artist, has that picture at
/// once: an album has one cover, and the picture then neither goes between two of its tracks nor is
/// missing on waking in a later one. And a track left with no picture on show is asked about again
/// now and then while it stays, in case Music comes to have one.
///
/// A picture is not asked for without need. The helper's question to Music for a library track's
/// picture can leave Music answering nobody for a minute, and a tap on Play then goes unsent. So a
/// track whose picture has come twice the same is settled, and a new connection asks nothing about
/// it. And the app keeps the last settled picture on the device, so that a track still current when
/// the app is started again has its picture with nothing asked either.
///
/// It holds no picture. It says when to ask, and whether what came is to be shown.
public final class PictureWatch {
    /// What a picture is of: the helper's name for it, and the track in words.
    public struct Of: Equatable, Sendable {
        public var ref: String
        public var title: String
        public var artist: String
        public var album: String

        public init(ref: String, title: String, artist: String, album: String) {
            self.ref = ref
            self.title = title
            self.artist = artist
            self.album = album
        }
    }

    /// One asking of the helper: for which track, and which asking of it this is, from 0.
    public struct Asking: Equatable, Sendable {
        public let of: Of
        public let attempt: Int
        let turn: Int
    }

    /// What becomes of the picture on show when the state's track is looked at.
    public enum Then: Sendable {
        /// The track is the one it was, and the picture stays as it is.
        case stays
        /// The picture on show is not this track's, or there is no track. It is taken away.
        case goes
        /// The picture last shown is this track's: the track is back, or it is another track of the
        /// same album. That picture is shown.
        case returns
    }

    /// The track last asked about: the askings made of it, its picture's mark once one was shown, and
    /// how many answers have brought that picture.
    private final class Known {
        let of: Of
        var asked: Int
        var mark: Int?
        var times: Int

        init(_ of: Of, asked: Int = 0, mark: Int? = nil, times: Int = 0) {
            self.of = of
            self.asked = asked
            self.mark = mark
            self.times = times
        }

        /// True once the picture has come twice the same: it is the track's, and Music has caught up.
        var settled: Bool { mark != nil && times >= settledAt }
    }

    /// A settled picture that the app kept from before it was started: its track by name and words, and
    /// its mark.
    private struct Kept {
        let ref: String
        let words: Int
        let mark: Int
    }

    /// The last picture shown for any track: the album it was shown for, and its mark.
    private struct Last {
        let album: String
        let artist: String
        let mark: Int

        /// True for a track of that same album. An album with no name is nobody's.
        func isOfTheAlbum(of: Of) -> Bool { !album.isBlank && album == of.album && artist == of.artist }
    }

    private let clock: any RunningClock
    private let ask: (Asking) -> Void

    private var current: Of?
    /// Counts the tracks seen, so that an answer is held against the seeing it was asked for.
    private var turn = 0
    /// The picture shown for `current`, by its mark. Nil when none is shown.
    private var shown: Int?
    private var known: Known?
    private var before: Last?
    private var kept: Kept?
    private var again: (any Pending)?

    public init(clock: any RunningClock, ask: @escaping (Asking) -> Void) {
        self.clock = clock
        self.ask = ask
    }

    /// The state has this track, or none. It says what becomes of the picture on show. A track not
    /// asked about before is asked about at once.
    @discardableResult
    public func track(_ of: Of?) -> Then {
        if of == current { return .stays }
        again?.cancel()
        again = nil
        current = of
        turn += 1
        shown = nil
        guard let of else { return .goes }
        let same = known.flatMap { $0.of == of ? $0 : nil } ?? restored(of) ?? Known(of)
        known = same
        // Its own picture, when one was shown for it. Failing that, its album's.
        shown = same.mark ?? before.flatMap { $0.isOfTheAlbum(of: of) ? $0.mark : nil }
        let then: Then = shown == nil ? .goes : .returns
        next(same)
        return then
    }

    /// The helper answered an asking, or no answer came. `mark` tells one picture from another, and is
    /// nil when none came. True when the picture that came is to be shown.
    @discardableResult
    public func answered(_ asking: Asking, mark: Int?) -> Bool {
        // An answer to an asking made before the track was last seen anew is nobody's.
        guard asking.turn == turn, let same = known else { return false }
        let show = takes(same, mark)
        // The picture on show, given again, is counted: twice the same and the track is settled. One
        // shown for the album's sake becomes the track's own at its first coming.
        if !show, mark != nil, mark == shown {
            same.times = same.mark == mark ? same.times + 1 : 1
            same.mark = mark
        }
        next(same)
        return show
    }

    /// The mark of this track's picture once it is settled, and nil until then. The app keeps a settled
    /// picture on the device.
    public func settled(_ of: Of) -> Int? { known.flatMap { $0.of == of && $0.settled ? $0.mark : nil } }

    /// The app has a settled picture from before it was started: of the track with this name and these
    /// `words`, with this mark. It is that track's until any other picture is shown. It is taken only
    /// before any track was seen, which is when the app starts.
    public func keep(ref: String, words: Int, mark: Int) {
        if known == nil, before == nil { kept = Kept(ref: ref, words: words, mark: mark) }
    }

    /// What was kept is another helper's, or nobody's.
    public func forgetKept() { kept = nil }

    /// The kept picture's track, as if it had been asked about and settled. Nil for any other track.
    private func restored(_ of: Of) -> Known? {
        guard let old = kept, old.ref == of.ref, old.words == Self.words(of: of) else { return nil }
        kept = nil
        before = Last(album: of.album, artist: of.artist, mark: old.mark)
        return Known(of, asked: Self.usedUp, mark: old.mark, times: Self.settledAt)
    }

    /// True when the picture with this mark is to be shown for the track, and it is then the one on
    /// show.
    private func takes(_ same: Known, _ mark: Int?) -> Bool {
        guard let mark, mark != shown else { return false }
        // The picture last shown, given again for another album, is Music not having caught up.
        if let before, before.mark == mark, before.album != same.of.album { return false }
        shown = mark
        same.mark = mark
        same.times = 1
        before = Last(album: same.of.album, artist: same.of.artist, mark: mark)
        // The picture the app kept is no longer the one last shown.
        kept = nil
        return true
    }

    /// There is a new connection. What was asked on the last one does not count against it: the track
    /// is asked about from the start, with its picture on show meanwhile. A settled track is not asked
    /// about at all: it has its picture, and the question goes to Music.
    public func anew() {
        guard let known else { return }
        known.asked = known.settled ? Self.usedUp : 0
    }

    /// The picture on show was asked for in a smaller size than it is drawn in from now on, and is asked
    /// for once more. A track with none on show is not: its next asking is in the new size.
    public func larger() {
        guard let known, current != nil, shown != nil else { return }
        again?.cancel()
        again = nil
        send(known, turn)
    }

    /// Makes the next asking of the track, if one is left: the first at once, the next two after their
    /// waits, and more after those only while no picture is on show.
    private func next(_ same: Known) {
        again?.cancel()
        again = nil
        let mine = turn
        let wait: Int
        switch same.asked {
        case 0:
            send(same, mine)
            return
        case ...Self.again.count: wait = Self.again[same.asked - 1]
        case ..<Self.most where shown == nil: wait = Self.later
        default: return
        }
        again = clock.after(wait) { [weak self] in
            guard let self else { return }
            again = nil
            if turn == mine { send(same, mine) }
        }
    }

    private func send(_ same: Known, _ mine: Int) {
        let attempt = same.asked
        same.asked += 1
        ask(Asking(of: same.of, attempt: attempt, turn: mine))
    }

    /// How long after an answer the helper is asked again, for the second and the third asking, in
    /// milliseconds.
    public static let again = [2_500, 8_000]

    /// How long after an answer the helper is asked again after those, while the track has no picture on
    /// show.
    public static let later = 20_000

    /// The most askings of one track on one connection: after four minutes without a picture it is left
    /// without.
    public static let most = 15

    /// How many answers with the same picture settle a track.
    public static let settledAt = 2

    /// The count of askings at which a track with a picture on show is asked about no more.
    private static let usedUp = again.count + 1

    /// A track's words as one number, by which a kept picture knows its track again. The name is left
    /// out. The number is written to a file, and is the same for the same words in every run.
    public static func words(of: Of) -> Int {
        // No text has the byte 0xFF in it, so the end of one part is never read as the next one's start.
        [of.title, of.artist, of.album].map { Array($0.utf8) }.joined(separator: [0xFF]).lastingHash
    }
}

extension Sequence<UInt8> {
    /// One number for these bytes, for what is written to a file and compared in a later run. Swift's
    /// own hash is another in every run. This is FNV-1a in 64 bits.
    var lastingHash: Int {
        Int(truncatingIfNeeded: reduce(0xCBF2_9CE4_8422_2325 as UInt64) { ($0 ^ UInt64($1)) &* 0x100_0000_01B3 })
    }
}
