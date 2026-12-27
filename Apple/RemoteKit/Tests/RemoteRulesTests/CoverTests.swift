// SPDX-License-Identifier: GPL-3.0-only
import Testing
@testable import RemoteRules

@Suite struct CoverTests {
    private final class Sent { var askings: [CoverWatch.Asking] = [] }

    private let clock = HandClock()
    private let sent = Sent()
    private let watch: CoverWatch
    private var asked: [CoverWatch.Asking] { sent.askings }

    init() { watch = CoverWatch(clock: clock) { [sent] in sent.askings.append($0) } }

    private func cover(_ number: Int) -> CoverWatch.Of { CoverWatch.Of(name: "cover-\(number)", size: Wire.lineArtwork) }

    /// The names asked for, in order.
    private var names: [String] { asked.map(\.of.name) }

    private func reply(_ text: String) throws -> Reply {
        guard case let .reply(reply) = Incoming(reading: text) else { throw Fixtures.NotThere(name: text) }
        return reply
    }

    @Test func aLineOfTheCatalogNamesItsCoverAndAnAlbumsTracksHaveTheAlbums() throws {
        let results = try #require(try reply("""
            {"id": 4, "ok": true, "results": [
              {"kind": "album", "title": "Time Out", "artist": "The Dave Brubeck Quartet", "trackCount": 7,
               "artwork": "cover-193085545", "item": {"source": "catalog", "albumId": 193085545}},
              {"kind": "artist", "title": "The Dave Brubeck Quartet", "artist": "", "item": {"source": "catalogArtist", "artistId": 1}},
              {"kind": "song", "title": "No cover given", "artist": "A", "artwork": "", "item": {"source": "catalog", "albumId": 2, "trackId": 3}},
              {"kind": "song", "title": "A cover that is no name", "artist": "A", "artwork": 7, "item": {"source": "catalog", "albumId": 2, "trackId": 4}}
            ]}
            """).results)
        #expect(results.map(\.artwork) == ["cover-193085545", nil, nil, nil])

        let album = try #require(try reply("""
            {"id": 5, "ok": true, "album": {"title": "Time Out", "artist": "The Dave Brubeck Quartet", "artwork": "cover-193085545",
              "item": {"source": "catalog", "albumId": 193085545},
              "tracks": [{"kind": "song", "title": "Take Five", "artist": "The Dave Brubeck Quartet", "artwork": "cover-193085545",
                          "item": {"source": "catalog", "albumId": 193085545, "trackId": 193085790}}]}}
            """).album)
        #expect(album.artwork == "cover-193085545")
        #expect(album.tracks.map(\.artwork) == ["cover-193085545"])

        // A helper built before the covers names none, and the album is read as it was.
        let older = AlbumListing(["title": "Time Out", "artist": "A", "item": .object(["source": "catalog", "albumId": 1]), "tracks": .list([])])
        #expect(try #require(older).artwork == nil)
    }

    @Test func aFewAreAskedForAtATimeAndTheLineThatCameLastIsAskedAboutFirst() {
        for number in 1...6 { #expect(watch.want(cover(number))) }
        // The first three went as they were wanted. No more than three wait for an answer at once.
        #expect(names == ["cover-1", "cover-2", "cover-3"])

        watch.answered(asked[0], .picture)
        // Of the three that wait, the one wanted last goes first: that is where the listener is.
        #expect(names.last == "cover-6")
        watch.answered(asked[1], .picture)
        watch.answered(asked[2], .picture)
        #expect(names == ["cover-1", "cover-2", "cover-3", "cover-6", "cover-5", "cover-4"])
    }

    @Test func noMoreThanEightAreAskedForInASecondHoweverFastTheAnswersCome() {
        for number in 1...20 { watch.want(cover(number)) }
        // The helper answers each at once, as it does for a cover it holds.
        var answered = 0
        func answerAll() {
            while answered < asked.count {
                watch.answered(asked[answered], .picture)
                answered += 1
            }
        }
        answerAll()
        #expect(asked.count == CoverWatch.inASecond)

        clock.pass(999)
        answerAll()
        #expect(asked.count == CoverWatch.inASecond)

        clock.pass(1)
        answerAll()
        #expect(asked.count == 2 * CoverWatch.inASecond)

        // In any two seconds it is far under the forty requests at which the helper closes a connection.
        clock.pass(1_000)
        answerAll()
        #expect(asked.count == 20)
        #expect(Set(names).count == 20)
    }

    @Test func aLineThatWentByBeforeItWasAskedAboutIsNotAskedAbout() {
        for number in 1...5 { watch.want(cover(number)) }
        watch.leave(cover(4))
        #expect(!watch.asks(cover(4)))
        // One that is being asked for is not taken back: its answer is kept for the next time.
        watch.leave(cover(1))
        #expect(watch.asks(cover(1)))
        for index in 0...2 { watch.answered(asked[index], .picture) }
        #expect(names == ["cover-1", "cover-2", "cover-3", "cover-5"])
    }

    @Test func whatIsWantedLongestAgoIsLetGoWhenTooManyWait() {
        let many = CoverWatch.atOnce + CoverWatch.held + 4
        for number in 1...many { watch.want(cover(number)) }
        // Three are being asked for, and as many as may wait do, the last wanted. The four between are let go.
        for number in 4...7 { #expect(!watch.asks(cover(number)), "cover-\(number)") }
        #expect(watch.asks(cover(8)))
        #expect(watch.asks(cover(many)))
    }

    @Test func aNameTheHelperHasNoPictureForIsNotAskedForAgainOnThatConnection() {
        #expect(watch.want(cover(1)))
        watch.answered(asked[0], .none)
        #expect(!watch.want(cover(1)))
        #expect(asked.count == 1)
        // In another size it is another asking.
        #expect(watch.want(CoverWatch.Of(name: "cover-1", size: 600)))

        // A new connection may have it: a helper that could not reach the host may reach it now.
        watch.anew()
        #expect(watch.want(cover(1)))
        #expect(names == ["cover-1", "cover-1", "cover-1"])
    }

    @Test func aPictureIsAskedForInTheSizeItIsDrawnUpToTheNextHundred() {
        #expect(Wire.artworkSize(drawn: 764) == 800)
        #expect(Wire.artworkSize(drawn: 800) == 800)
        #expect(Wire.artworkSize(drawn: 801) == 900)
        // A small one is asked for as a list's line asks for its own, and none is larger than the helper gives.
        #expect(Wire.artworkSize(drawn: 0) == Wire.lineArtwork)
        #expect(Wire.artworkSize(drawn: 90) == Wire.lineArtwork)
        #expect(Wire.artworkSize(drawn: 1_600) == 1_200)
        for drawn in 0...3_000 {
            let asked = Wire.artworkSize(drawn: drawn)
            #expect((Wire.lineArtwork...Wire.largestArtwork).contains(asked) && asked % 100 == 0, "\(drawn)")
            #expect(asked >= min(drawn, Wire.largestArtwork), "\(drawn)")
        }
    }

    @Test func aCoverTheHelperPutsOffIsAskedForAgainByItselfAndTheOthersGoOnMeanwhile() {
        for number in 1...4 { watch.want(cover(number)) }
        // The helper would have to look for the first, and has made too many searches. The next has its turn at once.
        watch.answered(asked[0], .later(seconds: 30))
        #expect(names == ["cover-1", "cover-2", "cover-3", "cover-4"])
        #expect(watch.asks(cover(1)), "It is still waited for.")
        for index in 1...3 { watch.answered(asked[index], .picture) }

        // Another line comes on show, and is not kept waiting by the one put off.
        clock.pass(10_000)
        watch.want(cover(5))
        #expect(names.last == "cover-5")
        watch.answered(asked[4], .picture)

        clock.pass(19_999)
        #expect(asked.count == 5)
        clock.pass(1)
        #expect(names == ["cover-1", "cover-2", "cover-3", "cover-4", "cover-5", "cover-1"])
        watch.answered(asked[5], .picture)
        #expect(!watch.asks(cover(1)))
        clock.pass(120_000)
        #expect(asked.count == 6)
    }

    @Test func aCoverPutOffWhoseLineHasGoneIsNotAskedForUntilItsLineIsBackAndTheWaitIsOver() {
        watch.want(cover(1))
        // Its line went out of sight while the helper was asked.
        watch.leave(cover(1))
        watch.answered(asked[0], .later(seconds: 20))
        #expect(!watch.asks(cover(1)))
        clock.pass(5_000)
        // Back in sight it waits for the rest of the time.
        #expect(watch.want(cover(1)))
        #expect(asked.count == 1)
        clock.pass(14_999)
        #expect(asked.count == 1)
        clock.pass(1)
        #expect(asked.count == 2)

        // Put off while its line is on show, it is let go when the line goes.
        watch.answered(asked[1], .later(seconds: 20))
        #expect(watch.asks(cover(1)))
        watch.leave(cover(1))
        clock.pass(60_000)
        #expect(asked.count == 2)
        // By then the wait is over, and it is asked for at once.
        watch.want(cover(1))
        #expect(asked.count == 3)

        // A line that went and came back while the helper was asked is one on show.
        watch.leave(cover(1))
        watch.want(cover(1))
        watch.answered(asked[2], .later(seconds: 20))
        clock.pass(20_000)
        #expect(asked.count == 4)
    }

    @Test func aCoverIsPutOffForNoLongerThanAMinuteAndForAFewSecondsWhereTheHelperDoesNotSay() {
        for (said, waits) in [(nil, SearchWatch.usualWait), (0, 1), (7, 7), (4_000, SearchWatch.longestWait)] {
            sent.askings = []
            watch.want(cover(1))
            watch.answered(asked[0], .later(seconds: said))
            clock.pass(waits * 1_000 - 1)
            #expect(asked.count == 1, "\(said ?? -1)")
            clock.pass(1)
            #expect(asked.count == 2, "\(said ?? -1)")
            watch.answered(asked[1], .picture)
        }
    }

    @Test func aNewConnectionAsksAtOnceForWhatWasPutOffOnTheOneBefore() {
        watch.want(cover(1))
        watch.answered(asked[0], .later(seconds: 40))
        clock.pass(1_000)
        watch.anew()
        #expect(asked.count == 2)
        // The wait of the one before asks for nothing twice.
        watch.answered(asked[1], .picture)
        clock.pass(60_000)
        #expect(asked.count == 2)
    }

    @Test func aWaitThatIsLongDoesNotHoldUpTheNextSecondsShare() {
        watch.want(cover(100))
        watch.answered(asked[0], .later(seconds: 50))
        // More than a second's share is wanted, each answered at once.
        for number in 1...12 { watch.want(cover(number)) }
        var answered = 1
        func answerAll() {
            while answered < asked.count {
                watch.answered(asked[answered], .picture)
                answered += 1
            }
        }
        answerAll()
        #expect(asked.count == CoverWatch.inASecond)
        clock.pass(1_000)
        answerAll()
        #expect(asked.count == 13)
        clock.pass(49_000)
        #expect(names.last == "cover-100")
        #expect(asked.count == 14)
    }

    @Test func onlyARefusalThatSpeaksOfTheSearchesPutsACoverOff() {
        func refused(_ code: String, _ wait: Int? = nil) -> Outcome {
            .refused(RemoteError(code: code, message: "There is no picture for that.", retryAfter: wait))
        }
        #expect(CoverWatch.came(refused(Errors.searchLimited, 20), picture: false) == .later(seconds: 20))
        #expect(CoverWatch.came(refused(Errors.searchLimited), picture: false) == .later(seconds: nil))
        // Any other refusal is the helper's word that it has none, and so is an answer with no picture in it.
        #expect(CoverWatch.came(refused(Errors.badRequest), picture: false) == .none)
        #expect(CoverWatch.came(.done(Reply(id: 1)), picture: false) == .none)
        #expect(CoverWatch.came(.done(Reply(id: 1)), picture: true) == .picture)
        for connected in [true, false] { #expect(CoverWatch.came(.lost(connected: connected), picture: false) == .lost) }
    }

    @Test func anAskingWithNoAnswerIsMadeAgainWhenTheCoverIsWantedAgain() {
        watch.want(cover(1))
        watch.answered(asked[0], .lost)
        #expect(!watch.asks(cover(1)))
        #expect(watch.want(cover(1)))
        #expect(asked.count == 2)
    }

    @Test func aNewConnectionAsksForWhatWaitsAndPassesOverAnswersMeantForTheOneBefore() {
        for number in 1...5 { watch.want(cover(number)) }
        #expect(asked.count == 3)
        let before = asked

        watch.anew()
        // Nothing is being asked for on the new connection yet, so the two that waited go at once.
        #expect(names.dropFirst(3) == ["cover-5", "cover-4"])

        // An answer that the connection before would have had frees no place, and marks nothing.
        watch.answered(before[0], .none)
        #expect(watch.want(cover(1)))
        #expect(names.last == "cover-1")
        #expect(asked.count == 6)
    }

    @Test func wantingACoverTwiceAsksForItOnce() {
        watch.want(cover(1))
        watch.want(cover(1))
        for number in 2...4 { watch.want(cover(number)) }
        watch.want(cover(4))
        #expect(names == ["cover-1", "cover-2", "cover-3"])
        for index in 0...2 { watch.answered(asked[index], .picture) }
        #expect(names == ["cover-1", "cover-2", "cover-3", "cover-4"])
    }
}
