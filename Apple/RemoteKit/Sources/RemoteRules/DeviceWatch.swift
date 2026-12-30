// SPDX-License-Identifier: GPL-3.0-only

/// What is seen of a device that does not have the track's format, without a tap on the format. The listener chooses it in Settings.
public enum DeviceWay: String, CaseIterable, Sendable {
    /// A notice that stays until the two match, or until the listener puts it away.
    case stays
    /// A notice that goes by itself after a few seconds.
    case passes
    /// No notice, and a mark at the format alone. The two before it have the mark as well.
    case mark
    /// Neither.
    case nothing
}

/// What the listener chose: for a device that differs, and for one that RateCue has at another format on purpose.
public struct DeviceWays: Equatable, Sendable {
    public var differs: DeviceWay
    public var onPurpose: DeviceWay

    public init(differs: DeviceWay = .passes, onPurpose: DeviceWay = .mark) {
        self.differs = differs
        self.onPurpose = onPurpose
    }

    subscript(word: DeviceMatch) -> DeviceWay {
        switch word {
        case .differs: differs
        case .onPurpose: onPurpose
        case .matches: .nothing
        }
    }
}

/// Whether the device has the playing track's format, and what is seen without a tap where it has not: a mark at the format, and a
/// notice in RateCue's words.
///
/// Both the answer and the words are RateCue's, and the words always stand behind the tap on the format. RateCue has two answers for a
/// device at another format: that it differs, and that it does so on purpose. The listener chooses for each what is to be seen of it.
///
/// Nothing is seen until RateCue has given the one answer for `waits` without a break. At a change of track the device may be at the
/// other track's format for a moment, before the change or after it. When the one answer comes after the other, it has to stand anew.
///
/// Nor is anything seen while Music does not play, or where RateCue is not set to switch the device: whoever has that off has chosen the
/// device's format.
///
/// The helper sends a state when something is another than it was, so none comes because a time is up. `changed` is called then, and
/// whenever something else is seen for another reason than a state.
public final class DeviceWatch {
    /// What is seen without a tap: the mark for this word of RateCue's, and a notice in its words.
    public struct Shown: Equatable, Sendable {
        public let mark: DeviceMatch
        public var notice: String?

        public init(mark: DeviceMatch, notice: String? = nil) {
            self.mark = mark
            self.notice = notice
        }
    }

    private let clock: any RunningClock
    private let changed: () -> Void
    private var waiting: (any Pending)?
    private var state: RemoteState?

    /// RateCue's word on a device at another format, and since when it has given it.
    private var word: DeviceMatch?
    private var wordAt = 0
    /// RateCue's words with that, and since when it has given these.
    private var words: String?
    private var wordsAt = 0

    /// True from when a notice came in sight until it went.
    private var isUp = false
    /// Since when it has been in sight with these words. Nil while it is not.
    private var upAt: Int?
    /// The words of the notice that went last, by itself or by the listener's hand, and what they were of.
    private var away: (words: String, of: DeviceMatch)?

    /// What is seen now without a tap. Nil while there is nothing.
    public private(set) var shown: Shown?

    /// True while there is a notice that goes by itself.
    public var isPassing: Bool { shown?.notice != nil && shown.map { ways[$0.mark] } == .passes }

    public init(clock: any RunningClock, changed: @escaping () -> Void) {
        self.clock = clock
        self.changed = changed
    }

    /// What the listener chose. Whoever chooses anew is shown what is so now, also in words that went.
    public var ways = DeviceWays() {
        didSet {
            guard ways != oldValue else { return }
            (isUp, upAt, away) = (false, nil, nil)
            tell()
        }
    }

    /// True while Now Playing is in sight. The time of a notice runs only then, and one that nobody could see comes when it can be seen.
    public var inSight = false { didSet { tell() } }

    /// True while what stands behind the tap on the format is open there. A notice that goes by itself gives way to it: the words are
    /// in front of the listener, and have been read once it is closed.
    public var isOpen = false { didSet { tell() } }

    /// The listener has put the notice away.
    public func putAway() {
        guard isUp else { return }
        went()
        tell()
    }

    /// The app was left, or has another helper. What is so when it is come back to is news.
    public func forget() { away = nil }

    /// A state is on show. With nil there is no connection, and so none.
    public func state(_ state: RemoteState?) {
        let now = clock.tick()
        self.state = state
        let word = Self.word(state)
        if word != self.word {
            (self.word, wordAt) = (word, now)
            (words, isUp, upAt) = (nil, false, nil)
        }
        let said = word == nil ? nil : state?.device?.matchText
        if said != words {
            (words, wordsAt) = (said, now)
            // A notice in sight takes RateCue's new words at once, and has its time anew for them. One that is not has not been seen
            // with them.
            if upAt == nil { isUp = false } else { upAt = now }
        }
        if let away, !Self.staysAway(state, of: away.of) { forget() }
        look()
    }

