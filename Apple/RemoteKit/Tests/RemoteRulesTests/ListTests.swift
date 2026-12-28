// SPDX-License-Identifier: GPL-3.0-only
import Testing
@testable import RemoteRules

/// A list that comes a page at a time: when a page is asked for, and which answer counts.
@Suite struct ListTests {
    private final class Sent { var askings: [ListWatch.Asking] = [] }

    private let sent = Sent()
    private let watch: ListWatch
    private var asked: [ListWatch.Asking] { sent.askings }

    init() { watch = ListWatch { [sent] in sent.askings.append($0) } }

    private func song(_ place: Int) -> Entry {
        Entry(kind: .song, title: "Song \(place)", artist: "A", item: reference(["place": .whole(place)]))
    }

    /// `count` lines of a list of `total`, from the one after `from`.
    private func page(_ from: Int, _ count: Int, _ total: Int, revision: String? = "r1", letters: [Letter] = []) -> ListPage {
        ListPage(lines: (from..<from + count).map(song), count: count, total: total, offset: from, revision: revision, letters: letters)
    }

    private var places: [Int] { watch.lines.compactMap { $0.item.fields.whole("place") } }

    @Test func theTopIsAskedForAndThenThePageAfterWhatHasCome() {
        watch.begin()
        #expect(asked.count == 1)
        #expect(asked[0].offset == 0)
        #expect(asked[0].limit == Wire.page)
        #expect(!asked[0].fresh)
        #expect(watch.asking)
        #expect(watch.total == nil)

        #expect(watch.answered(asked[0], page(0, 100, 250)) == .shown)
        #expect(!watch.asking)
        #expect(watch.total == 250)
        #expect(watch.lines.count == 100)
        #expect(!watch.complete)

        // Far from the end of what has come, nothing is asked for.
        watch.sees(10)
        #expect(asked.count == 1)
        watch.sees(100 - ListWatch.ahead)
        #expect(asked.count == 2)
        #expect(asked[1].offset == 100)
        // One page at a time.
        watch.sees(99)
        #expect(asked.count == 2)

        #expect(watch.answered(asked[1], page(100, 100, 250)) == .shown)
        #expect(watch.lines.count == 200)
        watch.sees(199)
        #expect(asked[2].offset == 200)
        watch.answered(asked[2], page(200, 50, 250))
        #expect(places == Array(0..<250))
        #expect(watch.complete)

        watch.sees(249)
        watch.again(seeing: 249)
        #expect(asked.count == 3, "A list that has all come is not asked for more.")
    }

    private let aToZ = [Letter("A", offset: 0), Letter("B", offset: 400), Letter("Z", offset: 990)]

    /// A page as the helper's first of a list of 1,000: its letters say that B begins after 400 lines and Z after 990.
    private func lettered(_ from: Int, _ count: Int) -> ListPage { page(from, count, 1_000, letters: from == 0 ? aToZ : []) }

    @Test func aPlaceThatHasComeHasItsLineAndNothingIsAskedFor() {
        #expect(watch.line(at: 0) == nil, "Nothing has come yet.")
        watch.begin()
        watch.answered(asked[0], lettered(0, 100))
        #expect(watch.letters == aToZ)
        #expect(watch.line(at: 0) == song(0) && watch.line(at: 57) == song(57))
        #expect(watch.has(99) && !watch.has(100) && !watch.has(-1))
        #expect(watch.line(at: 400) == nil, "The lines under B have not come.")
        #expect(watch.line(at: -1) == nil && watch.line(at: 1_000) == nil)
        watch.sees(0)
        #expect(asked.count == 1)
        // The letters stay when a later page comes without them, as every later page does.
        watch.sees(99)
        watch.answered(asked[1], lettered(100, 100))
        #expect(watch.letters.count == 3)
        #expect(watch.line(at: 150) == song(150))
    }

