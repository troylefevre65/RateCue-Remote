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
        _ request: PlayRequest, on music: FakeMusic, settings: PlaySettings = PlaySettings()
    ) throws -> (outcome: PlayOutcome, stages: [PlayStage]) {
        var stages: [PlayStage] = []
        let outcome = try PlaySequence(settings: settings).run(request, music: music, pacing: music) { stages.append($0) }
        return (outcome, stages)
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

    @Test func aCommandMusicRefusesEndsTheSequenceWithItsError() throws {
        let music = music()
        music.refuses = "next"
        #expect(throws: FakeMusic.Refusal.self) {
            _ = try run(PlayRequest(link: Self.link, album: "Time Out", title: "Take Five", skips: 2), on: music)
        }
    }
}
