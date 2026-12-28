// SPDX-License-Identifier: GPL-3.0-only
import Foundation

/// Whether a station plays, as far as the helper knows.
///
/// Music's scripting does not say it. So it is what a remote had the helper begin, until a remote chooses
/// something else or Music is closed. What somebody begins at the Mac itself is not seen: a station begun
/// there is not told of, and one that was left there is told of still, but for a playlist in shuffle.
///
/// The remotes go by it where Music's level is not known, before they have a song put next: `LouderNext`.
/// A wrong yes asks a question too many there, and nothing else.
public struct StationWatch: Sendable {
    /// How long Music has no track, in seconds, before the station is taken for ended. It has none for a
    /// moment as it goes from one track to another.
    static let endsAfter = 10.0

    private var isOn = false
    private var nothingSince: Double?

    public init() {}

    /// A remote's choice was carried out, and this is how it ended. One that was refused before does not come
    /// here.
    public mutating func chose(_ reference: ItemReference, _ failure: PlayFailure?) {
        // Music was sent nothing for an empty playlist, and goes on with what it had.
        guard failure != .emptyPlaylist else { return }
        nothingSince = nil
        guard case .station = reference else {
            isOn = false
            return
        }
        // Music goes on as it was when the station chosen is on already.
        if failure == nil || failure == .musicWentOnAsItWas { isOn = true }
    }

    /// Takes what a look at Music found, at `at` by the continuous clock.
    public mutating func take(_ now: NowPlaying, at: Double) {
        guard now.track == nil else {
            nothingSince = nil
            return
        }
        let since = nothingSince ?? at
        nothingSince = since
        if at - since >= Self.endsAfter { isOn = false }
    }

    /// Whether the track that a look found is a station's. Music's shuffle is off while one plays, whatever it was
    /// set to.
    public func plays(_ now: NowPlaying) -> Bool { isOn && now.track != nil && now.shuffle != true }

    /// Music is not open.
    public mutating func forget() {
        isOn = false
        nothingSince = nil
    }
}