    @Test func aPlaceFarDownIsGoneToByAskingForThePageAroundIt() {
        watch.begin()
        watch.answered(asked[0], lettered(0, 100))
        watch.sees(400)
        #expect(asked[1].offset == 400 - ListWatch.ahead, "With the lines just before it, for the listener may go up from there.")
        #expect(asked[1].limit == Wire.page)
        #expect(watch.asking)
        #expect(places == Array(0..<100), "What is on show stays until the page has come.")

        #expect(watch.answered(asked[1], lettered(370, 100)) == .shown)
        #expect(places == Array(370..<470))
        #expect(watch.line(at: 400) == song(400) && watch.line(at: 370) == song(370) && watch.line(at: 469) == song(469))
        #expect(watch.line(at: 369) == nil && watch.line(at: 470) == nil && watch.line(at: 0) == nil)
        #expect(!watch.complete)
        #expect(watch.total == 1_000)
        #expect(watch.letters.count == 3)

        // A screen of lines at the letter asks for nothing more. The page after comes as the listener nears the end, as before.
        for place in 400..<440 { watch.sees(place) }
        #expect(asked.count == 2)
        watch.sees(440)
        #expect(asked[2].offset == 470)
        watch.answered(asked[2], lettered(470, 100))
        #expect(places == Array(370..<570))
        #expect(watch.line(at: 400) == song(400) && watch.line(at: 500) == song(500))
    }

    @Test func theLinesBeforeAPlaceComeAsTheListenerGoesUpAndNothingMoves() {
        watch.begin()
        watch.answered(asked[0], lettered(0, 100))
        watch.sees(400)
        watch.answered(asked[1], lettered(370, 100))

        // Far from the first line that has come, nothing is asked for.
        watch.sees(370 + ListWatch.ahead)
        #expect(asked.count == 2)
        watch.sees(370 + ListWatch.ahead - 1)
        #expect(asked[2].offset == 270)
        #expect(asked[2].limit == 100)
        #expect(watch.answered(asked[2], lettered(270, 100)) == .shown)
        #expect(places == Array(270..<470))
        #expect(watch.line(at: 400) == song(400) && watch.line(at: 270) == song(270) && watch.line(at: 369) == song(369))

        // And on up to the top, where the last page before is as long as what is missing.
        watch.sees(270)
        watch.answered(asked[3], lettered(170, 100))
        watch.sees(170)
        watch.answered(asked[4], lettered(70, 100))
        watch.sees(70)
        #expect(asked[5].offset == 0)
        #expect(asked[5].limit == 70, "No line is asked for twice.")
        watch.answered(asked[5], lettered(0, 70))
        #expect(places == Array(0..<470))
        #expect(watch.line(at: 0) == song(0) && watch.line(at: 400) == song(400))
        watch.sees(0)
        #expect(asked.count == 6, "With the first line there, no page is before it.")
    }

    @Test func aListenerWhoGoesFastIsKeptUpWithOnePageAtATime() {
        watch.begin()
        watch.answered(asked[0], lettered(0, 100))
        // Less than a page past the end, the next page has it.
        watch.sees(199)
        #expect(asked[1].offset == 100)
        // While it is on its way nothing else is asked for, however far the listener goes.
        watch.sees(700)
        watch.sees(300)
        #expect(asked.count == 2)
        watch.answered(asked[1], lettered(100, 100))
        // The screen then says again what is in sight.
        watch.sees(300)
        #expect(asked[2].offset == 300 - ListWatch.ahead)
        watch.answered(asked[2], lettered(270, 100))
        // Less than a page before the first, the page before has it.
        watch.sees(170)
        #expect(asked[3].offset == 170 && asked[3].limit == 100)
        watch.answered(asked[3], lettered(170, 100))
        watch.sees(69)
        #expect(asked[4].offset == 69 - ListWatch.ahead)
        watch.answered(asked[4], lettered(39, 100))
        #expect(places == Array(39..<139))
    }

