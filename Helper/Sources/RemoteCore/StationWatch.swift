// SPDX-License-Identifier: GPL-3.0-only
import Foundation

/// Whether a station plays, as far as the helper knows.
///
/// Music's scripting does not say it. So it is what a remote had the helper hand to Music, until something
/// else goes there or Music is closed. What somebody begins at the Mac itself is not seen: a station begun
/// there is not told of, and one that was left there is told of still, but for a playlist in shuffle.
///
/// The remotes go by it where Music's level is not known, before they have a song put next: `LouderNext`.
/// A wrong yes asks a question too many there, and nothing else.
public struct StationWatch: Sendable {
    /// How long Music has no track, in seconds, before the station is taken for ended. It has none for a
    /// moment as it goes from one track to another.
    static let endsAfter = 10.0
    /// The same for a station that has not begun yet. One took 9.2 seconds to on Dec 30, 2026, just after a restart
    /// of the Mac. One that never begins has a question asked too often, and no more.
    static let beginsWithin = 60.0

    /// How long a station's track is played, in seconds, before the level that RateCue gives is taken for its own.
    ///
    /// For 0.3 seconds after a track of a station began, RateCue gave 100%, which may have been the track before's,
    /// then none, then 124%: seen at the Hi-Fi Mac on Dec 31, 2026. And a station's track can begin at full level and
    /// be turned down some way in, 1.4 seconds at the most the three times that was seen. A remote that is told of 100
    /// has a song put next without asking, and the music can get louder at once. The 2 seconds are a margin.
    private let levelSettlesAfter: Double

    private var isOn = false
    /// The track that plays, and since when it was seen.
    private var track: TrackInfo?
    private var trackSince = 0.0
    /// Music has had a track since the link went out.
    private var hasBegun = false
    private var nothingSince: Double?

    public init(levelSettlesAfter: Double = 2) { self.levelSettlesAfter = levelSettlesAfter }

    /// A remote's choice goes to Music. `PlayStage.starting` is that moment: right before a station's link, and
    /// beside the stop that comes before anything else. A choice that ends earlier, as one of an empty playlist
    /// does, sent Music nothing that changes what plays, and does not come here.
    ///
    /// How the choice ends is not asked. Music can begin a station after the helper has left off waiting for
    /// it, since a remote sent something else meanwhile or the time was up. Until Dec 30, 2026 the remotes were
    /// not told of such a station.
    public mutating func goesToMusic(_ reference: ItemReference) {
        nothingSince = nil
        hasBegun = false
        isOn = if case .station = reference { true } else { false }
    }

    /// Takes what a look at Music found, at `at` by the continuous clock.
    public mutating func take(_ now: NowPlaying, at: Double) {
        if let track = now.track, self.track?.isTheSame(as: track) != true { trackSince = at }
        track = now.track
        guard now.track == nil else {
            nothingSince = nil
            hasBegun = true
            return
        }
        let since = nothingSince ?? at
        nothingSince = since
        if at - since >= (hasBegun ? Self.endsAfter : Self.beginsWithin) { isOn = false }
    }

    /// Whether the track that a look found is a station's. Music's shuffle is off while one plays, whatever it was
    /// set to.
    public func plays(_ now: NowPlaying) -> Bool { isOn && now.track != nil && now.shuffle != true }

    /// Whether the level that RateCue gives may still be another track's, or one from before Music turned this one
    /// down. The remotes are told of none then, and ask before a song is put next.
    public func levelIsUnsettled(at now: Double) -> Bool { isOn && track != nil && now - trackSince < levelSettlesAfter }

    /// Music is not open.
    public mutating func forget() {
        isOn = false
        nothingSince = nil
        track = nil
    }
}
