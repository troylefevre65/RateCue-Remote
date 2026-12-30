// SPDX-License-Identifier: GPL-3.0-only
import Foundation

/// What the listener chose: an album from its top, or one track of it.
public struct PlayRequest: Codable, Equatable, Sendable {
    public let link: MusicLink
    /// The album's title, which what Music plays is checked against.
    public let album: String
    /// The chosen track's title. Nil for the album from its top.
    public let title: String?
    /// How many tracks of the album come before the chosen one. 0 for the album from its top.
    public let skips: Int

    public init(link: MusicLink, album: String, title: String? = nil, skips: Int = 0) {
        self.link = link
        self.album = album
        self.title = title
        self.skips = max(0, skips)
    }
}

public struct PlaySettings: Codable, Equatable, Sendable {
    /// The wait between handing Music the link and telling it to play.
    public var linkSettle = 1.0
    /// The wait used for the one second try, made when Music played another album than the linked one.
    public var linkSettleOnRetry = 3.0
    /// How long Music may take to say it is playing.
    public var startTimeout = 10.0
    /// How long to wait for Music to start before sending play again.
    public var playResend = 1.5
    /// The longest a whole sequence may take, whatever Music does: this much, and `longestPerSkip`
    /// more for each skip. A sequence that reaches it sends Music nothing more.
    public var longest = 30.0
    public var longestPerSkip = 2.0
    /// How long Music may take to change track after a skip, before the skip is sent once more.
    public var skipTimeout = 3.0
    /// From how many tracks before the chosen one of an album Music is told to go straight to it.
    /// With one before it, that is one command either way.
    public var straightFrom = 2
    /// How often Music is to say that it is still on the track before, `poll` seconds apart, until it
    /// is told once more to go straight to a track. On Dec 25, 2026 it took the Hi-Fi Mac's Music 0.3
    /// to 0.6 seconds to go. Its answers are counted and not the seconds, because a Music that stood
    /// still for a while has not had its time.
    public var straightLooks = 15
    /// How far that track is to have played as well by then, in seconds.
    public var straightHeard = 1.0
    /// How often Music is asked at most, for a track that is not heard.
    public var straightLooksAtMost = 40
    /// How long the chosen track's position may stay at 0 once Music says it is playing.
    public var soundTimeout = 10.0
    public var poll = 0.1
    /// How long Music may take to say it is playing, when a playlist is begun for one of its tracks.
    /// After it the track is played by itself.
    public var onwardStartTimeout = 4.0
    /// For how long after a playlist has begun Music's word that it is not shuffled is looked at
    /// again, where the sound of its first track is not waited for. On Dec 25, 2026 Music's window
    /// had the shuffle of a playlist 0.15 to 0.25 seconds after its player had it.
    public var shuffleSettle = 0.5
    /// How long Music may take to begin a station after it was handed the link, before a Music that
    /// stands silent is handed it once more. On Dec 25, 2026 it was playing after 0.9 seconds.
    public var stationRetryAfter = 5.0
    /// How often it is said that Music plays on with what it had, while a station is waited for. The first
    /// time is this long after the link, since by then another track played on Dec 25, 2026.
    public var playsOnEvery = 1.0

    public init() {}
}

public enum PlayFailure: String, Codable, Equatable, Sendable {
    /// Music did not say it was playing in time. Music 1.7.3 does not start at all while its own
    /// volume is at 0.
    case musicDidNotStart
    /// Music is playing an album other than the linked one, after the second try as well.
    case wrongAlbum
    /// Music did not change track after a skip, sent twice.
    case skipNotActedOn
    /// The track reached is not the chosen one.
    case wrongTrack
    /// Music says it is playing and the position did not move.
    case noSound
    /// The listener chose something else, or sent a transport command, while this was under way.
    case replaced
    /// The sequence reached the longest time it is allowed.
    case tookTooLong
    /// The playlist chosen has no tracks. Music was sent nothing, and goes on with what it had.
    case emptyPlaylist
    /// Music put up an alert of its own while the sequence was under way. It plays nothing while
    /// the alert stands, and nothing more was sent once it was seen.
    case musicShowsAnAlert
    /// Music was handed a station's link and goes on with the track it was playing. It does so when
    /// that station is on already, and Music's scripting does not say which station is on.
    case musicWentOnAsItWas
}

/// What a play sequence does with Music's shuffle.
///
/// A choice may say what Music's shuffle is to be, and otherwise it stays as Music has it. One
/// thing stands in the way. A track of a catalog album is reached by starting the album from its
/// top and skipping, in the album's order, and a shuffled Music starts where it likes and skips to
/// where it likes. So for such a track the shuffle is off while the track is reached, and is set
/// to what it is to be once the track is heard.
public struct ShufflePlan: Equatable, Sendable {
    /// What Music's shuffle is set to before it is told to play. Nil when nothing is sent.
    public var before: Bool?
    /// What it is set to once the chosen track is heard. Nil when nothing is sent.
    public var after: Bool?
    /// True for a catalog album from its top, shuffled: Music picks the track it begins with, so
    /// the track it begins with is not checked against the album's first.
    public var musicPicksTheFirst = false
    /// True to turn Music's repeat off before it is told to play, because it stands at one track
    /// over and over. Whoever chooses an album or a playlist from a remote does not mean its first
    /// track without end, and on Dec 22, 2026 that is what a playlist shuffled from the phone gave:
    /// Music's repeat was at One, set by nothing of this project, and each track began again at
    /// its end. Sent where the shuffle is, once there is known to be something to play.
    public var endsRepeatOfOne = false
    /// What the choice asked of Music's shuffle, for a playlist or a track of the library. It is
    /// compared with what Music says once it has begun, since what Music said before may not have
    /// been so: `playWhole` has it. Nil for a choice that asked nothing.
    public var asked: Bool?

