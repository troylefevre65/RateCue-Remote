// SPDX-License-Identifier: GPL-3.0-only
import Testing
@testable import RemoteRules

/// The words of a track. Every line here is made up: no song has them.
@Suite struct LyricsTests {
    private static func line(_ at: Double?, _ text: String) -> Lyrics.Line { Lyrics.Line(at: at, text: text) }

    private static func sheet(_ lines: Lyrics.Line...) throws -> LyricsSheet { try #require(LyricsSheet(Lyrics(lines: lines))) }

    /// The rows in short: the time, and the words or a dash for none.
    private static func short(_ sheet: LyricsSheet) -> [String] {
        sheet.rows.map { row in
            let words = row.text.isEmpty ? "-" : row.text
            return row.at.map { "\($0) \(words)" } ?? words
        }
    }

    private static func reply(_ text: String) throws -> Reply {
        guard case let .reply(reply) = Incoming(reading: text) else { throw Fixtures.NotThere(name: text) }
        return reply
    }

    // MARK: What the helper sends

    @Test func theyAreAskedForByTheNameOfTheTracksPicture() {
        #expect(JSON(parsing: Request.lyrics(ref: "track-7").text(id: 3))?.asObject == ["id": 3, "type": "lyrics", "ref": "track-7"])
        // With the listener's yes the service is named, and without it there is no `ask` at all.
        #expect(JSON(parsing: Request.lyrics(ref: "track-7", ask: ["lrclib"]).text(id: 3))?.asObject == ["id": 3, "type": "lyrics", "ref": "track-7", "ask": .list([.text("lrclib")])])
        #expect(JSON(parsing: Request.lyrics(ref: "track-7", ask: []).text(id: 3))?.asObject?["ask"] == nil)
    }

    @Test func theLinesAreReadWithTheirTimes() throws {
        let reply = try Self.reply(#"{"id":3,"ok":true,"lyrics":{"lines":[{"at":2.5,"text":" One "},{"text":"Two"},{"at":-1,"text":"Three"},{"at":9},7]}}"#)
        #expect(reply.lyrics == Lyrics(lines: [Self.line(2.5, "One"), Self.line(nil, "Two"), Self.line(nil, "Three")]))
        #expect(try Self.reply(#"{"id":3,"ok":true,"lyrics":{"lines":[]}}"#).lyrics == Lyrics(lines: []))
        #expect(try Self.reply(#"{"id":3,"ok":true}"#).lyrics == nil)
        let sheet = try #require(LyricsSheet(Lyrics(lines: [Lyrics.Line(text: "One"), Lyrics.Line(text: "Two")])))
        #expect(sheet.row(1)?.text == "Two" && sheet.row(2) == nil && sheet.row(-1) == nil && sheet.row(nil) == nil)
        let credited = try #require(try Self.reply(#"{"id":3,"ok":true,"lyrics":{"lines":[{"text":"One"}],"from":"elsewhere","credit":" Lyrics from Elsewhere "}}"#).lyrics)
        #expect(LyricsSheet(credited)?.credit == "Lyrics from Elsewhere")
        #expect(try Self.reply(#"{"id":3,"ok":true,"lyrics":{}}"#).lyrics == nil)
        // Who had them, and that nothing is sung in the track.
        let nothing = try Self.reply(#"{"id":3,"ok":true,"lyrics":{"from":" lrclib ","credit":"Lyrics from LRCLIB","instrumental":true,"lines":[]}}"#).lyrics
        #expect(nothing == Lyrics(lines: [], credit: "Lyrics from LRCLIB", from: "lrclib", isInstrumental: true))
        #expect(try Self.reply(#"{"id":3,"ok":true,"lyrics":{"instrumental":"yes","lines":[]}}"#).lyrics == Lyrics(lines: []))
    }

    /// Under the last line it says whose the words are, where they are from LRCLIB. What another service would want said is not known here,
    /// and words that are made up are nobody's.
    @Test func theEndSaysWhoseTheWordsAre() throws {
        func end(_ from: String) throws -> String? {
            let lyrics = try #require(try Self.reply(#"{"id":3,"ok":true,"lyrics":{"lines":[{"text":"One"}]\#(from)}}"#).lyrics)
            return try #require(LyricsSheet(lyrics)).whose
        }
        #expect(try end(#","from":"lrclib","credit":"Lyrics from LRCLIB""#) == "Lyrics belong to their writers and publishers. Provided by LRCLIB, a community database. RateCue Remote claims no rights in them.")
        #expect(try end(#","from":"elsewhere","credit":"Lyrics from Elsewhere""#) == nil)
        #expect(try end(#","from":"demo""#) == nil)
        #expect(try end("") == nil)
    }

    // MARK: The rows

    @Test func aStretchWithNoSingingHasARowWhereItIsLong() throws {
        let sheet = try Self.sheet(
            Self.line(5, "One"), Self.line(8, ""), Self.line(12.9, "Two"), Self.line(20, ""), Self.line(22, ""), Self.line(25, "Three"), Self.line(30, "")
        )
        #expect(Self.short(sheet) == ["0.0 -", "5.0 One", "12.9 Two", "20.0 -", "25.0 Three", "30.0 -"])
        #expect(sheet.isTimed && sheet.rows.map(\.id) == Array(0..<6))
        // Sung soon after the start, there is no row before it.
        #expect(Self.short(try Self.sheet(Self.line(4.9, "One"))) == ["4.9 One"])
        #expect(Self.short(try Self.sheet(Self.line(0, ""), Self.line(4.9, "One"))) == ["4.9 One"])
    }

    @Test func theRowsAreInTheOrderOfTheirTimesAndWhatHasNoneIsLeftOut() throws {
        let sheet = try Self.sheet(Self.line(9, "Three"), Self.line(nil, "A heading"), Self.line(1, "One"), Self.line(4, "Two"), Self.line(4, "Two too"))
        #expect(Self.short(sheet) == ["1.0 One", "4.0 Two", "4.0 Two too", "9.0 Three"])
    }

    @Test func wordsWithoutTimesKeepTheRoomBetweenTheirVerses() throws {
        let sheet = try Self.sheet(Self.line(nil, ""), Self.line(nil, "One"), Self.line(nil, ""), Self.line(nil, ""), Self.line(nil, "Two"), Self.line(nil, ""))
        #expect(Self.short(sheet) == ["One", "-", "Two"])
        #expect(!sheet.isTimed && sheet.row(at: 60) == nil)
    }

    @Test func withNoWordsThereIsNothingToShow() {
        #expect(LyricsSheet(Lyrics(lines: [])) == nil)
        #expect(LyricsSheet(Lyrics(lines: [Self.line(nil, ""), Self.line(3, ""), Self.line(40, "")])) == nil)
        // A time that stands beside no words does not make the others words with times.
        #expect(LyricsSheet(Lyrics(lines: [Self.line(3, ""), Self.line(nil, "One")]))?.isTimed == false)
    }

    @Test(arguments: [(0, nil), (0.75, nil), (0.8, 0), (3.7, 0), (3.8, 1), (3.95, 2), (500, 2)] as [(Double, Int?)])
    func theRowThatIsSungIsTheLastThatWasBegun(at position: Double, _ row: Int?) throws {
        #expect(try Self.sheet(Self.line(1, "One"), Self.line(4, "Two"), Self.line(4.15, "Three")).row(at: position) == row)
    }

    @Test func rowsThatAreBegunTogetherAreSungTogether() throws {
        let sheet = try Self.sheet(Self.line(1, "One"), Self.line(4, "Two"), Self.line(4, "Two too"), Self.line(9, "Three"))
        func sung(at position: Double) -> [String] { sheet.rows.filter { sheet.isSung($0, with: sheet.row(at: position)) }.map(\.text) }
        #expect(sung(at: 0) == [] && sung(at: 2) == ["One"] && sung(at: 5) == ["Two", "Two too"] && sung(at: 9) == ["Three"])
        #expect(sheet.row(at: 5) == 1, "The first of the two has the place, and the other stands below it.")
        let plain = try Self.sheet(Self.line(nil, "One"), Self.line(nil, "Two"))
        #expect(!plain.isSung(plain.rows[0], with: 0), "Without times nobody knows.")
    }

    // MARK: When they are asked for

    /// The watch with what it sent, and a clock moved by hand.
    private final class Rig {
        let clock = HandClock()
        var askings: [LyricsWatch.Asking] = []
        var changes = 0
        lazy var watch = LyricsWatch(clock: clock, send: { [unowned self] in askings.append($0) }) { [unowned self] in changes += 1 }
        var refs: [String] { askings.map(\.ref) }

        /// With a track, and the page open.
        init(open: Bool = true) {
            track("track-1")
            watch.isOpen = open
        }

        /// Music is on the track whose picture has this name, or on none, and plays or stands still.
        func track(_ name: String?, _ title: String = "A Made-up Song", plays: Bool = true) {
            watch.track(name.map { PictureWatch.Of(ref: $0, title: title, artist: "The Made-up Quartet", album: "A Made-up Album") }, plays: plays)
        }

        /// How the last asking ended, or an earlier one.
        func answer(_ outcome: Outcome) { answer(askings.count - 1, outcome) }
        func answer(_ place: Int, _ outcome: Outcome) { watch.answered(askings[place], outcome) }
    }

    private static let words = Outcome.done(Reply(id: 1, fields: ["lyrics": .object(["lines": .list([.object(["at": .number(1), "text": "One"])])])]))
    private static let noWords = Outcome.done(Reply(id: 1, fields: ["lyrics": .object(["lines": .list([])])]))
    private static func refused(_ code: String, _ words: String, _ seconds: Int? = nil) -> Outcome {
        .refused(RemoteError(code: code, message: words, retryAfter: seconds))
    }

    private static let sung = LyricsWatch.Shown.sheet(LyricsSheet(Lyrics(lines: [line(1, "One")]))!)

    @Test func theyAreAskedForOnceForEachTrackWhileThePageIsOpen() {
        let rig = Rig(open: false)
        #expect(rig.refs == [])
        rig.watch.isOpen = true
        #expect(rig.refs == ["track-1"] && rig.watch.shown == .asking)
        rig.answer(Self.words)
        #expect(rig.watch.shown == Self.sung && rig.changes == 1)
        rig.track("track-1")
        rig.track("track-2")
        #expect(rig.refs == ["track-1", "track-2"] && rig.watch.shown == .asking)
        rig.answer(Self.noWords)
        #expect(rig.watch.shown == .none)
        // Going back to a track, and opening the page again, asks nothing. That there are none is kept as well.
        rig.track("track-1")
        #expect(rig.watch.shown == Self.sung)
        rig.track("track-2")
        rig.watch.isOpen = false
        rig.watch.isOpen = true
        #expect(rig.watch.shown == .none && rig.askings.count == 2)
        // With the page closed a new track asks nothing until it is opened.
        rig.watch.isOpen = false
        rig.track("track-3")
        #expect(rig.askings.count == 2)
        rig.watch.isOpen = true
        #expect(rig.refs.last == "track-3")
    }

    @Test func withNothingPlayingThereIsNothing() {
        let rig = Rig()
        rig.track(nil)
        #expect(rig.watch.shown == .nothing && rig.askings.count == 1)
    }

    @Test func anAnswerThatComesLateIsForItsOwnTrack() {
        let rig = Rig()
        rig.track("track-2")
        rig.answer(0, Self.words)
        #expect(rig.watch.shown == .asking)
        rig.answer(1, Self.noWords)
        #expect(rig.watch.shown == .none)
        rig.track("track-1")
        #expect(rig.watch.shown == Self.sung && rig.askings.count == 2)
        // One that failed says nothing of the track that plays by then.
        rig.track("track-3")
        rig.track("track-4")
        rig.answer(2, Self.refused("musicTimeout", "Music did not answer."))
        #expect(rig.watch.shown == .asking)
    }

    @Test func whatFailedIsTriedAgainAFewTimesAndThenLeft() {
        let rig = Rig()
        rig.answer(Self.refused("musicTimeout", "Music did not answer."))
        #expect(rig.watch.shown == .said("Music did not answer.", failed: true))
        rig.clock.pass(9_999)
        #expect(rig.askings.count == 1)
        rig.clock.pass(1)
        #expect(rig.askings.count == 2 && rig.watch.shown == .said("Music did not answer.", failed: true))
        // It may say how long to wait.
        rig.answer(Self.refused("lyricsUnavailable", "Too much was asked.", 30))
        rig.clock.pass(29_999)
        #expect(rig.askings.count == 2)
        rig.clock.pass(1)
        rig.answer(.lost(connected: true))
        #expect(rig.watch.shown == .said("The helper did not answer.", failed: true))
        rig.clock.pass(600_000)
        #expect(rig.askings.count == 3 && rig.clock.waiting == 0)
        // Opened again, it is asked anew.
        rig.watch.isOpen = false
        rig.watch.isOpen = true
        #expect(rig.askings.count == 4 && rig.watch.shown == .asking)
        rig.answer(Self.words)
        #expect(rig.watch.shown == Self.sung)
    }

    @Test func aNameThatIsAnotherSongsByNowIsAnotherTrack() {
        let rig = Rig()
        rig.answer(Self.words)
        // Music was closed and opened again, and gives its numbers anew.
        rig.track("track-1", "Another Made-up Song")
        #expect(rig.watch.shown == .asking && rig.refs == ["track-1", "track-1"])
        rig.answer(Self.noWords)
        #expect(rig.watch.shown == .none)
        rig.track("track-1")
        #expect(rig.watch.shown == Self.sung && rig.askings.count == 2)
    }


    @Test func musicGoingOnAsksOnlyForWhatIsMissing() {
        let rig = Rig()
        rig.answer(Self.words)
        rig.track("track-1", plays: false)
        rig.track("track-1")
        #expect(rig.askings.count == 1 && rig.watch.shown == Self.sung)
        // A state that has nothing new asks nothing more, and neither does a pause while an answer is on its way.
        rig.track("track-2")
        rig.track("track-2")
        rig.track("track-2", plays: false)
        rig.track("track-2")
        #expect(rig.askings.count == 2 && rig.watch.shown == .asking)
        // The words come in a pause as at any time: the helper asks Music for nothing.
        rig.track("track-2", plays: false)
        rig.answer(Self.words)
        #expect(rig.watch.shown == Self.sung)
    }

    @Test func whatWasLeftAfterAFewTriesIsAskedForOnceMoreAfterAPause() {
        let rig = Rig()
        for _ in 0..<3 {
            rig.answer(Self.refused("musicTimeout", "Music did not answer."))
            rig.clock.pass(10_000)
        }
        #expect(rig.askings.count == 3)
        rig.track("track-1", plays: false)
        #expect(rig.askings.count == 3 && rig.watch.shown == .said("Music did not answer.", failed: true))
        rig.track("track-1")
        #expect(rig.askings.count == 4 && rig.watch.shown == .asking)
    }

    @Test func aPageThatWasClosedAsksNoMore() {
        let rig = Rig()
        rig.answer(Self.refused("musicTimeout", "Music did not answer."))
        rig.watch.isOpen = false
        rig.clock.pass(600_000)
        #expect(rig.askings.count == 1)
    }

    @Test func anAnswerWithNoListIsNoAnswer() {
        let rig = Rig()
        rig.answer(.done(Reply(id: 1)))
        #expect(rig.watch.shown == .said("The helper's answer had no list in it.", failed: true))
    }

    // MARK: The listener's yes

    private static let notAllowed = refused("lyricsNotAllowed", "The lyrics come from a service on the web, and this remote has not said that it may be asked. Nothing was sent to it.")
    private static let nothingSung = Outcome.done(Reply(id: 1, fields: ["lyrics": .object(["from": "lrclib", "instrumental": .flag(true), "lines": .list([])])]))

    @Test func theListenerIsAskedWhereTheHelperWouldHaveToAskAServiceOnTheWeb() {
        let rig = Rig()
        #expect(rig.askings.map(\.ask) == [[]], "Until the listener has said yes, no service is named.")
        rig.answer(Self.notAllowed)
        #expect(rig.watch.shown == .leave && rig.watch.shown.inPlace == LyricsWatch.ofLRCLIB && rig.changes == 1)
        // That is no failure, and the helper is not asked again by itself.
        rig.clock.pass(600_000)
        #expect(rig.askings.count == 1)
        // The listener says yes. The track is asked for again, and the service is named from then on.
        rig.watch.asks = [LyricsWatch.lrclib]
        #expect(rig.askings.map(\.ask) == [[], ["lrclib"]] && rig.watch.shown == .asking)
        rig.answer(Self.words)
        #expect(rig.watch.shown == Self.sung)
        rig.track("track-2")
        #expect(rig.askings.last?.ask == ["lrclib"])
    }

    @Test func whatTheHelperHasAlreadyIsShownWhileTheQuestionStands() {
        let rig = Rig()
        rig.answer(Self.notAllowed)
        // Another remote has had the next track looked up, and the helper gives its words to this one too.
        rig.track("track-2")
        #expect(rig.askings.map(\.ask) == [[], []] && rig.watch.shown == .leave)
        rig.answer(Self.words)
        #expect(rig.watch.shown == Self.sung)
        rig.track("track-1")
        #expect(rig.watch.shown == .leave)
    }

    @Test func aPageThatIsOpenedAgainAsksTheHelperAgain() {
        let rig = Rig()
        rig.answer(Self.notAllowed)
        rig.watch.isOpen = false
        rig.watch.isOpen = true
        #expect(rig.askings.count == 2 && rig.watch.shown == .asking)
        rig.answer(Self.notAllowed)
        #expect(rig.watch.shown == .leave)
    }

    @Test func anAskingFromBeforeTheYesDoesNotBringTheQuestionBack() {
        let rig = Rig()
        // The yes comes while the first asking is on its way.
        rig.watch.asks = ["lrclib"]
        #expect(rig.askings.map(\.ask) == [[], ["lrclib"]])
        rig.answer(0, Self.notAllowed)
        #expect(rig.watch.shown == .asking)
        rig.answer(1, Self.words)
        #expect(rig.watch.shown == Self.sung)
        // Said once more, it asks nothing.
        rig.watch.asks = ["lrclib"]
        #expect(rig.askings.count == 2)
    }

    @Test func aYesThatIsSaidTwiceAsksOnce() {
        let rig = Rig()
        rig.answer(Self.notAllowed)
        // The button says it, and so does the option that the button turns on.
        rig.watch.asks = [LyricsWatch.lrclib]
        rig.watch.asks = [LyricsWatch.lrclib]
        #expect(rig.askings.map(\.ask) == [[], ["lrclib"]] && rig.watch.shown == .asking)
        // Nor is what went wrong meanwhile taken for nothing.
        rig.answer(Self.refused("lyricsUnavailable", "The lyrics could not be looked up just now.", 60))
        rig.watch.asks = [LyricsWatch.lrclib]
        #expect(rig.askings.count == 2 && rig.watch.shown == .said("The lyrics could not be looked up just now.", failed: true))
    }

    @Test func anotherHelperIsAskedBeforeTheQuestionIsPutAgain() {
        let rig = Rig()
        rig.answer(Self.notAllowed)
        #expect(rig.watch.shown == .leave)
        // The remote is paired with another helper, which may have the words, or need not ask anybody for them.
        rig.watch.forget()
        rig.track("track-1")
        #expect(rig.askings.count == 2 && rig.watch.shown == .asking)
    }

    @Test func aYesThatIsTakenBackNamesNoServiceAgain() {
        let rig = Rig()
        rig.watch.asks = ["lrclib"]
        rig.answer(Self.words)
        rig.watch.asks = []
        #expect(rig.watch.shown == Self.sung && rig.askings.count == 2, "What came stays.")
        rig.track("track-2")
        #expect(rig.askings.last?.ask == [])
        rig.answer(Self.notAllowed)
        #expect(rig.watch.shown == .leave)
        // With the page closed, a yes asks nothing until it is opened.
        rig.watch.isOpen = false
        rig.watch.asks = ["lrclib"]
        #expect(rig.askings.count == 3)
        rig.watch.isOpen = true
        #expect(rig.askings.count == 4 && rig.askings.last?.ask == ["lrclib"])
    }

    @Test func aHelperThatHasNoServiceOfThatNameSaysSoInItsOwnWords() {
        let rig = Rig()
        rig.watch.asks = ["lrclib"]
        rig.answer(Self.notAllowed)
        #expect(rig.watch.shown == .said("The lyrics come from a service on the web, and this remote has not said that it may be asked. Nothing was sent to it.", failed: false))
        rig.clock.pass(600_000)
        #expect(rig.askings.count == 2, "The listener has nothing more to say to it, and it is not asked again for this track.")
    }

    @Test func aTrackInWhichNothingIsSungIsSaidToBeOne() {
        let rig = Rig()
        rig.answer(Self.nothingSung)
        #expect(rig.watch.shown == .nothingSung(by: "lrclib") && rig.watch.shown.sheet == nil)
        #expect(rig.watch.shown.inPlace == "LRCLIB has this track as one in which nothing is sung.")
        rig.track("track-2")
        rig.answer(.done(Reply(id: 1, fields: ["lyrics": .object(["instrumental": .flag(true), "lines": .list([])])])))
        #expect(rig.watch.shown.inPlace == "This track is listed as one in which nothing is sung.")
        // It is kept as words are.
        rig.track("track-1")
        #expect(rig.watch.shown == .nothingSung(by: "lrclib") && rig.askings.count == 2)
    }

    @Test func aServiceThatIsLeftAloneIsAskedAgainOnceItsTimeIsOver() {
        let rig = Rig()
        rig.watch.asks = ["lrclib"]
        rig.answer(Self.refused("lyricsUnavailable", "The lyrics could not be looked up just now.", 60))
        #expect(rig.watch.shown == .said("The lyrics could not be looked up just now.", failed: true))
        rig.clock.pass(59_999)
        #expect(rig.askings.count == 2)
        rig.clock.pass(1)
        #expect(rig.askings.count == 3 && rig.askings.last?.ask == ["lrclib"])
        // A helper with nobody to ask names no time, and is asked as after any failure.
        rig.answer(Self.refused("lyricsUnavailable", "This helper has no way to look lyrics up."))
        rig.clock.pass(10_000)
        #expect(rig.askings.count == 4)
    }

    @Test func aTrackThatMusicHasLeftIsNoFault() {
        let rig = Rig()
        rig.answer(Self.refused("wrongTrack", "Music has gone on to another track."))
        #expect(rig.watch.shown == .asking)
        rig.track("track-2")
        #expect(rig.refs == ["track-1", "track-2"])
        // Where the state says nothing of another track, it is asked for once more after a while.
        rig.answer(Self.refused("wrongTrack", "Music has gone on to another track."))
        rig.clock.pass(10_000)
        #expect(rig.refs == ["track-1", "track-2", "track-2"])
    }

    @Test func anOlderHelperIsNotAskedAgainUntilThereIsAnother() {
        let rig = Rig()
        rig.answer(Self.refused("badRequest", "The helper does not know the request \"lyrics\"."))
        #expect(rig.watch.shown == .said(LyricsWatch.olderHelper, failed: false))
        rig.track("track-2")
        rig.clock.pass(600_000)
        #expect(rig.askings.count == 1 && rig.watch.shown == .said(LyricsWatch.olderHelper, failed: false))
        rig.track(nil)
        rig.watch.connected()
        rig.track("track-2")
        #expect(rig.refs == ["track-1", "track-2"] && rig.watch.shown == .asking)
    }

    @Test func aConnectionThatGoesTakesTheTrackWithItAndWhatWasMissingIsAskedForAfterIt() {
        let rig = Rig()
        rig.answer(.lost(connected: false))
        #expect(rig.watch.shown == .asking, "It is no fault of the asking.")
        rig.track(nil)
        rig.clock.pass(60_000)
        #expect(rig.refs == ["track-1"] && rig.watch.shown == .nothing)
        rig.watch.connected()
        rig.track("track-1")
        #expect(rig.refs == ["track-1", "track-1"])
        // What came is still there after the next one, and is not asked for again.
        rig.answer(Self.words)
        rig.track(nil)
        rig.watch.connected()
        rig.track("track-1")
        #expect(rig.askings.count == 2 && rig.watch.shown == Self.sung)
    }

    @Test func aPageThatIsClosedAndOpenedMeanwhileHasTheAnswerOfTheFirstAsking() {
        let rig = Rig()
        rig.watch.isOpen = false
        rig.watch.isOpen = true
        #expect(rig.askings.count == 1)
        rig.answer(Self.words)
        #expect(rig.watch.shown == Self.sung)
    }

    @Test func anotherHelpersWordsArePutAway() {
        let rig = Rig()
        rig.answer(Self.words)
        rig.watch.forget()
        #expect(rig.watch.shown == .nothing)
        rig.track("track-1")
        #expect(rig.askings.count == 2 && rig.watch.shown == .asking)
    }

    @Test func whatCameIsKeptForTheLastTracksAlone() {
        let rig = Rig()
        rig.answer(Self.words)
        for number in 2...21 {
            rig.track("track-\(number)")
            rig.answer(Self.words)
        }
        #expect(rig.askings.count == 21)
        rig.track("track-2")
        #expect(rig.askings.count == 21)
        rig.track("track-1")
        #expect(rig.askings.count == 22)
    }

    // MARK: Which row stands in the middle

    @Test func theListenerGoesFromTheRowThatIsSungAndIsBroughtBackToIt() throws {
        let sheet = try Self.sheet(Self.line(1, "One"), Self.line(2, "Two"), Self.line(3, "Three"), Self.line(4, "Four"))
        let clock = HandClock()
        var changes = 0
        let place = LyricsPlace(clock: clock) { changes += 1 }
        place.moved(by: 1, from: 1, in: sheet)
        #expect(place.chosen == 2 && changes == 1)
        clock.pass(4_999)
        // The music has gone on meanwhile. It goes on from where the listener is.
        place.moved(by: -1, from: 3, in: sheet)
        #expect(place.chosen == 1)
        place.moved(by: -9, from: 3, in: sheet)
        #expect(place.chosen == 0 && changes == 3)
        // At the end of the rows nothing changes, and it is no reason to be sent back sooner.
        clock.pass(4_000)
        place.moved(by: -1, from: 3, in: sheet)
        clock.pass(4_999)
        #expect(place.chosen == 0 && changes == 3)
        clock.pass(1)
        #expect(place.chosen == nil && changes == 4)
        place.back()
        #expect(changes == 4)
        // Before the first line it begins at the top.
        place.moved(by: 2, from: nil, in: sheet)
        #expect(place.chosen == 2)
        place.back()
        #expect(place.chosen == nil && clock.waiting == 0)
    }

    /// On a television, from the transport: a thumb that slipped up or down is no choice of a line, and a click after it would be a jump.
    @Test func aRemoteThatComesToTheWordsHasGoneToNoRow() throws {
        let sheet = try Self.sheet(Self.line(1, "One"), Self.line(2, "Two"), Self.line(3, "Three"), Self.line(4, "Four"))
        let clock = HandClock()
        let place = LyricsPlace(clock: clock) {}
        place.moved(isTimed: true)
        #expect(place.isMoved && place.chosen == nil)
        clock.pass(LyricsPlace.waits)
        #expect(!place.isMoved && place.chosen == nil && clock.waiting == 0)
        // The next press goes on from the row that is sung, and the time until all is back with the music counts from that press.
        place.moved(isTimed: true)
        clock.pass(LyricsPlace.waits - 1)
        place.moved(by: 1, from: 1, in: sheet)
        #expect(place.chosen == 2)
        clock.pass(LyricsPlace.waits - 1)
        #expect(place.isMoved && place.chosen == 2)
        clock.pass(1)
        #expect(!place.isMoved && place.chosen == nil && clock.waiting == 0)
    }

    @Test func wordsWithoutTimesStayWhereTheyWerePut() throws {
        let sheet = try Self.sheet(Self.line(nil, "One"), Self.line(nil, "Two"), Self.line(nil, "Three"))
        let clock = HandClock()
        let place = LyricsPlace(clock: clock) {}
        place.moved(by: 4, from: nil, in: sheet)
        clock.pass(600_000)
        #expect(place.chosen == 2)
    }

    // MARK: Under a finger, on a screen that is touched. The app for Android has the same four, case for case.

    @Test func wordsThatAFingerMovedGoBackToTheMusicOnceTheyAreLeftAlone() {
        let clock = HandClock()
        var changes = 0
        let place = LyricsPlace(clock: clock) { changes += 1 }
        place.held(true, isTimed: true)
        place.held(true, isTimed: true)
        #expect(changes == 1, "A finger that is down is told once.")
        place.moved(isTimed: true)
        #expect(place.isMoved)
        #expect(changes == 2)
        // However long the finger is on them, they stay under it.
        clock.pass(60_000)
        #expect(place.isMoved)
        place.held(false, isTimed: true)
        // They go on for a moment from the swipe, and the time counts from the end of that.
        clock.pass(700)
        place.moved(isTimed: true)
        #expect(changes == 3, "That they are moved is told once, however often they move: only the finger's going was new.")
        clock.pass(LyricsPlace.waits - 1)
        #expect(place.isMoved)
        let told = changes
        clock.pass(1)
        #expect(!place.isMoved)
        #expect(changes == told + 1)
        #expect(clock.waiting == 0)
    }

    @Test func aFingerThatMovedNothingLeavesThemWithTheMusic() {
        let clock = HandClock()
        let place = LyricsPlace(clock: clock) {}
        place.held(true, isTimed: true)
        #expect(place.isHeld)
        place.held(false, isTimed: true)
        #expect(!place.isHeld && !place.isMoved)
        #expect(clock.waiting == 0)
    }

    @Test func aLineThatWasChosenAndAnotherTrackBringThemBackAtOnce() {
        let clock = HandClock()
        var changes = 0
        let place = LyricsPlace(clock: clock) { changes += 1 }
        place.moved(isTimed: true)
        place.back()
        #expect(!place.isMoved)
        #expect(clock.waiting == 0)
        let told = changes
        place.back()
        #expect(changes == told)
    }

    @Test func wordsWithoutTimesStayWhereAFingerPutThem() {
        let clock = HandClock()
        let place = LyricsPlace(clock: clock) {}
        place.held(true, isTimed: false)
        place.moved(isTimed: false)
        place.held(false, isTimed: false)
        clock.pass(600_000)
        #expect(place.isMoved)
        #expect(clock.waiting == 0)
    }

    /// An iPad that is turned lays the page out anew, and words without times were at their top again: the PC's session named it on
    /// Dec 28, 2026 as the one difference from the app for Android, which keeps their place.
    @Test func wordsWithoutTimesBeginAgainWhereTheyWerePutWhenThePageIsLaidOutAnew() {
        let clock = HandClock()
        var changes = 0
        let place = LyricsPlace(clock: clock) { changes += 1 }
        #expect(place.top == nil, "Nobody has moved them, so they begin at the top.")
        place.moved(isTimed: false)
        place.stands(at: 7)
        place.stands(at: 9)
        #expect(place.top == 9)
        #expect(changes == 1, "That they were moved is told. Where they stand draws nothing.")
        // Moved so far that no row is found at the top, they stay where they were last.
        place.stands(at: nil)
        #expect(place.top == 9)
        clock.pass(600_000)
        #expect(place.top == 9)
        // With another track they begin at their top.
        place.back()
        #expect(place.top == nil)
    }

    /// Somebody who has them read out may have moved nothing by hand, and another track's words begin at their top all the same.
    @Test func anotherTracksWordsBeginAtTheirTopWhoeverMovedTheLast() {
        var changes = 0
        let place = LyricsPlace(clock: HandClock()) { changes += 1 }
        place.stands(at: 4)
        place.back()
        #expect(place.top == nil)
        #expect(changes == 0)
    }

    @Test func theRowAtTheTopIsTheFirstThatEndsBelowIt() {
        let ends = [0: 40.0, 1: 80.0, 2: 160.0, 3: 200.0]
        #expect(LyricsPlace.row(at: 0, in: ends) == 0)
        #expect(LyricsPlace.row(at: 39.9, in: ends) == 0)
        #expect(LyricsPlace.row(at: 40, in: ends) == 1, "One that ends there is gone from sight.")
        #expect(LyricsPlace.row(at: 100, in: ends) == 2, "A long row of which a part is in sight is still the one.")
        #expect(LyricsPlace.row(at: 200, in: ends) == nil)
        #expect(LyricsPlace.row(at: 10, in: [:]) == nil)
    }

    /// A finger that comes down again before the five seconds are over holds them for as long as it is there.
    @Test func aFingerThatComesDownAgainHoldsThemOnceMore() {
        let clock = HandClock()
        let place = LyricsPlace(clock: clock) {}
        place.moved(isTimed: true)
        clock.pass(LyricsPlace.waits - 1)
        place.held(true, isTimed: true)
        #expect(clock.waiting == 0)
        clock.pass(60_000)
        #expect(place.isMoved)
        place.held(false, isTimed: true)
        clock.pass(LyricsPlace.waits)
        #expect(!place.isMoved)
    }

    @Test func aPageKnowsWhenEachRowComesToItsPlace() throws {
        let sheet = try #require(LyricsSheet(Lyrics(lines: [.init(at: 6, text: "One"), .init(at: 8, text: "Two"), .init(at: 8, text: "Too"), .init(at: 11, text: "Three")])))
        #expect(sheet.rows.map(\.at) == [0, 6, 8, 8, 11])
        func near(_ one: [Double], _ other: [Double]) -> Bool { one.count == other.count && zip(one, other).allSatisfy { abs($0 - $1) < 0.000_1 } }
        #expect(near(sheet.comes(after: 0), [5.8, 7.8, 7.8, 10.8]), "Each comes a little before its time.")
        #expect(near(sheet.comes(after: 5.8), [2, 2, 5]), "And the one that is there by then no more.")
        #expect(sheet.comes(after: 10.8).isEmpty)
        // At that very moment it is the row that is sung.
        #expect(sheet.row(at: 5.8) == 1 && sheet.row(at: 5.799) == 0)
        #expect(try #require(LyricsSheet(Lyrics(lines: [.init(text: "No time")]))).comes(after: 0).isEmpty)
    }

    @Test func aPageLooksAtTheMomentOfEachRowAndTenTimesASecond() {
        #expect(Array(LyricsLooks(rows: [0.05, 0.2, 0.31]).prefix(7)) == [0, 0.05, 0.1, 0.2, 0.2, 0.3, 0.31])
        #expect(Array(LyricsLooks(rows: []).prefix(3)) == [0, 0.1, 0.2])
        // An hour on it is still in step.
        #expect(LyricsLooks(rows: []).dropFirst(36_000).first { _ in true } == 3_600)
    }
}
