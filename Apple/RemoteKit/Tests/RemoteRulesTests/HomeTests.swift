// SPDX-License-Identifier: GPL-3.0-only
import Testing
@testable import RemoteRules

/// Apple Music's Home: the request, how its answer is read, and when it is asked for.
///
/// `Protocol/fixtures` has the helper's own examples, which `FixtureTests` reads. The answers read
/// here are these tests' own, and the names in them are made up.
@Suite struct HomeTests {
    private final class Sent { var askings: [HomeWatch.Asking] = [] }

    private let clock = HandClock()
    private let box = Sent()
    private let watch: HomeWatch
    private var sent: [HomeWatch.Asking] { box.askings }

    init() { watch = HomeWatch(clock: clock) { [box] in box.askings.append($0) } }

    /// A Home with lines the helper does not play, which have no reference.
    private static let home = """
        {"id":4,"ok":true,"home":{"sections":[
          {"title":"Picked for You","items":[
            {"kind":"album","title":"Kind of Blue","artist":"Miles Davis","trackCount":5,"item":{"source":"catalog","albumId":268443092}},
            {"kind":"playlist","title":"Late Night Standards","artist":"The Stand-in's Editors"},
            {"kind":"station","title":"Brubeck and Others"}]},
          {"title":"More Like Kind of Blue","reason":"Because you played Kind of Blue","items":[
            {"kind":"album","title":"Blue Train","artist":"John Coltrane","item":{"source":"catalog","albumId":724349101}}]}]}}
        """
    private static let emptyHome = #"{"id":4,"ok":true,"home":{"sections":[]}}"#

    private func reply(_ text: String) throws -> Reply {
        guard case let .reply(reply) = Incoming(reading: text) else { throw Fixtures.NotAReply(name: text) }
        return reply
    }

    private func done(_ text: String = home) throws -> Outcome { .done(try reply(text)) }
    private func refused(_ code: String, _ message: String) -> Outcome { .refused(RemoteError(code: code, message: message)) }

    @Test func theRequestIsItsTypeAndNothingElse() {
        #expect(JSON(parsing: Request.home.text(id: 7))?.asObject == ["id": 7, "type": "home"])
    }

    @Test func homeIsReadInItsSectionsWithWhatEachLineIsAndWhoseItIs() throws {
        let home = try #require(try reply(Self.home).home)
        #expect(home.sections.map(\.title) == ["Picked for You", "More Like Kind of Blue"])
        #expect(home.sections.map(\.reason) == [nil, "Because you played Kind of Blue"])

        let picked = home.sections[0].lines
        #expect(picked.map(\.kind) == [.album, .playlist, .station])
        #expect(picked.map(\.title) == ["Kind of Blue", "Late Night Standards", "Brubeck and Others"])
        #expect(picked.map(\.by) == ["Miles Davis", "The Stand-in's Editors", ""])
        #expect(picked[0].trackCount == 5)
        #expect(picked.map(Says.under) == ["Album \u{2014} Miles Davis", "Playlist \u{2014} The Stand-in's Editors", "Station"])

        #expect(home.lines == 4)
        #expect(home.offered == 2)
    }

    @Test func aLineTheHelperGivesNoReferenceForIsShownAndNotOffered() throws {
        let picked = try #require(try reply(Self.home).home).sections[0].lines
        // The album has a reference, and is opened. The playlist and the station have none.
        #expect(picked.map(\.offered) == [true, false, false])
        #expect(picked.map(\.opens) == [true, false, false])
        #expect(picked[1].item == nil)
        #expect(picked[1].album == nil)
    }

    @Test func anAlbumOfHomeIsOpenedAsAnAlbumFoundByASearchWithItsReferenceUnchanged() throws {
        let line = try #require(try reply(Self.home).home).sections[0].lines[0]
        let album = try #require(line.album)
        #expect(album.kind == .album)
        #expect(album.title == "Kind of Blue")
        #expect(album.artist == "Miles Davis")
        #expect(album.trackCount == 5)
        #expect(album.opens && album.playable)
        // The reference is the helper's, handed back as it came, in the request that lists the album's tracks.
        let wanted = try #require(JSON(parsing: #"{"id":9,"type":"album","album":{"source":"catalog","albumId":268443092}}"#))
        #expect(JSON(parsing: Request.album(album.item).text(id: 9)) == wanted)
    }

