// SPDX-License-Identifier: GPL-3.0-only

/// When Up Next is asked for, which answer counts, and what there is to show.
///
/// A track that was put next is to be seen to be next, without waiting to hear it begin. So what
/// matters most is the look right after such a choice, and `putNext` has it: it tells where the track
/// stands in Music's list.
///
/// Otherwise the list is asked for while Now Playing is in sight: a moment after the track has
/// changed, after Music's shuffle or repeat was, and after a connection was made. It is asked for
/// when Now Playing comes in sight and when the listener opens the list, unless the last answer is
/// seconds old. It is never asked for by the clock. A change somebody makes to the queue at the Mac
/// is therefore seen at the next of these and not before.
///
/// While a play sequence is under way nothing is asked: Music is being handed things and skipped
/// through them, and the helper is at work in it.
///
/// Music may take a moment to move its list on when a track begins. When an answer has the playing
/// track for its first line, that line is not shown, and the list is asked for once more. The second
/// answer is believed: the same track can be queued behind itself.
///
/// A helper built before the request says that it does not know it. There is then no line and no
/// list, and it is not asked again until there is a new connection.
public final class UpNextWatch {
    /// One asking of the helper.
    public struct Asking: Equatable, Sendable {
        let turn: Int
    }

    /// A track that was put next, while it is looked for.
    private struct Look {
        let title: String
        let artist: String
        let found: (UpNextFound) -> Void
        /// How many answers did not have the track.
        var misses = 0
    }

    /// What the state says of the playing track: the name of its picture, which changes with the
    /// track, and its names.
    private struct Playing: Equatable {
        let ref: String?
        let title: String
        let artist: String
    }

    /// The settings of Music's that change what comes.
    private struct Settings: Equatable {
        let shuffle: Bool?
        let repeats: MusicRepeat?
    }

    private let clock: any RunningClock
    private let busy: () -> Bool
    private let send: (Asking) -> Void
    private let changed: () -> Void

    /// What comes after the playing track. Nil until the helper has said, and after it has refused.
    public private(set) var listing: UpNextListing?
    /// Why there is no list, in words for the list's place. Nil with nothing to say.
    public private(set) var said: String?
    /// True while Music does not know the helper as one of its remotes, by the last answer. A passcode
    /// mends it, which is `PasscodeWatch`'s.
    public private(set) var notPaired = false
    /// True once the helper has said it does not know the request.
    public private(set) var older = false
    /// True once this helper has answered the request, with a list or with why there is none. There is
    /// then something to open.
    public private(set) var known = false
    /// True while an answer is on its way.
    public private(set) var asking = false

    private var isConnected = false
    private var playing: Playing?
    private var settings: Settings?
    private var lookers: Set<AnyHashable> = []
    private var look: Look?
    private var turn = 0
    private var pending: (any Pending)?
    /// True when something has changed since the list was last asked for.
    private var stale = true
    /// When the last answer came, by the running clock.
    private var cameAt: Int?
    /// True when the list is being asked for a second time, since the first answer had the playing
    /// track for its first line.
    private var twice = false

    /// `busy` is true while a play sequence is under way. `send` asks the helper, and how that ended is
    /// handed to `answered`. `changed` is called when an answer has been taken.
    public init(clock: any RunningClock, busy: @escaping () -> Bool, send: @escaping (Asking) -> Void, changed: @escaping () -> Void) {
        self.clock = clock
        self.busy = busy
        self.send = send
        self.changed = changed
    }

    /// Now Playing has come in sight, on the screen that `by` stands for.
    public func shown(by: AnyHashable) {
        if lookers.insert(by).inserted, lookers.count == 1 { opened() }
    }

    /// Now Playing on this screen has gone out of sight.
    public func hidden(by: AnyHashable) {
        lookers.remove(by)
        if !wanted { stop() }
    }

    /// The listener opened the list, or Now Playing came in sight: it is asked for, unless the last
    /// answer is seconds old.
    public func opened() {
        if !stale, let cameAt, clock.tick() - cameAt < Self.freshFor { return }
        // One that is due already comes when it is due: Music is left its moment after a change.
        if pending == nil, !asking { due(0) }
    }

    /// A connection was made. The helper behind it may be another build than the one that did not know
    /// the request.
    public func connected() {
        older = false
        isConnected = true
        stale = true
        due(Self.afterHello)
    }

    /// What the state says now. Told of every state, it asks for the list when the track or a setting
    /// is another than before.
    public func state(_ state: RemoteState) {
        let now = state.track.map { Playing(ref: $0.artwork, title: $0.title, artist: $0.artist) }
        let set = Settings(shuffle: state.music.shuffle, repeats: state.music.repeats)
        let moved = now != playing
        let reset = settings != nil && set != settings
        playing = now
        settings = set
        if moved {
            // An answer on its way was asked for while another track played.
            turn += 1
            asking = false
            twice = false
            // What was next plays now, and the rest has moved up. Anything else is another list.
            if let now, let next = listing?.lines.first, next.isNamed(now.title, by: now.artist) {
                listing = listing?.withoutFirst()
            } else {
                listing = nil
            }
        }
        if now == nil {
            // With nothing playing there is nothing to come after it.
            said = nil
            notPaired = false
            stale = true
            stop()
            end(.notRead)
        } else if moved || reset {
            stale = true
            // After a hello the first state is no change. What is due then is left as it is due.
            if pending == nil || cameAt != nil { due(Self.afterChange) }
        }
    }