    public init(
        before: Bool? = nil, after: Bool? = nil, musicPicksTheFirst: Bool = false, endsRepeatOfOne: Bool = false, asked: Bool? = nil
    ) {
        self.before = before
        self.after = after
        self.musicPicksTheFirst = musicPicksTheFirst
        self.endsRepeatOfOne = endsRepeatOfOne
        self.asked = asked
    }

    /// Music's shuffle is not touched and not known: the sequence as it was before shuffle.
    public static let none = ShufflePlan()

    /// `asked` is what the choice said of shuffle and `was` is how Music had it, each nil when
    /// unknown. `skipsToATrack` is true for one track of a catalog album.
    public static func make(asked: Bool?, was: Bool?, skipsToATrack: Bool) -> ShufflePlan {
        // Neither asked for nor read: nothing is known that could be set.
        guard let wanted = asked ?? was else { return .none }
        let meanwhile = skipsToATrack ? false : wanted
        return ShufflePlan(
            before: meanwhile != was ? meanwhile : nil, after: wanted != meanwhile ? wanted : nil,
            musicPicksTheFirst: !skipsToATrack && wanted
        )
    }
}

/// What came of telling Music to go straight to a track further on in what it has lined up.
public enum Straight: String, Codable, Equatable, Sendable {
    /// Music went to the chosen track.
    case reached
    /// Music's Remote service did not take it, or Music stayed on the track that played.
    case stayed
    /// Music went to another track than the chosen one.
    case elsewhere
}

public enum PlayStage: Equatable, Sendable {
    case opening
    case starting
    case skipping(track: Int, of: Int)
    case playing
    case failed(PlayFailure)
}

/// A station's link that Music was handed, and what Music was playing until then.
///
/// Its link names the station, and a listener's own station stands for that listener. So this is no
/// part of an outcome, which a trial writes down.
public struct StationUnderWay: Sendable {
    let link: MusicLink
    /// When Music was handed it, by the sequence's clock.
    let at: Double
    /// The track that played until then, and how far it was. A Music that was silent has none: whatever
    /// plays after the link is then the link's doing.
    let before: TrackInfo?
    let position: Double

    /// Whether Music goes on with the track from before the link. A station may begin with the very track
    /// that played, and that track is then nearer its start.
    func goesOnAsItWas(_ now: NowPlaying) -> Bool {
        guard let before, let track = now.track else { return false }
        return before.isTheSame(as: track) && (now.position ?? 0) >= position
    }
}

/// What a run of the play sequence came to, with what a trial needs to count.
public struct PlayOutcome: Codable, Equatable, Sendable {
    public var played = false
    public var failure: PlayFailure?
    /// What Music was left on, played or not.
    public var leftOn: TrackInfo?
    public var albumMatch: TitleMatch?
    public var titleMatch: TitleMatch?
    /// True when Music started another album at the first try, or no station, and the link was
    /// handed over again.
    public var linkRetried = false
    /// How far that other album was seen to have played when it was stopped, in seconds. Nil when
    /// no other album started. Above 0 means some of it was heard.
    public var otherAlbumPosition: Double?
    /// How many times play was sent before Music started. More than 1 means the album's page was
    /// still loading when the first went out.
    public var playCommands = 0
    public var skipsSent = 0
    /// Skips sent a second time because Music's track had not changed.
    public var skipsRepeated = 0
    /// How many times play was sent to a Music that stood paused or stopped on the chosen track.
    public var resumes = 0
    /// For a track of a playlist: true when Music was started in a way that leaves the playlist
    /// lined up after the track, and false when the track was played by itself, after which Music
    /// stops. Nil for anything else that was chosen.
    public var playsOn: Bool?
    /// True when Music was on another track than the chosen one, in a way that was to leave the
    /// playlist lined up. That track was stopped at once, and the chosen one played by itself.
    public var otherTrackBegun = false
    /// What came of telling Music to go straight to the chosen track. Nil when it was not told to.
    public var straight: Straight?
    /// How many times it was told to.
    public var straightSent = 0
    /// True when a playlist had begun with another shuffle than the one asked for, so that the
    /// shuffle was set then and the playlist begun once more.
    public var begunAgainForShuffle = false
    /// Each track Music made current on the way, the first track of the album first.
    public var titlesPassed: [String] = []
    /// How far each track that was skipped over was last seen to have played before Music left it,
    /// in seconds. A value above 0 means some of that track was heard.
    public var skippedTrackPositions: [Double] = []
    /// From the play command until Music said it was playing.
    public var secondsToPlayingState: Double?
    /// From the play command until the position of the track left playing had moved.
    public var secondsToSound: Double?
    /// From the first command to the end of the sequence.
    public var secondsTotal = 0.0
    /// How many times Music did not answer in time when asked what was playing. The sequence asks
    /// again: a Music that has just been opened can take ten seconds over its first answer.
    public var readsUnanswered = 0

    /// The most that any skipped-over track had played. 0 when none was heard.
    public var heardOnTheWay: Double { skippedTrackPositions.max() ?? 0 }

    public init() {}
}

/// Makes Music play a catalog album, or one track of it, with the commands of its scripting
/// dictionary: a link, stop, play, and one skip at a time. Each step waits for Music and checks what
/// it reports. A sequence ends within its timeouts and never loops.
///
/// Where it is handed a way to have Music go straight to a track further on, that takes the place
/// of the skips, and lets a playlist go on from any of its tracks. What Music then plays is checked
/// as after a skip, and where it is not the chosen track the sequence does as it does without.
///
/// It sends Music nothing else. In particular it never touches Music's volume or its `mute`
/// property: in Music 1.7.3, setting `mute` puts the volume at 0 and clearing it does not bring the
/// volume back (seen Dec 21, 2026).
public struct PlaySequence {
    public let settings: PlaySettings

    public init(settings: PlaySettings = PlaySettings()) {
        self.settings = settings
    }

