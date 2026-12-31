// SPDX-License-Identifier: GPL-3.0-only
import Foundation

/// What the app says in words about the state it is in. They are the words of the app for Android,
/// so that two remotes of one Mac say the same.
///
/// A warning that is RateCue's is given in RateCue's words as far as the protocol carries them.
/// Nothing here says anything about a format: that is `RemoteState.Format.text`, which is RateCue's
/// and is shown as it comes.
public enum Says {
    /// Between an artist and an album, as Apple's own Remote has it: a long dash.
    static let between = " \u{2014} "

    /// The connection, in a line. `helper` is the helper's name from pairing.
    public static func link(_ link: Link, helper: String?) -> String {
        switch link {
        case .idle: "Not connected."
        case .looking(failures: 0, why: _): "Looking for the helper…"
        case let .looking(_, why): "\(why ?? "The helper cannot be reached.") Looking for it…"
        case .connected: helper.flatMap { $0.isBlank ? nil : "Connected to \($0)." } ?? "Connected."
        case .removed: "This remote was removed at the Mac. To use it again, pair it again."
        case let .unsupported(speaks):
            "The helper speaks \(speaks.isEmpty ? "another version of the protocol" : "protocol \(speaks.map(String.init).joined(separator: ", "))")"
                + " and this app speaks \(Wire.version). One of the two has to be updated."
        }
    }

    /// What plays, as it is read out: the track's names, or why there is no track.
    public static func playing(_ state: RemoteState, sinceClosed: Int? = nil) -> String {
        if let why = noTrack(state, sinceClosed: sinceClosed) { return why }
        return state.track.map { [named($0), under($0)].filter { !$0.isEmpty }.joined(separator: ", ") } ?? ""
    }

    /// Where a track is, for whoever has the screen read out: `1 minute 38 seconds of 5 minutes 28 seconds`. With no position it is
    /// how long the track is, which is what the screen shows then.
    public static func position(_ at: Double?, of duration: Double?) -> String {
        let whole = duration.flatMap { $0 > 0 ? FormatWords.timeSaid($0) : nil }
        guard let at else { return whole.map { "\($0) long" } ?? "" }
        return FormatWords.timeSaid(at) + (whole.map { " of \($0)" } ?? "")
    }

    /// Why there is no track to show, when there is none. Nil when there is a track. `sinceClosed` is how long ago a state last had
    /// Music closed, in milliseconds, and nil once Music has answered after that. A Music that does not answer yet is starting, and
    /// nothing is wrong with it.
    public static func noTrack(_ state: RemoteState, sinceClosed: Int? = nil) -> String? {
        if !state.music.running { return "Music is not open on the Mac." }
        if !state.music.allowed {
            return "macOS has not let the helper control Music. On the Mac, allow it in System Settings, under Privacy & Security, Automation."
        }
        if state.track != nil { return nil }
        if state.says(Notices.musicNotAnswering) {
            return OpenWatch.isStarting(sinceClosed) ? musicStarting : "Music is not answering the helper."
        }
        if state.says(Notices.musicNotResponding) { return "Music is paused with nothing loaded." }
        return "Nothing is playing."
    }

    /// Said of a Music that is open and does not answer yet, whoever opened it. It promises no time.
    public static let musicStarting = "Music is starting on the Mac. That can take a minute or more."
    /// Said where macOS was asked to open Music, and no state has it open by `OpenWatch.waits`.
    public static let musicNotOpenedYet = "Music has not opened on the Mac yet."

    /// Why the place of the format is empty, when RateCue's status gave none. Nil when it gave one.
    public static func noFormat(_ state: RemoteState) -> String? {
        state.format.available ? nil : "RateCue is not running on the Mac, or its status is more than five seconds old. Without it there is no format to show."
    }

    /// What to say where RateCue runs and its status has no format because Music is not playing. Nil
    /// while Music plays: a format RateCue could not find then is said in RateCue's own words.
    public static func idleFormat(_ state: RemoteState) -> String? {
        guard state.format.available, state.format.text == nil, state.music.player != .playing else { return nil }
        return "RateCue gives a format while a track plays."
    }

