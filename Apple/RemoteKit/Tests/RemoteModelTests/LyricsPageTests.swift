// SPDX-License-Identifier: GPL-3.0-only
import Testing
@testable import RemoteModel
@testable import RemoteRules

/// The page with the words of the track that plays. Every line is made up.
@MainActor @Suite struct LyricsPageTests {
    private let remote = HandRemote()
    private var controller: Controller { remote.controller }

    private static let one: JSONObject = ["lyrics": ["lines": [["at": 1, "text": "A line that is made up"]]]]
    private static let shown = LyricsWatch.Shown.sheet(LyricsSheet(Lyrics(lines: [Lyrics.Line(at: 1, text: "A line that is made up")]))!)

    @Test func theyAreAskedForWhileThePageIsThereAndForTheTrackThatPlays() {
        remote.connect(Playing())
        #expect(remote.asked("lyrics").isEmpty, "Nobody looks at them.")
        controller.lyrics(shown: true)
        #expect(remote.asked("lyrics").map { $0.text("ref") } == ["track-1"])
        #expect(controller.lyrics == .asking)
        #expect(controller.lyrics.inPlace == "Asking for the lyrics\u{2026}")
        let before = remote.told
        remote.answer("lyrics", Self.one)
        #expect(controller.lyrics == Self.shown && remote.told > before)
        #expect(controller.lyrics.sheet != nil && controller.lyrics.inPlace == nil)
        remote.tell(.second)
        #expect(remote.asked("lyrics").map { $0.text("ref") } == ["track-2"])
        remote.answer("lyrics", ["lyrics": ["lines": []]])
        #expect(controller.lyrics.inPlace == "No lyrics are known for this track.")
        controller.lyrics(shown: false)
        remote.tell(.ofAnotherAlbum)
        #expect(remote.asked("lyrics", ["ref": "track-9"]).isEmpty)
        remote.tell(.nothing)
        #expect(controller.lyrics == .nothing)
    }

    /// The first state of a connection comes while the app draws its first page. In a simulator it was taken 0.07 s late, and every line was
    /// lit as late as that until the next track.
    @Test func thePageAsksForOneMoreStateOnceItHasComeToRest() {
        remote.connect(Playing())
        remote.pass(5_000)
        #expect(remote.asked("state").isEmpty, "On no other page does so little matter.")
        controller.lyrics(shown: true)
        remote.pass(999)
        #expect(remote.asked("state").isEmpty)
        remote.pass(1)
        #expect(remote.asked("state").count == 1)
        let before = remote.told
        remote.answer("state", ["state": .object(Playing().fields)])
        #expect(remote.told > before, "The page looks anew when the next line is due.")
        remote.pass(60_000)
        #expect(remote.asked("state").isEmpty, "Once is enough.")
        // Behind a new connection the first state comes as the one before did.
        remote.reconnect()
        remote.pass(1_000)
        #expect(remote.asked("state").count == 1)
        controller.lyrics(shown: false)
        controller.lyrics(shown: true)
        controller.lyrics(shown: false)
        remote.passOver()
        remote.pass(5_000)
        #expect(remote.asked("state").isEmpty, "It had gone before it came to rest.")
    }

    @Test func aStateThatWasQuickerPutsTheWordsInTime() {
        let playing = Playing(position: 20, duration: 200, readAt: "2026-12-29T12:00:00.000Z").fields
        // The helper says this at noon, and the app comes to it 0.08 s later.
        remote.connect()
        remote.line.hear(playing.merging(["type": "state", "at": "2026-12-29T12:00:00.000Z"]) { $1 })
        controller.lyrics(shown: true)
        #expect(controller.positionForWords == 20)
        remote.pass(1_000)
        #expect(controller.positionForWords == 21, "And it is 0.08 s further on.")
        remote.answer("state", ["state": .object(playing.merging(["at": "2026-12-29T12:00:01.080Z"]) { $1 })])
        #expect(controller.positionForWords == 21.08)
    }

