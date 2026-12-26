// SPDX-License-Identifier: GPL-3.0-only
import Testing
@testable import RemoteRules

/// The start page: what the Apple Music place shows while nothing is searched for. The names are made
/// up, and the references are these tests' own.
@Suite struct StartTests {
    private let evening = Entry(kind: .playlist, title: "Evening", trackCount: 12, item: reference([:]))
    private let sunday = Entry(kind: .playlist, title: "Sunday Morning", trackCount: 0, item: reference([:]))
    private let words = "Apple does not know this helper yet. Whoever released it mends that at Apple's developer site, not at the Mac."

    private func reply(_ text: String) throws -> Reply {
        guard case let .reply(reply) = Incoming(reading: text) else { throw Fixtures.NotAReply(name: text) }
        return reply
    }

    /// The rows in words, one to a row.
    private func said(_ rows: [StartRow]) -> [String] {
        rows.map {
            switch $0 {
            case let .note(words): "note: \(words)"
            case let .title(title, reason): "title: \(title)" + (reason.map { " (\($0))" } ?? "")
            case let .line(line): "line: \(line.title)"
            case let .own(playlist): "own: \(playlist.title)"
            case let .last(words, asks): "last: \(words)" + (asks ? " (asks)" : "")
            }
        }
    }

    @Test func withNoHomeThePageHasThePlaylistsAndSaysWhyThereIsNoHomeAtItsEnd() {
        let rows = StartPage.rows(home: nil, playlists: [evening, sunday], playlistsTitle: "Playlists", why: words, asks: true)
        // What says why is the last row whatever is over it, and says nothing of searching.
        #expect(rows == [.title("Playlists"), .own(evening), .own(sunday), .last(words, asks: true)])
    }