    /// What Music does to the level of the playing track by itself, which its volume does not show. Nil while it does nothing. It is no
    /// fault and no notice: with a station it is so for nearly every track, no setting of Music's is known that stops it, and the way
    /// around it is to play the album or a playlist. So the words name stations, and the app offers nothing to set.
    ///
    /// How the track was mastered comes before that, where it is known, since no player brings back what a loud master took. It is said of a
    /// track that Music leaves alone too. What the level costs of the track's bits comes last.
    public static func level(_ state: RemoteState) -> String? {
        let master = master(state)
        guard let to = state.turnedTo else { return master }
        let bits = Loudness.bits(state).map { ", so by arithmetic \($0.kept) of its \($0.of) bits reach the device" } ?? ""
        let turns = "\(to < 100 ? "down" : "up") to \(to)%"
        let what = master.map { "\($0) Music turns it \(turns)\(bits)." } ?? "Music turns this track \(turns) to even out its loudness\(bits)."
        return what + " With Sound Check off, Music does this with stations only."
    }

    /// How the playing track was mastered. Without RateCue's two numbers only one of the loudest is known, and that by its level.
    private static func master(_ state: RemoteState) -> String? {
        let war = Loudness.war(state)
        guard let master = state.mastered else {
            return war.map { "Loudness war: mastered at about \u{2212}\($0) LUFS, with its peaks only about \($0) dB above its average." }
        }
        let named = war != nil ? "Loudness war: mastered" : Loudness.praises(state) ? "Dynamic master: mastered" : "Mastered"
        let peaks = Loudness.peaks(state).map { peaks in
            let passage = peaks.overPassage.map { $0 > 0 ? " and \(Loudness.written($0)) dB above its loudest passage" : "" } ?? ""
            return ", with its peaks \(war != nil ? "only " : "")\(Loudness.written(peaks.overAll)) dB above its average\(passage)"
        }
        return "\(named) at \(Loudness.written(Loudness.tenths(master.loudness))) LUFS\(peaks ?? "")."
    }

    /// True for a notice that is about Music's own volume, which the app offers to set to 100%.
    public static func isAboutVolume(_ notice: String) -> Bool { notice == Notices.musicVolumeBelowFull || notice == Notices.musicVolumeZero }

    /// A notice in words. Nil for one that is said in another place: RateCue not running is said where
    /// the format would be, and Music not answering where the track would be.
    public static func notice(_ notice: String, _ state: RemoteState) -> String? {
        switch notice {
        case Notices.rateCueNotRunning: nil
        case Notices.musicNotAnswering: state.track == nil ? nil : "Music is not answering the helper."
        // RateCue's own warning: below 100% Music makes every sample smaller before it reaches the device.
        case Notices.musicVolumeBelowFull: state.music.volume.map { "Music's digital volume is at \($0)%." } ?? "Music's digital volume is below 100%."
        case Notices.musicVolumeZero: "Music's digital volume is at 0%. Music will not start playing until it is raised."
        case Notices.musicShowsAlert: "Music is showing a message on the Mac's screen, and plays nothing until it is answered there."
        case Notices.musicNotResponding:
            "Music is paused with nothing loaded and does not act on play. In the trials, playing a track of the library in Music itself, at the Mac, brought it back."
        case Notices.otherRateSwitcher: "Another program that switches the sample rate is running on the Mac, beside RateCue."
        case Notices.logHelperNotRunning: "RateCue's log helper is not running. No records arrive, so formats stay estimates."
        default: "The helper gives a notice this version of the app does not know: \(notice.prefix(40))."
        }
    }

    /// Music's state in a word or two, for the list of what each piece is doing.
    public static func player(_ state: RemoteState) -> String {
        if !state.music.running { return "Not open" }
        if !state.music.allowed { return "Not allowed to be controlled" }
        if state.says(Notices.musicNotAnswering) { return "Not answering the helper" }
        return switch state.music.player {
        case .playing: "Playing"
        case .paused: "Paused"
        case .stopped: "Stopped"
        case .other: "Doing something this app does not know"
        }
    }

    /// What is asked before Music's volume is set to 100%.
    public static let beforeFullVolume =
        "Music's volume will be set to 100%. Below that, Music makes the sound smaller before it reaches the device. The system may then play louder, so turn the amplifier down first."

    // MARK: Choosing what to play

