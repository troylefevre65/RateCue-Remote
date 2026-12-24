// SPDX-License-Identifier: GPL-3.0-only
import Foundation
import RemoteTestSupport
import Testing
@testable import RemoteCore

@Suite struct PlaySequenceTests {
    static let timeOut = FakeMusic.Album(title: "Time Out", tracks: [
        "Blue Rondo À la Turk", "Strange Meadow Lark", "Take Five", "Three to Get Ready"
    ])
    static let kindOfBlue = FakeMusic.Album(title: "Kind of Blue", tracks: ["So What", "Freddie Freeloader"])
    static let link = MusicLink.album(193085545, track: 193085790)!

    func music() -> FakeMusic {
        let music = FakeMusic()
        music.albums = [Self.link.text: Self.timeOut]
        return music
    }

    func run(
        _ request: PlayRequest, on music: FakeMusic, settings: PlaySettings = PlaySettings(), shuffle: ShufflePlan = .none
    ) throws -> (outcome: PlayOutcome, stages: [PlayStage]) {
        var stages: [PlayStage] = []
        let outcome = try PlaySequence(settings: settings).run(request, music: music, pacing: music, shuffle: shuffle, report: { stages.append($0) })
        return (outcome, stages)
    }

    // MARK: Shuffle

    @Test func whatIsDoneWithShuffleFollowsFromWhatWasAskedAndHowMusicHadIt() {
        // Nothing asked: Music's shuffle stays as it is, and nothing is sent for an album or a playlist.
        #expect(ShufflePlan.make(asked: nil, was: false, skipsToATrack: false) == ShufflePlan())
        #expect(ShufflePlan.make(asked: nil, was: true, skipsToATrack: false) == ShufflePlan(musicPicksTheFirst: true))
        #expect(ShufflePlan.make(asked: nil, was: nil, skipsToATrack: true) == .none)
        // Asked for: set before Music is told to play, when Music has it otherwise.
        #expect(ShufflePlan.make(asked: true, was: false, skipsToATrack: false) == ShufflePlan(before: true, musicPicksTheFirst: true))
        #expect(ShufflePlan.make(asked: true, was: true, skipsToATrack: false) == ShufflePlan(musicPicksTheFirst: true))
        #expect(ShufflePlan.make(asked: false, was: true, skipsToATrack: false) == ShufflePlan(before: false))
        #expect(ShufflePlan.make(asked: false, was: false, skipsToATrack: false) == ShufflePlan())
        #expect(ShufflePlan.make(asked: true, was: nil, skipsToATrack: false) == ShufflePlan(before: true, musicPicksTheFirst: true))
        // A track that is skipped to: off on the way, and as it is to be once the track is heard.
        #expect(ShufflePlan.make(asked: nil, was: true, skipsToATrack: true) == ShufflePlan(before: false, after: true))
        #expect(ShufflePlan.make(asked: true, was: false, skipsToATrack: true) == ShufflePlan(after: true))
        #expect(ShufflePlan.make(asked: true, was: true, skipsToATrack: true) == ShufflePlan(before: false, after: true))
        #expect(ShufflePlan.make(asked: false, was: true, skipsToATrack: true) == ShufflePlan(before: false))
        #expect(ShufflePlan.make(asked: nil, was: false, skipsToATrack: true) == ShufflePlan())
    }

    @Test func aShuffledMusicIsWhyTheSequenceTurnsShuffleOffForAChosenTrack() throws {
        // Left shuffled, this Music starts the album elsewhere than at its top and skips elsewhere
        // than to the next track, and the chosen track is not reached.
        let music = music()
        music.shuffle = true
        let (outcome, _) = try run(PlayRequest(link: Self.link, album: "Time Out", title: "Take Five", skips: 2), on: music)
        #expect(!outcome.played)
        #expect(outcome.failure == .wrongTrack)
    }

    @Test func aChosenTrackIsReachedWithShuffleOffAndShuffleIsThenPutBack() throws {
        let music = music()
        music.shuffle = true
        let plan = ShufflePlan.make(asked: nil, was: true, skipsToATrack: true)
        let (outcome, stages) = try run(PlayRequest(link: Self.link, album: "Time Out", title: "Take Five", skips: 2), on: music, shuffle: plan)
        #expect(outcome.played)
        #expect(outcome.leftOn?.title == "Take Five")
        #expect(outcome.titlesPassed == ["Blue Rondo À la Turk", "Strange Meadow Lark", "Take Five"])
        // Off before anything else, and on again only once the track is heard.
        #expect(music.sent == ["shuffle off", "open \(Self.link.text)", "stop", "play", "next", "next", "shuffle on"])
        #expect(music.shuffle)
        #expect(stages == [.opening, .starting, .skipping(track: 2, of: 3), .skipping(track: 3, of: 3), .playing])
    }

