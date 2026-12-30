// SPDX-License-Identifier: GPL-3.0-only
import Foundation

extension PlayRequest {
    /// The request for a catalog album from its top, or for one of its tracks. `album` is the album
    /// as Apple's search service lists it.
    public static func make(album: CatalogAlbum, trackID: Int?, country: String) throws -> PlayRequest {
        guard let link = MusicLink.album(album.albumID, track: trackID, country: country) else {
            throw RemoteError(.badRequest, "No link could be made for that album.")
        }
        guard let trackID else {
            return PlayRequest(link: link, album: album.title, title: album.tracks.first?.title)
        }
        guard let position = album.position(ofTrack: trackID) else {
            throw RemoteError(.badRequest, "That track is not on that album.")
        }
        guard album.tracks[position].streamable else {
            throw RemoteError(.notStreamable, "Apple Music does not stream \"\(album.tracks[position].title)\".")
        }
        return PlayRequest(link: link, album: album.title, title: album.tracks[position].title, skips: position)
    }
}

/// What the helper does to Music for a handset, with every failure named as the protocol names it.
/// It is used from one thread, the one that talks to Music.
public struct MusicService {
    public let music: any MusicControlling
    public let pacing: any Pacing
    public var settings = PlaySettings()
    /// True when the listener has turned the volume slider on. Otherwise only 100 is accepted.
    public var volumeSliderAllowed = false
    /// What has Music go straight to a chosen track. Nil for a helper with no way to it: a track of
    /// an album is then skipped to, and a track further down a playlist played by itself.
    public var straight: (any LinedUpPlaying)?

    private let askedIn = AskedIntoTheLibrary()
    private let lastStation = LastStation()

    public init(music: any MusicControlling, pacing: any Pacing) {
        self.music = music
        self.pacing = pacing
    }

    /// The station whose link Music was handed last. Nil once something else was chosen.
    private final class LastStation {
        var underWay: StationUnderWay?
    }

    /// The last track that was asked into the library, and what that had under its words until then, by the lasting
    /// identifiers. The library's copy of it is the one that is not among those. So it is known when the track is added
    /// to a second playlist, or asked for again because Music was slow, also where its length would not tell.
    private final class AskedIntoTheLibrary {
        typealias Remembered = (databaseID: Int, words: [String], before: Set<String>)
        private var last: Remembered?

        /// Remembers the track, and gives what was remembered until then, for `putBack`.
        func remember(_ track: TrackInfo, before: Set<String>) -> Remembered? {
            defer { last = (track.databaseID, Self.words(track), before) }
            return last
        }

        /// For an asking that Music said it did not take: what was remembered before it stands again. An asking that
        /// Music left unanswered stays remembered, since Music may have taken the track all the same.
        func putBack(_ earlier: Remembered?) { last = earlier }

        func before(_ track: TrackInfo) -> Set<String>? {
            guard let last, last.databaseID == track.databaseID, last.words == Self.words(track) else { return nil }
            return last.before
        }

        private static func words(_ track: TrackInfo) -> [String] { [track.title, track.artist, track.album] }
    }

    /// Sends Music one command. A place in the track is for the one with the identifier `databaseID`, as
    /// the state named it to whoever asked for the place, so that a move that arrives after Music has gone
    /// on to another track moves nothing there. With none given it is for whatever plays.
    public func transport(_ action: TransportAction, inTrack databaseID: Int? = nil) throws {
        try remote {
            // A command sent into an alert is acted on when the alert closes, however late.
            try MusicFitness.checkForAnAlert(music)
            switch action {
            case .play: try music.play()
            case .pause: try music.pause()
            case .playpause: try music.playPause()
            case .next: try music.nextTrack()
            case .back: try music.backTrack()
            case .previous: try music.previousTrack()
            case let .seek(position):
                if let databaseID, let track = try music.nowPlaying().track, track.databaseID != databaseID {
                    throw RemoteError(.wrongTrack, "Music has gone on to another track. Nothing was moved.")
                }
                try music.seek(to: position)
            }
        }
    }