    /// `isCancelled` is asked between steps and while waiting. Once it answers true the sequence sends
    /// Music nothing more and ends as `replaced`. One thing is still sent then, and when the
    /// sequence fails: a shuffle that the sequence turned off to reach a track is turned on again,
    /// since it is the listener's setting and was to be off only while the sequence ran. That
    /// changes nothing that is heard. It is not sent to a Music that gave no answer in time, is not
    /// running or may not be controlled: a Music in that state is sent nothing.
    public func run(
        _ request: PlayRequest, music: any MusicControlling, pacing: any Pacing, shuffle: ShufflePlan = .none,
        straight: (any LinedUpPlaying)? = nil, isCancelled: () -> Bool = { false }, report: (PlayStage) -> Void = { _ in }
    ) throws -> PlayOutcome {
        var outcome = PlayOutcome()
        unanswered.count = 0
        let begun = pacing.now()
        let deadline = begun + settings.longest + settings.longestPerSkip * Double(request.skips)
        var shuffleSent = (before: false, after: false)
        var thrown: (any Error)?
        do {
            try perform(
                request, shuffle: shuffle, shuffleSent: &shuffleSent, straight: straight, music: music, pacing: pacing, outcome: &outcome,
                isCancelled: { isCancelled() || pacing.now() >= deadline }, report: report
            )
        } catch is AlertShown {
            outcome.failure = .musicShowsAnAlert
            outcome.played = false
        } catch is Replaced {
            outcome.failure = isCancelled() ? .replaced : .tookTooLong
            outcome.played = false
        } catch {
            thrown = error
        }
        if let after = shuffle.after, shuffleSent.before, !shuffleSent.after, Self.musicTakesCommands(after: thrown) {
            _ = try? music.setShuffle(after)
        }
        if let thrown { throw thrown }
        outcome.secondsTotal = pacing.now() - begun
        outcome.readsUnanswered = unanswered.count
        report(outcome.failure.map(PlayStage.failed) ?? .playing)
        return outcome
    }

    /// Plays a track or a playlist of the library directly, or a playlist from one of its tracks:
    /// stop, the one play command, and a wait for the position to move. A track is checked by its
    /// lasting identifier.
    ///
    /// A playlist from one of its tracks takes more than the one command, because Music's command
    /// for a track of a playlist plays that track and nothing after it: `startPlaylistTrack` has it.
    ///
    /// Before the stop Music is asked whether it has what was chosen. A stop with nothing to start
    /// after it ends what the listener had on and leaves silence. So a playlist with no tracks ends
    /// as `emptyPlaylist`, and a track or a playlist Music no longer has ends with Music's own error,
    /// each with nothing sent. So does a choice that is over by then, and one that finds Music showing an
    /// alert: Music can take seconds over those questions.
    ///
    /// Music's shuffle is set after that question and before the stop, when the choice asks for
    /// another setting than Music has. Music then starts a shuffled playlist on a track of its own
    /// choosing, and plays a chosen track first whatever the shuffle. It is compared once more when
    /// Music has begun, since Music does not always say how it stands: `playWhole` has that.
    public func runLibrary(
        _ reference: ItemReference, music: any MusicControlling, pacing: any Pacing, shuffle: ShufflePlan = .none,
        straight: (any LinedUpPlaying)? = nil, isCancelled: () -> Bool = { false }, report: (PlayStage) -> Void = { _ in }
    ) throws -> PlayOutcome {
        var outcome = PlayOutcome()
        unanswered.count = 0
        let begun = pacing.now()
        let deadline = begun + settings.longest
        func isOver() -> Bool { isCancelled() || pacing.now() >= deadline }
        do {
            guard try music.tracksToPlay(for: reference) > 0 else { throw NothingToPlay() }
            let way = try wayThroughThePlaylist(to: reference, shuffled: shuffle.musicPicksTheFirst, music: music, straight: straight)
            if isOver() { throw Replaced() }
            try notIntoAnAlert(music)
            if shuffle.endsRepeatOfOne { try music.setRepeat(.off) }
            if let setting = shuffle.before { try music.setShuffle(setting) }
            report(.starting)
            try music.stop()
            let playCommandAt = pacing.now()
            var chosen: String?
            var begins = true
            switch reference {
            case let .library(persistentID):
                try music.playLibraryTrack(persistentID: persistentID)
                chosen = persistentID
                outcome.playCommands = 1
            case let .playlist(persistentID):
                // An "off" that is as asked is looked at until the track is heard: nothing is lost
                // by it, since the sound is waited for anyway.
                begins = try playWhole(
                    persistentID, shuffle: shuffle.asked, startWithin: settings.startTimeout,
                    offHoldsAfter: shuffle.asked == true ? settings.shuffleSettle : .infinity, music: music, pacing: pacing,
                    outcome: &outcome, isCancelled: isOver
                ) != nil
            case let .playlistTrack(playlistID, trackID, index):
                try startPlaylistTrack(
                    playlistID: playlistID, trackID: trackID, index: index, way: way, shuffle: shuffle, straight: straight,
                    music: music, pacing: pacing, outcome: &outcome, isCancelled: isOver
                )
                chosen = trackID
            case .catalog: preconditionFailure("A catalog item is played with run(_:).")
            case .librarySet: preconditionFailure("A part of the library is listed, and not played.")
            case .catalogArtist: preconditionFailure("An artist of the catalog is listed, and not played.")
            case .station: preconditionFailure("A station is played with runStation(_:).")
            }
            var shuffleNow: Bool?
            // A playlist that has not begun by now is not waited for a second time.
            let heard = !begins ? nil : try waitFor(music: music, pacing: pacing, timeout: settings.soundTimeout, isCancelled: isOver, where: { now in
                shuffleNow = now.shuffle
                return now.state == .playing && (now.position ?? 0) > 0 ? now.track : nil
            })
            outcome.leftOn = heard ?? (try? music.nowPlaying())?.track
            if let heard {
                outcome.secondsToSound = pacing.now() - playCommandAt
                outcome.titlesPassed = [heard.title]
                if let chosen, heard.persistentID != chosen {
                    outcome.failure = .wrongTrack
                } else {
                    outcome.played = true
                    // A track by itself has no order to begin again for. The setting is made what
                    // was asked all the same, so that the state does not say Music is shuffled when
                    // nobody asked for it. The track is heard, and goes on whatever comes of this.
                    if let asked = shuffle.asked, shuffleNow == !asked { _ = try? music.setShuffle(asked) }
                }
            } else {
                outcome.failure = outcome.leftOn == nil ? .musicDidNotStart : .noSound
            }
        } catch is AlertShown {
            outcome.failure = .musicShowsAnAlert
            outcome.played = false
        } catch is Replaced {
            outcome.failure = isCancelled() ? .replaced : .tookTooLong
        } catch is NothingToPlay {
            outcome.failure = .emptyPlaylist
        }
        outcome.secondsTotal = pacing.now() - begun
        outcome.readsUnanswered = unanswered.count
        report(outcome.failure.map(PlayStage.failed) ?? .playing)
        return outcome
    }

