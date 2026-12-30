// SPDX-License-Identifier: GPL-3.0-only

/// The play sequence the listener last asked for, as the screens show it: what was chosen, and what
/// the helper says is happening to it while it happens.
///
/// The helper accepts a `play` at once and then reports each stage in an event that names the request
/// by its `id`. A new choice takes the place of one under way, and what the helper still says of the
/// old one is dropped. The specification has a sequence end within 30 seconds and two more for each
/// track skipped, so one that has said nothing for longer than that is told so.
///
/// A playlist asked for shuffled is such a sequence, with the same stages. What differs is what is
/// said at its end, and of a helper that does not have the request.
///
/// A track asked to play after the one that plays is a choice too, and one with no stages: the helper
/// answers once, when it has taken the track or cannot, and that answer is its end.
///
/// It sends nothing. It is told what was asked and what came, and it says what to show.
public final class PlayWatch {
    /// What the screens show of the choice. `failed` is for the color of a warning.
    public struct Progress: Equatable, Sendable {
        public var title: String
        public var words: String
        public var failed: Bool
        public var underWay: Bool

        public init(title: String, words: String, failed: Bool, underWay: Bool) {
            self.title = title
            self.words = words
            self.failed = failed
            self.underWay = underWay
        }
    }

    /// One choice of the listener's. The same title chosen twice is two of them. `next` is true for a
    /// track to play after the one that plays, and `shuffled` for a playlist to be played in an order
    /// Music makes up.
    public final class Choice: Sendable {
        let title: String
        let next: Bool
        let shuffled: Bool

        init(_ title: String, next: Bool = false, shuffled: Bool = false) {
            self.title = title
            self.next = next
            self.shuffled = shuffled
        }
    }

    private let clock: any RunningClock
    private let changed: () -> Void

    /// Nil with nothing to show.
    public private(set) var progress: Progress?

    private var current: Choice?
    /// The `id` of the current choice's request, once it is sent.
    private var request: Int?
    private var ending: (any Pending)?

    /// `changed` is called whenever `progress` has been set.
    public init(clock: any RunningClock, changed: @escaping () -> Void) {
        self.clock = clock
        self.changed = changed
    }

    /// The listener chose something to play, by this name. It takes the place of any choice before it.
    /// `shuffled` is true for a playlist chosen to be played in an order Music makes up.
    public func choose(_ title: String, shuffled: Bool = false) -> Choice { begin(Choice(title, shuffled: shuffled)) }

    /// The listener chose a track to play after the one that plays, by this name. Nothing that plays is
    /// replaced by it. In this watch it takes the place of any choice before it, as every choice does.
    public func next(_ title: String) -> Choice { begin(Choice(title, next: true)) }

    private func begin(_ choice: Choice) -> Choice {
        current = choice
        request = nil
        show(choice, Says.playAsked, failed: false, underWay: true)
        return choice
    }

    /// The request was sent with this `id`, or with nil could not be sent.
    public func sent(_ choice: Choice, id: Int?) {
        guard choice === current else { return }
        if let id {
            request = id
        } else if progress?.underWay == true {
            // With no connection the answer has said so already.
            show(choice, Says.playNotConnected, failed: true, underWay: false)
        }
    }

    /// How the request itself ended. For a choice to play, done means only that the helper accepted it:
    /// the events follow. For a track to play next, done is the end: the helper has taken it.
    public func answered(_ choice: Choice, _ outcome: Outcome) {
        guard choice === current else { return }
        switch outcome {
        case .done:
            if choice.next { show(choice, Says.nextTaken, failed: false, underWay: false) }
        case let .refused(error):
            // A helper that does not know the request is said in the app's words, and any other refusal
            // in the helper's.
            let words = choice.next ? Says.notNext(error) : choice.shuffled ? Says.notShuffled(error) : error.message
            show(choice, words, failed: true, underWay: false)
        case .lost(connected: true):
            show(choice, choice.next ? Says.nextNoAnswer : Says.playNoAnswer, failed: true, underWay: false)
        case .lost:
            // One that was sent lost its connection before the answer: the helper may have begun.
            show(choice, request == nil ? Says.playNotConnected : lostWords(choice), failed: true, underWay: false)
        }
    }

    /// Up Next is being looked at for the track this choice put next. That the helper took it stays said
    /// meanwhile, so that what the look finds is read beside the track's name.
    public func looking(_ choice: Choice) {
        guard choice === current, choice.next, progress?.words == Says.nextTaken else { return }
        show(choice, Says.nextTaken, failed: false, underWay: false, stays: Self.lookStays)
    }

    /// What that look found. It is the end of the choice, as the helper's answer is where nothing is
    /// looked at.
    public func looked(_ choice: Choice, _ found: UpNextFound) {
        guard choice === current, choice.next, progress?.words == Says.nextTaken else { return }
        show(choice, Says.found(found), failed: false, underWay: false, stays: found == .missing ? Self.failureStays : Self.endStays)
    }

    /// The helper reported a stage. One for another request than the current choice's is dropped, and a
    /// track to play next has no stages.
    public func event(_ event: PlayEvent) {
        guard let choice = current, !choice.next, event.request == request, progress?.underWay == true else { return }
        // The station that is on already goes on. Nothing went wrong, and the helper's words say what
        // happened.
        let wentOn = event.stage == .failed && event.reason == Errors.musicWentOn
        // Another choice in this one's place is no fault either: somebody chose it.
        let failed = event.stage == .failed && event.reason != Errors.replaced && !wentOn
        show(
            choice, Says.stage(event, shuffled: choice.shuffled), failed: failed, underWay: !event.ends,
            // The words for the station are two sentences, and stay as long as a warning does.
            stays: failed || wentOn ? Self.failureStays : Self.endStays
        )
    }

    /// The connection is gone. A sequence under way is then never heard of again.
    public func lost() {
        guard let choice = current, progress?.underWay == true else { return }
        show(choice, lostWords(choice), failed: true, underWay: false)
    }

    /// Puts away what is shown, when the listener has read it.
    public func dismiss() {
        if progress?.underWay != true { clear() }
    }

    /// `stays` is how long the words are there once nothing more is awaited. With nil it is as long as
    /// an ending stays, or a failure.
    private func show(_ choice: Choice, _ words: String, failed: Bool, underWay: Bool, stays: Int? = nil) {
        ending?.cancel()
        progress = Progress(title: choice.title, words: words, failed: failed, underWay: underWay)
        ending = clock.after(underWay ? Self.quietFor : stays ?? (failed ? Self.failureStays : Self.endStays)) { [weak self] in
            guard let self else { return }
            ending = nil
            guard choice === current else { return }
            if underWay {
                show(choice, choice.next ? Says.nextNoAnswer : Says.playNoEnd, failed: true, underWay: false)
            } else {
                clear()
            }
        }
        changed()
    }

    /// What is said of a choice whose connection went after it was sent.
    private func lostWords(_ choice: Choice) -> String { choice.next ? Says.nextLost : Says.playLost }

    private func clear() {
        ending?.cancel()
        ending = nil
        current = nil
        request = nil
        guard progress != nil else { return }
        progress = nil
        changed()
    }

    /// A sequence that has said nothing for this long is taken to have been lost. In milliseconds, as
    /// every time here.
    public static let quietFor = 45_000

    /// How long the last stage stays on the screen after a sequence that ended well, and after one that
    /// did not or whose ending has more to read.
    public static let endStays = 4_000
    public static let failureStays = 15_000

    /// How long "Plays next." stays while Up Next is looked at. The look may be three askings, over some
    /// three seconds.
    public static let lookStays = 12_000
}