    @Test func aPlaceAtTheEndShowsTheLastLinesAndNothingIsAskedForAfterThem() {
        watch.begin()
        watch.answered(asked[0], lettered(0, 100))
        watch.sees(990)
        #expect(asked[1].offset == 960)
        watch.answered(asked[1], lettered(960, 40))
        #expect(places == Array(960..<1_000))
        #expect(watch.complete)
        watch.sees(999)
        #expect(asked.count == 2)
        watch.sees(989)
        #expect(asked[2].offset == 860)
    }

    @Test func aPageAroundAPlaceOfALibraryReadAgainBeginsTheListAgain() {
        watch.begin()
        watch.answered(asked[0], lettered(0, 100))
        watch.sees(400)
        // A track was added meanwhile: the letter may begin elsewhere now.
        #expect(watch.answered(asked[1], page(370, 100, 1_001, revision: "r2")) == .begunAgain)
        #expect(asked[2].offset == 0)
        #expect(places == Array(0..<100))
        let moved = [Letter("A", offset: 0), Letter("B", offset: 401)]
        watch.answered(asked[2], page(0, 100, 1_001, revision: "r2", letters: moved))
        #expect(watch.letters == moved)

        // A page before that is shorter than was asked for would leave lines out, and is not shown.
        watch.sees(401)
        watch.answered(asked[3], page(371, 100, 1_001, revision: "r2"))
        watch.sees(371)
        #expect(asked[4].offset == 271)
        #expect(watch.answered(asked[4], page(271, 60, 1_001, revision: "r2")) == .begunAgain)
    }

    @Test func aPageAroundAPlaceThatDidNotComeLeavesWhatWasOnShow() {
        watch.begin()
        watch.answered(asked[0], lettered(0, 100))
        watch.sees(400)
        #expect(watch.failed(asked[1]))
        #expect(!watch.asking)
        #expect(places == Array(0..<100))
        watch.sees(400)
        #expect(asked.count == 2, "It is not asked for again at every move.")
        // Asked again, it is for the place the listener has in sight by then.
        watch.again(seeing: 700)
        #expect(asked[2].offset == 670)
    }

    @Test func aPlaceTheListDoesNotHaveIsNotAskedFor() {
        watch.sees(5)
        #expect(asked.isEmpty, "Nothing has come yet.")
        watch.begin()
        watch.answered(asked[0], page(0, 3, 3))
        watch.sees(3)
        watch.sees(-1)
        #expect(asked.count == 1)
    }

    private func reply(_ text: String) throws -> Reply {
        guard case let .reply(reply) = Incoming(reading: text) else { throw Fixtures.NotThere(name: text) }
        return reply
    }