    /// A stage of a play sequence, said while it happens. The 7 of "track 3 of 7" is the chosen track's
    /// place on the album, and the 3 the track the skip goes to. A failure is said in the helper's own
    /// words, which name what Music was left playing when it is something else.
    public static func stage(_ event: PlayEvent, shuffled: Bool = false) -> String {
        switch event.stage {
        case .opening: "Opening the album…"
        case .starting: "Starting…"
        case .skipping:
            switch (event.track, event.of) {
            case let (at?, to?): "Skipping to track \(at) of \(to)…"
            case let (nil, to?): "Skipping to track \(to)…"
            default: "Skipping to the track…"
            }
        case .playing: shuffled ? Self.shuffled : "Playing."
        case .failed: event.message.flatMap { $0.isBlank ? nil : $0 } ?? "Music did not play what was chosen."
        }
    }

    public static let playAsked = "Asking the helper…"
    public static let playNotConnected = "Not connected to the helper, so nothing was asked."
    public static let playNoAnswer = "The helper did not answer."
    /// Said of a tap on the controls that went out and whose answer was lost with the connection, as it is where the Mac has just fallen
    /// asleep. It may have been taken all the same, so it is not sent again, and whoever tapped is to look first: a second skip skips twice.
    public static let tapLost = "That may not have reached the Mac. If nothing has changed once it is connected, tap again."
    public static let playNoEnd = "The helper has not said how it ended. Now Playing shows what Music is doing."
    public static let playLost = "The connection was lost before the helper said how it ended."

    // MARK: Having a track play next

    /// Said when the helper has taken a track to play after the one that plays.
    public static let nextTaken = "Plays next."
    /// Said where a helper built before Play next is asked for it.
    public static let nextOlderHelper = "The helper on the Mac does not have Play next yet. Nothing was changed."
    /// Said where no answer came. The helper may have taken the track all the same.
    public static let nextNoAnswer = "The helper did not answer. The track may play next, or may not."
    public static let nextLost = "The connection was lost before the helper answered. The track may play next, or may not."

    /// Why a track was not taken to play next, in the helper's words, or in the app's for a helper that
    /// has no such request.
    public static func notNext(_ error: RemoteError) -> String { error.isUnknownRequest ? nextOlderHelper : error.message }

    /// What is said of a track that was put next once Music's list was looked at. The names may be
    /// written otherwise in Music, so that no line has them is said as what was seen and not as a
    /// failure. Where Music's list was not read, the helper's answer is all there is to say.
    public static func found(_ found: UpNextFound) -> String {
        switch found {
        case .at(1): nextTaken + " It is first in Up Next."
        case let .at(place): "It is number \(place) in Up Next."
        case .missing: "The helper put it next, and Up Next has no track by that name."
        case .notRead: nextTaken
        }
    }

    // MARK: Up Next

    public static let upNext = "Up Next"

    /// What a line of Up Next is called.
    public static func named(_ line: UpNextLine) -> String { line.title.trimmed.nonEmpty ?? noTitle }

    /// The line under such a title: whose it is, and its album.
    public static func under(_ line: UpNextLine) -> String { joined(line.artist, line.album) }

    private static func joined(_ one: String?, _ other: String?) -> String {
        [one, other].compactMap { $0.flatMap { $0.isBlank ? nil : $0 } }.joined(separator: between)
    }

    /// What Now Playing says after the words Up Next. Dots stand there until the helper has answered.
    /// While Music repeats the one track, that track comes again whatever is queued, and so it is said.
    /// `notPaired` is true while Music does not know the helper, which the opened list has the passcode
    /// for.
    public static func comes(_ listing: UpNextListing?, said: String?, repeats: MusicRepeat? = nil, notPaired: Bool = false) -> String {
        if repeats == .one { return "this track again" }
        if let listing { return listing.lines.first.map(named) ?? "nothing" }
        if notPaired { return "not set up yet" }
        return said == nil ? "…" : "not known"
    }

    /// In the list's place while Music does not know the helper. A button under it asks for the digits.
    public static let musicDoesNotKnow =
        "Music on the Mac says what plays next to the remotes it knows, and this one it does not know yet. That takes a passcode, typed in Music once."
    public static let showPasscode = "Show the passcode"
    public static let showAnotherPasscode = "Show another passcode"

    /// Over the digits: where at the Mac they are typed.
    public static func typeIt(_ name: String?) -> String {
        "In Music on the Mac, select \(name ?? "the remote") below Devices in the sidebar, and type this passcode:"
    }

