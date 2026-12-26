// SPDX-License-Identifier: GPL-3.0-only

/// One row of the start page: what the Apple Music place shows while nothing is searched for.
public enum StartRow: Equatable, Sendable {
    /// A few words at the head, about the lines under them: that what is dimmed is not played.
    case note(String)
    /// A title over lines. Over a section of Home it is Apple Music's, with what Apple Music says of the
    /// section under it where it says anything. Over the listener's playlists it is the app's.
    case title(String, reason: String? = nil)
    /// A line of Home. One the helper gave a reference for is chosen at a tap.
    case line(HomeLine)
    /// A playlist of the listener's own. A tap opens it, as in the list of playlists.
    case own(Entry)
    /// The words at the page's end: why there is no Home on it. With `asks`, a tap asks the helper
    /// whether there is one now.
    case last(String, asks: Bool)
}

/// The start page: where a listening session is begun from the remote, away from the Mac.
///
/// The search field stands over it, and the place says how to search before anything else, for
/// searching is what the place is for. Under that the page has what there is to begin with. Home's
/// sections come first, as the helper gives them and in its order: a section of the helper's own, such
/// as the listener's stations, is one of them and is shown like any other. The listener's own playlists
/// come after, under a title of the app's.
///
/// Apple may give the helper no Home, and a helper may have Home turned off. Why there is none is said
/// once, at the page's end, in small plain words: it is no fault of the page, and nothing that is on
/// the page waits for it. Under the search field the same words would be read as something being wrong
/// with the search.
public enum StartPage {
    /// The page's rows. `home` is what the helper gave, or nil. `playlists` are the listener's own,
    /// under `playlistsTitle`. `why` says why there is no Home, where there is none and that is no
    /// fault, and `asks` is true when the helper can be asked again about it.
    public static func rows(home: HomeListing?, playlists: [Entry], playlistsTitle: String, why: String?, asks: Bool) -> [StartRow] {
        var rows: [StartRow] = []
        if let home, home.offered < home.lines { rows.append(.note(Says.homeNotAll)) }
        for section in home?.sections ?? [] {
            // A section that Apple Music gave no words for has its lines, and nothing over them. With no
            // title, what Apple Music says of the section stands where the title would.
            if !section.title.isEmpty {
                rows.append(.title(section.title, reason: section.reason))
            } else if let reason = section.reason {
                rows.append(.title(reason))
            }
            rows += section.lines.map { .line($0) }
        }
        if !playlists.isEmpty {
            rows.append(.title(playlistsTitle))
            rows += playlists.map { .own($0) }
        }
        if let why = why?.trimmed.nonEmpty { rows.append(.last(why, asks: asks)) }
        return rows
    }
}

/// When the start page asks the helper for the listener's playlists.
///
/// The helper keeps no copy of that list. It asks Music each time, and Music has taken 1.6 seconds over
/// twelve playlists. A tap of the listener's that comes meanwhile waits behind the question, and the
/// first tap after the app is opened is the one that matters most. So the start page shows the playlists
/// the app had last, which `KeptPlaylists` keeps on the device, and asks only when it has none or they
/// are ten minutes old. Then it asks some seconds after the hello and after a command of the listener's,
/// and not while a choice is under way. The list of playlists itself asks each time it comes in front.
///
/// Since helper 0.3.11 the list is read a column at a time, and Music takes 0.27 seconds over the same
/// twelve. The wait stays, as in the app for Android: Music still counts each playlist's tracks by itself,
/// so that two hundred would take 3.4 seconds. And with the playlists that are kept, only the first
/// opening after a pairing has none to show meanwhile.
public enum StartAsking {
    /// How long the playlists on the start page answer before the helper is asked again. In milliseconds,
    /// as every time here.
    public static let keptFor = 600_000

    /// How long after the hello the helper is first asked.
    public static let afterHello = 5_000

    /// How long after a command of the listener's it is asked.
    public static let afterCommand = 5_000

    /// How long until the page looks again while a choice of the listener's is under way.
    public static let lookAgain = 2_000

    /// How long the start page waits before it asks: 0 to ask now, and nil to ask nothing and wait for
    /// nothing. After a wait the page looks again, since a tap may have come.
    ///
    /// `have` is true with playlists to show, and `age` is how long ago they came, by the device's time
    /// of day, which is nil when that is not known. `sinceHello` is how long the connection has stood,
    /// and nil with none. `sinceCommand` is how long ago the listener last had the helper do something,
    /// and nil when that was never. `busy` is true while a choice is under way.
    public static func wait(have: Bool, age: Int?, sinceHello: Int?, sinceCommand: Int?, busy: Bool) -> Int? {
        // With no connection there is nobody to ask. The page looks again when there is one.
        guard let sinceHello else { return nil }
        // A time of day set back makes an age below nothing, and such a list is taken as old.
        if have, let age, (0..<keptFor).contains(age) { return nil }
        if busy { return lookAgain }
        // The longer of the two waits is the one that counts.
        return max(0, afterHello - sinceHello, sinceCommand.map { afterCommand - $0 } ?? 0)
    }
}