    /// Plays a station of Apple Music's: the link, and a wait for a track to be heard.
    ///
    /// Music starts a station by its link alone. On Dec 25, 2026 the Hi-Fi Mac's Music was playing
    /// one 0.9 seconds after it was handed the link, with nothing else sent. The stop and the play
    /// that an album takes do harm here: sent after a station's link the same morning, they ended
    /// what was on, and six plays then started nothing. So neither follows the link.
    ///
    /// A Music that was playing and goes on with its track is left with it: that is what Music does
    /// with the link of the station that is on. A Music that stood silent, and does after
    /// `stationRetryAfter`, is stopped, where it stood paused on a track, and handed the link once
    /// more: the station may be the one it was paused on. What Music does then was not tried, nor
    /// what it does with a station's link while it is stopped. Nothing can start but the station,
    /// since no play is sent.
    ///
    /// Music's shuffle is left alone, since a station has no order to keep. A repeat of one track is
    /// ended first, as for every choice.
    ///
    /// Whoever hears nothing yet taps the station once more. `underWay` is the link that Music was handed
    /// last, where nothing else was chosen since, and `handed` is told of each that it is handed here. Where
    /// that is the same station, a moment ago, and Music has gone on to it, heard or not, the second tap is
    /// the same choice: Music is sent nothing, and the wait is for the track it is on. On Dec 30, 2026 a
    /// station took 9.2 seconds to be heard at the Hi-Fi Mac, which had just been started, and was tapped
    /// again as it began. The helper waited 15 seconds for yet another track then, and no remote was told
    /// meanwhile what was playing.
    ///
    /// `playsOn` is called every `playsOnEvery` seconds while Music plays on with its track. That is for up
    /// to 15 seconds where the station is on already, and is no time to leave anybody in the dark.
    public func runStation(
        _ link: MusicLink, underWay: StationUnderWay? = nil, music: any MusicControlling, pacing: any Pacing,
        endsRepeatOfOne: Bool = false, isCancelled: () -> Bool = { false }, handed: (StationUnderWay) -> Void = { _ in },
        playsOn: () -> Void = {}, report: (PlayStage) -> Void = { _ in }
    ) throws -> PlayOutcome {
        var outcome = PlayOutcome()
        unanswered.count = 0
        let begun = pacing.now()
        let deadline = begun + settings.longest
        do {
            try startStation(
                link, underWay: underWay, music: music, pacing: pacing, endsRepeatOfOne: endsRepeatOfOne, outcome: &outcome,
                isCancelled: { isCancelled() || pacing.now() >= deadline }, handed: handed, playsOn: playsOn, report: report
            )
        } catch is AlertShown {
            outcome.failure = .musicShowsAnAlert
        } catch is Replaced {
            outcome.failure = isCancelled() ? .replaced : .tookTooLong
        }
        outcome.secondsTotal = pacing.now() - begun
        outcome.readsUnanswered = unanswered.count
        report(outcome.failure.map(PlayStage.failed) ?? .playing)
        return outcome
    }

    private func startStation(
        _ link: MusicLink, underWay: StationUnderWay?, music: any MusicControlling, pacing: any Pacing, endsRepeatOfOne: Bool,
        outcome: inout PlayOutcome, isCancelled: () -> Bool, handed: (StationUnderWay) -> Void, playsOn: () -> Void,
        report: (PlayStage) -> Void
    ) throws {
        let was = try music.nowPlaying()
        if isCancelled() { throw Replaced() }
        try notIntoAnAlert(music)
        if endsRepeatOfOne { try music.setRepeat(.off) }
        report(.starting)
        let under: StationUnderWay
        if let underWay, underWay.link == link, pacing.now() - underWay.at < settings.stationRetryAfter + settings.startTimeout,
           was.state == .playing, !underWay.goesOnAsItWas(was) {
            under = underWay
        } else {
            // For the first time, or anew: a Music that goes on with what it played, or stands silent, may
            // have taken no notice of the link.
            under = StationUnderWay(link: link, at: pacing.now(), before: was.state == .playing ? was.track : nil, position: was.position ?? 0)
            // Before it is sent: a Music that leaves it unanswered may have taken it.
            handed(under)
            try music.openLocation(link)
        }
        var saidAt = pacing.now()
        let begins: (NowPlaying) -> TrackInfo? = { now in
            guard now.state == .playing, (now.position ?? 0) > 0 else { return nil }
            guard under.goesOnAsItWas(now) else { return now.track }
            if pacing.now() - saidAt >= settings.playsOnEvery {
                saidAt = pacing.now()
                playsOn()
            }
            return nil
        }
        var heard = try waitFor(music: music, pacing: pacing, timeout: settings.stationRetryAfter, isCancelled: isCancelled, where: begins)
        if heard == nil {
            // Music may ask about the tracks it has lined up, before it lets a station begin.
            try notIntoAnAlert(music)
            let now = try music.nowPlaying()
            if now.state != .playing {
                if now.track != nil { try music.stop() }
                outcome.linkRetried = true
                handed(StationUnderWay(link: link, at: pacing.now(), before: nil, position: 0))
                try music.openLocation(link)
            }
            heard = try waitFor(music: music, pacing: pacing, timeout: settings.startTimeout, isCancelled: isCancelled, where: begins)
        }
        if let heard {
            outcome.played = true
            outcome.leftOn = heard
            outcome.titlesPassed = [heard.title]
            outcome.secondsToSound = pacing.now() - under.at
            return
        }
        try notIntoAnAlert(music)
        let now = try? music.nowPlaying()
        outcome.leftOn = now?.track
        guard now?.state == .playing else {
            outcome.failure = .musicDidNotStart
            return
        }
        let goesOn = if let before = under.before, let track = now?.track { before.isTheSame(as: track) } else { false }
        outcome.failure = goesOn ? .musicWentOnAsItWas : .noSound
    }