    /// Under the digits: what not to do once they are typed, and for how long they count. Music 1.7.3
    /// quits when the OK it then shows is pressed with a key, and not when it is clicked. Whoever types
    /// a code presses Return after it by habit, so this comes first, where it is in sight also with
    /// large text.
    public static func onceTyped(_ minutes: Int?) -> String {
        switch minutes {
        case nil: noReturn
        case 1?: "\(noReturn) The passcode counts for a minute more."
        case let minutes?: "\(noReturn) The passcode counts for \(minutes) minutes more."
        }
    }

    private static let noReturn = "Do not press Return or Enter, which can make Music quit. Click OK there instead."

    /// Said when the helper waits no more, and Music has not taken it.
    public static let passcodeRanOut =
        "The passcode was not typed in Music in time, or was wrong five times. Music still does not know this remote."
    /// Said of an answer without the digits it should have, which no helper of this protocol gives.
    public static let noPasscode = "The helper did not give a passcode."

    /// Over the list while Music repeats the one track. A track that was put next waits then, too.
    public static let oneRepeats =
        "Repeat is on for the one track, so it begins again when it ends. What is here comes at a skip, or once repeat is off."
    /// Over the tracks that were put next, whoever did it.
    public static let putNext = "Put next"
    /// Over what goes on after those. With nothing put next there is no heading.
    public static let afterThose = "Then"
    /// Over what Music picks by itself. The word is Music's own for it.
    public static let autoplay = "Autoplay"
    public static let autoplayWhy = "Music picks these by itself, for when the rest has played."
    /// In the list's place when nothing comes after the playing track.
    public static let nothingUpNext = "Nothing comes after this track."
    /// The same, while Music repeats the one track.
    public static let nothingButThis = "Nothing comes after this track. Repeat is on for it, so it begins again when it ends."
    /// After the last line, when there are others the helper did not send.
    public static let moreUpNext = "More comes after these."
    /// Over a list that is not Music's own.
    public static let helpersAccount = "This is what the helper had Music line up. A change made at the Mac is not in it."

    // MARK: Having a playlist play shuffled

    /// The last stage of a sequence that was asked for shuffled. The helper says only that it plays.
    public static let shuffled = "Playing, shuffled."
    /// Said where a helper built before Shuffle is asked for it.
    public static let shuffleOlderHelper = "The helper on the Mac does not have Shuffle yet. Nothing was changed."

    public static func notShuffled(_ error: RemoteError) -> String { error.isUnknownRequest ? shuffleOlderHelper : error.message }

    // MARK: Searching

    /// Why a search, an album or the list of playlists has nothing to show, in the helper's words. With
    /// `searchLimited` the helper says how long to wait, and the app then asks again by itself: `again`
    /// is what it does then, said after the helper's words.
    public static func refused(_ error: RemoteError, again: String = searchingAgain) -> String {
        guard error.code == Errors.searchLimited, let wait = error.retryAfter, wait > 0 else { return error.message }
        var words = error.message.trimmed
        while words.last == "." { words.removeLast() }
        return "\(words). \(again) in \(wait == 1 ? "a second." : "\(wait) seconds.")"
    }

    public static let searchingAgain = "Searching again"
    public static let askingAgain = "Asking again"
    /// Said while an answer is on its way.
    public static let searching = "Searching…"
    public static let asking = "Asking the helper…"
    /// Said of an answer that has no list in it, which no helper of this protocol gives.
    public static let noList = "The helper's answer had no list in it."

    /// What the place for results says before anything is searched for.
    public static func toSearch(_ scope: SearchScope) -> String {
        switch scope {
        case .catalog: "Search for songs, albums or artists."
        case .library: "Search the library on the Mac for artists, albums or songs."
        }
    }

    /// Said, in plain words and not as a fault, where Apple Music is searched for artists and the helper
    /// was built before it found them.
    public static let artistsOlderHelper = "The helper on the Mac does not find artists yet. It finds songs and albums."
    /// Said where an artist of Apple Music is opened and the helper was built before it listed one's
    /// albums.
    public static let artistOlderHelper = "The helper on the Mac does not list an artist's albums yet. With a newer helper they are here."
    public static let noAlbumsBy = "Apple Music lists no albums for this artist."