    public func setVolume(_ percent: Int) throws {
        guard percent == 100 || volumeSliderAllowed else {
            throw RemoteError(.volumeLocked, "Music's volume is set to 100% only, unless the volume slider is turned on in the helper's settings.")
        }
        try remote { try music.setVolume(percent) }
    }

    /// Sets Music's repeat, and says so in words where Music lets it go by: `letItGoBy` has that.
    public func setRepeat(_ mode: SongRepeat) throws {
        try remote {
            try MusicFitness.checkForAnAlert(music)
            try music.setRepeat(mode)
            if let now = try letItGoBy({ $0.repeats == nil || $0.repeats == mode }) {
                throw RemoteError(.playFailed, "Music leaves its repeat as it is while \(Self.whatPlays(now)).")
            }
        }
    }

    /// Marks the playing track as a favourite of the listener's, or takes the mark off. The track
    /// is named by its database identifier, as the state named it, so that a tap that arrives after
    /// Music has gone on to another track marks nothing.
    ///
    /// A Music that shows an alert is sent nothing: it would keep the mark and make it when the
    /// alert is closed, which may be hours later.
    public func setFavorite(_ on: Bool, ofTrack databaseID: Int) throws {
        try remote {
            try MusicFitness.checkForAnAlert(music)
            let moved = RemoteError(.wrongTrack, "Music has gone on to another track. Nothing was marked.")
            guard let track = try music.nowPlaying().track else {
                throw RemoteError(.wrongTrack, "Music has no track to mark. Nothing was changed.")
            }
            guard track.databaseID == databaseID else { throw moved }
            guard try music.setFavorite(on, ofTrack: databaseID) else { throw moved }
        }
    }

