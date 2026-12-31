// SPDX-License-Identifier: GPL-3.0-only

/// When the words of the track that plays are asked for, and what there is to show of them.
///
/// They are asked for while their page is open and at no other time, once for each track. What came is kept for the last tracks, so that
/// going back to one, or closing the page and opening it again, asks nothing.
///
/// A track is known by its title, its artist and its album as well as by the name of its picture. That name is a number of Music's, and
/// Music gives its numbers anew when it is opened again: what was kept under the name alone would then stand beside another song.
///
/// The helper has them from a service on the web, which is told what plays. So the listener is asked first, once on each device, and each
/// asking names the services that the listener has said yes to. Where it names none, the helper sends nothing out and says so, and the
/// page then has the question. What the helper has already it gives all the same.
///
/// That no words are known for a track is no fault, and the page then waits for the next one. Where the asking itself failed it is made
/// again by itself, a few times and with a while between: nobody is to get up for it. What still has none after that is asked for once
/// more when Music goes on after a pause. The helper asks Music for nothing, so the words come while Music stands still too.
///
/// A helper built before the request says that it does not know it, and is not asked again until there is a new connection, behind which
/// the helper may be another.
public final class LyricsWatch {
    /// One asking of the helper, for this track.
    public struct Asking: Equatable, Sendable {
        let of: PictureWatch.Of
        let turn: Int
        /// The services on the web that the helper may ask for it, by the listener's word.
        public let ask: [String]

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
        /// Whoever had the words says that nothing is sung in this track. `by` is its name for a program, where the helper gave it.
        case nothingSung(by: String?)
        case sheet(LyricsSheet)
        /// The words would come from a service on the web, and the listener has not said on this device that it may be asked.
        case leave
        /// Why there are none, in words. `failed` is true for something that went wrong.
        case said(String, failed: Bool)

        public var sheet: LyricsSheet? { if case let .sheet(sheet) = self { sheet } else { nil } }

        /// What the page says in place of the track's words. Nil where it shows them, and where nothing plays, which is said elsewhere.
        public var inPlace: String? {
            switch self {
            case .nothing, .sheet: nil
            case .asking: "Asking for the lyrics\u{2026}"
            case .none: "No lyrics are known for this track."
            case let .nothingSung(by): by == LyricsWatch.lrclib ? "LRCLIB has this track as one in which nothing is sung." : "This track is listed as one in which nothing is sung."
            case .leave: LyricsWatch.ofLRCLIB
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
    /// What came for the last tracks, the newest last: their words, that none are known, or that nothing is sung.
    private var kept: [(of: PictureWatch.Of, had: Shown)] = []
    /// True where the helper said that it would have to ask a service on the web, and this device named none.
    private var wantsLeave = false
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
            // A page that is opened again asks the helper again, and the listener again where the helper still has to ask.
            wantsLeave = false
            isOpen ? ask() : wait(nil)
        }
    }

    /// The services on the web that the listener has said the helper may ask, on this device. Every asking names them.
    public var asks: [String] = [] {
        didSet {
            guard asks != oldValue else { return }
            wantsLeave = false
            fault = nil
            // An asking that is under way named the old ones, and what is refused of it is not held against the new.
            underWay = nil
            ask()
        }
    }

    public var shown: Shown {
        guard let of else { return .nothing }
        if let had = kept.last(where: { $0.of == of }) { return had.had }
        if older { return .said(Self.olderHelper, failed: false) }
        if wantsLeave { return .leave }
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
        let asking = Asking(of: of, turn: turn, ask: asks)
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
            if let lyrics = reply.lyrics { keep(lyrics, for: asking.of) } else if counts { failed(Says.noList) }
        case let .refused(error) where error.isUnknownRequest: older = true
        // Music has gone on, and the state that says so is on its way.
        case let .refused(error) where error.code == Errors.wrongTrack: if counts { wait(Self.waits) }
        // Nothing was sent anywhere. Where this device named no service, the listener is asked. Where it named one, the helper has none of
        // that name, and its words say what it has.
        case let .refused(error) where error.code == Errors.lyricsNotAllowed:
            if counts, asking.ask.isEmpty { wantsLeave = true } else if counts { fault = (error.message, false, 0) }
        case let .refused(error): if counts { failed(error.message, after: error.retryAfter) }
        case .lost(connected: true): if counts { failed(Says.unanswered(connected: true)) }
        case .lost: break
        }
        changed()
    }

