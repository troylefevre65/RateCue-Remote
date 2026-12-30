// SPDX-License-Identifier: GPL-3.0-only

/// What is read out by itself, for whoever does not see the screen, of what plays and of the connection. It is what changed while the
/// app was on show. What there was as the app came on show is no news: it would be said in the place of the screen's own name.
public struct News: Equatable, Sendable {
    /// What was said to play in the state before this one. Nil where there was none.
    private var played: String?
    /// True while there is a connection.
    private var connected = false
    /// True from when the connection was said to be amiss until it has been said to be back.
    private var amiss = false

    public init() {}

    /// The names of a track that has begun, or why there is none any more. `chosen` is what the listener chose last: what becomes of
    /// that is said with its name, and the track is not named once more.
    public mutating func plays(_ state: RemoteState?, sinceClosed: Int? = nil, chosen: String? = nil) -> String? {
        let now = state.map { Says.playing($0, sinceClosed: sinceClosed) }
        defer { played = now }
        guard let played, let now, now != played else { return nil }
        return chosen != nil && chosen == state?.track.map(Says.named) ? nil : now
    }

    /// How the connection stands, in the `words` that are on show, where that is news: it is lost or cannot be made, or it is back
    /// after that was said. That the first one is being made and is there is none.
    public mutating func link(_ link: Link, _ words: String) -> String? {
        switch link {
        case .idle:
            (connected, amiss) = (false, false)
            return nil
        case .connected:
            defer { (connected, amiss) = (true, false) }
            return amiss ? words : nil
        case .looking(failures: 0, _) where !connected && !amiss && words == Says.link(link, helper: nil):
            return nil
        default:
            (connected, amiss) = (false, true)
            return words
        }
    }
}