    /// Has Music go on from a track that it came to by itself and does not play: `Standstill` has when
    /// that is so.
    ///
    /// That is `next`, once more where Music stays on the track as a skip is, and then `play` where it
    /// stands still on the one it went to as well. Play is not sent for the track it stands at: made by
    /// hand on Dec 27, 2026, it had Music stop and let go of that track, with nothing to go on from.
    ///
    /// Whether `next` gets Music on there was not seen. The sequence sends a Music that has stopped with
    /// no track nothing more, and it ends within its times whatever Music does.
    public func runPast(
        _ databaseID: Int, music: any MusicControlling, pacing: any Pacing, isCancelled: () -> Bool = { false }
    ) throws -> PlayOutcome {
        var outcome = PlayOutcome()
        unanswered.count = 0
        let begun = pacing.now()
        let deadline = begun + settings.longest
        do {
            try goPast(databaseID, music: music, pacing: pacing, outcome: &outcome, isCancelled: { isCancelled() || pacing.now() >= deadline })
        } catch is AlertShown {
            outcome.failure = .musicShowsAnAlert
        } catch is Replaced {
            outcome.failure = pacing.now() >= deadline ? .tookTooLong : .replaced
        }
        outcome.secondsTotal = pacing.now() - begun
        outcome.readsUnanswered = unanswered.count
        return outcome
    }

    private func goPast(
        _ databaseID: Int, music: any MusicControlling, pacing: any Pacing, outcome: inout PlayOutcome, isCancelled: () -> Bool
    ) throws {
        var last = try music.nowPlaying()
        outcome.leftOn = last.track
        // Somebody was quicker, at the Mac.
        guard Standstill.isAtABeginning(last), last.track?.databaseID == databaseID else { throw Replaced() }
        let nextAt = pacing.now()
        var reached: TrackInfo?
        while reached == nil, last.track != nil, outcome.skipsSent < 2 {
            if isCancelled() { throw Replaced() }
            try notIntoAnAlert(music)
            try music.nextTrack()
            outcome.skipsSent += 1
            reached = try waitFor(music: music, pacing: pacing, timeout: settings.skipTimeout, isCancelled: isCancelled, where: { now in
                last = now
                return now.track?.databaseID == databaseID ? nil : now.track
            })
        }
        outcome.skipsRepeated = max(0, outcome.skipsSent - 1)
        outcome.leftOn = last.track
        guard reached != nil else {
            outcome.failure = last.track == nil ? .musicDidNotStart : .skipNotActedOn
            return
        }
        // A Music that was paused can be so on the next track too, and is told to play at once.
        let soundDeadline = pacing.now() + settings.soundTimeout
        var heard: TrackInfo?
        while heard == nil, last.track != nil, pacing.now() < soundDeadline {
            if isCancelled() { throw Replaced() }
            if last.state != .playing {
                try notIntoAnAlert(music)
                try music.play()
                outcome.resumes += 1
            }
            heard = try waitFor(music: music, pacing: pacing, timeout: settings.playResend, isCancelled: isCancelled, where: { now in
                last = now
                return now.state == .playing && (now.position ?? 0) > 0 ? now.track : nil
            })
        }
        outcome.leftOn = last.track
        guard heard != nil else {
            outcome.failure = last.track == nil ? .musicDidNotStart : .noSound
            return
        }
        outcome.secondsToSound = pacing.now() - nextAt
        outcome.played = true
    }

