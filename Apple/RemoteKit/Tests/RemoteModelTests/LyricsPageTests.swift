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

    @Test func theListenerIsAskedBeforeTheMacTellsAServiceWhatPlays() {
        remote.connect(Playing())
        controller.lyrics(shown: true)
        #expect(remote.asked("lyrics").map { $0.list("ask") } == [nil], "No service is named until the listener has said yes.")
        remote.refuse("lyrics", Errors.lyricsNotAllowed, "The lyrics come from a service on the web, and this remote has not said that it may be asked. Nothing was sent to it.")
        #expect(controller.lyrics == .leave)
        #expect(controller.lyrics.inPlace == "The lyrics come from LRCLIB, a free service on the web. While this page is open, the Mac sends it the title, artist, album and length of each track that plays.")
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

    @Test func inAPauseTheyAreAskedForOnceMusicGoesOn() {
        remote.connect(Playing(player: "paused"))
        controller.lyrics(shown: true)
        remote.refuse("lyrics", "musicNotPlaying", "Music is asked for the lyrics when it plays.")
        #expect(controller.lyrics == .said("Music is asked for the lyrics when it plays.", failed: false))
        remote.pass(300_000)
        #expect(remote.asked("lyrics").isEmpty)
        remote.tell(Playing())
        #expect(remote.asked("lyrics").count == 1 && controller.lyrics == .asking)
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
