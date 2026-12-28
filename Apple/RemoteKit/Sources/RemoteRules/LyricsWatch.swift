// SPDX-License-Identifier: GPL-3.0-only

/// When the words of the track that plays are asked for, and what there is to show of them.
///
/// They are asked for while their page is open and at no other time, once for each track. What came is kept for the last tracks, so that
/// going back to one, or closing the page and opening it again, asks nothing.
///
/// A track is known by its title, its artist and its album as well as by the name of its picture. That name is a number of Music's, and
/// Music gives its numbers anew when it is opened again: what was kept under the name alone would then stand beside another song.
///
/// That no words are known for a track is no fault, and the page then waits for the next one. Where the asking itself failed it is made
/// again by itself, a few times and with a while between: nobody is to get up for it. Of a track that stands still the helper asks Music
/// nothing. That is no fault either, however long it lasts, and the track is asked for again once Music goes on.
///
/// A helper built before the request says that it does not know it, and is not asked again until there is a new connection, behind which
/// the helper may be another.
public final class LyricsWatch {
    /// One asking of the helper, for this track.
    public struct Asking: Equatable, Sendable {
        let of: PictureWatch.Of
        let turn: Int

        /// The name of the track's picture, by which the helper knows it.
        public var ref: String { of.ref }
    }

    public enum Shown: Equatable, Sendable {
        /// Nothing plays, or it is not known what.
        case nothing
        /// An answer is on its way.
        case asking
        /// No words are known for this track.
        case none
        case sheet(LyricsSheet)
        /// Why there are none, in words. `failed` is true for something that went wrong.
        case said(String, failed: Bool)

        public var sheet: LyricsSheet? { if case let .sheet(sheet) = self { sheet } else { nil } }

        /// What the page says in place of the track's words. Nil where it shows them, and where nothing plays, which is said elsewhere.
        public var inPlace: String? {
            switch self {
            case .nothing, .sheet: nil
            case .asking: "Asking for the lyrics\u{2026}"
            case .none: "No lyrics are known for this track."
            case let .said(words, _): words
            }
        }
    }

    private let clock: any RunningClock
    private let send: (Asking) -> Void
    private let changed: () -> Void

    /// The track that Music is on. Nil where it is on none.
    private var of: PictureWatch.Of?
    /// Whether Music plays it, or stands still.
    private var plays = false
    private var turn = 0
    private var underWay: Asking?
    /// What came for the last tracks, the newest last.
    private var kept: [(of: PictureWatch.Of, sheet: LyricsSheet?)] = []
    /// Why the present track has none, whether something went wrong, and how often it did.
    private var fault: (words: String, failed: Bool, times: Int)?
    private var again: (any Pending)?
    private var older = false

    public init(clock: any RunningClock, send: @escaping (Asking) -> Void, changed: @escaping () -> Void) {
        self.clock = clock
        self.send = send
        self.changed = changed
    }

    /// True while the page is open.
    public var isOpen = false {
        didSet {
            guard isOpen != oldValue else { return }
            fault = nil
            isOpen ? ask() : wait(nil)
        }
    }

    public var shown: Shown {
        guard let of else { return .nothing }
        if let had = kept.last(where: { $0.of == of }) { return had.sheet.map(Shown.sheet) ?? .none }
        if older { return .said(Self.olderHelper, failed: false) }
        if let fault { return .said(fault.words, failed: fault.failed) }
        return .asking
    }

    /// What Music is on now, as the state has it, and whether it plays. Without a connection there is no state, and so there is no track.
    public func track(_ of: PictureWatch.Of?, plays: Bool) {
        let goesOn = plays && !self.plays
        self.plays = plays
        if of != self.of {
            self.of = of
            underWay = nil
        } else if !goesOn {
            return
        }
        fault = nil
        ask()
    }

    private func ask() {
        wait(nil)
        guard isOpen, !older, underWay == nil, let of, !kept.contains(where: { $0.of == of }) else { return }
        turn += 1
        let asking = Asking(of: of, turn: turn)
        underWay = asking
        send(asking)
    }