    /// Said after the last track of an album of Apple Music, where not all of its songs came. Apple's search
    /// service gives 200 of an album at most and says nothing of the rest. One of fewer comes whole, though
    /// its line may count a few more, since that counts music videos and booklets too: so nothing is said of
    /// it, unless nothing came at all. Nil too where nothing says how many there are.
    public static func cameShort(_ came: Int, counted: Int?) -> String? {
        guard let counted, came < counted, came == 0 || counted > 200 else { return nil }
        return "Apple Music lists \(came == 0 ? "none" : "\(came)") of this album's \(tracks(counted))."
    }

    /// Why an artist's albums did not come.
    public static func unlistedArtist(_ error: RemoteError) -> String { error.isUnknownRequest ? artistOlderHelper : refused(error, again: askingAgain) }

    /// What a search that found nothing says: what was looked for, and where. `everyKind` is true for a
    /// search of the library that the helper answered for artists and albums as well as for songs.
    ///
    /// Apple's public search leaves out every explicit song and album. `originals` is true where the helper
    /// looked for them by themselves. Where it did not, that is said too, with the way to them: an artist's
    /// list of albums has them all.
    public static func nothingFound(
        _ text: String, _ scope: SearchScope, _ kind: SearchKind, everyKind: Bool = false, originals: Bool = false
    ) -> String {
        switch scope {
        case .catalog: "No \(kind.rawValue) were found in Apple Music for \"\(text)\"."
            + (originals || kind == .artists ? "" : " Explicit \(kind.rawValue) are left out of this search. Look for the artist to find them.")
        case .library: everyKind ? "Nothing was found in the library for \"\(text)\"." : "No songs were found in the library for \"\(text)\"."
        }
    }

    /// How much a search found, for whoever has the screen read out: `5 songs`, and of the library `1 artist, 2 albums, 6 songs`, in
    /// the order of its groups on the screen. Empty when nothing was found, for which the screen has words of its own.
    public static func searchFound(_ query: SearchWatch.Query, lines: Int, artists: Int = 0, albums: Int = 0) -> String {
        let counts: [(LibraryList, Int)] = switch (query.scope, query.kind) {
        case (.library, _): [(.artists, artists), (.albums, albums), (.songs, lines)]
        case (_, .songs): [(.songs, lines)]
        case (_, .albums): [(.albums, lines)]
        case (_, .artists): [(.artists, lines)]
        }
        return counts.filter { $0.1 > 0 }.map { listed($0.0, $0.1) }.joined(separator: ", ")
    }

    /// A request with no answer, where the screen has no result to show for it.
    public static func unanswered(connected: Bool) -> String { connected ? "The helper did not answer." : "Not connected to the helper." }

    /// How long words stay that the app says and takes away again by itself, in milliseconds. The more of them there are, the longer: two
    /// seconds to find them and sixty milliseconds for each letter, seven seconds at least and twenty at most. The pace is a choice, and
    /// nothing was measured for it. The app for Android has the same, and both read the same examples of it.
    public static func staysFor(_ words: String) -> Int { min(max(2_000 + 60 * words.unicodeScalars.count, 7_000), 20_000) }

    // MARK: The library's lists

    /// What a line is called. The helper gives an empty title to the artist and to the album of the
    /// tracks Music has no name for, and the protocol leaves the words for that to the remote.
    public static func named(_ entry: Entry) -> String {
        guard entry.title.isBlank else { return entry.title }
        return switch entry.kind {
        case .artist: noArtist
        case .album: noAlbum
        default: noTitle
        }
    }

    public static let noArtist = "No artist"
    public static let noAlbum = "No album"
    public static let noTitle = "No title"

    /// How many of something, in words: `1 track`, `7 tracks`, `30,036 songs`. The words are English wherever the
    /// device is, and so is the comma.
    private static func count(_ count: Int, _ one: String) -> String {
        count == 1 ? "1 \(one)" : "\(count.formatted(.number.locale(Locale(identifier: "en_US")))) \(one)s"
    }
    public static func albums(_ count: Int) -> String { self.count(count, "album") }
    public static func tracks(_ count: Int) -> String { self.count(count, "track") }

    /// What a list of the library is called.
    public static func called(_ list: LibraryList) -> String {
        switch list {
        case .artists: "Artists"
        case .albums: "Albums"
        case .songs: "Songs"
        case .genres: "Genres"
        case .composers: "Composers"
        }
    }

    /// How many lines a list of the library has, in words: `1 artist`, `23 albums`, `28 songs`.
    public static func listed(_ list: LibraryList, _ count: Int) -> String { self.count(count, String(list.rawValue.dropLast())) }