    @Test func shuffleAskedForWithAChosenTrackIsTurnedOnOnceTheTrackIsHeard() throws {
        let music = music()
        let plan = ShufflePlan.make(asked: true, was: false, skipsToATrack: true)
        let (outcome, _) = try run(PlayRequest(link: Self.link, album: "Time Out", title: "Take Five", skips: 2), on: music, shuffle: plan)
        #expect(outcome.played)
        #expect(music.sent == ["open \(Self.link.text)", "stop", "play", "next", "next", "shuffle on"])
        #expect(music.shuffle)
    }

    @Test func aShuffledAlbumBeginsWithTheTrackMusicPicks() throws {
        let music = music()
        let plan = ShufflePlan.make(asked: true, was: false, skipsToATrack: false)
        let (outcome, stages) = try run(PlayRequest(link: Self.link, album: "Time Out", title: "Blue Rondo À la Turk"), on: music, shuffle: plan)
        // The album is checked and the track is not: it is whichever Music began with.
        #expect(outcome.played)
        #expect(outcome.albumMatch == .exact)
        #expect(outcome.titleMatch == nil)
        #expect(outcome.leftOn?.title == "Three to Get Ready")
        #expect(music.sent == ["shuffle on", "open \(Self.link.text)", "stop", "play"])
        #expect(stages == [.opening, .starting, .playing])
    }

    @Test func anAlbumChosenWhileMusicIsShuffledPlaysShuffledAndIsNotTakenForAWrongTrack() throws {
        let music = music()
        music.shuffle = true
        let plan = ShufflePlan.make(asked: nil, was: true, skipsToATrack: false)
        let (outcome, _) = try run(PlayRequest(link: Self.link, album: "Time Out", title: "Blue Rondo À la Turk"), on: music, shuffle: plan)
        #expect(outcome.played)
        #expect(outcome.failure == nil)
        // Nothing was sent about shuffle: it was on, and stays on.
        #expect(music.sent == ["open \(Self.link.text)", "stop", "play"])
        #expect(music.shuffle)
    }

    @Test func aShuffleTurnedOffToReachATrackIsPutBackWhenTheSequenceFails() throws {
        let music = music()
        music.shuffle = true
        music.skipsNotActedOn = [1, 2]
        let plan = ShufflePlan.make(asked: nil, was: true, skipsToATrack: true)
        let (outcome, _) = try run(PlayRequest(link: Self.link, album: "Time Out", title: "Take Five", skips: 2), on: music, shuffle: plan)
        #expect(outcome.failure == .skipNotActedOn)
        #expect(music.sent.first == "shuffle off")
        #expect(music.sent.last == "shuffle on")
        #expect(music.shuffle)
    }

    @Test func aShuffleTurnedOffToReachATrackIsPutBackWhenAnotherChoiceTakesItsPlace() throws {
        let music = music()
        music.shuffle = true
        let plan = ShufflePlan.make(asked: nil, was: true, skipsToATrack: true)
        var asked = 0
        let outcome = try PlaySequence().run(
            PlayRequest(link: Self.link, album: "Time Out", title: "Take Five", skips: 2), music: music, pacing: music, shuffle: plan,
            isCancelled: { asked += 1; return asked > 6 }
        )
        #expect(outcome.failure == .replaced)
        // The one thing sent after the sequence was given up, and it changes nothing that is heard.
        #expect(music.sent.last == "shuffle on")
        #expect(music.sent.filter { $0.hasPrefix("shuffle") } == ["shuffle off", "shuffle on"])
        #expect(music.shuffle)
    }

    @Test func aSequenceReplacedBeforeItBeganSendsNothingAboutShuffle() throws {
        let music = music()
        music.shuffle = true
        let plan = ShufflePlan.make(asked: nil, was: true, skipsToATrack: true)
        let outcome = try PlaySequence().run(
            PlayRequest(link: Self.link, album: "Time Out", title: "Take Five", skips: 2), music: music, pacing: music, shuffle: plan,
            isCancelled: { true }
        )
        #expect(outcome.failure == .replaced)
        #expect(music.sent.isEmpty)
    }