    /// The words on show are not to be said again by a notice for now.
    private func went() {
        if let word, let words { away = (words, word) }
        (isUp, upAt) = (false, nil)
    }

    private func tell() { if look() { changed() } }

    /// Works out what is seen now, and when to look again with no state that says so. True when it is something else than before.
    @discardableResult private func look() -> Bool {
        waiting?.cancel()
        waiting = nil
        let now = clock.tick()
        let before = shown
        if !inSight { upAt = nil }
        let isOpen = isOpen && inSight
        shown = Self.shown(
            state, ways, since: now - wordAt, stood: now - wordsAt, up: upAt.map { now - $0 }, away: away?.words, open: isOpen
        )
        let passes = word.map { ways[$0] } == .passes
        if shown?.notice == nil {
            // Its time is over, or whoever has the rest of the format open has the words in front of them.
            if shown != nil, passes, upAt != nil || isOpen && now - wordsAt >= Self.waits { went() }
            (isUp, upAt) = (false, nil)
        } else if inSight {
            upAt = upAt ?? now
            if !isUp { (isUp, away) = (true, nil) }
        } else if !isUp {
            shown?.notice = nil
        }
        if word != nil {
            let times = [wordAt + Self.waits, wordsAt + Self.waits] + (passes ? upAt.map { [$0 + Self.lasts] } ?? [] : [])
            if let next = times.filter({ $0 > now }).min() { waiting = clock.after(next - now) { [weak self] in self?.tell() } }
        }
        return shown != before
    }

    /// How long RateCue has to give one answer before anything is seen of it, in milliseconds.
    public static let waits = 5_000

    /// How long a notice that goes by itself is in sight, in milliseconds.
    public static let lasts = 8_000

    /// RateCue's word on a device at another format than the track's. Nil where nothing is to be seen of one.
    private static func word(_ state: RemoteState?) -> DeviceMatch? {
        guard let state, state.music.player == .playing, let device = state.device, device.switching, device.matchText != nil else { return nil }
        return device.match == .matches ? nil : device.match
    }

    /// What is seen without a tap where RateCue has given its word on the device for `since` milliseconds, and its words with it for
    /// `stood`. `up` is how long a notice has been in sight with these words, and nil where none is. `away` are the words of the one
    /// that went last. While what stands behind the tap is `open`, no notice passes by. `lasts` is how long one that does is in sight.
    static func shown(
        _ state: RemoteState?, _ ways: DeviceWays, since: Int, stood: Int, up: Int?, away: String?, open: Bool, lasts: Int = DeviceWatch.lasts
    ) -> Shown? {
        guard let word = word(state), since >= waits, ways[word] != .nothing else { return nil }
        let isSaid = switch ways[word] {
        case .stays: up != nil || stood >= waits
        case .passes: !open && up.map { $0 < lasts } ?? (stood >= waits)
        case .mark, .nothing: false
        }
        let words = state?.device?.matchText
        return Shown(mark: word, notice: isSaid && words != away ? words : nil)
    }

    /// Whether the words of a notice that went stay away now that this state has come. `word` is RateCue's answer they were given with.
    /// While Music is paused RateCue gives none, and with no connection there is none. That is no news, and another answer is.
    static func staysAway(_ state: RemoteState?, of word: DeviceMatch) -> Bool { state?.device?.match.map { $0 == word } ?? true }

    /// What stands of the device behind the tap: its format on a line of its own, RateCue's words, or both.
    public struct Said: Equatable, Sendable {
        public var format: String?
        public var match: String?
    }

    /// What is said of the device behind the tap on the format. RateCue's words for a difference have the device's format in them, and
    /// stand alone then. While they are `noticed`, by a notice on show, they are not said here a second time.
    public static func behindTheTap(_ state: RemoteState, noticed: Bool) -> Said? {
        guard let device = state.device else { return nil }
        let format = FormatWords.device(device)
        guard !noticed, let match = device.matchText else { return Said(format: format) }
        return Said(format: match.contains(format) ? nil : format, match: match)
    }

    /// What is said of the device where what plays is shown alone, to be read from across the room with nothing to tap: RateCue's words,
    /// at any time, and also for a device that has the track's format. For one that has not they stand from when it is `seen` without a
    /// tap, since it may be so for a moment at a change of track. Until then its format stands, and so it does where RateCue has no words.
    public static func standingAlone(_ state: RemoteState, seen: Shown?) -> Said? {
        guard let device = state.device else { return nil }
        guard let match = device.matchText, seen != nil || device.match == .matches else { return Said(format: FormatWords.device(device)) }
        return Said(match: match)
    }
}