    /// What a list of the library says when it has no lines. `narrowed` is true for a list of a part of
    /// the library: the part was listed a moment ago, so the library has changed since.
    public static func nothingListed(_ list: LibraryList, narrowed: Bool) -> String {
        if narrowed { return "The library no longer has anything here." }
        return switch list {
        case .genres: "No track in the library has a genre."
        case .composers: "No track in the library has a composer."
        default: "The library on the Mac has no tracks."
        }
    }

    /// Said where a helper built before the library's lists is asked for one.
    public static let olderHelper = "The helper on the Mac is older than this app and does not have this list. With a newer helper it is here."
    /// Said over the tracks of an album of the library. The helper plays the chosen track directly, and
    /// does not play an album of the library as one: Music's scripting has no command for it.
    public static let playsAlone = "A track plays by itself. Music lines nothing up after it."

    /// Why a list of the library or a playlist's tracks did not come.
    public static func unlisted(_ error: RemoteError) -> String { error.isUnknownRequest ? olderHelper : error.message }

    /// Said where a list was begun again and again and its pages still told of another list each time.
    public static let listChanged = "The list changed on the Mac while it was being read."

    public static let noPlaylists = "The library has no playlists of the listener's own."

    // MARK: Adding the track that plays to a playlist

    /// In the place of the mark for Add to playlist, when the helper's list has no playlist that takes a
    /// track: a library whose playlists Music fills by rules of its own, or a helper built before it
    /// said which take one. The app cannot tell the two apart.
    public static let noPlaylistTakes = "The helper on the Mac names no playlist that takes a track."

    /// What is said when Music has added the track. A track of Apple Music that was not in the library is
    /// in it now as well, and that is said.
    public static func added(to playlist: Entry, andLibrary: Bool = false) -> String {
        "Added to \"\(named(playlist))\"\(andLibrary ? ", and to the library." : ".")"
    }

    public static func notAdded(_ error: RemoteError) -> String {
        error.isUnknownRequest ? "The helper on the Mac does not have Add to playlist. Nothing was changed." : error.message
    }

    /// A request to add that got no answer may have been taken. The app does not know which.
    public static let addUnanswered = "The helper did not answer. The playlist itself says whether the track was added."
    /// The same for one whose connection went after it was sent. One that was never sent is said as a choice to play is.
    public static let addLost = "The connection was lost before the helper answered. The playlist itself says whether the track was added."

    // MARK: What it takes at the Mac

    /// The first screen, for whoever has the app alone, as one who comes from an app store has. First what the Mac needs, and the page
    /// that has it. A sentence about an app begins with the app's name.
    public static let firstWhat = "RateCue Remote controls Apple Music on a Mac. It plays nothing itself."
    public static let firstInstall = "On the Mac, install two free apps"
    public static let firstHelper = "RateCue Remote Helper controls Music for this remote, which does nothing without it."
    public static let firstRateCue =
        "RateCue reads the sample rate and bit depth of what plays, and can set the DAC to match. Without it this remote shows no format."
    public static let firstWhere = "Both are at"
    /// The page as it is typed at the Mac.
    public static let projectPage = "github.com/troylefevre65/RateCue-Remote"
    /// The same for a browser, at the part that says how to get each piece. GitHub shows a list of files above it.
    public static let projectLink = "https://github.com/troylefevre65/RateCue-Remote#getting-it"
    /// On the button that hands the page on.
    public static let firstSend = "Send the address to the Mac"
    public static let firstWhichMac = "The helper needs a Mac with Apple silicon and macOS 15 or later."
    /// Then the pairing.
    public static let firstPair = "Pair this remote"

    // MARK: The check for updates

    /// A build in words: its version, then its build's number and its commit where they are said.
    private static func build(_ release: Releases.Release) -> String {
        release.version + (release.build.map { " (build \($0))" } ?? "") + (release.commit.map { ", built from \($0)" } ?? "")
    }

    /// A released build in words: the same, and the day it was published where that is said. It is the
    /// day in `zone`, which is where the reader is.
    public static func released(_ release: Releases.Release, in zone: TimeZone = .autoupdatingCurrent) -> String {
        build(release) + (Releases.day(release.published, in: zone).map { ", of \($0)" } ?? "")
    }