    @Test func shuffleIsPutBackAfterAnErrorOfMusicsOwnAndNotSentToAMusicThatDoesNotAnswer() {
        let request = PlayRequest(link: Self.link, album: "Time Out", title: "Take Five", skips: 2)
        let plan = ShufflePlan.make(asked: nil, was: true, skipsToATrack: true)
        // Music answers a command with an error. It is answering, so it is sent the shuffle again.
        let refusing = music()
        refusing.shuffle = true
        refusing.refuses = "stop"
        #expect(throws: FakeMusic.Refusal.self) { _ = try run(request, on: refusing, shuffle: plan) }
        #expect(refusing.sent == ["shuffle off", "open \(Self.link.text)", "stop", "shuffle on"])
        #expect(refusing.shuffle)

        // Music stops answering part of the way. It is sent nothing more, the shuffle among it.
        let silent = music()
        silent.shuffle = true
        var asked = 0
        #expect(throws: MusicError.timedOut) {
            _ = try PlaySequence().run(request, music: silent, pacing: silent, shuffle: plan, isCancelled: {
                asked += 1
                if asked == 3 { silent.fails = .timedOut }
                return false
            })
        }
        #expect(silent.sent == ["shuffle off", "open \(Self.link.text)", "stop"])
        #expect(!silent.shuffle)
    }

    @Test func anAlbumPlaysFromItsFirstTrack() throws {
        let music = music()
        let (outcome, stages) = try run(PlayRequest(link: Self.link, album: "Time Out", title: "Blue Rondo À la Turk"), on: music)
        #expect(outcome.played)
        #expect(outcome.failure == nil)
        #expect(outcome.leftOn?.title == "Blue Rondo À la Turk")
        #expect(outcome.titleMatch == .exact)
        #expect(outcome.albumMatch == .exact)
        #expect(outcome.skipsSent == 0)
        // A link, then stop, then play, and nothing else.
        #expect(music.sent == ["open \(Self.link.text)", "stop", "play"])
        #expect(outcome.playCommands == 1)
        #expect(stages == [.opening, .starting, .playing])
        // "Playing" comes before any sound: the sequence waits for the position to move.
        #expect(outcome.secondsToPlayingState! < outcome.secondsToSound!)
        #expect(outcome.secondsToSound! > music.buffering)
    }

    @Test func aChosenTrackIsReachedOneSkipAtATime() throws {
        let music = music()
        let (outcome, stages) = try run(PlayRequest(link: Self.link, album: "Time Out", title: "Take Five", skips: 2), on: music)
        #expect(outcome.played)
        #expect(outcome.leftOn?.title == "Take Five")
        #expect(outcome.skipsSent == 2)
        #expect(outcome.skipsRepeated == 0)
        #expect(outcome.titlesPassed == ["Blue Rondo À la Turk", "Strange Meadow Lark", "Take Five"])
        // Both skips went out before the track being left had begun to sound.
        #expect(outcome.skippedTrackPositions == [0, 0])
        #expect(outcome.heardOnTheWay == 0)
        #expect(stages == [.opening, .starting, .skipping(track: 2, of: 3), .skipping(track: 3, of: 3), .playing])
        // The second skip is not sent until Music's track has changed after the first.
        let commands = music.commands
        let first = commands.firstIndex(of: "next")!
        let second = commands.lastIndex(of: "next")!
        #expect(commands[(first + 1)..<second].contains("now"))
    }

    @Test func aMusicLeftPausedOnTheChosenTrackIsToldToPlay() throws {
        // As on the Hi-Fi Mac on Dec 23, 2026: after the last skip Music stood paused at the start of
        // the chosen track, with no pause sent, and the sequence waited for a sound that never came.
        let music = music()
        music.pausesAfterSkips = 2
        let (outcome, stages) = try run(PlayRequest(link: Self.link, album: "Time Out", title: "Take Five", skips: 2), on: music)
        #expect(outcome.played)
        #expect(outcome.failure == nil)
        #expect(outcome.leftOn?.title == "Take Five")
        #expect(outcome.resumes == 1)
        #expect(stages.last == .playing)
        #expect(music.state == .playing)
        // Play went out after the last skip, and nothing else did: no stop, no link, no further skip.
        let commands = music.commands.filter { $0 != "now" }
        let lastSkip = try #require(commands.lastIndex(of: "next"))
        #expect(Array(commands[(lastSkip + 1)...]) == ["play"])
    }

    @Test func aMusicThatPlaysOnIsNotSentPlayAgain() throws {
        let music = music()
        let (outcome, _) = try run(PlayRequest(link: Self.link, album: "Time Out", title: "Take Five", skips: 2), on: music)
        #expect(outcome.played)
        #expect(outcome.resumes == 0)
        let commands = music.commands.filter { $0 != "now" }
        let lastSkip = try #require(commands.lastIndex(of: "next"))
        #expect(!commands[(lastSkip + 1)...].contains("play"))
    }

    @Test func aMusicThatStaysPausedIsGivenUpOnWithinTheTimeForTheSound() throws {
        let music = music()
        music.pausesAfterSkips = 2
        music.staysPaused = true
        var settings = PlaySettings()
        settings.soundTimeout = 4
        let began = music.now()
        let (outcome, stages) = try run(PlayRequest(link: Self.link, album: "Time Out", title: "Take Five", skips: 2), on: music, settings: settings)
        #expect(!outcome.played)
        #expect(outcome.failure == .noSound)
        #expect(stages.last == .failed(.noSound))
        // Play is sent again only as often as at the start: every `playResend` while Music stands there.
        #expect(outcome.resumes >= 1)
        #expect(outcome.resumes <= 3)
        #expect(music.now() - began < 12)
    }

    @Test func aSkipMusicDoesNotActOnIsSentOnceMore() throws {
        let music = music()
        music.skipsNotActedOn = [1]
        let (outcome, _) = try run(PlayRequest(link: Self.link, album: "Time Out", title: "Take Five", skips: 2), on: music)
        #expect(outcome.played)
        #expect(outcome.leftOn?.title == "Take Five")
        #expect(outcome.skipsSent == 3)
        #expect(outcome.skipsRepeated == 1)
    }

    @Test func aSkipNotActedOnTwiceEndsTheSequence() throws {
        let music = music()
        music.skipsNotActedOn = [1, 2]
        let (outcome, stages) = try run(PlayRequest(link: Self.link, album: "Time Out", title: "Take Five", skips: 2), on: music)
        #expect(!outcome.played)
        #expect(outcome.failure == .skipNotActedOn)
        #expect(outcome.leftOn?.title == "Blue Rondo À la Turk")
        #expect(outcome.skipsSent == 2)
        #expect(stages.last == .failed(.skipNotActedOn))
    }

    @Test func aPageStillLoadingIsWaitedForWithPlaySentAgain() throws {
        let music = music()
        music.shown = Self.kindOfBlue
        // As for 3 albums of 20 on Dec 21, 2026: the page took longer than the wait after the link.
        music.linkTakes = 3
        let (outcome, _) = try run(PlayRequest(link: Self.link, album: "Time Out", title: "Blue Rondo À la Turk"), on: music)
        #expect(outcome.played)
        #expect(outcome.leftOn?.album == "Time Out")
        #expect(outcome.playCommands == 3)
        // The link was handed over once: nothing else had played.
        #expect(!outcome.linkRetried)
        #expect(music.sent.filter { $0.hasPrefix("open") }.count == 1)
    }

    @Test func aLinkMusicTookNoNoticeOfIsHandedOverOnceMore() throws {
        let music = music()
        music.shown = Self.kindOfBlue
        music.linksNotActedOn = 1
        let (outcome, _) = try run(PlayRequest(link: Self.link, album: "Time Out", title: "Blue Rondo À la Turk"), on: music)
        #expect(outcome.played)
        #expect(outcome.linkRetried)
        #expect(outcome.leftOn?.album == "Time Out")
        #expect(music.sent.filter { $0.hasPrefix("open") }.count == 2)
    }

    @Test func theOtherAlbumIsStoppedAtOnceAndNotLeftToPlayThroughTheWait() throws {
        // As twice in 20 on the Hi-Fi Mac on Dec 21, 2026: play started the album the page still
        // showed, and it played for 3.7 s until the second try stopped it.
        let music = music()
        music.shown = Self.kindOfBlue
        music.linksNotActedOn = 1
        let (outcome, _) = try run(PlayRequest(link: Self.link, album: "Time Out", title: "Blue Rondo À la Turk"), on: music)
        let link = "open \(Self.link.text)"
        #expect(music.sent == [link, "stop", "play", "stop", link, "stop", "play"])
        // It was stopped while Music still gave its position as 0, which is before any sound.
        #expect(outcome.otherAlbumPosition == 0)
        #expect(outcome.played)
    }

    @Test func noOtherAlbumIsNotedWhenTheChosenOneStarts() throws {
        let (outcome, _) = try run(PlayRequest(link: Self.link, album: "Time Out", title: "Blue Rondo À la Turk"), on: music())
        #expect(outcome.otherAlbumPosition == nil)
        #expect(!outcome.linkRetried)
    }

    @Test func anotherAlbumIsNeverTakenForTheChosenOne() throws {
        let music = music()
        music.shown = Self.kindOfBlue
        music.albums = [:]
        let (outcome, stages) = try run(PlayRequest(link: Self.link, album: "Time Out", title: "Take Five", skips: 2), on: music)
        #expect(!outcome.played)
        #expect(outcome.failure == .wrongAlbum)
        #expect(outcome.leftOn?.album == "Kind of Blue")
        // No skip is sent into an album that is not the chosen one.
        #expect(outcome.skipsSent == 0)
        #expect(stages.last == .failed(.wrongAlbum))
    }

    @Test func aTrackThatIsNotTheChosenOneIsNotReportedAsPlayed() throws {
        let music = music()
        // The service's order and Music's differ: the third track is not the one chosen.
        let (outcome, _) = try run(PlayRequest(link: Self.link, album: "Time Out", title: "Three to Get Ready", skips: 2), on: music)
        #expect(!outcome.played)
        #expect(outcome.failure == .wrongTrack)
        #expect(outcome.titleMatch == .different)
        #expect(outcome.leftOn?.title == "Take Five")
    }

    @Test func aTitleThatDiffersOnlyInFormIsTheChosenOne() throws {
        let music = music()
        let (outcome, _) = try run(PlayRequest(link: Self.link, album: "time out", title: "Blue Rondo à la Turk"), on: music)
        #expect(outcome.played)
        #expect(outcome.titleMatch == .normalized)
        #expect(outcome.albumMatch == .normalized)
    }

    @Test func playingSomethingElseDoesNotStopTheChosenAlbum() throws {
        let music = music()
        music.startPlaying(Self.kindOfBlue)
        let (outcome, _) = try run(PlayRequest(link: Self.link, album: "Time Out", title: "Blue Rondo À la Turk"), on: music)
        // Play does nothing while a track is playing, which is why the sequence stops Music first.
        #expect(outcome.played)
        #expect(outcome.leftOn?.album == "Time Out")
        #expect(!outcome.linkRetried)
    }

    @Test func musicThatDoesNotStartEndsTheSequence() throws {
        let music = FakeMusic()
        var settings = PlaySettings()
        settings.startTimeout = 2
        let (outcome, stages) = try run(PlayRequest(link: Self.link, album: "Time Out"), on: music, settings: settings)
        #expect(!outcome.played)
        #expect(outcome.failure == .musicDidNotStart)
        #expect(outcome.leftOn == nil)
        #expect(stages.last == .failed(.musicDidNotStart))
        // It ended within its timeouts, on the first try.
        #expect(outcome.secondsTotal < 4)
    }

    @Test func aPositionThatNeverMovesIsNotReportedAsPlayed() throws {
        let music = music()
        music.buffering = 60
        var settings = PlaySettings()
        settings.soundTimeout = 3
        let (outcome, _) = try run(PlayRequest(link: Self.link, album: "Time Out"), on: music, settings: settings)
        #expect(!outcome.played)
        #expect(outcome.failure == .noSound)
    }

    @Test func aSkippedTrackThatHadBegunToSoundIsCounted() throws {
        let music = music()
        // This Music is quick to sound and slow to act on a skip, so each track is heard before it is left.
        music.buffering = 0.1
        music.skipTakes = 0.6
        let (outcome, _) = try run(PlayRequest(link: Self.link, album: "Time Out", title: "Take Five", skips: 2), on: music)
        #expect(outcome.played)
        #expect(outcome.skippedTrackPositions.count == 2)
        #expect(outcome.heardOnTheWay > 0)
    }

    @Test func musicIsSentNothingButTheFourCommands() throws {
        let music = music()
        music.skipsNotActedOn = [2]
        _ = try run(PlayRequest(link: Self.link, album: "Time Out", title: "Three to Get Ready", skips: 3), on: music)
        // A link, stop, play and skips. Nothing that touches the volume, the library or the queue.
        let kinds = Set(music.sent.map { $0.split(separator: " ").first.map(String.init) ?? "" })
        #expect(kinds == ["open", "stop", "play", "next"])
        #expect(music.sent.filter { $0.hasPrefix("open") }.allSatisfy { $0.hasPrefix("open music://") })
    }

    @Test func aSequenceEndsWithinItsLongestTimeWhateverMusicDoes() throws {
        let music = music()
        // This Music acts on no skip at all: each is sent twice and waited for, three seconds a time.
        music.skipsNotActedOn = Set(1...500)
        var settings = PlaySettings()
        settings.longest = 8
        settings.longestPerSkip = 0
        let slow = FakeMusic.Album(title: "Time Out", tracks: (1...100).map { "Track \($0)" })
        music.albums = [Self.link.text: slow]
        let (outcome, stages) = try run(PlayRequest(link: Self.link, album: "Time Out", title: "Track 90", skips: 89), on: music, settings: settings)
        #expect(!outcome.played)
        // The first skip, sent twice, ends it before the limit. With every skip failing so it would
        // otherwise go on for minutes, so the limit is put where the first failure does not reach.
        #expect(outcome.failure == .skipNotActedOn || outcome.failure == .tookTooLong)
        #expect(outcome.secondsTotal <= 8.5)
        #expect(stages.last == .failed(outcome.failure!))
    }

    @Test func aMusicThatIsSlowAtEveryStepIsGivenUpOnAtTheLimit() throws {
        let music = music()
        // Each skip takes just under the three seconds allowed, so none fails and none is quick.
        music.skipTakes = 2.9
        var settings = PlaySettings()
        settings.longest = 10
        settings.longestPerSkip = 0
        let long = FakeMusic.Album(title: "Time Out", tracks: (1...50).map { "Track \($0)" })
        music.albums = [Self.link.text: long]
        let (outcome, _) = try run(PlayRequest(link: Self.link, album: "Time Out", title: "Track 40", skips: 39), on: music, settings: settings)
        #expect(!outcome.played)
        #expect(outcome.failure == .tookTooLong)
        #expect(outcome.secondsTotal >= 10 && outcome.secondsTotal <= 10.5)
        // It stopped sending skips when it gave up: far fewer than the 39 asked for.
        #expect(outcome.skipsSent < 6)
        #expect(MusicService.error(for: outcome)?.code == .playFailed)
    }

    @Test func theLimitGrowsWithTheSkipsSoThatADeepTrackIsNotCutShort() throws {
        let music = music()
        let long = FakeMusic.Album(title: "Time Out", tracks: (1...72).map { "Track \($0)" })
        music.albums = [Self.link.text: long]
        // As measured on Dec 21, 2026: about half a second a skip, 48 skips deep.
        music.skipTakes = 0.5
        let (outcome, _) = try run(PlayRequest(link: Self.link, album: "Time Out", title: "Track 49", skips: 48), on: music)
        #expect(outcome.played)
        #expect(outcome.secondsTotal > 25)
    }

    @Test func aMusicThatIsSlowToAnswerAfterItWasOpenedIsWaitedFor() throws {
        let music = music()
        // As on Dec 21, 2026, twelve seconds after Music was opened: it started the album, and its
        // first answer about what was playing took longer than the ten seconds allowed.
        music.readsUnanswered = 1
        let (outcome, stages) = try run(PlayRequest(link: Self.link, album: "Time Out", title: "Blue Rondo À la Turk"), on: music)
        #expect(outcome.played)
        #expect(outcome.readsUnanswered == 1)
        #expect(outcome.leftOn?.title == "Blue Rondo À la Turk")
        #expect(stages.last == .playing)
        // Nothing was sent twice because of it but play, which does nothing once a track is playing.
        #expect(music.sent.filter { $0 == "stop" }.count == 1)
        #expect(music.sent.filter { $0.hasPrefix("open") }.count == 1)
    }

    @Test func aMusicThatNeverAnswersEndsTheSequenceAtItsLimit() throws {
        let music = music()
        music.readsUnanswered = 1_000
        let (outcome, _) = try run(PlayRequest(link: Self.link, album: "Time Out"), on: music)
        #expect(!outcome.played)
        #expect(outcome.failure == .musicDidNotStart || outcome.failure == .tookTooLong)
        #expect(outcome.readsUnanswered >= 1)
        #expect(outcome.secondsTotal <= 45)
    }

    @Test func aCommandMusicRefusesEndsTheSequenceWithItsError() throws {
        let music = music()
        music.refuses = "next"
        #expect(throws: FakeMusic.Refusal.self) {
            _ = try run(PlayRequest(link: Self.link, album: "Time Out", title: "Take Five", skips: 2), on: music)
        }
    }
}