    private func keep(_ lyrics: Lyrics, for of: PictureWatch.Of) {
        let had: Shown = lyrics.isInstrumental ? .nothingSung(by: lyrics.from) : LyricsSheet(lyrics).map(Shown.sheet) ?? .none
        kept.removeAll { $0.of == of }
        kept.append((of, had))
        if kept.count > Self.keeps { kept.removeFirst() }
    }

    private func failed(_ words: String, after seconds: Int? = nil) {
        let times = (fault?.times ?? 0) + 1
        fault = (words, true, times)
        if times < Self.tries { wait(max(Self.waits, (seconds ?? 0) * 1_000)) }
    }

    /// There is a new connection. The helper behind it may be another build than the one that had no words. What plays is told after this.
    public func connected() { older = false }

    /// Another helper's words are not this one's.
    public func forget() {
        kept = []
        fault = nil
        wantsLeave = false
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

    /// The one service on the web that this app asks its listener about.
    public static let lrclib = "lrclib"
    /// The question to the listener, before the Mac tells that service what plays. The first answer is the one that is ready, and with
    /// it nothing is sent.
    public static let leaveTitle = "Get lyrics from LRCLIB?"
    public static let ofLRCLIB = "The lyrics come from LRCLIB, a free service on the web. While this page is open, the Mac sends it the title, artist, album and length of each track that plays, one of your own library too."
    public static let leaveAnswers = ["Not now", "Get lyrics"]
    /// What stands after the last line, at the owner's wish of Dec 31, 2026. It says whose the words are. It is no permission to show them,
    /// and nothing is to say that it is.
    public static let whoseOfLRCLIB = "Lyrics belong to their writers and publishers. Provided by LRCLIB, a community database. RateCue Remote claims no rights in them."
    /// What Settings says under the switch that takes the answer back, or gives it.
    public static let ofTheSwitch = "The lyrics come from LRCLIB, a free service on the web. With this on, the Mac sends it the title, artist, album and length of each track that plays while the lyrics are open here, one of your own library too. With it off, nothing new is looked up for this device. Lyrics that the Mac has already are shown either way."
}

/// Which row stands in the middle: the one that is sung, or for a while the one that the listener went to.
///
/// On a television the listener goes from row to row, and one of them is `chosen`. On a screen that is touched a finger moves the words
/// like any page, and they are `isMoved` until they go with the music again. The app for Android has the second half under the same name.
/// A television has them as moved too once the remote comes to them from the transport, and no row is chosen by that.
public final class LyricsPlace {
    private let clock: any RunningClock
    private let changed: () -> Void
    private var waiting: (any Pending)?

    /// The row the listener went to. Nil while the page goes with the music.
    public private(set) var chosen: Int?

    /// True from when a finger moved the words until they go with the music again.
    public private(set) var isMoved = false

    /// True while a finger is on them.
    public private(set) var isHeld = false

    /// The row that the listener put at the top of words without times. They do not move by themselves, so a page that is laid out anew,
    /// as when an iPad is turned, begins there again. Nil where nobody moved them, and with another track.
    public private(set) var top: Int?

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

    /// A finger has come down on the words, or has gone from them. While it is on them they stay under it, however long.
    public func held(_ on: Bool, isTimed: Bool) {
        guard on != isHeld else { return }
        isHeld = on
        if on {
            waiting?.cancel()
            waiting = nil
        } else if isMoved {
            waits(isTimed)
        }
        changed()
    }

    /// A finger has moved the words by some way, or they still go on from that. The time until they go back counts from the last of it.
    ///
    /// With times they go back to the music by themselves once they have been left alone for `waits`. Words without times stay where they
    /// were put, since there is nothing to go back to.
    public func moved(isTimed: Bool) {
        waits(isTimed)
        guard !isMoved else { return }
        isMoved = true
        changed()
    }

    /// Words without times were moved to where this row is at the top. Nothing is drawn by it, so nobody is told.
    public func stands(at row: Int?) { if let row { top = row } }

    /// The row at the top of a page that begins at `point` of all there is: the first that ends below it. `ends` has where each row ends.
    /// Nil where none does.
    public static func row(at point: Double, in ends: [Int: Double]) -> Int? { ends.filter { $0.value > point }.map(\.key).min() }

    private func waits(_ isTimed: Bool) {
        waiting?.cancel()
        waiting = isTimed && !isHeld ? clock.after(Self.waits) { [weak self] in self?.back() } : nil
    }

    /// Back to the music: the listener chose the row, or another track plays.
    public func back() {
        waiting?.cancel()
        waiting = nil
        top = nil
        guard chosen != nil || isMoved else { return }
        chosen = nil
        isMoved = false
        changed()
    }

    /// How long it is left alone before it goes back to the music, in milliseconds.
    public static let waits = 5_000
}