    /// What Settings says of the helper's releases, by the helper's own comparing. A newer one is said
    /// plainly and is no fault: nothing is wrong with the helper that runs.
    public static func helperRelease(_ releases: Releases, in zone: TimeZone = .autoupdatingCurrent) -> String {
        let running = releases.helper.map { " The one on the Mac is \(build($0))." } ?? ""
        guard let newest = releases.newestHelper else { return "No helper is released." + running }
        if releases.helperNewer { return "A newer helper is released: \(released(newest, in: zone))." + running }
        return releases.helper.map { "The helper on the Mac is \(build($0)). No newer one is released." } ?? "No newer helper is released."
    }

    /// Why Settings has nothing of releases to say, in the helper's words. Nil for a helper that does not
    /// know the request, of which Settings says nothing.
    public static func noReleases(_ error: RemoteError) -> String? { error.isUnknownRequest ? nil : error.message }

    public static let noReleasesSaid = "The helper's answer said nothing of releases."

    // MARK: Apple Music's Home

    /// Said, at the end of the start page, where a helper built before Home is asked for it.
    public static let homeOlderHelper = "Home is not here: the helper on the Mac does not have it yet."
    public static let homeEmpty = "Apple Music's Home has nothing that the helper plays."
    /// Said at the head of a Home that has lines the listener cannot choose.
    public static let homeNotAll = "What is dimmed is listed only: the helper does not play it yet."
    /// Said of such a line where it is read out.
    public static let homeNotPlayed = "Not played from the remote yet"

    public static func kind(_ kind: HomeKind) -> String {
        switch kind {
        case .album: "Album"
        case .playlist: "Playlist"
        case .station: "Station"
        }
    }

    /// The line under the title of a line of Home: what it is, and whose. Home has the three kinds side
    /// by side.
    public static func under(_ line: HomeLine) -> String { joined(kind(line.kind), line.by) }

    // MARK: A line of a list

    /// The title of the playing track, and the line under it: whose it is, and its album.
    public static func named(_ track: RemoteState.Track) -> String { track.title.isBlank ? noTitle : track.title }
    public static func under(_ track: RemoteState.Track) -> String { joined(track.artist, track.album) }

    /// The line under a result's title: whose it is, and for a song its album. An album of the library
    /// has its year there too, and an artist, a genre or a composer how many albums it has. An artist of
    /// Apple Music's catalog has its genre there, where the helper gave one.
    public static func under(_ entry: Entry) -> String {
        switch entry.kind {
        case .song: joined(whose(entry.artist, entry.edition), entry.album)
        case .album: joined(whose(entry.artist, entry.edition), entry.year.map(String.init))
        case .playlist: ""
        case .artist, .genre, .composer: entry.albumCount.map(albums) ?? entry.genre ?? ""
        }
    }

    /// Whose a song or an album is, and before that that it is the clean version, where it is one. The original
    /// of the same name has its mark after the name, and nothing here.
    public static func whose(_ artist: String, _ edition: Edition?) -> String { joined(edition == .clean ? cleanVersion : nil, artist) }

    /// Said of a song or an album of Apple Music's that its explicit words were taken out of.
    public static let cleanVersion = "Clean version"
    /// The mark after the name of a song or an album that has explicit words in it, and that mark as it is read out.
    public static let explicitMark = "E"
    public static let explicit = "Explicit"

    /// What is at the end of a result's line: a song's length, or how many tracks anything else has.
    public static func beside(_ entry: Entry) -> String {
        entry.kind == .song ? entry.duration.map(FormatWords.time) ?? "" : entry.trackCount.map(tracks) ?? ""
    }

    /// The same as it is read out.
    public static func besideSaid(_ entry: Entry) -> String { entry.kind == .song ? entry.duration.map(FormatWords.timeSaid) ?? "" : beside(entry) }

    public static let notStreamed = "Apple Music does not stream it."
    public static let emptyPlaylist = "It has no tracks to play."
    public static let noFile = "Music has no file for it."
    public static let unticked = "Not ticked: a list goes past it."

    /// Why a line is not to be tapped, under its title. Nil for one that is.
    public static func unplayable(_ entry: Entry) -> String? {
        if !entry.streamable { return notStreamed }
        if entry.passedOver == .noFile { return noFile }
        return entry.playable ? nil : emptyPlaylist
    }

    /// What is said under a track that a list goes past and a tap still sends. Nil for any other line.
    public static func goesPast(_ entry: Entry) -> String? { entry.passedOver == .unticked ? unticked : nil }
}