    /// Plays a playlist whole, after Music has been stopped, and answers with the track it begins
    /// with once Music says it is playing, or nil when it does not say so in time.
    ///
    /// Music's shuffle is compared then with what was asked, because what Music said of it before
    /// may not have been so. It keeps a setting for the library, and says "off" whatever that is
    /// while a station or an album of Apple Music plays. On Dec 25, 2026 the Hi-Fi Mac's setting was
    /// on, and a playlist asked for in its own order after a station played shuffled, five times of
    /// five. Sent an "off" while the station played, or after a stop, Music kept it on.
    ///
    /// Once the playlist has begun Music says how the setting stands, and takes another. So where it
    /// is not as asked it is set then, and the playlist is stopped and begun once more, as a choice
    /// is. That evening Music had said so 0.4 seconds after it was told to play, before the track was
    /// heard, and the second time it began with the playlist's first track, the next ones lined up in
    /// their order. It is done once. Music keeps the setting, so the choice after it begins right at
    /// once.
    ///
    /// An "on" is news, and is believed at once. An "off" is also what Music said behind the station,
    /// and it may go on saying so for a moment after it is playing: whether it does was not seen. So
    /// an "off" holds when the track is heard, or when the track has been on for `settle` seconds.
    /// Where it is known which track the playlist begins with in its order, `first`, an "off" with
    /// that track on holds at once.
    private func playWhole(
        _ playlistID: String, first: String? = nil, shuffle asked: Bool?, startWithin timeout: Double, offHoldsAfter settle: Double,
        music: any MusicControlling, pacing: any Pacing, outcome: inout PlayOutcome, isCancelled: () -> Bool
    ) throws -> TrackInfo? {
        var shuffleNow: Bool?
        func begin() throws -> TrackInfo? {
            try music.playPlaylist(persistentID: playlistID)
            outcome.playCommands += 1
            var begun: TrackInfo?
            var since: Double?
            _ = try waitFor(music: music, pacing: pacing, timeout: timeout, isCancelled: isCancelled, where: { now in
                begun = now.state == .playing ? now.track : nil
                guard begun != nil else { return nil }
                shuffleNow = now.shuffle
                let playingFor = pacing.now() - (since ?? pacing.now())
                since = pacing.now() - playingFor
                let holds = shuffleNow != false || (now.position ?? 0) > 0 || playingFor >= settle || begun?.persistentID == first
                return asked == nil || holds ? begun : nil
            })
            return begun
        }
        let begun = try begin()
        guard begun != nil, let asked, shuffleNow == !asked else { return begun }
        if isCancelled() { throw Replaced() }
        try notIntoAnAlert(music)
        try music.setShuffle(asked)
        try music.stop()
        outcome.begunAgainForShuffle = true
        return try begin()
    }

    /// For a track of a playlist that the playlist is to go on from: how Music comes to it. Nil for
    /// any other choice, and where the track is to be played by itself: while Music is to shuffle,
    /// when it begins a playlist where it likes; for a track Music goes past; for one further down
    /// while there is no way straight to it; and where Music's list of the playlist could not be
    /// read, as when the playlist changes just then. A Music that does not answer ends the choice.
    ///
    /// Asked before Music is stopped, so that what plays goes on meanwhile.
    private func wayThroughThePlaylist(
        to reference: ItemReference, shuffled: Bool, music: any MusicControlling, straight: (any LinedUpPlaying)?
    ) throws -> PlaylistContents.Way? {
        guard case let .playlistTrack(playlistID, trackID, index) = reference, !shuffled else { return nil }
        // Music begins with the track in the first place, or goes past it. What it begins with says which.
        if index == 1 { return PlaylistContents.Way(first: trackID, before: 0) }
        guard let straight, straight.canPlayFurtherOn() else { return nil }
        do {
            return try music.playlistTracks(persistentID: playlistID).way(to: trackID, at: index)
        } catch MusicError.unreadableReply {
            return nil
        } catch MusicError.failed {
            return nil
        }
    }

    /// Starts a playlist at one of its tracks, after Music has been stopped.
    ///
    /// Music's command for it, `play track N of` the playlist, plays that one track: on Dec 23, 2026
    /// the Hi-Fi Mac's Music had nothing lined up after such a track, a `next` had nothing to go to,
    /// and the owner's playlist of 129 tracks, chosen at its first place, played that track and
    /// stopped. A playlist played whole has the rest lined up. So where the `way` to the chosen track
    /// is known, the playlist is played whole, and Music is told to go straight to that track. On
    /// Dec 25 it did, from the first track of a playlist to its seventh place: the track was heard 1.6
    /// seconds after the telling, with the rest of the playlist behind it.
    ///
    /// Music is told as soon as the playlist's first track is on, so that this one is not heard, and a
    /// RateCue on the Mac does not set the device for it.
    ///
    /// The track Music comes to is checked. When it is another one, as when the first place holds a
    /// track Music passes over, it is stopped at once, before its position has moved, and the
    /// chosen track is played by Music's command for it, alone.
    private func startPlaylistTrack(
        playlistID: String, trackID: String, index: Int, way: PlaylistContents.Way?, shuffle: ShufflePlan, straight: (any LinedUpPlaying)?,
        music: any MusicControlling, pacing: any Pacing, outcome: inout PlayOutcome, isCancelled: () -> Bool
    ) throws {
        if let way {
            let begun = try playWhole(
                playlistID, first: way.first, shuffle: shuffle.asked, startWithin: settings.onwardStartTimeout,
                offHoldsAfter: settings.shuffleSettle, music: music, pacing: pacing, outcome: &outcome, isCancelled: isCancelled
            )
            var reached = begun
            // The places are counted from the track the playlist begins with in its order.
            if way.before > 0, let begun, begun.persistentID == way.first, let straight {
                reached = try goStraight(
                    by: way.before, from: begun, with: straight, music: music, pacing: pacing, outcome: &outcome, isCancelled: isCancelled,
                    isTheChosen: { $0.persistentID == trackID }
                )
            }
            if reached?.persistentID == trackID {
                outcome.playsOn = true
                return
            }
            if begun != nil {
                outcome.otherTrackBegun = true
                try music.stop()
            }
            if isCancelled() { throw Replaced() }
        }
        try notIntoAnAlert(music)
        try music.playPlaylistTrack(playlistID: playlistID, trackID: trackID, index: index)
        outcome.playCommands += 1
        outcome.playsOn = false
    }