    private func wait(_ time: Int?) {
        again?.cancel()
        again = time.map { clock.after($0) { [weak self] in self?.ask() } }
    }

    /// How an asking ended. One that a newer one has taken the place of still tells of its own track.
    public func answered(_ asking: Asking, _ outcome: Outcome) {
        let counts = asking == underWay
        if counts { underWay = nil }
        switch outcome {
        case let .done(reply):
            if let lyrics = reply.lyrics { keep(LyricsSheet(lyrics), for: asking.of) } else if counts { failed(Says.noList) }
        case let .refused(error) where error.isUnknownRequest: older = true
        // Music has gone on, and the state that says so is on its way.
        case let .refused(error) where error.code == Errors.wrongTrack: if counts { wait(Self.waits) }
        case let .refused(error) where error.code == Errors.musicNotPlaying: if counts { stands(error.message) }
        case let .refused(error): if counts { failed(error.message, after: error.retryAfter) }
        case .lost(connected: true): if counts { failed(Says.unanswered(connected: true)) }
        case .lost: break
        }
        changed()
    }

    private func keep(_ sheet: LyricsSheet?, for of: PictureWatch.Of) {
        kept.removeAll { $0.of == of }
        kept.append((of, sheet))
        if kept.count > Self.keeps { kept.removeFirst() }
    }

    private func failed(_ words: String, after seconds: Int? = nil) {
        let times = (fault?.times ?? 0) + 1
        fault = (words, true, times)
        if times < Self.tries { wait(max(Self.waits, (seconds ?? 0) * 1_000)) }
    }

    /// Music stands still, and is asked for nothing of the track. `track` has it asked for again once Music goes on. It may have gone on
    /// while the answer was on its way.
    private func stands(_ words: String) {
        fault = (words, false, 0)
        if plays { wait(Self.waits) }
    }

    /// There is a new connection. The helper behind it may be another build than the one that had no words. What plays is told after this.
    public func connected() { older = false }

    /// Another helper's words are not this one's.
    public func forget() {
        kept = []
        fault = nil
        older = false
        underWay = nil
        of = nil
        wait(nil)
    }

    /// For how many tracks what came is kept.
    static let keeps = 20
    /// How often one track is asked for when nothing comes of it.
    static let tries = 3
    /// How long after a try that failed the next one is made, in milliseconds.
    static let waits = 10_000

    static let olderHelper = "The helper on the Mac is older than this, and has no lyrics. A newer one does."
}

/// Which row stands in the middle: the one that is sung, or for a while the one that the listener went to.
public final class LyricsPlace {
    private let clock: any RunningClock
    private let changed: () -> Void
    private var waiting: (any Pending)?

    /// The row the listener went to. Nil while the page goes with the music.
    public private(set) var chosen: Int?

    public init(clock: any RunningClock, changed: @escaping () -> Void) {
        self.clock = clock
        self.changed = changed
    }

    /// The listener went on by so many rows, or back. It begins at the row that is sung, and before the first one at the top.
    ///
    /// With times it goes back to the music by itself once it has been left alone for `waits`. Words without times stay where they were
    /// put, since there is nothing to go back to.
    public func moved(by rows: Int, from sung: Int?, in sheet: LyricsSheet) {
        let to = min(max(0, (chosen ?? sung ?? 0) + rows), sheet.rows.count - 1)
        waiting?.cancel()
        waiting = sheet.isTimed ? clock.after(Self.waits) { [weak self] in self?.back() } : nil
        guard to != chosen else { return }
        chosen = to
        changed()
    }

    /// Back to the music: the listener chose the row, or another track plays.
    public func back() {
        waiting?.cancel()
        waiting = nil
        guard chosen != nil else { return }
        chosen = nil
        changed()
    }

    /// How long it is left alone before it goes back to the music, in milliseconds.
    public static let waits = 5_000
}