    /// Adds the playing track to one of the listener's playlists. The track is named by its
    /// database identifier, as the state named it, so that a tap that arrives after Music has gone
    /// on to another track adds nothing. A track the playlist has already is not added again: a
    /// handset has nobody to ask whether it is wanted twice.
    ///
    /// A Music that shows an alert is sent nothing, as for the star.
    ///
    /// A track of Apple Music that plays from outside the library is first asked into the library,
    /// and added to the playlist when it is there. Music's scripting adds no other track to a
    /// playlist, and Music itself puts such a track in the library when it is added to a playlist
    /// at the Mac, unless its own setting says otherwise. True is the answer when that was done.
    ///
    /// Nothing is added on a guess. The library can have another edition under the same words, and
    /// `LibraryTwin` has how the one that plays is told from it. Of a track that was asked into the library
    /// it is the one that was not there before. Where it cannot be told, and where Music does not say
    /// whether the playlist has the track, the answer is a refusal. And what was added is looked for in
    /// the playlist before the answer says so.
    @discardableResult
    public func addToPlaylist(trackWithDatabaseID databaseID: Int, playlist playlistID: String) throws -> Bool {
        try remote {
            try MusicFitness.checkForAnAlert(music)
            guard let track = try music.nowPlaying().track else {
                throw RemoteError(.wrongTrack, "Music has no track to add. Nothing was changed.")
            }
            guard track.databaseID == databaseID else { throw Self.movedOn() }
            var toAdd = try whatToAdd(databaseID, notOneOf: askedIn.before(track))
            // Before the track is asked into the library, which is for nothing where the playlist takes none.
            try checkThePlaylist(playlistID, for: toAdd.track, asked: "")
            var askedIntoTheLibrary = false
            // What is said when the track was asked into the library and is in no playlist for it.
            var butTheLibrary = ""
            if toAdd.isMissing {
                let before = toAdd.others
                // Before Music is asked: one that does not answer in time may have taken the track all the same.
                let earlier = askedIn.remember(track, before: before)
                switch try inTime(orSay: "Music was asked to put the track in the library, and did not answer in time. Nothing was added to the playlist.", {
                    try music.addToLibrary(trackWithDatabaseID: databaseID)
                }) {
                case .asked: break
                case .otherTrack:
                    askedIn.putBack(earlier)
                    throw Self.movedOn()
                case let .refused(number):
                    askedIn.putBack(earlier)
                    throw RemoteError(.notAdded, "Music did not take the track into the library, and it adds to a playlist only what is there. It gave its error \(number).")
                }
                askedIntoTheLibrary = true
                butTheLibrary = " Music was asked to put the track in the library, and that was not undone."
                // Music has the track in the library some seconds after it is asked.
                let began = pacing.now()
                pacing.sleep(Self.libraryFirstLook)
                while true {
                    toAdd = try whatToAdd(databaseID, notOneOf: before, asked: butTheLibrary)
                    guard toAdd.isMissing else { break }
                    guard pacing.now() - began < Self.libraryWait else {
                        throw RemoteError(
                            .notAdded,
                            "Music was asked to put the track in the library, and it was not there after \(Int(Self.libraryWait)) seconds. Nothing was added to the playlist."
                                + (before.isEmpty ? "" : " The library has another edition of it, which was left alone.")
                                + " Asking again adds it once Music has it."
                        )
                    }
                    pacing.sleep(Self.libraryLookEvery)
                }
                try checkThePlaylist(playlistID, for: toAdd.track, asked: butTheLibrary)
            }
            switch try inTime(orSay: "Music was told to add the track, and did not answer in time. Look in the playlist before adding it again.\(butTheLibrary)", as: .notConfirmed, {
                try music.addToPlaylist(playlistID, track: toAdd.plays ? nil : toAdd.track, whilePlaying: databaseID)
            }) {
            case .taken: break
            case .otherTrack: throw Self.movedOn(asked: butTheLibrary)
            case let .refused(number):
                // An error says that something went wrong, and not always that nothing was added: the connection to
                // Music can end while the add is out. So the playlist is looked at once.
                switch try? music.look(intoPlaylist: playlistID, forTrack: toAdd.track) {
                case .has: return askedIntoTheLibrary
                case .hasNot, .noSuchPlaylist, .takesNoTracks:
                    throw RemoteError(.notAdded, "Music did not add the track to the playlist. It gave its error \(number).\(butTheLibrary)")
                case .unsure, nil:
                    throw RemoteError(
                        .notConfirmed,
                        "Music gave its error \(number) when it was told to add the track, and then did not say whether the playlist has it. Look there before adding it again.\(butTheLibrary)"
                    )
                }
            }
            // Music gives no error for some things it does not do. It had the track there at once on Dec 24, 2026.
            let told = pacing.now()
            while true {
                // A question that fails now is no failure of the add, and is not told as one.
                let seen = try? music.look(intoPlaylist: playlistID, forTrack: toAdd.track)
                if seen == .has { return askedIntoTheLibrary }
                guard pacing.now() - told < Self.playlistWait else {
                    let what = seen == .hasNot ? "the playlist does not show it" : "then did not say whether the playlist has it"
                    throw RemoteError(.notConfirmed, "Music was told to add the track and gave no error, and \(what). Look there before adding it again.\(butTheLibrary)")
                }
                pacing.sleep(Self.libraryLookEvery)
            }
        }
    }

    /// What is to go into a playlist for the playing track.
    private struct ToAdd {
        /// The lasting identifier of a track of the library, or nil where the library has not got it.
        var track: String?
        /// Whether that is the very track that plays, and not the library's copy of it.
        var plays = false
        /// The library's tracks under the same words that are not the one that plays.
        var others: Set<String> = []

        var isMissing: Bool { track == nil }
    }