    /// Tells Music to go straight to the track `places` after `before`, which plays, and answers
    /// with the track it goes to. Nil when it says that it does not take it, and when it stays where
    /// it is.
    ///
    /// A Music that stays is told once more, as a skip is sent once more. Music counts from the track
    /// that plays, so one that acts on both ends up twice as far, and it can do so after the chosen
    /// track was heard and nobody looks any more. So it is told again only when the first telling is
    /// over. Each time it was tried, the track that played had been heard for half a second or longer.
    /// Here it is not heard yet, and what Music does then was not seen: it may let the telling go by,
    /// or keep it until the track is heard. So that track is to have been heard for `straightHeard`
    /// seconds, and Music is to have said `straightLooks` times that it is still on it.
    ///
    /// One that goes twice as far all the same is on another track than the chosen one, and is not
    /// left to play.
    private func goStraight(
        by places: Int, from before: TrackInfo, with straight: any LinedUpPlaying, music: any MusicControlling, pacing: any Pacing,
        outcome: inout PlayOutcome, isCancelled: () -> Bool, isTheChosen: (TrackInfo) -> Bool
    ) throws -> TrackInfo? {
        // How far the track being left is seen to have played before Music leaves it.
        var heard = 0.0
        for _ in 1...2 {
            if isCancelled() { throw Replaced() }
            try notIntoAnAlert(music)
            let taken: Bool
            do {
                taken = try straight.play(furtherOnBy: places)
            } catch UpNextFailure.noAnswer {
                // It did not say, and may have taken it all the same.
                taken = true
            } catch is UpNextFailure {
                // There is no way to Music, and it was told nothing.
                return nil
            }
            outcome.straightSent += 1
            outcome.straight = .stayed
            guard taken else { return nil }
            var reached: TrackInfo?
            var looks = 0
            while reached == nil, looks < settings.straightLooks || (heard < settings.straightHeard && looks < settings.straightLooksAtMost) {
                pacing.sleep(settings.poll)
                looks += 1
                reached = try waitFor(music: music, pacing: pacing, timeout: 0, isCancelled: isCancelled, where: { now in
                    guard let track = now.track else { return nil }
                    guard track.databaseID != before.databaseID else {
                        heard = max(heard, now.position ?? 0)
                        return nil
                    }
                    return track
                })
            }
            if let reached {
                outcome.skippedTrackPositions.append(heard)
                outcome.straight = isTheChosen(reached) ? .reached : .elsewhere
                return reached
            }
        }
        return nil
    }

    private struct Replaced: Error {}
    /// Music was seen to show an alert, before something that plays was to be sent.
    private struct AlertShown: Error {}

    /// What is sent before each command that plays, once a sequence is under way. A Music that
    /// stands in an alert keeps what it is sent and acts on all of it when the alert closes.
    private func notIntoAnAlert(_ music: any MusicControlling) throws {
        if music.showsAnAlert { throw AlertShown() }
    }
    private struct NothingToPlay: Error {}

    /// False after an error that says Music is not there to be sent anything more.
    private static func musicTakesCommands(after error: (any Error)?) -> Bool {
        switch error as? MusicError {
        case .timedOut?, .notRunning?, .notAllowed?: false
        // A fault in Music's window says nothing against Music taking a command.
        default: true
        }
    }

    /// Counts unanswered questions across the steps of one run.
    private final class Unanswered {
        var count = 0
    }

    private let unanswered = Unanswered()

    private func perform(
        _ request: PlayRequest, shuffle: ShufflePlan, shuffleSent: inout (before: Bool, after: Bool),
        straight: (any LinedUpPlaying)?, music: any MusicControlling, pacing: any Pacing,
        outcome: inout PlayOutcome, isCancelled: () -> Bool, report: (PlayStage) -> Void
    ) throws {
        if isCancelled() { throw Replaced() }
        if shuffle.endsRepeatOfOne { try music.setRepeat(.off) }
        if let before = shuffle.before {
            try music.setShuffle(before)
            shuffleSent.before = true
        }
        guard var (current, playCommandAt) = try beginAlbum(
            request, music: music, pacing: pacing, outcome: &outcome, isCancelled: isCancelled, report: report
        ) else { return }

        // The chosen track, straight.
        if request.skips >= settings.straightFrom, let straight {
            let reached = try goStraight(
                by: request.skips, from: current, with: straight, music: music, pacing: pacing, outcome: &outcome, isCancelled: isCancelled,
                isTheChosen: { track in
                    Titles.compare(track.title, request.title ?? track.title) != .different
                        && Titles.compare(track.album, request.album) != .different
                }
            )
            if let reached {
                outcome.leftOn = reached
                outcome.titlesPassed.append(reached.title)
                if outcome.straight == .reached {
                    current = reached
                } else {
                    // Music counted otherwise than the album does. That track is stopped at once, and
                    // the album begun once more, to be skipped through as without this way.
                    try music.stop()
                    guard let again = try beginAlbum(
                        request, music: music, pacing: pacing, outcome: &outcome, isCancelled: isCancelled, report: report
                    ) else { return }
                    (current, playCommandAt) = again
                }
            }
        }

        // The chosen track, one skip at a time.
        if request.skips > 0, outcome.straight != .reached {
            for skip in 1...request.skips {
                report(.skipping(track: skip + 1, of: request.skips + 1))
                var next: TrackInfo?
                // How far the track being left is seen to have played before Music leaves it.
                var heard = 0.0
                for attempt in 1...2 {
                    try music.nextTrack()
                    outcome.skipsSent += 1
                    if attempt == 2 { outcome.skipsRepeated += 1 }
                    let before = current
                    next = try waitFor(music: music, pacing: pacing, timeout: settings.skipTimeout, isCancelled: isCancelled, where: { now in
                        guard let track = now.track else { return nil }
                        guard track.databaseID != before.databaseID else {
                            heard = max(heard, now.position ?? 0)
                            return nil
                        }
                        return track
                    })
                    if next != nil { break }
                }
                outcome.skippedTrackPositions.append(heard)
                guard let reached = next else {
                    outcome.failure = .skipNotActedOn
                    return
                }
                current = reached
                outcome.leftOn = reached
                outcome.titlesPassed.append(reached.title)
            }
            outcome.albumMatch = Titles.compare(current.album, request.album)
        }

        // What plays is checked, and a wrong track is never taken for the chosen one. A shuffled
        // album begins with any of its tracks, and the album was checked above.
        if let title = request.title, !shuffle.musicPicksTheFirst {
            outcome.titleMatch = Titles.compare(current.title, title)
        }
        if outcome.titleMatch == .different || outcome.albumMatch == .different {
            outcome.failure = .wrongTrack
            return
        }

        // Music says "playing" before any sound. The position moving is what says it is heard, and
        // only while Music says it is playing: a track that stands paused part way in is not heard.
        //
        // A Music that stands paused or stopped on the chosen track is told to play. On Dec 23, 2026
        // the Hi-Fi Mac's Music was left paused at the start of the ninth track of an album, twice
        // of two, after eight skips and with no pause sent. Play then takes up that track, which is
        // the chosen one. It is sent as the play at the start is: again after `playResend`, while
        // Music still stands there, until the time for the sound is up.
        let playing = current
        let soundDeadline = pacing.now() + settings.soundTimeout
        var heard: TrackInfo?
        while heard == nil {
            var standsStill = false
            let left = soundDeadline - pacing.now()
            heard = try waitFor(music: music, pacing: pacing, timeout: min(settings.playResend, max(left, 0)), isCancelled: isCancelled, where: { now in
                guard let track = now.track, track.databaseID == playing.databaseID else {
                    standsStill = false
                    return nil
                }
                standsStill = now.state != .playing
                return !standsStill && (now.position ?? 0) > 0 ? track : nil
            })
            if heard != nil || pacing.now() >= soundDeadline { break }
            if standsStill {
                if isCancelled() { throw Replaced() }
                try notIntoAnAlert(music)
                try music.play()
                outcome.resumes += 1
            }
        }
        guard heard != nil else {
            outcome.failure = .noSound
            return
        }
        outcome.secondsToSound = pacing.now() - playCommandAt
        outcome.played = true
        // The track is heard. A shuffle that fails to be set now leaves it playing all the same,
        // and the state the helper sends says how Music's shuffle stands.
        if let after = shuffle.after {
            shuffleSent.after = true
            _ = try? music.setShuffle(after)
        }
    }

