// SPDX-License-Identifier: GPL-3.0-only
import Testing
@testable import RemoteRules

/// Up Next: the request, how its answer is read, when it is asked for, and what a look at it says of a
/// track that was put next.
///
/// What the two sides have agreed on is in `Protocol/fixtures`. The messages here are these tests' own,
/// but for one.
@Suite struct UpNextTests {
    /// What the watch asked for and told, and what it is told of a play sequence.
    private final class Told {
        var sent: [UpNextWatch.Asking] = []
        var busy = false
        var changes = 0
        var found: [UpNextFound] = []
    }

    private let clock = HandClock()
    private let told = Told()
    private let watch: UpNextWatch
    private let screen = "Now Playing"

    init() {
        let told = self.told
        watch = UpNextWatch(clock: clock, busy: { told.busy }, send: { told.sent.append($0) }, changed: { told.changes += 1 })
    }

    private var sent: [UpNextWatch.Asking] { told.sent }
    private var titles: [String]? { watch.listing?.lines.map(\.title) }

    private func reply(_ text: String, _ here: SourceLocation = #_sourceLocation) -> Reply {
        guard case let .reply(reply) = Incoming(reading: text) else {
            Issue.record("This is no reply: \(text)", sourceLocation: here)
            return Reply(id: nil)
        }
        return reply
    }