    /// Looks up which track of the library is the playing one. Where that has been asked into the library, `before` is
    /// what the library had under its words until then. `asked` is said after a refusal.
    private func whatToAdd(_ databaseID: Int, notOneOf before: Set<String>? = nil, asked: String = "") throws -> ToAdd {
        switch try inTime(orSay: Self.unanswered(asked), { try music.addable(trackWithDatabaseID: databaseID) }) {
        case let .ofTheLibrary(persistentID): return ToAdd(track: persistentID, plays: true)
        case .otherTrack: throw Self.movedOn(asked: asked)
        case let .unsure(number):
            throw RemoteError(.notAdded, "Music did not say whether its library has the track, and gave its error \(number). Nothing was added.\(asked)")
        case let .fromOutside(duration, twins):
            let match: LibraryTwin.Match
            if let before {
                // The one that was not there before is the one that was asked in, unless its length shows another
                // edition, which has come into the library by another way.
                let new = twins.filter { !before.contains($0.persistentID) && !LibraryTwin.showTwoEditions($0.duration, duration) }
                match = new.count > 1 ? .unclear(new.count) : new.first.map { .one(persistentID: $0.persistentID) } ?? .none
            } else {
                match = LibraryTwin.match(for: duration, among: twins)
            }
            switch match {
            case let .one(persistentID): return ToAdd(track: persistentID)
            case .none: return ToAdd(others: Set(twins.map(\.persistentID)))
            case let .unclear(count):
                let has = count == 1 ? "a track" : "\(count) tracks", which = count == 1 ? "whether that is the one that plays" : "which of them plays"
                throw RemoteError(
                    .notAdded, "The library has \(has) with this title, artist and album, and Music does not say \(which). Nothing was added. It can be added at the Mac.\(asked)"
                )
            }
        }
    }

    /// Refuses a playlist that takes no track, and one that has this one already or may have it.
    private func checkThePlaylist(_ playlistID: String, for persistentID: String?, asked: String) throws {
        switch try inTime(orSay: Self.unanswered(asked), { try music.look(intoPlaylist: playlistID, forTrack: persistentID) }) {
        case .hasNot: break
        case .has: throw RemoteError(.notAdded, "The track is in that playlist already. Nothing was added.")
        case .noSuchPlaylist: throw RemoteError(.notAdded, "Music no longer has that playlist. Nothing was added.\(asked)")
        case .takesNoTracks:
            throw RemoteError(.notAdded, "Music fills that playlist by a rule of its own, and it takes no track. Nothing was added.")
        case let .unsure(number):
            throw RemoteError(.notAdded, "Music did not say whether that playlist has the track already, and gave its error \(number). Nothing was added.\(asked)")
        }
    }

    /// What Music answers. Where it does not in time, `words` say what that leaves open: a question that was not
    /// answered has added nothing, and a command may have been carried out all the same.
    private func inTime<Answer>(orSay words: String, as code: ErrorCode = .musicTimeout, _ ask: () throws -> Answer) throws -> Answer {
        do { return try ask() } catch MusicError.timedOut { throw RemoteError(code, words) }
    }

    private static func unanswered(_ asked: String) -> String { "Music did not answer in time. Nothing was added.\(asked)" }

    private static func movedOn(asked: String = "") -> RemoteError {
        RemoteError(.wrongTrack, "Music has gone on to another track. Nothing was added\(asked.isEmpty ? "" : " to the playlist").\(asked)")
    }

    /// How long a playlist is looked at for the track that Music took for it.
    public static let playlistWait = 2.0

    /// How long after the asking the library is first looked at for a track asked into it, how
    /// often after that, and for how long. Music had one there about four seconds after the asking
    /// one time on Dec 24, 2026, and between five and six another. The Mac's other commands wait
    /// while this does, so it is not waited for longer.
    public static let libraryFirstLook = 1.0
    public static let libraryLookEvery = 0.5
    public static let libraryWait = 12.0

    /// Turns Music's shuffle on or off, and says so in words where Music lets it go by.
    public func setShuffle(_ on: Bool) throws {
        try remote {
            try MusicFitness.checkForAnAlert(music)
            try music.setShuffle(on)
            if let now = try letItGoBy({ $0.shuffle == nil || $0.shuffle == on }) {
                throw RemoteError(.playFailed, "Music leaves its shuffle \(on ? "off" : "on") while \(Self.whatPlays(now)).")
            }
        }
    }