    @Test func theLettersOfAListAreReadAsFarAsTheyMakeSense() throws {
        func read(_ letters: String) throws -> [Letter] {
            let text = #"{"id":1,"ok":true,"library":{"list":"artists","total":50,"offset":0,"revision":"r","items":[],"letters":\#(letters)}}"#
            return try #require(try reply(text).library).page.letters
        }
        #expect(try read(##"[{"letter":"A","offset":0},{"letter":"M","offset":20},{"letter":"#","offset":48}]"##)
            == [Letter("A", offset: 0), Letter("M", offset: 20), Letter("#", offset: 48)])
        // One with no letter or no place is left out, and so is one that does not come after the one before it.
        #expect(try read("""
            [{"letter":"A","offset":0},{"letter":"","offset":3},{"letter":"B"},{"letter":"B","offset":-1},
             {"letter":"C","offset":9},{"letter":"D","offset":9},{"letter":"E","offset":"12"},7]
            """) == [Letter("A", offset: 0), Letter("C", offset: 9)])
        // A letter is one letter, however many the helper wrote.
        #expect(try read(#"[{"letter":"Abc","offset":0}]"#) == [Letter("A", offset: 0)])
        #expect(try read(#""ABC""#) == [])
        // A helper built before the letters sends none.
        let older = try reply(#"{"id":1,"ok":true,"library":{"list":"artists","total":0,"offset":0,"items":[]}}"#)
        #expect(try #require(older.library).page.letters == [])
    }

    @Test func anEmptyListHasComeWhole() {
        watch.begin()
        watch.answered(asked[0], page(0, 0, 0))
        #expect(watch.total == 0)
        #expect(watch.complete)
        watch.sees(0)
        #expect(asked.count == 1)
    }

    @Test func anAnswerToAListNoLongerWantedIsDropped() {
        watch.begin()
        watch.begin(fresh: true)
        #expect(asked[1].fresh)
        #expect(watch.answered(asked[0], page(0, 3, 3)) == .dropped)
        #expect(watch.total == nil)
        #expect(watch.asking, "The answer that counts has not come yet.")
        #expect(watch.answered(asked[1], page(0, 2, 2)) == .shown)
        #expect(watch.lines.count == 2)

        watch.begin()
        watch.forget()
        #expect(watch.answered(asked[2], page(0, 5, 5)) == .dropped)
        #expect(!watch.failed(asked[2]))
        #expect(watch.lines == [])
        #expect(watch.total == nil)
        #expect(!watch.asking)
    }

    @Test func aLibraryReadAgainBetweenTwoPagesBeginsTheListAgain() {
        watch.begin()
        watch.answered(asked[0], page(0, 100, 250, revision: "r1"))
        watch.sees(99)
        // Music was asked again meanwhile, and a track had been added: this is a page of another list.
        #expect(watch.answered(asked[1], page(100, 100, 251, revision: "r2")) == .begunAgain)
        #expect(watch.lines.count == 100, "What is on show stays until the new top has come.")
        #expect(watch.asking)
        #expect(asked[2].offset == 0)
        #expect(!asked[2].fresh)

        watch.answered(asked[2], page(0, 100, 251, revision: "r2"))
        #expect(watch.total == 251)
        watch.sees(99)
        #expect(watch.answered(asked[3], page(100, 100, 251, revision: "r2")) == .shown)
        #expect(watch.lines.count == 200)
    }

    @Test func aPlaylistThatChangedBetweenTwoPagesBeginsAgainToo() {
        // A playlist has no revision. How many tracks it counts is what its pages share.
        watch.begin()
        watch.answered(asked[0], page(0, 100, 129, revision: nil))
        watch.sees(99)
        #expect(watch.answered(asked[1], page(100, 28, 128, revision: nil)) == .begunAgain)
        watch.answered(asked[2], page(0, 100, 128, revision: nil))
        watch.sees(99)
        #expect(watch.answered(asked[3], page(100, 28, 128, revision: nil)) == .shown)
        #expect(watch.complete)
    }

    @Test func pagesThatNeverFitAreNotAskedForOverAndOver() {
        watch.begin()
        // A helper whose every later page tells of another list.
        var revision = 1
        for _ in 0..<ListWatch.mostMisfits {
            watch.answered(asked.last!, page(0, 100, 300, revision: "r\(revision)"))
            watch.sees(99)
            revision += 1
            #expect(watch.answered(asked.last!, page(100, 100, 300, revision: "r\(revision)")) == .begunAgain)
        }
        watch.answered(asked.last!, page(0, 100, 300, revision: "r\(revision)"))
        watch.sees(99)
        let before = asked.count
        #expect(watch.answered(asked.last!, page(100, 100, 300, revision: "another")) == .unfit)
        #expect(asked.count == before, "It is not begun a third time.")
        #expect(watch.lines.count == 100 && !watch.asking)
        watch.sees(99)
        #expect(asked.count == before, "And no more is asked for unasked.")
        // The listener may still ask. The list is then read from its top, for no page fits what is on show.
        watch.again(seeing: 99)
        #expect(asked.count == before + 1)
        #expect(asked.last!.offset == 0 && !asked.last!.fresh)
        watch.answered(asked.last!, page(0, 100, 300, revision: "another"))
        watch.sees(99)
        #expect(asked.last!.offset == 100)
        #expect(watch.answered(asked.last!, page(100, 100, 300, revision: "another")) == .shown)
    }

    @Test func aPageThatDidNotComeIsAskedForAgainOnlyWhenAsked() {
        watch.begin()
        watch.answered(asked[0], page(0, 100, 250))
        watch.sees(99)
        #expect(watch.failed(asked[1]))
        #expect(!watch.asking)
        #expect(watch.lines.count == 100)
        // The list is still under the listener's finger, and the helper is not asked at every move of it.
        watch.sees(99)
        watch.sees(99)
        #expect(asked.count == 2)

        watch.again(seeing: 99)
        #expect(asked.count == 3)
        #expect(asked[2].offset == 100)
        watch.answered(asked[2], page(100, 100, 250))
        // Once a page has come, the next is asked for as before.
        watch.sees(199)
        #expect(asked[3].offset == 200)
    }

    @Test func aTopThatDidNotComeLeavesWhatWasOnShowAndIsAskedForAgain() {
        watch.begin()
        #expect(watch.failed(asked[0]))
        #expect(watch.total == nil)
        watch.sees(0)
        #expect(asked.count == 1)
        watch.again(seeing: 0)
        #expect(asked[1].offset == 0)
        watch.answered(asked[1], page(0, 3, 3))
        #expect(watch.complete)

        // Asked for afresh, and refused: the three lines stay, and asking again asks for the top, fresh as before.
        watch.begin(fresh: true)
        #expect(watch.failed(asked[2]))
        #expect(watch.lines.count == 3)
        watch.again(seeing: 0)
        #expect(asked.count == 4)
        #expect(asked[3].offset == 0)
        #expect(asked[3].fresh)
        // While it is on its way, asking again sends nothing more.
        watch.again(seeing: 0)
        #expect(asked.count == 4)
    }

    @Test func linesThisBuildCannotReadAreCountedForThePlaceOfTheNextPage() {
        watch.begin()
        // The helper sent 100 lines, two of a kind of a later version.
        watch.answered(asked[0], ListPage(lines: (0..<98).map(song), count: 100, total: 150, offset: 0, revision: "r1"))
        #expect(watch.lines.count == 98)
        watch.sees(97)
        #expect(asked[1].offset == 100)
        watch.answered(asked[1], page(100, 50, 150))
        #expect(watch.lines.count == 148)
        #expect(watch.complete)
    }

    @Test func aHelperThatCountsMoreLinesThanItSendsIsNotAskedOverAndOver() {
        watch.begin()
        watch.answered(asked[0], page(0, 100, 300))
        watch.sees(99)
        #expect(watch.answered(asked[1], page(100, 0, 300)) == .shown)
        #expect(!watch.complete)
        watch.sees(99)
        #expect(asked.count == 2)
    }

    @Test func linesThisBuildCannotReadLeaveAsManyEmptyPlacesOnTheirPage() {
        watch.begin()
        watch.answered(asked[0], page(0, 100, 300))
        watch.sees(99)
        // The last two of these hundred are of a kind of a later version.
        watch.answered(asked[1], ListPage(lines: (100..<198).map(song), count: 100, total: 300, offset: 100, revision: "r1"))
        watch.sees(197)
        #expect(asked[2].offset == 200)
        watch.answered(asked[2], page(200, 100, 300))
        #expect(watch.line(at: 197) == song(197) && watch.line(at: 200) == song(200))
        #expect(watch.has(199) && watch.line(at: 199) == nil)
        // An empty place on a page that has come asks for nothing.
        watch.sees(199)
        #expect(asked.count == 3)
    }

    @Test func aPageFromAnotherPlaceThanWasAskedForIsNotShown() {
        watch.begin()
        watch.answered(asked[0], page(0, 100, 300))
        watch.sees(99)
        // It is of the same list. Shown, it would leave out a hundred lines before it.
        #expect(watch.answered(asked[1], page(200, 100, 300)) == .begunAgain)
        #expect(places == Array(0..<100))
    }

    @Test func pagesThatDoNotFitAreCountedAnewOnceOneHasFitted() {
        watch.begin()
        // More of them in all than are borne in a row.
        for round in 0...ListWatch.mostMisfits {
            watch.answered(asked.last!, page(0, 100, 300, revision: "r\(round)"))
            watch.sees(99)
            #expect(watch.answered(asked.last!, page(100, 100, 300, revision: "r\(round)")) == .shown)
            watch.sees(199)
            #expect(watch.answered(asked.last!, page(200, 100, 300, revision: "r\(round + 1)")) == .begunAgain)
        }
    }

    @Test func aPageBeforeTheFirstLineThatDidNotComeIsNotAskedForAtEveryMove() {
        watch.begin()
        watch.answered(asked[0], lettered(0, 100))
        watch.sees(990)
        watch.answered(asked[1], lettered(960, 40))
        watch.sees(960)
        #expect(watch.failed(asked[2]))
        watch.sees(960)
        #expect(asked.count == 3)
        watch.again(seeing: 960)
        #expect(asked.count == 4)
        #expect(asked[3].offset == 860)
    }

    // MARK: How the two answers are read

    @Test func aPageOfTheLibraryIsReadWithWhatItCounts() throws {
        let library = try #require(try reply("""
            {"id": 4, "ok": true, "library": {"list": "composers", "total": 40, "offset": 20, "revision": "abc", "items": [
              {"kind": "composer", "title": "Paul Desmond", "artist": "", "trackCount": 1, "albumCount": 1,
               "item": {"source": "librarySet", "composer": "Paul Desmond"}},
              {"kind": "decade", "title": "A kind of a later version", "artist": "", "item": {"source": "librarySet"}},
              "not a line"
            ]}}
            """).library)
        #expect(library.list == .composers)
        #expect(library.page.lines.map(\.title) == ["Paul Desmond"])
        #expect(library.page.lines[0].kind == .composer)
        #expect(library.page.count == 3)
        #expect(library.page.total == 40)
        #expect(library.page.offset == 20)
        #expect(library.page.revision == "abc")
    }

    @Test func anAnswerWithNoListInItIsNotAPage() throws {
        #expect(try reply(#"{"id": 4, "ok": true}"#).library == nil)
        #expect(try reply(#"{"id": 4, "ok": true, "library": {"list": "songs", "total": 3}}"#).library == nil)
        #expect(try reply(#"{"id": 4, "ok": true, "playlist": {"title": "Evening"}}"#).playlist == nil)
        // A list of a later version is still a page, of a list this build has no name for.
        let later = try #require(try reply(#"{"id": 4, "ok": true, "library": {"list": "decades", "items": []}}"#).library)
        #expect(later.list == nil)
        // A helper that does not count has sent all it has.
        let uncounted = try #require(try reply("""
            {"id": 4, "ok": true, "playlist": {"title": "Evening", "tracks": [
              {"kind": "song", "title": "T", "artist": "A", "item": {"source": "playlistTrack"}}]}}
            """).playlist)
        #expect(uncounted.page.total == 1)
        #expect(uncounted.page.offset == 0)
        #expect(uncounted.item == nil)
        #expect(uncounted.page.revision == nil)
    }

    @Test func theTwoRequestsSayWhichLinesAndSayFreshOnlyWhenItIsWanted() throws {
        func fields(_ request: Request, _ id: Int) throws -> JSONObject { try #require(JSON(parsing: request.text(id: id))?.asObject) }
        let part = reference(["source": "librarySet", "genre": "Jazz"])
        #expect(try fields(.library(.albums, within: part, offset: 200), 5) == [
            "id": 5, "type": "library", "list": "albums", "within": .object(["source": "librarySet", "genre": "Jazz"]), "offset": 200, "limit": 100
        ])
        #expect(try Set(fields(.library(.songs), 6).keys) == ["id", "type", "list", "offset", "limit"])
        #expect(try Set(fields(.library(.songs, fresh: true), 7).keys) == ["id", "type", "list", "offset", "limit", "fresh"])
        #expect(try Set(fields(.playlist(part, offset: 100), 8).keys) == ["id", "type", "playlist", "offset", "limit"])
        #expect(LibraryList.allCases.map(\.rawValue) == ["artists", "albums", "songs", "genres", "composers"])
    }

    @Test func aHelperThatDoesNotKnowARequestIsToldFromOneThatRefusesIt() {
        let older = RemoteError(code: Errors.badRequest, message: "The helper does not know the request \"library\".")
        #expect(older.isUnknownRequest)
        #expect(Says.unlisted(older) == Says.olderHelper)
        let refused = RemoteError(code: Errors.badRequest, message: "Music has no playlist for that reference.")
        #expect(!refused.isUnknownRequest)
        #expect(Says.unlisted(refused) == "Music has no playlist for that reference.")
        // The same words under another code are not that.
        #expect(!RemoteError(code: Errors.musicTimeout, message: "The helper does not know the request \"library\".").isUnknownRequest)
    }

    @Test func whatAListWithNothingInItSays() {
        #expect(Says.nothingListed(.artists, narrowed: false) == "The library on the Mac has no tracks.")
        #expect(Says.nothingListed(.songs, narrowed: false) == "The library on the Mac has no tracks.")
        #expect(Says.nothingListed(.genres, narrowed: false) == "No track in the library has a genre.")
        #expect(Says.nothingListed(.composers, narrowed: false) == "No track in the library has a composer.")
        #expect(Says.nothingListed(.albums, narrowed: true) == "The library no longer has anything here.")
    }

    @Test func whatALineOfTheLibraryIsCalledAndWhatIsWrittenByIt() {
        let item = reference([:])
        func with(_ entry: Entry, _ change: (inout Entry) -> Void) -> Entry {
            var changed = entry
            change(&changed)
            return changed
        }
        let artist = Entry(kind: .artist, title: "Miles Davis", trackCount: 11, albumCount: 2, item: item)
        #expect(Says.named(artist) == "Miles Davis")
        #expect(Says.under(artist) == "2 albums")
        #expect(Says.beside(artist) == "11 tracks")
        #expect(Says.under(with(artist) { $0.albumCount = nil }) == "")
        #expect(artist.opens)
        #expect(artist.playable, "It is a line to be tapped: the tap opens it.")

        // The helper gives no name to the artist and the album of the tracks Music has none for.
        #expect(Says.named(with(artist) { $0.title = "" }) == "No artist")
        #expect(Says.named(Entry(kind: .album, title: "", item: item)) == "No album")
        #expect(Says.named(Entry(kind: .song, title: " ", artist: "A", item: item)) == "No title")

        let album = Entry(kind: .album, title: "Kind of Blue", artist: "Miles Davis", trackCount: 5, year: 1959, item: item)
        #expect(Says.under(album) == "Miles Davis \u{2014} 1959")
        #expect(Says.under(with(album) { $0.artist = "" }) == "1959")
        #expect(Says.under(with(album) { $0.year = nil }) == "Miles Davis")
        #expect(Says.beside(album) == "5 tracks")

        let genre = Entry(kind: .genre, title: "Jazz", trackCount: 1, albumCount: 1, item: item)
        #expect(Says.under(genre) == "1 album")
        #expect(Says.beside(genre) == "1 track")
        #expect(Says.under(Entry(kind: .composer, title: "Paul Desmond", albumCount: 3, item: item)) == "3 albums")
    }
}