    @Test func theListenerIsAskedBeforeTheMacTellsAServiceWhatPlays() {
        remote.connect(Playing())
        controller.lyrics(shown: true)
        #expect(remote.asked("lyrics").map { $0.list("ask") } == [nil], "No service is named until the listener has said yes.")
        remote.refuse("lyrics", Errors.lyricsNotAllowed, "The lyrics come from a service on the web, and this remote has not said that it may be asked. Nothing was sent to it.")
        #expect(controller.lyrics == .leave)
        #expect(controller.lyrics.inPlace == "The lyrics come from LRCLIB, a free service on the web. While this page is open, the Mac sends it the title, artist, album and length of each track that plays, one of your own library too.")
        let before = remote.told
        controller.lyrics(ask: [LyricsWatch.lrclib])
        #expect(remote.told > before && controller.lyrics == .asking)
        #expect(remote.asked("lyrics").map { $0.list("ask") } == [[.text("lrclib")]])
        remote.answer("lyrics", Self.one)
        #expect(controller.lyrics == Self.shown)
        // The next track is asked for with the service named, and one in which nothing is sung is said to be that.
        remote.tell(.second)
        #expect(remote.asked("lyrics").map { $0.list("ask") } == [[.text("lrclib")]])
        remote.answer("lyrics", ["lyrics": ["from": "lrclib", "credit": "Lyrics from LRCLIB", "instrumental": true, "lines": []]])
        #expect(controller.lyrics.inPlace == "LRCLIB has this track as one in which nothing is sung.")
    }

    @Test func aServiceThatCannotBeAskedJustNowIsAskedAgainByItself() {
        remote.connect(Playing())
        controller.lyrics(ask: [LyricsWatch.lrclib])
        controller.lyrics(shown: true)
        remote.refuse("lyrics", Errors.lyricsUnavailable, "The lyrics could not be looked up just now.", retryAfter: 20)
        #expect(controller.lyrics == .said("The lyrics could not be looked up just now.", failed: true))
        remote.pass(19_999)
        #expect(remote.asked("lyrics").isEmpty)
        remote.pass(1)
        #expect(remote.asked("lyrics").count == 1)
    }

    @Test func theAnswerIsWaitedForAsLongAsAPictures() {
        remote.connect(Playing())
        controller.lyrics(shown: true)
        remote.pass(29_999)
        #expect(controller.lyrics == .asking)
        remote.pass(1)
        #expect(controller.lyrics == .said("The helper did not answer.", failed: true))
    }

    @Test func theyAreThereAgainWithTheConnection() {
        remote.connect(Playing())
        controller.lyrics(shown: true)
        remote.answer("lyrics", Self.one)
        remote.lose()
        #expect(controller.lyrics == .nothing, "Without a connection it is not known what plays.")
        remote.pass(500)
        remote.greet(Playing())
        #expect(controller.lyrics == Self.shown && remote.asked("lyrics").isEmpty)
        remote.reconnect(.second)
        #expect(remote.asked("lyrics").count == 1, "Asked for once the state says what plays, and not before.")
    }

    @Test func aNumberThatNamesAnotherSongByNowHasNotTheFirstOnesWords() {
        remote.connect(Playing())
        controller.lyrics(shown: true)
        remote.answer("lyrics", Self.one)
        // Music was closed and opened again, and gives its numbers anew.
        remote.tell(.closed)
        remote.tell(Playing(title: "Another Song", artist: "Somebody Else", album: "Another Album"))
        #expect(controller.lyrics == .asking)
        #expect(remote.asked("lyrics").count == 1)
    }

    @Test func theyComeWhileMusicIsPausedToo() {
        remote.connect(Playing(player: "paused"))
        controller.lyrics(shown: true)
        #expect(remote.asked("lyrics").count == 1)
        remote.answer("lyrics", Self.one)
        #expect(controller.lyrics == Self.shown)
        // Music goes on, and nothing more is asked for the track.
        remote.tell(Playing())
        #expect(remote.asked("lyrics").isEmpty && controller.lyrics == Self.shown)
    }

    @Test func anOlderHelperIsSaidToBeOne() {
        remote.connect(Playing())
        controller.lyrics(shown: true)
        remote.doesNotKnow("lyrics")
        #expect(controller.lyrics == .said("The helper on the Mac is older than this, and has no lyrics. A newer one does.", failed: false))
        // It may have been put anew on the Mac meanwhile.
        remote.reconnect()
        #expect(remote.asked("lyrics").count == 1 && controller.lyrics == .asking)
    }
}