    /// What Music is doing when it has let a setting go by that it was just sent, or nil when it
    /// took it.
    ///
    /// Music gives no error for a setting it does not take. On Dec 25, 2026 the Hi-Fi Mac's Music
    /// left its shuffle off while a station played, whatever it was sent, and a tap on a remote's
    /// mark for shuffle was answered as done and showed nothing. So Music is asked how the setting
    /// stands, at once and for `settingWait` at most, since it goes on reporting its old state for
    /// a moment after a command. A Music that does not say how the setting stands is believed.
    private func letItGoBy(_ took: (NowPlaying) -> Bool) throws -> NowPlaying? {
        let began = pacing.now()
        while true {
            let now = try music.nowPlaying()
            if took(now) { return nil }
            if pacing.now() - began >= Self.settingWait { return now }
            pacing.sleep(settings.poll)
        }
    }

    /// How long Music is asked for a setting it was sent. The helper's last look after a command
    /// comes as late.
    public static let settingWait = 1.0

    private static func whatPlays(_ now: NowPlaying) -> String { now.track == nil ? "nothing plays" : "this plays" }

    public func playlists() throws -> [ResultItem] {
        try remote { try music.userPlaylists().map(ResultItem.init(playlist:)) }
    }

    /// The library, read from Music whole and ready to be listed from memory.
    public func library() throws -> LibraryIndex {
        try remote { LibraryIndex(tracks: try music.libraryTracks()) }
    }

    /// One of the listener's playlists with its tracks.
    public func playlist(_ persistentID: String) throws -> PlaylistContents {
        try remote {
            do {
                return try music.playlistTracks(persistentID: persistentID)
            } catch MusicError.failed(number: Self.noSuchObject, _) {
                throw RemoteError(.badRequest, "Music has no playlist for that reference.")
            }
        }
    }

    /// The number of the error Music answers with when it has no track or playlist for what was
    /// asked: AppleScript's "Can't get".
    public static let noSuchObject = -1_728

    /// Plays what a reference stands for. `album` is the catalog album, looked up beforehand, for a
    /// catalog reference. `shuffle` is what the choice says of Music's shuffle, nil to leave it as
    /// Music has it. A station leaves it so whatever is said. With `endsRepeatOfOne`, a Music that
    /// repeats one track is set to repeat nothing before it plays what was chosen. A repeat of
    /// everything is left as it is. The outcome is returned with the error that describes it when
    /// it did not play. `playsOn` is for a station alone, and `PlaySequence.runStation` has when it is called.
    public func play(
        _ reference: ItemReference, album: CatalogAlbum?, country: String, shuffle: Bool? = nil, endsRepeatOfOne: Bool = true,
        isCancelled: () -> Bool = { false }, playsOn: () -> Void = {}, report: (PlayStage) -> Void = { _ in }
    ) throws -> (outcome: PlayOutcome, error: RemoteError?) {
        try remote {
            let fit = try MusicFitness.check(music)
            let was = fit.shuffle
            let endsRepeat = endsRepeatOfOne && fit.repeats == .one
            let sequence = PlaySequence(settings: settings)
            let outcome: PlayOutcome
            // Until Music is handed another station's link it has this one, whatever became of the tap.
            if case .station = reference {} else { lastStation.underWay = nil }
            switch reference {
            case let .catalog(_, trackID):
                guard let album else { throw RemoteError(.badRequest, "The album was not looked up.") }
                let request = try PlayRequest.make(album: album, trackID: trackID, country: country)
                var plan = ShufflePlan.make(asked: shuffle, was: was, skipsToATrack: trackID != nil)
                plan.endsRepeatOfOne = endsRepeat
                outcome = try sequence.run(
                    request, music: music, pacing: pacing, shuffle: plan, straight: straight, isCancelled: isCancelled, report: report
                )
            case .library, .playlist, .playlistTrack:
                // Music plays a track of the library, or of a playlist, itself: nothing is skipped to.
                var plan = ShufflePlan.make(asked: shuffle, was: was, skipsToATrack: false)
                plan.endsRepeatOfOne = endsRepeat
                plan.asked = shuffle
                do {
                    outcome = try sequence.runLibrary(
                        reference, music: music, pacing: pacing, shuffle: plan, straight: straight, isCancelled: isCancelled, report: report
                    )
                } catch MusicError.failed(number: Self.noSuchObject, _) {
                    throw RemoteError(.playFailed, "Music no longer has what was chosen.")
                }
            case .librarySet:
                throw RemoteError(.badRequest, "An artist, an album, a genre or a composer of the library is listed and not played.")
            case .catalogArtist:
                throw RemoteError(.badRequest, "An artist of Apple Music is listed and not played.")
            case let .station(id):
                guard let link = MusicLink.station(id, country: country) else {
                    throw RemoteError(.badRequest, "No link could be made for that station.")
                }
                outcome = try sequence.runStation(
                    link, underWay: lastStation.underWay, music: music, pacing: pacing, endsRepeatOfOne: endsRepeat, isCancelled: isCancelled,
                    handed: { lastStation.underWay = $0 }, playsOn: playsOn, report: report
                )
            }
            return (outcome, Self.error(for: outcome))
        }
    }

