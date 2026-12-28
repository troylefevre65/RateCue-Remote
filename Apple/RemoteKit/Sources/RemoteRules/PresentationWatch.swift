// SPDX-License-Identifier: GPL-3.0-only

/// Presentation Mode, for a device that shows what plays while nobody touches it.
///
/// A phone and a tablet count from the last touch until their screen goes out, and an Apple TV from the last one of its remote until its
/// screen saver comes, and until it goes to sleep. Whoever listens touches nothing. So the app holds that off while Music plays, and for
/// `lingers` after it did: choosing the next record is no reason for it. Then the device's own settings count again.
///
/// Once it has been left alone for a while, what plays is shown alone, without the controls. Any touch brings them back. It begins only
/// while Music plays, never over something that waits for an answer, and it stays through a pause.
///
/// The listener turns it on. Nothing of it is so before.
public final class PresentationWatch {
    private let clock: any RunningClock
    private let mayBegin: () -> Bool
    private let changed: () -> Void
    private var waiting: (any Pending)?

    /// True while the screen is kept on, and a screen saver and the sleep are held off.
    public private(set) var keepsOn = false
    /// True while what plays is shown alone.
    public private(set) var isAlone = false

    private var plays = false
    private var hasTrack = false
    /// When Music last played. Nil until it has.
    private var playedAt: Int?
    /// Since when it has been left alone with something to show.
    private var since = 0
    private var wasReady = false

    /// `mayBegin` is asked at the moment what plays would be shown alone. It is false while something lies over the app's screen, which the
    /// system may have put there. `changed` is called whenever the screen is to be another than before.
    public init(clock: any RunningClock, mayBegin: @escaping () -> Bool, changed: @escaping () -> Void) {
        self.clock = clock
        self.mayBegin = mayBegin
        self.changed = changed
    }

    /// What the listener chose.
    public var isOn = false { didSet { if isOn != oldValue { touched() } } }

    /// True while a page is open that is read along with the music, as the words of a track are. Nobody touches anything there either, so
    /// the screen is kept on as in Presentation Mode, whether that is turned on or not. Nothing else of it is so.
    public var follows = false { didSet { if follows != oldValue { look() } } }

    /// True where somebody may be reading: in a list, in Settings, or where Now Playing has something open. It takes longer there.
    public var reads = false { didSet { if reads != oldValue { look() } } }

    /// True while something on the screen waits for the listener, as digits that are to be typed at the Mac, or a Music that stands still.
    public var isHeld = false { didSet { if isHeld != oldValue { look() } } }

    /// How it stands with Music, as it is on show. With no connection there is no track.
    public func music(plays: Bool, hasTrack: Bool) {
        guard (plays, hasTrack) != (self.plays, self.hasTrack) else { return }
        if self.plays { playedAt = clock.tick() }
        (self.plays, self.hasTrack) = (plays, hasTrack)
        look()
    }

    /// The screen or the remote was touched, or something else says that somebody is there.
    public func touched() {
        since = clock.tick()
        end()
        look()
    }

    private func end() {
        guard isAlone else { return }
        isAlone = false
        changed()
    }

    /// Works out what is so now, and when to look again.
    private func look() {
        waiting?.cancel()
        waiting = nil
        let now = clock.tick()
        let before = (keepsOn, isAlone)
        let until = playedAt.map { $0 + Self.lingers }
        keepsOn = (isOn || follows) && (plays || until.map { now < $0 } ?? false)
        let stays = isOn && hasTrack && !isHeld
        if !stays { isAlone = false }
        // The wait begins once everything is there for it, and not with a touch from before.
        let ready = stays && plays
        if ready, !wasReady { since = now }
        wasReady = ready
        let wait = reads ? Self.waitsReading : Self.waits
        if ready, !isAlone, now >= since + wait {
            if mayBegin() { isAlone = true } else { since = now }
        }
        if (keepsOn, isAlone) != before { changed() }
        let next = [keepsOn && !plays ? until : nil, ready && !isAlone ? since + wait : nil].compactMap { $0 }.min()
        if let next { waiting = clock.after(next - now) { [weak self] in self?.look() } }
    }

    /// How long after Music last played the screen is kept on, in milliseconds.
    public static let lingers = 300_000

    /// How long it is left alone on Now Playing before what plays is shown alone, in milliseconds.
    public static let waits = 15_000

    /// The same where somebody may be reading.
    public static let waitsReading = 60_000
}