    /// What this remote chose has ended, one way or the other, and the queue may be another.
    public func choiceEnded() {
        stale = true
        due(Self.afterChange)
    }

    /// Music has taken the helper for one of its remotes, so there is a list to be had.
    public func mended() {
        notPaired = false
        said = nil
        stale = true
        due(0)
    }

    /// The helper has taken a track to play next, one with these names. Music's list is asked for at
    /// once, whatever is in sight, and `found` is told once where the track stands in it.
    ///
    /// Music has such a track in its order some 600 ms after it was put there, and the helper's answer
    /// can come before that. So when the first answer does not have the track, the list is asked for a
    /// second later, and once more two seconds after that, before it is said to be missing.
    ///
    /// False when there is nothing to look at: `found` is then not told anything.
    @discardableResult
    public func putNext(_ title: String, by artist: String, found: @escaping (UpNextFound) -> Void) -> Bool {
        end(.notRead)
        stale = true
        guard !older, isConnected, playing != nil else { return false }
        look = Look(title: title, artist: artist, found: found)
        turn += 1
        asking = false
        twice = false
        due(0)
        return true
    }

    /// True while there is somebody to ask for: Now Playing is in sight, or a track that was put next
    /// is looked for.
    private var wanted: Bool { !lookers.isEmpty || look != nil }

    private func due(_ wait: Int) {
        guard wanted, !older, isConnected else { return }
        pending?.cancel()
        pending = nil
        if wait <= 0, !busy() { return ask() }
        pending = clock.after(wait <= 0 ? Self.looksAgain : wait) { [weak self] in
            self?.pending = nil
            self?.due(0)
        }
    }

    private func ask() {
        guard playing != nil else { return }
        turn += 1
        asking = true
        stale = false
        send(Asking(turn: turn))
    }

    /// Nothing is asked until something changes or somebody looks. What was due then is asked first.
    private func stop() {
        guard let due = pending else { return }
        due.cancel()
        pending = nil
        stale = true
    }

    /// How an asking ended. An answer to an older one is dropped.
    public func answered(_ asking: Asking, _ outcome: Outcome) {
        guard asking.turn == turn, self.asking else { return }
        self.asking = false
        cameAt = clock.tick()
        switch outcome {
        case let .done(reply):
            known = true
            notPaired = false
            if let came = reply.upNext { took(came) } else { refused(Says.noList) }
        case let .refused(error):
            notPaired = error.code == Errors.musicNotPaired
            if error.isUnknownRequest {
                older = true
                known = false
                stop()
                refused(nil)
            } else {
                known = true
                refused(error.message)
            }
        case let .lost(connected):
            stale = true
            // What was read before is of the same track, and stays. With no connection, the line at the
            // top of the screen says so.
            if listing == nil, connected { said = Says.unanswered(connected: true) }
            end(.notRead)
        }
        changed()
    }

    private func took(_ came: UpNextListing) {
        said = nil
        if !twice, let playing, let first = came.lines.first, first.isNamed(playing.title, by: playing.artist) {
            // Music has not moved its list on yet.
            twice = true
            listing = came.withoutFirst()
            due(Self.onceMore)
        } else {
            twice = false
            listing = came
        }
        guard let looked = look, let shown = listing else { return }
        if !shown.fromMusic {
            end(.notRead)
        } else if let place = shown.place(of: looked.title, by: looked.artist) {
            end(.at(place))
        } else if let playing, UpNextLine(title: looked.title, artist: looked.artist).isNamed(playing.title, by: playing.artist) {
            // It plays already. Nothing is left to look for.
            end(.notRead)
        } else if looked.misses == 2 {
            end(.missing)
        } else {
            look?.misses += 1
            due(looked.misses == 0 ? Self.onceMore : Self.aLastTime)
        }
    }

    private func refused(_ words: String?) {
        listing = nil
        twice = false
        said = words?.trimmed.nonEmpty
        end(.notRead)
    }

    private func end(_ found: UpNextFound) {
        guard let ended = look else { return }
        look = nil
        ended.found(found)
    }

    /// The connection is gone, and what was queued may change unseen.
    public func lost() {
        turn += 1
        isConnected = false
        asking = false
        twice = false
        listing = nil
        said = nil
        notPaired = false
        cameAt = nil
        stale = true
        stop()
        end(.notRead)
    }

    /// The helper is another, or there is none.
    public func forget() {
        lost()
        older = false
        known = false
        playing = nil
        settings = nil
    }

    /// How long after a track, or a setting of Music's, has changed the list is asked for. In
    /// milliseconds, as every time here.
    public static let afterChange = 1_000

    /// The same after a connection was made: the state, the picture and what is on the screen are asked
    /// for first.
    public static let afterHello = 2_000

    /// How long after an answer that Music may have given too early the list is asked for once more.
    public static let onceMore = 1_000

    /// How long after a second answer without a track that was put next it is looked for a last time.
    public static let aLastTime = 2_000

    /// How long is waited, again and again, for a play sequence to end.
    public static let looksAgain = 1_000

    /// An answer this young answers for the list that is opened, too.
    public static let freshFor = 5_000
}