    /// Whether Music still stands at the beginning of that track, and is fit to go on from it. The error
    /// says why it is not where Music shows an alert, or its volume is at 0.
    public func stands(at databaseID: Int) throws -> Bool {
        try standsAtTheBeginning(of: databaseID) != nil
    }

    /// The track at whose beginning Music stands, fit to go on from it: that one, or any where none is
    /// named. Nil where it does not. The error is as for `stands`.
    public func standsAtTheBeginning(of databaseID: Int? = nil) throws -> Int? {
        try remote {
            try MusicFitness.checkForAnAlert(music)
            let now = try music.nowPlaying()
            guard Standstill.isAtABeginning(now), let found = now.track?.databaseID, found == databaseID ?? found else { return nil }
            try MusicFitness.checkTheVolume(now)
            return found
        }
    }

    /// Has Music go on from a track it came to by itself and does not play: `PlaySequence.runPast` has how.
    public func goOn(past databaseID: Int, isCancelled: () -> Bool = { false }) throws -> PlayOutcome {
        try remote { try PlaySequence(settings: settings).runPast(databaseID, music: music, pacing: pacing, isCancelled: isCancelled) }
    }

    /// Puts one track after the one that plays, with Music's own Play Next. `album` is the catalog
    /// album, looked up beforehand, for a catalog reference. Nothing that plays is touched: there is
    /// no stop and no play in it.
    ///
    /// Music is asked first what it is doing. With nothing playing or paused there is nothing to
    /// put the track after, and Music's Play Next would then start the track at once, which is not
    /// what was asked for.
    public func playNext(_ reference: ItemReference, album: CatalogAlbum?, country: String) throws {
        try remote {
            try MusicFitness.checkForAnAlert(music)
            let now = try music.nowPlaying()
            guard now.track != nil, now.state == .playing || now.state == .paused else {
                throw RemoteError(.playFailed, "Nothing is playing to put it after.")
            }
            switch reference {
            case let .catalog(_, trackID?):
                guard let album else { throw RemoteError(.badRequest, "The album was not looked up.") }
                // The same checks as for a track to play now: on the album, and streamed.
                let request = try PlayRequest.make(album: album, trackID: trackID, country: country)
                let duration = album.tracks.first { $0.trackID == trackID }?.duration
                try music.playNext(.catalog(link: request.link, row: TrackRow(title: request.title ?? "", duration: duration)))
            case .library, .playlistTrack:
                do {
                    // Asked before Music's window is changed for it.
                    guard try music.tracksToPlay(for: reference) > 0 else { throw RemoteError(.playFailed, "Music no longer has what was chosen.") }
                    if case let .playlistTrack(playlistID, trackID, _) = reference {
                        try music.playNext(.playlistTrack(playlistID: playlistID, trackID: trackID))
                    } else if case let .library(persistentID) = reference {
                        try music.playNext(.library(persistentID: persistentID))
                    }
                } catch MusicError.failed(number: Self.noSuchObject, _) {
                    throw RemoteError(.playFailed, "Music no longer has what was chosen.")
                }
            case .catalog, .playlist, .librarySet, .catalogArtist, .station:
                throw RemoteError(.badRequest, "playNext needs one track: a song from a result, or a track of an album or of a playlist.")
            }
        }
    }