    @Test func aPlaylistTheHelperGivesAReferenceForIsOfferedAndPlayedAndNotOpened() throws {
        let lines = try #require(try reply("""
            {"id":4,"ok":true,"home":{"sections":[{"title":"Made for You","items":[
              {"kind":"playlist","title":"Morning Mix","artist":"The Stand-in's Editors","item":{"source":"somethingLater","id":"pl.1"}},
              {"kind":"station","title":"Brubeck and Others","item":{"source":"somethingLater","id":"ra.1"}}]}]}}
            """).home).sections[0].lines
        #expect(lines.map(\.offered) == [true, true])
        #expect(lines.map(\.opens) == [false, false])
        #expect(lines[0].album == nil)
        // Whatever the reference is, it is played with what the helper made, as it came.
        let item = try #require(lines[0].item)
        let wanted = try #require(JSON(parsing: #"{"id":11,"type":"play","item":{"source":"somethingLater","id":"pl.1"}}"#))
        #expect(JSON(parsing: Request.play(item).text(id: 11)) == wanted)
    }

    @Test func whatThisBuildDoesNotKnowIsLeftOutAndASectionLeftWithNothingGoesWithIt() throws {
        let home = try #require(try reply("""
            {"id":4,"ok":true,"home":{"later":true,"sections":[
              {"title":"Videos for You","items":[{"kind":"musicVideo","title":"A Film"}]},
              {"title":"  Picked for You ","reason":"  ","later":1,"items":[
                {"kind":"musicVideo","title":"A Film"},
                {"kind":"album","title":"","artist":"Nobody"},
                {"kind":"album","artist":"Nobody"},
                "not a line",
                {"kind":"album","title":"Blue Train","artist":"John Coltrane","trackCount":-1,"later":"x",
                 "item":{"source":"catalog","albumId":724349101}}]},
              {"title":"No lines at all"},
              "not a section"]}}
            """).home)
        #expect(home.sections.map(\.title) == ["Picked for You"])
        #expect(home.sections[0].reason == nil)
        #expect(home.sections[0].lines.map(\.title) == ["Blue Train"])
        #expect(home.sections[0].lines[0].trackCount == nil)

        // An answer with no list of sections is not a Home with nothing in it.
        #expect(try reply(#"{"id":4,"ok":true,"home":{}}"#).home == nil)
        #expect(try reply(#"{"id":4,"ok":true}"#).home == nil)
        #expect(try #require(try reply(Self.emptyHome).home).sections == [])
    }

    @Test func homeIsAskedForWhenItComesInFrontAndNotAgainWithinAMinute() throws {
        #expect(watch.listing == nil)
        watch.wanted()
        #expect(sent.count == 1)
        #expect(watch.asking)
        // In front again before the answer: the one asking is enough.
        watch.wanted()
        #expect(sent.count == 1)

        #expect(watch.answered(sent[0], try done()))
        #expect(!watch.asking)
        #expect(watch.listing?.sections.count == 2)
        #expect(watch.said == nil)
        #expect(!watch.failed)

        // To an album and back, within the minute, asks nothing.
        clock.pass(HomeWatch.keptFor - 1)
        watch.wanted()
        #expect(sent.count == 1)
        clock.pass(1)
        watch.wanted()
        #expect(sent.count == 2)
    }

    @Test func whatIsOnShowStaysWhileItIsAskedForAgainAndWhenNoAnswerComes() throws {
        watch.wanted()
        watch.answered(sent[0], try done())
        clock.pass(HomeWatch.keptFor)
        watch.wanted()
        #expect(watch.asking)
        #expect(watch.listing?.sections.count == 2)

        #expect(watch.answered(sent[1], .lost(connected: true)))
        #expect(watch.said == "The helper did not answer.")
        #expect(watch.failed)
        #expect(watch.listing?.sections.count == 2)
        // What did not come is asked for the next time Home is in front, however soon.
        watch.wanted()
        #expect(sent.count == 3)
    }

    @Test func withNoConnectionNothingIsSaidAndHomeIsAskedForAgainWhenItIsNextInFront() {
        watch.wanted()
        #expect(watch.answered(sent[0], .lost(connected: false)))
        // The line at the top of the screen says that there is no connection.
        #expect(watch.said == nil)
        #expect(!watch.failed)
        #expect(watch.listing == nil)
        watch.wanted()
        #expect(sent.count == 2)
    }

    @Test func aHelperBuiltBeforeHomeIsNotAskedAgainUntilThereIsANewConnection() {
        watch.wanted()
        #expect(watch.answered(sent[0], refused(Errors.badRequest, "The helper does not know the request \"home\".")))
        #expect(watch.older)
        #expect(watch.listing == nil)
        // It is no failure, and nothing to tap: the list is for searching, as it was.
        #expect(watch.said == nil)
        #expect(!watch.failed)
        #expect(HomeWatch.noHome(watch.why) == "Search Apple Music for songs or albums. Home is not here: the helper on the Mac does not have it yet.")

        clock.pass(10 * HomeWatch.keptFor)
        watch.wanted()
        #expect(sent.count == 1)

        // The helper may have been replaced while the connection was away.
        watch.connected()
        #expect(!watch.older)
        watch.wanted()
        #expect(sent.count == 2)
        #expect(HomeWatch.noHome(watch.why) == "Search Apple Music for songs or albums.")
    }

    @Test func aHomeThatAppleMusicDidNotGiveIsSaidAfterTheWordsForSearchingAndWhatWasShownIsPutAway() throws {
        watch.wanted()
        watch.answered(sent[0], try done())
        clock.pass(HomeWatch.keptFor)
        watch.wanted()
        let words = "Apple Music did not answer."
        #expect(watch.answered(sent[1], refused(Errors.homeUnavailable, words)))
        // Searching needs no Home, and searching is what the list is for. So the words for it come first, and this is no warning.
        #expect(watch.said == "Search Apple Music for songs or albums. \(words)")
        #expect(!watch.failed)
        #expect(watch.unavailable)
        #expect(!watch.older)
        #expect(!watch.notAllowed)
        // What the helper will not give is not shown as what it gives.
        #expect(watch.listing == nil)

        // A tap on the words asks again, and so does Home coming in front.
        watch.again()
        #expect(sent.count == 3)
        #expect(watch.said == nil)
        #expect(watch.answered(sent[2], try done()))
        #expect(watch.listing?.sections.count == 2)
        #expect(!watch.failed)
        #expect(!watch.unavailable)
    }

    @Test func aHomeThatCannotBeGivenIsAskedAgainEachTimeHomeIsInFrontWithTheWordsLeftInSight() throws {
        let words = "Apple does not know this helper yet. Whoever released it mends that at Apple's developer site, not at the Mac."
        let shown = "Search Apple Music for songs or albums. \(words)"
        watch.wanted()
        #expect(watch.answered(sent[0], refused(Errors.homeUnavailable, words)))
        #expect(watch.said == shown)
        #expect(!watch.failed)
        // The helper asks Apple afresh each time, so the app asks the helper each time. The words do not blink meanwhile.
        watch.wanted()
        #expect(sent.count == 2)
        #expect(watch.asking)
        #expect(watch.said == shown)
        #expect(watch.answered(sent[1], refused(Errors.homeUnavailable, words)))
        #expect(watch.said == shown)
        // The day Apple Music gives it, Home is there with nothing done at the remote.
        watch.wanted()
        #expect(watch.answered(sent[2], try done()))
        #expect(watch.said == nil)
        #expect(!watch.unavailable)
        #expect(watch.listing?.sections.count == 2)
        // What one helper said of its Home is not said of another's.
        clock.pass(HomeWatch.keptFor)
        watch.wanted()
        #expect(watch.answered(sent[3], refused(Errors.homeUnavailable, words)))
        watch.forget()
        #expect(!watch.unavailable)
        #expect(watch.said == nil)
    }

    @Test func aHomeThatIsNotTurnedOnAtTheMacIsSaidQuietlyAndAskedForEachTimeItIsInFront() throws {
        let words = "Apple Music's Home is off at the Mac. The helper's setup turns it on there."
        let shown = "Search Apple Music for songs or albums. \(words)"
        watch.wanted()
        #expect(watch.answered(sent[0], refused(Errors.homeNotAllowed, words)))
        // It is how every helper begins, and no fault. The list is for searching, and the words say how Home is turned on.
        #expect(watch.notAllowed)
        #expect(!watch.failed)
        #expect(!watch.older)
        #expect(watch.listing == nil)
        #expect(watch.said == shown)

        // The helper answers it without asking Apple. So it is asked each time Home is in front, and the words stay meanwhile.
        watch.wanted()
        #expect(sent.count == 2)
        #expect(watch.asking)
        #expect(watch.said == shown)
        #expect(watch.answered(sent[1], refused(Errors.homeNotAllowed, words)))
        #expect(watch.said == shown)

        // A tap on the words asks too, and then they go while the answer is on its way.
        watch.again()
        #expect(sent.count == 3)
        #expect(watch.said == nil)
        // Turned on at the Mac meanwhile, Home is there.
        #expect(watch.answered(sent[2], try done()))
        #expect(!watch.notAllowed)
        #expect(watch.said == nil)
        #expect(watch.listing?.sections.count == 2)

        // Turned off again there, what was shown is put away and the words are back.
        clock.pass(HomeWatch.keptFor)
        watch.wanted()
        let leave = "macOS has not let the helper use Apple Music. It is allowed at the Mac, in Privacy & Security, under Media & Apple Music."
        #expect(watch.answered(sent[3], refused(Errors.homeNotAllowed, leave)))
        #expect(watch.listing == nil)
        #expect(watch.notAllowed)
        #expect(!watch.failed)
        #expect(watch.said == "Search Apple Music for songs or albums. \(leave)")

        // With the connection gone, the line at the top of the screen says so, and this says nothing.
        watch.wanted()
        #expect(watch.answered(sent[4], .lost(connected: false)))
        #expect(!watch.notAllowed)
        #expect(watch.said == nil)

        // What one helper said of its Home is not said of another's.
        watch.wanted()
        #expect(watch.answered(sent[5], refused(Errors.homeNotAllowed, "")))
        #expect(watch.said == "Search Apple Music for songs or albums.")
        watch.forget()
        #expect(!watch.notAllowed)
        #expect(watch.said == nil)
    }

    @Test func whyThereIsNoHomeIsHadWithoutTheWordsForSearching() throws {
        #expect(watch.why == nil)
        watch.wanted()
        // While the first asking is on its way there is nothing to say.
        #expect(watch.why == nil)
        let words = "Apple does not know this helper yet. Whoever released it mends that at Apple's developer site, not at the Mac."
        #expect(watch.answered(sent[0], refused(Errors.homeNotAllowed, " \(words) ")))
        #expect(watch.why == words)
        // Asked again as Home comes in front, the words stay in sight.
        watch.wanted()
        #expect(watch.why == words)
        #expect(watch.answered(sent[1], refused(Errors.homeUnavailable, "Apple Music did not answer.")))
        #expect(watch.why == "Apple Music did not answer.")
        // Asked at a tap, they go while the answer is on its way.
        watch.again()
        #expect(watch.why == nil)
        // A Home with nothing in it that the helper plays.
        #expect(watch.answered(sent[2], try done(Self.emptyHome)))
        #expect(watch.why == Says.homeEmpty)
        // A Home to show has nothing to say.
        clock.pass(HomeWatch.keptFor)
        watch.wanted()
        #expect(watch.answered(sent[3], try done()))
        #expect(watch.why == nil)
        // A fault is said as one, and is not this.
        clock.pass(HomeWatch.keptFor)
        watch.wanted()
        #expect(watch.answered(sent[4], .lost(connected: true)))
        #expect(watch.failed)
        #expect(watch.why == nil)
        // A refusal with no words has none here either.
        watch.wanted()
        #expect(watch.answered(sent[5], refused(Errors.homeNotAllowed, "")))
        #expect(watch.why == nil)
        // A helper built before Home.
        watch.wanted()
        #expect(watch.answered(sent[6], refused(Errors.badRequest, "The helper does not know the request \"home\".")))
        #expect(watch.why == Says.homeOlderHelper)
        watch.forget()
        #expect(watch.why == nil)
    }

    @Test func aHelperWithoutApplesHomeGivesItsOwnSectionAndSaysInANoteWhyTheRestIsMissing() throws {
        let words = "Apple Music's own picks are not here yet: Apple does not know this helper. Nothing is wrong at the Mac."
        watch.wanted()
        #expect(watch.answered(sent[0], try done("""
            {"id":4,"ok":true,"home":{"note":" \(words) ","sections":[{"title":"Your stations","kept":true,"items":[
              {"kind":"station","title":"Brubeck and Others","item":{"source":"somethingLater","id":"ra.1"}}]}]}}
            """)))
        let home = try #require(watch.listing)
        #expect(home.note == words)
        #expect(home.sections.map(\.title) == ["Your stations"])
        // The section is on show, and nothing is said where the search is. The note is why the rest is missing.
        #expect(watch.said == nil)
        #expect(!watch.failed)
        #expect(watch.why == words)
        // Asked again when it has been kept its minute, with the note left in sight meanwhile.
        watch.wanted()
        #expect(sent.count == 1)
        clock.pass(HomeWatch.keptFor)
        watch.wanted()
        #expect(sent.count == 2)
        #expect(watch.why == words)
        // The day Apple gives its part, the note is gone with nothing done at the remote.
        #expect(watch.answered(sent[1], try done()))
        #expect(try #require(watch.listing).note == nil)
        #expect(watch.why == nil)

        // A note with no sections: the words for searching, and then the helper's.
        clock.pass(HomeWatch.keptFor)
        watch.wanted()
        #expect(watch.answered(sent[2], try done(#"{"id":5,"ok":true,"home":{"sections":[],"note":"\#(words)"}}"#)))
        #expect(watch.said == "Search Apple Music for songs or albums. \(words)")
        #expect(watch.why == words)
        // A note that is not words is no note.
        #expect(try #require(try reply(#"{"id":6,"ok":true,"home":{"sections":[],"note":7}}"#).home).note == nil)
        #expect(try #require(try reply(#"{"id":6,"ok":true,"home":{"sections":[],"note":"  "}}"#).home).note == nil)
    }

    @Test func aBadRequestThatIsNotAnUnknownRequestIsARefusalAndNotAnOlderHelper() {
        watch.wanted()
        #expect(watch.answered(sent[0], refused(Errors.badRequest, "home takes no fields.")))
        #expect(!watch.older)
        #expect(watch.said == "home takes no fields.")
        #expect(watch.failed)
    }

    @Test func aHomeWithNothingInItSaysSoAndAnAnswerWithNoListIsAFailure() throws {
        watch.wanted()
        #expect(watch.answered(sent[0], try done(Self.emptyHome)))
        // The helper gives the lines it plays, so a Home of playlists and stations comes with nothing in it.
        #expect(watch.said == "Search Apple Music for songs or albums. Apple Music's Home has nothing that the helper plays.")
        #expect(!watch.failed)
        #expect(!watch.notAllowed)
        #expect(watch.listing?.lines == 0)

        clock.pass(HomeWatch.keptFor)
        watch.wanted()
        #expect(watch.answered(sent[1], try done(#"{"id":5,"ok":true}"#)))
        #expect(watch.said == Says.noList)
        #expect(watch.failed)
        watch.wanted()
        #expect(sent.count == 3)
    }

    @Test func anAnswerToAnEarlierAskingDoesNotCountAndAnAnswerCountsOnce() throws {
        watch.wanted()
        // Paired with another helper meanwhile: what the first was asked is not this one's Home.
        watch.forget()
        #expect(!watch.asking)
        #expect(!watch.answered(sent[0], try done()))
        #expect(watch.listing == nil)

        watch.wanted()
        #expect(watch.answered(sent[1], try done()))
        #expect(!watch.answered(sent[1], refused(Errors.homeUnavailable, "No.")))
        #expect(watch.listing?.sections.count == 2)

        watch.forget()
        #expect(watch.listing == nil)
        #expect(watch.said == nil)
    }

    @Test func aTapAsksAgainOnceAndNotWhileAnAnswerIsOnItsWay() throws {
        watch.again()
        watch.again()
        #expect(sent.count == 1)
        watch.answered(sent[0], try done())
        // Asked for by a tap, it is asked for whatever its age.
        watch.again()
        #expect(sent.count == 2)
    }

    @Test func anAnswerToAnEarlierAskingDoesNotCountWhileTheNextIsOnItsWay() throws {
        watch.wanted()
        watch.forget()
        watch.wanted()
        #expect(!watch.answered(sent[0], try done()))
        #expect(watch.asking)
        #expect(watch.listing == nil)
        #expect(watch.answered(sent[1], try done()))
    }

    @Test func aHomeThatCouldNotBeReadAgainIsAskedForTheNextTimeItIsInFront() throws {
        for outcome in [Outcome.lost(connected: true), try done(#"{"id":4,"ok":true}"#)] {
            watch.again()
            watch.answered(sent.last!, try done())
            watch.again()
            watch.answered(sent.last!, outcome)
            #expect(watch.listing != nil, "What came before stays on show, and no longer counts as new.")
            let before = sent.count
            watch.wanted()
            #expect(sent.count == before + 1)
            watch.answered(sent.last!, try done())
        }
    }
}