    /// Starts the album from its first track, or from the track a shuffled Music picks, and answers
    /// with that track and when play was sent for it. Nil when Music did not start, or started
    /// another album twice: the outcome then says which.
    private func beginAlbum(
        _ request: PlayRequest, music: any MusicControlling, pacing: any Pacing, outcome: inout PlayOutcome,
        isCancelled: () -> Bool, report: (PlayStage) -> Void
    ) throws -> (track: TrackInfo, playedAt: Double)? {
        var playCommandAt = 0.0
        var started: TrackInfo?
        for (attempt, settle) in [settings.linkSettle, settings.linkSettleOnRetry].enumerated() {
            if isCancelled() { throw Replaced() }
            report(.opening)
            try music.openLocation(request.link)
            pacing.sleep(settle)
            if isCancelled() { throw Replaced() }
            try notIntoAnAlert(music)
            // Play does nothing while a track is playing, so Music is stopped first.
            try music.stop()
            report(.starting)
            playCommandAt = pacing.now()
            // Until Music has loaded the album's page, play does nothing, and how long the page takes
            // varies. So play is sent again until Music starts. It does nothing once a track is playing.
            var begun: TrackInfo?
            var positionAtStart: Double?
            while begun == nil {
                try notIntoAnAlert(music)
                try music.play()
                outcome.playCommands += 1
                let left = playCommandAt + settings.startTimeout - pacing.now()
                begun = try waitFor(music: music, pacing: pacing, timeout: min(settings.playResend, max(left, 0)), isCancelled: isCancelled, where: { now in
                    guard now.state == .playing else { return nil }
                    positionAtStart = now.position
                    return now.track
                })
                if pacing.now() >= playCommandAt + settings.startTimeout { break }
            }
            guard let track = begun else {
                outcome.failure = .musicDidNotStart
                outcome.leftOn = (try? music.nowPlaying())?.track
                return nil
            }
            outcome.secondsToPlayingState = pacing.now() - playCommandAt
            outcome.albumMatch = Titles.compare(track.album, request.album)
            started = track
            if outcome.albumMatch != .different { break }
            // Music started the album its page still showed: the link had not taken. One more try,
            // with a longer wait. That album is stopped first, at once: Music says "playing" before
            // its position moves, and a stop sent then found the position still at 0. Left to play
            // through the wait, it played for 3.7 seconds, twice in 20 on the Hi-Fi Mac on Dec 21, 2026.
            if attempt == 0 {
                outcome.linkRetried = true
                outcome.otherAlbumPosition = positionAtStart ?? 0
                try music.stop()
            }
        }
        guard let started else { return nil }
        outcome.leftOn = started
        outcome.titlesPassed.append(started.title)
        guard outcome.albumMatch != .different else {
            outcome.failure = .wrongAlbum
            return nil
        }
        return (started, playCommandAt)
    }

    /// Asks Music what is playing until `accept` returns a track or the time is up.
    private func waitFor(
        music: any MusicControlling, pacing: any Pacing, timeout: Double, isCancelled: () -> Bool,
        where accept: (NowPlaying) -> TrackInfo?
    ) throws -> TrackInfo? {
        let deadline = pacing.now() + timeout
        var askedOnceMore = false
        while true {
            if isCancelled() { throw Replaced() }
            var wentUnanswered = false
            do {
                if let track = accept(try music.nowPlaying()) { return track }
            } catch MusicError.timedOut {
                // Asking again changes nothing in Music, so an unanswered question is asked again.
                unanswered.count += 1
                wentUnanswered = true
            }
            if pacing.now() >= deadline {
                // A question Music left unanswered used up this step's time by itself, and says
                // nothing of what Music did meanwhile. So it is asked once more before the step is
                // given up. The whole sequence's limit still holds.
                guard wentUnanswered, !askedOnceMore else { return nil }
                askedOnceMore = true
                continue
            }
            pacing.sleep(settings.poll)
        }
    }
}