    @Test func homesSectionsComeFirstInTheHelpersOrderAndThePlaylistsAfterThem() throws {
        // A Home whose first section is one of the helper's own, with a station it plays.
        let home = try #require(try reply(#"""
        {"id":4,"ok":true,"home":{"sections":[
        {"title":"Your stations","kept":true,"items":[
          {"kind":"station","title":"Brubeck and Others","item":{"source":"somethingLater","id":"ra.1"}}]},
        {"title":"More Like Kind of Blue","reason":"Because you played Kind of Blue","items":[
          {"kind":"album","title":"Blue Train","artist":"John Coltrane","item":{"source":"catalog","albumId":724349101}}]},
        {"title":"","reason":"Made for you","items":[
          {"kind":"playlist","title":"Late Night Standards","artist":"The Stand-in's Editors"}]}]}}
        """#).home)
        let rows = StartPage.rows(home: home, playlists: [evening], playlistsTitle: "Playlists", why: nil, asks: false)
        #expect(said(rows) == [
            "note: \(Says.homeNotAll)",
            // A section of the helper's own is one of Home's, and is shown like any other.
            "title: Your stations",
            "line: Brubeck and Others",
            "title: More Like Kind of Blue (Because you played Kind of Blue)",
            "line: Blue Train",
            // With no title, what Apple Music says of the section stands where the title would.
            "title: Made for you",
            "line: Late Night Standards",
            "title: Playlists",
            "own: Evening"
        ])
        // The station has a reference, and is played at a tap with it as it came.
        guard case let .line(station) = rows[2] else { Issue.record("The station has no row."); return }
        #expect(station.offered && !station.opens)
        #expect(station.item == reference(["source": "somethingLater", "id": "ra.1"]))
    }

    /// The example of `Protocol/fixtures` with the stations kept at the Mac, and why there is no more.
    @Test func theProtocolsExampleOfKeptStationsAloneHasItsNoteAtItsEnd() throws {
        let alone = try #require(try Fixtures.reply("homeWithKeptStationsAlone", in: try Fixtures.read("replies.json")).home)
        let page = StartPage.rows(home: alone, playlists: [], playlistsTitle: "Playlists", why: alone.note, asks: true)
        #expect(page.count == 4)
        #expect(page.first == .title("Your stations"))
        #expect(page.last == .last(try #require(alone.note), asks: true))
    }

    private func blueTrain(under title: String) -> HomeListing {
        let line = HomeLine(kind: .album, title: "Blue Train", by: "John Coltrane", item: reference([:]))
        return HomeListing(sections: [HomeSection(title: title, lines: [line])])
    }

    @Test func aHomeWhoseEveryLineIsOfferedHasNoWordsAtItsHead() {
        let rows = StartPage.rows(home: blueTrain(under: "Picked for You"), playlists: [], playlistsTitle: "Playlists", why: nil, asks: false)
        #expect(said(rows) == ["title: Picked for You", "line: Blue Train"])
    }

    @Test func aSectionWithNoWordsHasItsLinesAndNothingOverThem() {
        let rows = StartPage.rows(home: blueTrain(under: ""), playlists: [], playlistsTitle: "Playlists", why: nil, asks: false)
        #expect(said(rows) == ["line: Blue Train"])
    }

    @Test func withNoPlaylistsThereIsNoTitleForThem() {
        func rows(why: String?, asks: Bool) -> [StartRow] {
            StartPage.rows(home: nil, playlists: [], playlistsTitle: "Playlists", why: why, asks: asks)
        }
        #expect(rows(why: nil, asks: false) == [])
        #expect(rows(why: "  ", asks: true) == [])
        // A Home that is off and a library with no playlists: the words are all there is, and they are not
        // to be tapped where nothing can be asked.
        #expect(rows(why: " \(words) ", asks: false) == [.last(words, asks: false)])
    }

    @Test func theStartPageAsksForThePlaylistsWhenItHasNoneOrTheyAreTenMinutesOld() {
        let long = 60_000
        // None to show, a connection that has stood a while, and nothing under way: asked now.
        #expect(StartAsking.wait(have: false, age: nil, sinceHello: long, sinceCommand: nil, busy: false) == 0)
        // Those it has are shown, and nothing is asked until they are ten minutes old.
        #expect(StartAsking.wait(have: true, age: 0, sinceHello: long, sinceCommand: nil, busy: false) == nil)
        #expect(StartAsking.wait(have: true, age: StartAsking.keptFor - 1, sinceHello: long, sinceCommand: nil, busy: false) == nil)
        #expect(StartAsking.wait(have: true, age: StartAsking.keptFor, sinceHello: long, sinceCommand: nil, busy: false) == 0)
        // When they came is not known, or the device's time of day was set back: taken as old.
        #expect(StartAsking.wait(have: true, age: nil, sinceHello: long, sinceCommand: nil, busy: false) == 0)
        #expect(StartAsking.wait(have: true, age: -5, sinceHello: long, sinceCommand: nil, busy: false) == 0)
        // With no connection there is nobody to ask, and nothing to wait for.
        #expect(StartAsking.wait(have: false, age: nil, sinceHello: nil, sinceCommand: nil, busy: false) == nil)
    }

    @Test func itDoesNotAskAtTheHelloNorJustAfterACommandNorWhileAChoiceIsUnderWay() {
        let long = 60_000
        func wait(_ sinceHello: Int, _ sinceCommand: Int?) -> Int? {
            StartAsking.wait(have: false, age: nil, sinceHello: sinceHello, sinceCommand: sinceCommand, busy: false)
        }
        // The first tap after the app is opened is not to wait behind a question to Music.
        #expect(wait(0, nil) == StartAsking.afterHello)
        #expect(wait(StartAsking.afterHello - 1_000, nil) == 1_000)
        #expect(wait(StartAsking.afterHello, nil) == 0)
        // Nor is what follows a command.
        #expect(wait(long, 200) == StartAsking.afterCommand - 200)
        #expect(wait(long, StartAsking.afterCommand) == 0)
        // The longer of the two waits is the one that counts.
        #expect(wait(1_000, 3_000) == 4_000)
        #expect(wait(3_000, 500) == 4_500)
        // While a choice is under way the page looks again in a moment, and asks nothing.
        #expect(StartAsking.wait(have: false, age: nil, sinceHello: long, sinceCommand: long, busy: true) == StartAsking.lookAgain)
        #expect(StartAsking.wait(have: true, age: StartAsking.keptFor, sinceHello: 0, sinceCommand: 0, busy: true) == StartAsking.lookAgain)
        // Playlists that are fresh are asked for at no time.
        #expect(StartAsking.wait(have: true, age: 1, sinceHello: 0, sinceCommand: 0, busy: true) == nil)
    }

    @Test func thePlaylistsAreKeptAsTheHelperSentThemAndReadBackTheSame() throws {
        let helper = "0123456789abcdef"
        let reply = try reply(#"""
        {"id":3,"ok":true,"playlists":[
        {"kind":"playlist","title":"Evening","trackCount":12,"takesTracks":true,"item":{"source":"playlist","playlistId":"00000000000000A1"}},
        {"kind":"playlist","title":"A \"quoted\" name\non two lines","trackCount":0,"item":{"source":"playlist","playlistId":"00000000000000A2"}}]}
        """#)
        let kept = try #require(KeptPlaylists(helper: helper, cameAt: 1_798_000_000_000, reply: reply))
        #expect(kept.lines.count == 2)
        #expect(kept.lines == reply.playlists)

        // The helper, the time, and the lines on one line of their own, whatever a name has in it.
        #expect(kept.written.split(whereSeparator: \.isNewline).count == 3)
        #expect(kept.written.hasPrefix("0123456789abcdef\n1798000000000\n[{"))
        let read = try #require(KeptPlaylists(parsing: kept.written, helper: helper))
        #expect(read.cameAt == 1_798_000_000_000)
        #expect(read.lines == reply.playlists)
        #expect(read.lines.map(\.takesTracks) == [true, false])
        #expect(read.lines.map(\.playable) == [true, false])
        #expect(read.written == kept.written)

        // Another helper's are not this one's.
        #expect(KeptPlaylists(parsing: kept.written, helper: "fedcba9876543210") == nil)
        // Nor is a file that is not one of these.
        for text in ["", "\(helper)\n12", "\(helper)\nlately\n[]", "\(helper)\n12\n[{\"kind\":", "\(helper)\n12\n{\"playlists\":[]}"] {
            #expect(KeptPlaylists(parsing: text, helper: helper) == nil, "\(text)")
        }
        // A list with nothing in it is a list.
        #expect(KeptPlaylists(parsing: "\(helper)\n12\n[]", helper: helper)?.lines == [])
        // A reply with no list has nothing to keep.
        #expect(KeptPlaylists(helper: helper, cameAt: 12, reply: Reply(id: 3)) == nil)
    }
}