    /// The protocol's error for a sequence that did not play, in words for the screen.
    public static func error(for outcome: PlayOutcome) -> RemoteError? {
        guard let failure = outcome.failure else { return nil }
        let left = outcome.leftOn.map { " Music is on \"\($0.title)\" from \"\($0.album)\"." } ?? ""
        switch failure {
        case .musicDidNotStart: return RemoteError(.playFailed, "Music did not start playing.")
        case .wrongAlbum: return RemoteError(.wrongTrack, "Music started another album than the one chosen." + left)
        case .wrongTrack: return RemoteError(.wrongTrack, "The track Music reached is not the one chosen." + left)
        case .skipNotActedOn: return RemoteError(.playFailed, "Music did not act on a skip, sent twice." + left)
        case .noSound: return RemoteError(.playFailed, "Music says it is playing and the track has not begun." + left)
        case .replaced: return RemoteError(.replaced, "Another choice took this one's place.")
        case .tookTooLong: return RemoteError(.playFailed, "Music took too long, and the helper stopped waiting." + left)
        case .emptyPlaylist: return RemoteError(.playFailed, "That playlist has no tracks to play.")
        case .musicShowsAnAlert: return RemoteError(.playFailed, MusicFitness.alertWords + " Nothing more was sent to Music.")
        case .musicWentOnAsItWas:
            return RemoteError(.musicWentOn, "Music goes on with what it was playing. It does that when the station chosen is on already.")
        }
    }

    private func remote<Value>(_ body: () throws -> Value) throws -> Value {
        do {
            return try body()
        } catch let error as RemoteError {
            throw error
        } catch let error as MusicError {
            throw RemoteError(error)
        }
    }
}

/// Keeps the helper's searches within what Apple's search service allows, about 20 a minute.
public struct SearchLimiter: Sendable {
    public let limit: Int
    public let window: Double
    private var times: [Double] = []

    public init(limit: Int = 20, window: Double = 60) {
        self.limit = limit
        self.window = window
    }

    /// Nil when the search may go out now, and it is then counted. Otherwise the seconds to wait.
    /// One that can be done without goes out only where `spare` more could go out after it.
    public mutating func admit(at now: Double, leaving spare: Int = 0) -> Int? {
        times.removeAll { now - $0 >= window }
        if let wait = wait(for: 1, at: now, leaving: spare) { return wait }
        times.append(now)
        return nil
    }

    /// Nil when `searches` that can be done without may go out now, one after another. Otherwise the
    /// seconds until they may. Nothing is counted.
    public func wait(for searches: Int, at now: Double, leaving spare: Int = 0) -> Int? {
        let counted = times.filter { now - $0 < window }
        let tooMany = counted.count + searches - max(searches, limit - spare)
        guard tooMany > 0 else { return nil }
        return max(1, Int((window - (now - counted[tooMany - 1])).rounded(.up)))
    }
}

/// The helper's recent answers from the search service, so that the same question is not asked twice
/// in a few minutes.
public struct RecentAnswers<Value: Sendable>: Sendable {
    public let capacity: Int
    public let lifetime: Double
    private var entries: [(key: String, at: Double, value: Value)] = []

    public init(capacity: Int = 40, lifetime: Double = 300) {
        self.capacity = capacity
        self.lifetime = lifetime
    }

    public mutating func value(for key: String, at now: Double) -> Value? {
        entries.removeAll { now - $0.at >= lifetime }
        return entries.first { $0.key == key }?.value
    }

    public mutating func keep(_ value: Value, for key: String, at now: Double) {
        entries.removeAll { $0.key == key }
        entries.append((key, now, value))
        if entries.count > capacity { entries.removeFirst(entries.count - capacity) }
    }
}