    private func listed(_ titles: [String], from: String = "music", more: Bool = false) -> Reply {
        let tracks = titles.map { #"{"title":"\#($0)","artist":"The Quartet"}"# }.joined(separator: ",")
        return reply(#"{"id":4,"ok":true,"upNext":{"from":"\#(from)","more":\#(more),"tracks":[\#(tracks)]}}"#)
    }

    private func list(_ titles: String..., from: String = "music") -> Outcome { .done(listed(titles, from: from)) }

    private func refused(_ code: String, _ message: String) -> Outcome { .refused(RemoteError(code: code, message: message)) }

    private func state(_ title: String?, shuffle: Bool = false, repeats: MusicRepeat = .off) -> RemoteState {
        RemoteState(
            music: .init(running: true, player: .playing, volume: 100, shuffle: shuffle, repeats: repeats),
            track: title.map { .init(title: $0, artist: "The Quartet", album: "An Album", artwork: "track-\($0)") }
        )
    }

    /// Ends the asking at this place among those that were sent.
    private func answer(_ index: Int, _ outcome: Outcome, _ here: SourceLocation = #_sourceLocation) {
        guard sent.indices.contains(index) else { Issue.record("There was no asking \(index).", sourceLocation: here); return }
        watch.answered(sent[index], outcome)
    }

    /// Connected, with a track playing, Now Playing in sight and the first list there.
    private func begun(_ next: String...) {
        watch.shown(by: screen)
        watch.connected()
        watch.state(state("One"))
        clock.pass(UpNextWatch.afterHello)
        answer(0, .done(listed(next)))
    }

    // MARK: The messages

    @Test func theRequestIsItsTypeAndNothingElse() {
        #expect(Request.upNext.text(id: 41) == #"{"id":41,"type":"upNext"}"#)
    }

    @Test func aListIsReadInItsOrderWithThePartEachLineStandsIn() throws {
        let came = try #require(reply(#"""
        {"id":41,"ok":true,"upNext":{"from":"music","more":true,"tracks":[
        {"title":"Take Five","artist":"The Dave Brubeck Quartet","album":"Time Out","duration":324,"putNext":true,"artwork":"cover-1"},
        {"title":"So What","artist":"Miles Davis"},
        {"title":"Blue Train","autoplay":true,"putNext":true}]}}
        """#).upNext)
        #expect(came.fromMusic)
        #expect(came.more)
        #expect(came.lines.map(\.title) == ["Take Five", "So What", "Blue Train"])
        #expect(came.lines.map(\.part) == [.putNext, .follows, .autoplay])
        #expect(came.lines[0] == UpNextLine(
            title: "Take Five", artist: "The Dave Brubeck Quartet", album: "Time Out", duration: 324, artwork: "cover-1", part: .putNext
        ))
        #expect(came.lines[1] == UpNextLine(title: "So What", artist: "Miles Davis"))
        #expect(Says.under(came.lines[0]) == "The Dave Brubeck Quartet \u{2014} Time Out")
        #expect(Says.under(came.lines[1]) == "Miles Davis")
        #expect(Says.under(came.lines[2]) == "")
    }

    @Test func aLineWithNoTitleKeepsItsPlaceAndWhatIsNoLineIsLeftOut() throws {
        let came = try #require(reply(
            #"{"id":4,"ok":true,"upNext":{"from":"music","later":1,"tracks":["x",{"artist":"Nobody","duration":-1,"later":[]},{"title":"So What"}]}}"#
        ).upNext)
        #expect(came.lines.map { Says.named($0) } == ["No title", "So What"])
        #expect(came.lines[0].duration == nil)
        #expect(!came.more)
    }

    @Test func anAnswerWithNoListIsNotAnEmptyOneAndALongOneIsCutAndSaidToBe() throws {
        #expect(reply(#"{"id":4,"ok":true}"#).upNext == nil)
        #expect(reply(#"{"id":4,"ok":true,"upNext":{"from":"music"}}"#).upNext == nil)
        #expect(reply(#"{"id":4,"ok":true,"upNext":{"from":"music","tracks":[]}}"#).upNext == UpNextListing(lines: []))
        let long = try #require(listed((0..<60).map { "Track \($0)" }).upNext)
        #expect(long.lines.count == UpNextListing.most)
        #expect(long.more)
    }

    @Test func onlyMusicsOwnListIsTakenForMusics() throws {
        #expect(try #require(listed(["Two"]).upNext).fromMusic)
        #expect(try !#require(listed(["Two"], from: "helper").upNext).fromMusic)
        #expect(try !#require(listed(["Two"], from: "somethingLater").upNext).fromMusic)
        #expect(try !#require(reply(#"{"id":4,"ok":true,"upNext":{"tracks":[{"title":"Two"}]}}"#).upNext).fromMusic)
    }

    @Test func aTracksPlaceIsCountedFromOneAndCapitalsAndSpacesDoNotCount() {
        let came = UpNextListing(lines: [
            UpNextLine(title: "So What", artist: "Miles Davis"), UpNextLine(title: "Take  Five ", artist: "the Dave Brubeck Quartet"),
            UpNextLine(title: "Blue Train")
        ])
        #expect(came.place(of: "So What", by: "Miles Davis") == 1)
        #expect(came.place(of: "take five", by: "The Dave Brubeck Quartet") == 2)
        // Another artist's track of the same name is not it. One with no artist named may be.
        #expect(came.place(of: "So What", by: "Somebody Else") == nil)
        #expect(came.place(of: "Blue Train", by: "John Coltrane") == 3)
        #expect(came.place(of: "Blue Rondo", by: "") == nil)
        // An accent that came as a character of its own is the same accent, and spaces of any kind are spaces.
        #expect(UpNextListing(lines: [UpNextLine(title: "Caf\u{E9}")]).place(of: "Cafe\u{301}", by: "") == 1)
        #expect(came.place(of: "\u{A0}Take\u{A0}\u{202F}Five\n", by: "") == 2)
    }

    // MARK: When it is asked for

    @Test func itIsAskedForAMomentAfterAHelloWhileNowPlayingIsInSight() {
        watch.shown(by: screen)
        #expect(sent.count == 0, "Nothing is asked with no connection.")
        watch.connected()
        watch.state(state("One"))
        clock.pass(UpNextWatch.afterHello - 1)
        #expect(sent.count == 0)
        #expect(!watch.known)
        clock.pass(1)
        #expect(sent.count == 1)
        #expect(watch.asking)
        answer(0, list("Two", "Three"))
        #expect(titles == ["Two", "Three"])
        #expect(watch.known)
        #expect(told.changes == 1)
        // Never by the clock.
        clock.pass(3_600_000)
        #expect(sent.count == 1)
    }

    @Test func withNowPlayingOutOfSightNothingIsAskedUntilItComesInSight() {
        watch.connected()
        watch.state(state("One"))
        clock.pass(60_000)
        watch.state(state("Two"))
        clock.pass(60_000)
        #expect(sent.count == 0)
        watch.shown(by: screen)
        #expect(sent.count == 1)
        answer(0, list("Three"))

        // Out of sight and back within seconds asks nothing. A screen that comes before the old one goes
        // counts as one in sight.
        let other = "another Now Playing"
        watch.shown(by: other)
        watch.hidden(by: screen)
        #expect(sent.count == 1)
        watch.hidden(by: other)
        watch.shown(by: screen)
        #expect(sent.count == 1)
        // Back later asks: somebody at the Mac may have changed the queue.
        watch.hidden(by: screen)
        clock.pass(UpNextWatch.freshFor)
        watch.shown(by: screen)
        #expect(sent.count == 2)
    }

    @Test func whenTheTrackChangesTheRestMovesUpAndTheListIsAskedForAgain() {
        begun("Two", "Three")
        watch.state(state("Two"))
        #expect(titles == ["Three"])
        clock.pass(UpNextWatch.afterChange - 1)
        #expect(sent.count == 1)
        clock.pass(1)
        #expect(sent.count == 2)
        answer(1, list("Three", "Four"))
        #expect(titles == ["Three", "Four"])

        // A track that was not the next one is from another list, and the old one goes.
        watch.state(state("Elsewhere"))
        #expect(watch.listing == nil)
        #expect(watch.known, "There is still a list to come.")
        // The same track told of again, further on, is no change.
        clock.pass(UpNextWatch.afterChange)
        #expect(sent.count == 3)
        watch.state(state("Elsewhere"))
        clock.pass(60_000)
        #expect(sent.count == 3)
    }

    @Test func aListOfOneTrackIsNotSaidToBeEmptyOnceThatTrackPlaysBeforeMusicWasAsked() {
        begun("Two")
        var line: String { Says.comes(watch.listing, said: watch.said) }
        #expect(line == "Two")
        watch.state(state("Two"))
        #expect(line == "…")
        #expect(UpNextPage.instead(watch.listing, said: watch.said) == UpNextInstead(Says.asking))
        clock.pass(UpNextWatch.afterChange)
        answer(1, list("Three"))
        #expect(line == "Three")

        // Nor when Music has not moved its list on yet, and still has the playing track for its only line.
        watch.state(state("Three"))
        clock.pass(UpNextWatch.afterChange)
        answer(2, list("Three"))
        #expect(line == "…")
        clock.pass(UpNextWatch.onceMore)
        #expect(sent.count == 4)
        // Once Music has said that nothing comes, that is said.
        answer(3, list())
        #expect(line == "nothing")
        clock.pass(60_000)
        #expect(sent.count == 4)
    }

    @Test func aTrackPutNextIsLookedForAgainWhereMusicHadThePlayingTrackAlone() {
        begun("Two")
        #expect(putNext("Mine", "The Quartet"))
        answer(1, list("One"))
        #expect(told.found == [])
        clock.pass(UpNextWatch.onceMore)
        answer(2, list("Mine", "Two"))
        #expect(told.found == [.at(1)])
    }

    @Test func skipsOneAfterAnotherAskOnceAndAnAnswerForAnEarlierTrackIsDropped() {
        begun("Two", "Three", "Four", "Five")
        watch.state(state("Two"))
        clock.pass(UpNextWatch.afterChange)
        #expect(sent.count == 2)
        // Skipped again before the answer has come: it would tell what came after the track before.
        watch.state(state("Three"))
        answer(1, list("Three", "Four", "Five"))
        #expect(titles == ["Four", "Five"])
        clock.pass(300)
        watch.state(state("Four"))
        clock.pass(UpNextWatch.afterChange - 1)
        #expect(sent.count == 2)
        clock.pass(1)
        #expect(sent.count == 3)
        answer(2, list("Five"))
        #expect(titles == ["Five"])
    }

    @Test func anAnswerAskedForWhileTheTrackBeforePlayedIsDroppedWheneverItComes() {
        begun("Two", "Three", "Four", "Five")
        watch.state(state("Two"))
        clock.pass(UpNextWatch.afterChange)
        watch.state(state("Three"))
        answer(1, list("Elsewhere"))
        #expect(titles == ["Four", "Five"])
        clock.pass(UpNextWatch.afterChange)
        watch.state(state("Four"))
        clock.pass(UpNextWatch.afterChange)
        #expect(sent.count == 4)
        // The list has been asked for again by now, and that answer is still to come.
        answer(2, list("Elsewhere"))
        #expect(titles == ["Five"])
        #expect(watch.asking)
        answer(3, list("Five", "Six"))
        #expect(titles == ["Five", "Six"])
    }

    @Test func aChangeOfShuffleOrRepeatAsksAgainAndTheListStaysMeanwhile() {
        begun("Two", "Three")
        watch.state(state("One", shuffle: true))
        #expect(titles == ["Two", "Three"])
        clock.pass(UpNextWatch.afterChange)
        #expect(sent.count == 2)
        answer(1, list("Three", "Two"))
        watch.state(state("One", shuffle: true, repeats: .all))
        clock.pass(UpNextWatch.afterChange)
        #expect(sent.count == 3)
    }

    @Test func anAnswerThatStillHasThePlayingTrackFirstIsAskedForOnceMoreAndThenBelieved() {
        begun("Two", "Three")
        watch.state(state("Two"))
        clock.pass(UpNextWatch.afterChange)
        answer(1, list("Two", "Three"))
        // The playing track is not said to come next.
        #expect(titles == ["Three"])
        clock.pass(UpNextWatch.onceMore)
        #expect(sent.count == 3)
        // It is there again: the same track is queued behind itself.
        answer(2, list("Two", "Three"))
        #expect(titles == ["Two", "Three"])
        clock.pass(60_000)
        #expect(sent.count == 3)
    }

    @Test func aSecondAskingThatWasDueOutOfSightIsMadeWhenNowPlayingIsBack() {
        begun("Two", "Three")
        watch.state(state("Two"))
        clock.pass(UpNextWatch.afterChange)
        answer(1, list("Two", "Three"))
        watch.hidden(by: screen)
        clock.pass(UpNextWatch.onceMore)
        #expect(sent.count == 2)
        // The last answer is seconds old, and Music had not moved its list on in it.
        watch.shown(by: screen)
        #expect(sent.count == 3)
    }

    @Test func nothingIsAskedWhileAPlaySequenceIsUnderWay() {
        begun("Two")
        told.busy = true
        watch.state(state("Elsewhere"))
        clock.pass(20_000)
        #expect(sent.count == 1)
        watch.opened()
        #expect(sent.count == 1)
        told.busy = false
        clock.pass(UpNextWatch.looksAgain)
        #expect(sent.count == 2)
        answer(1, list("Next There"))
        // One that ended with the same track playing may have lined up another list all the same.
        watch.choiceEnded()
        clock.pass(UpNextWatch.afterChange)
        #expect(sent.count == 3)
    }

    @Test func openingTheListAsksUnlessTheLastAnswerIsSecondsOld() {
        begun("Two")
        watch.opened()
        #expect(sent.count == 1)
        clock.pass(UpNextWatch.freshFor)
        watch.opened()
        #expect(sent.count == 2)
        // Tapped again before the answer: the one asking is enough.
        watch.opened()
        #expect(sent.count == 2)
        #expect(titles == ["Two"])
    }

    @Test func withNothingPlayingThereIsNoListAndNothingIsAsked() {
        begun("Two")
        watch.state(state(nil))
        #expect(watch.listing == nil)
        clock.pass(60_000)
        watch.opened()
        #expect(sent.count == 1)
        watch.state(state("One"))
        clock.pass(UpNextWatch.afterChange)
        #expect(sent.count == 2)
    }

    // MARK: What there is to say

    @Test func aHelperBuiltBeforeTheRequestIsAskedOnceForEachConnection() {
        watch.shown(by: screen)
        watch.connected()
        watch.state(state("One"))
        clock.pass(UpNextWatch.afterHello)
        answer(0, refused(Errors.badRequest, "The helper does not know the request \"upNext\"."))
        #expect(watch.older)
        #expect(!watch.known)
        #expect(watch.listing == nil)
        #expect(watch.said == nil, "The app says nothing of Up Next then.")
        watch.state(state("Two"))
        watch.opened()
        #expect(!putNext("Three", ""))
        #expect(told.found == [], "There is nothing to look at.")
        clock.pass(60_000)
        #expect(sent.count == 1)

        // The helper was replaced by a newer one.
        watch.lost()
        watch.connected()
        watch.state(state("Two"))
        clock.pass(UpNextWatch.afterHello)
        #expect(sent.count == 2)
        answer(1, list("Three"))
        #expect(watch.known)
        #expect(titles == ["Three"])
    }

    @Test func aRefusalIsSaidInTheHelpersWordsAndStaysSaidUntilTheNextAnswer() {
        begun("Two")
        watch.state(state("Two"))
        clock.pass(UpNextWatch.afterChange)
        answer(1, refused(Errors.musicTimeout, " Music's list could not be read. "))
        #expect(watch.listing == nil)
        #expect(watch.said == "Music's list could not be read.")
        #expect(watch.known)
        #expect(Says.comes(watch.listing, said: watch.said) == "not known")
        // At the next track the reason is likely the same, so the words do not come and go.
        watch.state(state("Three"))
        #expect(watch.said == "Music's list could not be read.")
        clock.pass(UpNextWatch.afterChange)
        answer(2, list("Four"))
        #expect(watch.said == nil)
        #expect(Says.comes(watch.listing, said: watch.said) == "Four")
    }

    @Test func aMusicThatDoesNotKnowTheHelperIsToldOfAndOnceItDoesTheListIsAskedForAtOnce() {
        let unknown = refused(Errors.musicNotPaired, "Music at the Mac does not know the helper as a remote yet.")
        begun("Two")
        watch.state(state("Two"))
        clock.pass(UpNextWatch.afterChange)
        #expect(!watch.notPaired)
        answer(1, unknown)
        #expect(watch.notPaired)
        #expect(watch.known)
        // It stays so over a track that changes, until an answer says otherwise.
        watch.state(state("Three"))
        #expect(watch.notPaired)
        clock.pass(UpNextWatch.afterChange)
        answer(2, unknown)

        // Somebody typed the passcode in Music.
        watch.mended()
        #expect(!watch.notPaired)
        #expect(watch.said == nil)
        #expect(sent.count == 4)
        answer(3, list("Four"))
        #expect(Says.comes(watch.listing, said: watch.said, notPaired: watch.notPaired) == "Four")

        // Music has forgotten its remotes, and then gives another reason. A lost connection leaves none.
        clock.pass(UpNextWatch.freshFor)
        watch.opened()
        answer(4, unknown)
        #expect(watch.notPaired)
        watch.choiceEnded()
        clock.pass(UpNextWatch.afterChange)
        answer(5, refused(Errors.upNextUnavailable, "Music did not say what plays next."))
        #expect(!watch.notPaired)
        #expect(watch.said == "Music did not say what plays next.")
        watch.choiceEnded()
        clock.pass(UpNextWatch.afterChange)
        answer(6, refused(Errors.musicNotPaired, ""))
        watch.lost()
        #expect(!watch.notPaired)
    }

    @Test func anAnswerThatDoesNotComeLeavesWhatWasReadAndSaysSoWhereNothingWas() {
        begun("Two")
        clock.pass(UpNextWatch.freshFor)
        watch.opened()
        answer(1, .lost(connected: true))
        #expect(titles == ["Two"])
        #expect(watch.said == nil)

        watch.state(state("Elsewhere"))
        clock.pass(UpNextWatch.afterChange)
        answer(2, .lost(connected: true))
        #expect(watch.said == "The helper did not answer.")
        // It is asked again when it is opened, however soon.
        watch.opened()
        #expect(sent.count == 4)
    }

    @Test func whatIsSaidAfterTheWordsUpNext() {
        #expect(Says.comes(nil, said: nil) == "…")
        #expect(Says.comes(UpNextListing(lines: []), said: nil) == "nothing")
        #expect(Says.comes(UpNextListing(lines: [UpNextLine(title: " Two ")]), said: nil) == "Two")
        #expect(Says.comes(UpNextListing(lines: [UpNextLine(title: "")]), said: nil) == "No title")
    }

    @Test func whenTheConnectionIsLostTheListGoesAndItIsAskedForAfterTheNextHello() {
        begun("Two")
        watch.state(state("Two"))
        watch.lost()
        #expect(watch.listing == nil)
        clock.pass(60_000)
        #expect(sent.count == 1)
        watch.connected()
        watch.state(state("Two"))
        clock.pass(UpNextWatch.afterHello)
        #expect(sent.count == 2)

        // Another helper, or none: what was known of this one goes too, and an answer on its way is dropped.
        watch.forget()
        #expect(!watch.known)
        answer(1, list("Three"))
        #expect(watch.listing == nil)
    }

    // MARK: The opened list

    private func line(_ title: String, _ part: UpNextPart = .follows) -> UpNextLine { UpNextLine(title: title, part: part) }

    @Test func theRowsHaveAHeadingWhereAPartBeginsAndNoneOverWhatSimplyFollows() {
        let (put, rest, more, picked) = (line("Two", .putNext), line("Three"), line("Four"), line("Five", .autoplay))
        #expect(UpNextPage.rows(UpNextListing(lines: [rest, more])) == [.line(rest), .line(more)])
        #expect(UpNextPage.rows(UpNextListing(lines: [put, rest, more, picked], more: true)) == [
            .title("Put next"), .line(put), .title("Then"), .line(rest), .line(more), .title("Autoplay", reason: Says.autoplayWhy), .line(picked),
            .last(Says.moreUpNext)
        ])
        // The parts in the order the helper has them, whatever that is.
        #expect(UpNextPage.rows(UpNextListing(lines: [picked, rest])) == [
            .title("Autoplay", reason: Says.autoplayWhy), .line(picked), .title("Then"), .line(rest)
        ])
    }

    /// The example of `Protocol/fixtures`, as far as the page.
    @Test func theListOfTheProtocolsExampleIsShownInItsParts() throws {
        let replies = try Fixtures.read("replies.json")
        let listing = try #require(try Fixtures.reply("upNext", in: replies).upNext)
        #expect(Says.comes(listing, said: nil) == "Take Five")
        #expect(UpNextPage.rows(listing) == [
            .title("Put next"), .line(listing.lines[0]), .title("Then"), .line(listing.lines[1]), .title("Autoplay", reason: Says.autoplayWhy),
            .line(listing.lines[2]), .last(Says.moreUpNext)
        ])
        let nothing = try #require(try Fixtures.reply("upNextWithNothing", in: replies).upNext)
        #expect(UpNextPage.instead(nothing, said: nil) == UpNextInstead("Nothing comes after this track."))
    }

    @Test func theListSaysWhoseItIsAndThatTheOneTrackRepeats() {
        let two = line("Two")
        #expect(UpNextPage.rows(UpNextListing(lines: [two], fromMusic: false)) == [.note(Says.helpersAccount), .line(two)])
        #expect(UpNextPage.rows(UpNextListing(lines: [two]), repeats: .one) == [.note(Says.oneRepeats), .line(two)])
        #expect(UpNextPage.rows(UpNextListing(lines: [two]), repeats: .all) == [.line(two)])
        // A track that was put next waits while the playing one repeats, and the line on Now Playing says
        // what comes in truth.
        #expect(Says.comes(UpNextListing(lines: [two]), said: nil, repeats: .one) == "this track again")
        #expect(Says.comes(UpNextListing(lines: [two]), said: nil, repeats: .all) == "Two")
    }

    @Test func wordsStandInTheListsPlaceWhenItHasNoLine() {
        let none = UpNextListing(lines: [])
        #expect(UpNextPage.rows(nil) == [])
        #expect(UpNextPage.rows(none, repeats: .one) == [])
        #expect(UpNextPage.instead(nil, said: nil) == UpNextInstead("Asking the helper…"))
        #expect(UpNextPage.instead(nil, said: "Music did not answer.") == UpNextInstead("Music did not answer."))
        #expect(UpNextPage.instead(none, said: nil) == UpNextInstead("Nothing comes after this track."))
        #expect(UpNextPage.instead(none, said: nil, repeats: .one) == UpNextInstead(Says.nothingButThis))
        #expect(UpNextPage.instead(UpNextListing(lines: [line("Two")]), said: nil) == nil)
    }

    // MARK: After Play next

    @discardableResult
    private func putNext(_ title: String, _ artist: String) -> Bool {
        let told = self.told
        return watch.putNext(title, by: artist) { told.found.append($0) }
    }

    @Test func aTrackPutNextIsLookedForAtOnceWhateverIsInSight() {
        watch.connected()
        watch.state(state("One"))
        clock.pass(60_000)
        #expect(sent.count == 0)
        #expect(putNext("Three", "The Quartet"))
        #expect(sent.count == 1)
        answer(0, list("Three", "Two"))
        #expect(told.found == [.at(1)])
        #expect(titles == ["Three", "Two"])
        // It is told once, and with Now Playing out of sight nothing more is asked.
        watch.state(state("Three"))
        clock.pass(60_000)
        #expect(sent.count == 1)
        #expect(told.found.count == 1)
    }

    @Test func aTrackThatIsNotInTheListYetIsLookedForTwiceMore() {
        begun("Two")
        putNext("Three", "The Quartet")
        answer(1, list("Two"))
        #expect(told.found == [])
        #expect(titles == ["Two"])
        clock.pass(UpNextWatch.onceMore)
        #expect(sent.count == 3)
        answer(2, list("Three", "Two"))
        #expect(told.found == [.at(1)])

        // A Music that is slower with it has it the third time.
        putNext("Four", "The Quartet")
        answer(3, list("Three", "Two"))
        clock.pass(UpNextWatch.onceMore)
        answer(4, list("Three", "Two"))
        #expect(told.found.count == 1)
        clock.pass(UpNextWatch.aLastTime - 1)
        #expect(sent.count == 5)
        clock.pass(1)
        answer(5, list("Four", "Three", "Two"))
        #expect(told.found == [.at(1), .at(1)])

        // One that has not been in it three times over is said to be missing, and is looked for no more.
        putNext("Five", "The Quartet")
        answer(6, list("Four"))
        clock.pass(UpNextWatch.onceMore)
        answer(7, list("Four"))
        clock.pass(UpNextWatch.aLastTime)
        answer(8, list("Four"))
        #expect(told.found == [.at(1), .at(1), .missing])
        clock.pass(60_000)
        #expect(sent.count == 9)
    }

    @Test func theHelpersOwnAccountTellsNothingOfWhatMusicDid() {
        begun("Two")
        putNext("Three", "The Quartet")
        answer(1, list("Three", "Two", from: "helper"))
        #expect(told.found == [.notRead])
        #expect(titles == ["Three", "Two"])
    }

    @Test func aLookThatCannotEndWellEndsAllTheSame() {
        begun("Two")
        // The helper refuses, the connection goes, Music stops, and another track is put next meanwhile.
        putNext("Three", "")
        answer(sent.count - 1, refused(Errors.musicTimeout, "Music did not answer."))
        #expect(told.found.count == 1)
        putNext("Three", "")
        answer(sent.count - 1, .lost(connected: true))
        #expect(told.found.count == 2)
        putNext("Three", "")
        watch.lost()
        #expect(told.found.count == 3)
        #expect(!putNext("Three", ""))
        #expect(told.found.count == 3, "There is no connection.")
        watch.connected()
        putNext("Three", "")
        watch.state(state(nil))
        #expect(told.found.count == 4)
        watch.state(state("One"))
        putNext("Three", "")
        putNext("Four", "")
        #expect(told.found.count == 5)
        #expect(told.found.allSatisfy { $0 == .notRead })
        answer(sent.count - 1, list("Four"))
        #expect(told.found.last == .at(1))
    }

    @Test func aTrackThatPlaysAlreadyIsNotSaidToBeMissing() {
        begun("Two")
        putNext("Three", "The Quartet")
        // The track before it ended meanwhile.
        watch.state(state("Three"))
        clock.pass(UpNextWatch.afterChange)
        answer(sent.count - 1, list("Two"))
        #expect(told.found == [.notRead])
    }

    @Test func whatTheLookFoundIsSaidWithTheTrackThatWasPutNext() {
        let told = self.told
        let nexts = PlayWatch(clock: clock) { told.changes += 1 }
        let choice = nexts.next("Three")
        nexts.sent(choice, id: 7)
        nexts.answered(choice, .done(Reply(id: 7)))
        nexts.looking(choice)
        #expect(nexts.progress?.words == "Plays next.")
        // It stays while the look goes on, which may be longer than an ending stays.
        clock.pass(PlayWatch.endStays + 1_000)
        #expect(nexts.progress?.words == "Plays next.")
        nexts.looked(choice, .at(1))
        #expect(nexts.progress == PlayWatch.Progress(title: "Three", words: "Plays next. It is first in Up Next.", failed: false, underWay: false))
        clock.pass(PlayWatch.endStays)
        #expect(nexts.progress == nil)
        // A look that ends after its choice has gone from the screen brings nothing back.
        let before = told.changes
        nexts.looked(choice, .at(1))
        #expect(nexts.progress == nil)
        #expect(told.changes == before)
    }

    @Test func aTrackThatIsFurtherDownOrNotThereIsSaidSoAndIsNoWarning() {
        let nexts = PlayWatch(clock: clock) {}
        func afterALook(_ found: UpNextFound) -> PlayWatch.Progress? {
            let choice = nexts.next("Three")
            nexts.sent(choice, id: 7)
            nexts.answered(choice, .done(Reply(id: 7)))
            nexts.looking(choice)
            nexts.looked(choice, found)
            return nexts.progress
        }
        #expect(afterALook(.at(3))?.words == "It is number 3 in Up Next.")
        #expect(afterALook(.notRead)?.words == "Plays next.")
        let missing = afterALook(.missing)
        #expect(missing?.words == "The helper put it next, and Up Next has no track by that name.")
        #expect(missing?.failed == false)
        // There is more to read in that, and it may matter.
        clock.pass(PlayWatch.endStays)
        #expect(nexts.progress != nil)
        clock.pass(PlayWatch.failureStays)
        #expect(nexts.progress == nil)
    }

    @Test func aLookChangesNothingOfAChoiceThatWasRefusedOrReplaced() {
        let nexts = PlayWatch(clock: clock) {}
        let refusedOne = nexts.next("Three")
        nexts.sent(refusedOne, id: 7)
        nexts.answered(refusedOne, refused(Errors.playFailed, "Nothing is playing to put it after."))
        nexts.looking(refusedOne)
        nexts.looked(refusedOne, .at(1))
        #expect(nexts.progress?.words == "Nothing is playing to put it after.")

        let first = nexts.next("Three")
        let second = nexts.next("Four")
        nexts.looked(first, .at(1))
        #expect(nexts.progress == PlayWatch.Progress(title: "Four", words: "Asking the helper…", failed: false, underWay: true))
        // A choice to play has no look.
        let play = nexts.choose("Five")
        nexts.looked(play, .at(1))
        #expect(nexts.progress == PlayWatch.Progress(title: "Five", words: "Asking the helper…", failed: false, underWay: true))
        nexts.looked(second, .missing)
        #expect(nexts.progress?.title == "Five")
    }
}
