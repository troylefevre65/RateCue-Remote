// SPDX-License-Identifier: GPL-3.0-only
import Foundation
import Testing
@testable import RemoteCore

/// Apple Music's Home: the request, what the helper makes of what Apple Music gives, and what a
/// handset is told when there is none to give. The names here are made up.
@Suite struct HomeTests {
    func request(_ text: String) throws -> Request {
        try Messages.decode(text).get().request
    }

    func isRefused(_ text: String) -> Bool {
        if case .failure = Messages.decode(text) { return true }
        return false
    }

    @Test func theRequestIsItsTypeAndNothingElse() throws {
        #expect(try request(#"{"type":"home","id":7}"#) == .home)
        // A field of a later version is passed over, as for every request.
        #expect(try request(#"{"type":"home","id":7,"country":"gb"}"#) == .home)
        #expect(!Request.home.isForTheMacOnly)
    }

    @Test func howHomeStandsIsAskedAndChangedFromTheMacOnly() throws {
        #expect(try request(#"{"type":"homeLeave","id":1}"#) == .homeLeave(allow: nil))
        #expect(try request(#"{"type":"homeLeave","id":1,"allow":true}"#) == .homeLeave(allow: true))
        #expect(try request(#"{"type":"homeLeave","id":1,"allow":false}"#) == .homeLeave(allow: false))
        for request in [Request.homeLeave(allow: nil), .homeLeave(allow: true), .homeLeave(allow: false)] {
            #expect(request.isForTheMacOnly)
        }
        // True or false, and nothing that could be taken for either.
        #expect(isRefused(#"{"type":"homeLeave","id":1,"allow":1}"#))
        #expect(isRefused(#"{"type":"homeLeave","id":1,"allow":"yes"}"#))
    }

    @Test func anAlbumOfTheCatalogGetsTheReferenceASearchGivesForIt() {
        let listing = HomeBuilder.listing(from: [
            HomeRecommendation(title: "Picked for You", picks: [
                HomePick(kind: .album, id: "268443092", title: "Kind of Blue", artist: "Miles Davis", trackCount: 5)
            ])
        ], onlyWhatPlays: true)
        #expect(listing == HomeListing(sections: [
            HomeSection(title: "Picked for You", lines: [
                HomeLine(kind: .album, title: "Kind of Blue", artist: "Miles Davis", trackCount: 5, item: .catalog(albumID: 268443092, trackID: nil))
            ])
        ]))
        // The reference is read back as the one `album` and `play` take.
        let line = listing.sections[0].lines[0].json
        #expect(ItemReference(json: line["item"]) == .catalog(albumID: 268443092, trackID: nil))
        #expect(line["kind"] as? String == "album")
        #expect(line["trackCount"] as? Int == 5)
    }

    @Test func onlyANumberOfTheCatalogMakesAReference() {
        #expect(HomeBuilder.catalogAlbum("193085545") == 193085545)
        // An album of the listener's own library, a playlist's and a station's identifier, and
        // what is no identifier at all.
        for id in ["l.AbCdEfG", "pl.0123456789abcdef", "ra.978194965", "", "0", "-5", "12a", " 12", "1.5", "١٢٣", "1234567890123456"] {
            #expect(HomeBuilder.catalogAlbum(id) == nil, "\(id)")
        }
    }

    @Test func aHelperThatGivesOnlyWhatPlaysLeavesTheRestOut() {
        let listing = HomeBuilder.listing(from: FixtureTests.picked, onlyWhatPlays: true)
        #expect(listing.sections.map(\.title) == ["Picked for You", "More Like Kind of Blue"])
        #expect(listing.sections.map { $0.lines.map(\.title) } == [["Kind of Blue", "Brubeck and Others"], ["Blue Train"]])
        #expect(listing.lines == 3)
        #expect(listing.offered == 3)
        // A station is played from its line, by the reference that comes with it.
        #expect(ItemReference(json: listing.sections[0].lines[1].json["item"]) == .station(id: "ra.978194965"))
        // A section with nothing the helper plays is not a title over nothing. Nor is a station
        // played whose name is not one that goes into a link.
        let none = HomeBuilder.listing(from: [
            HomeRecommendation(title: "Playlists for You", picks: [
                HomePick(kind: .playlist, id: "pl.0123456789abcdef", title: "Late Night Standards"),
                HomePick(kind: .station, id: "ra.1/../2", title: "Brubeck and Others")
            ])
        ], onlyWhatPlays: true)
        #expect(none.sections.isEmpty)
    }

    @Test func aHelperSetToNameEverythingGivesTheRestWithNoReference() {
        let listing = HomeBuilder.listing(from: FixtureTests.picked, onlyWhatPlays: false)
        let first = listing.sections[0].lines
        #expect(first.map(\.kind) == [.album, .playlist, .station])
        #expect(first.map { $0.item != nil } == [true, false, true])
        #expect(first[1].artist == "The Stand-in's Editors")
        // A station has nobody's name, and the line says nothing where there is nothing to say.
        #expect(first[2].json["artist"] == nil)
        #expect(first[1].json["item"] == nil)
        #expect(first[2].json["trackCount"] == nil)
        // An album of the listener's library is named, and not offered: no search gives it.
        let second = listing.sections[1].lines
        #expect(second.map(\.title) == ["Blue Train", "Somethin' Else"])
        #expect(second.map { $0.item != nil } == [true, false])
        #expect(listing.lines == 5)
        #expect(listing.offered == 3)
        #expect(listing.sections[1].reason == "Because you played Kind of Blue")
        #expect(listing.sections[0].json["reason"] == nil)
    }

    @Test func wordsAreTrimmedAndWhatHasNoTitleIsLeftOut() {
        let long = String(repeating: "a", count: 300)
        let listing = HomeBuilder.listing(from: [
            HomeRecommendation(title: "  Made for You \n", reason: "   ", picks: [
                HomePick(kind: .album, id: "1", title: "  ", artist: "Nobody"),
                HomePick(kind: .album, id: "2", title: " \(long) ", artist: " Somebody ", trackCount: 0),
                HomePick(kind: .album, id: "3", title: "Third", trackCount: -1)
            ]),
            HomeRecommendation(title: nil, reason: nil, picks: [HomePick(kind: .album, id: "4", title: "Fourth")])
        ], onlyWhatPlays: true)
        #expect(listing.sections.count == 2)
        #expect(listing.sections[0].title == "Made for You")
        #expect(listing.sections[0].reason == nil)
        #expect(listing.sections[0].lines.map(\.title) == [String(repeating: "a", count: HomeBuilder.longestText), "Third"])
        #expect(listing.sections[0].lines[0].artist == "Somebody")
        // A count of no tracks says nothing, and is not passed on.
        #expect(listing.sections[0].lines.map(\.trackCount) == [nil, nil])
        // Apple Music gives a section no title now and then. It is passed on with none.
        #expect(listing.sections[1].title == "")
    }

    @Test func noMoreSectionsAndLinesAreGivenThanTheMost() {
        let picks = (1...100).map { HomePick(kind: .album, id: String($0), title: "Album \($0)") }
        let listing = HomeBuilder.listing(from: (1...100).map { HomeRecommendation(title: "Section \($0)", picks: picks) }, onlyWhatPlays: true)
        #expect(listing.sections.count == HomeBuilder.mostSections)
        #expect(listing.sections.allSatisfy { $0.lines.count == HomeBuilder.mostLines })
        #expect(listing.sections[0].lines.last?.title == "Album \(HomeBuilder.mostLines)")
    }

    @Test func theReplyIsTheOneTheHandsetAppAskedFor() throws {
        let reply = Messages.reply(id: 7, ["home": HomeBuilder.listing(from: FixtureTests.picked, onlyWhatPlays: false).json])
        let fields = try #require(try JSONSerialization.jsonObject(with: Data(reply.utf8)) as? [String: Any])
        #expect(fields["id"] as? Int == 7)
        #expect(fields["ok"] as? Bool == true)
        let sections = try #require((fields["home"] as? [String: Any])?["sections"] as? [[String: Any]])
        #expect(sections.map { $0["title"] as? String } == ["Picked for You", "More Like Kind of Blue"])
        let items = try #require(sections[0]["items"] as? [[String: Any]])
        #expect(items.map { $0["kind"] as? String } == ["album", "playlist", "station"])
        #expect(Set(items[0].keys) == ["kind", "title", "artist", "trackCount", "item"])
        #expect(Set(items[1].keys) == ["kind", "title", "artist"])
        #expect(Set(items[2].keys) == ["kind", "title", "item"])
    }

    @Test func eachFailureHasItsCodeAndWordsForTheScreen() {
        // Turned off at the Mac, or for want of macOS's leave, nothing was sent to Apple, and the code says so.
        for failure in [HomeFailure.turnedOff, .leave(.notAsked), .leave(.refused), .leave(.restricted)] {
            let error = RemoteError(failure)
            #expect(error.code == .homeNotAllowed, "\(failure)")
            #expect(error.message.count > 20)
        }
        // It sends nobody to the Mac: Apple gives this helper no Home yet, and the setup turns it on no more.
        #expect(RemoteError(HomeFailure.turnedOff).message == "Apple Music's Home is off at the Mac. A search needs none of it.")
        // The app shows these under its search field, about 45 letters to a line. None is longer
        // than three such lines, and none has a command in it for the phone to break at a hyphen.
        let all: [HomeFailure] = [
            .turnedOff, .leave(.notAsked), .leave(.refused), .leave(.restricted), .notSignedIn, .privacyNoticeNotAgreed,
            .developerNotKnown, .accountRefused, .notInThisHelper, .noAnswer("status 500")
        ]
        for failure in all {
            let words = RemoteError(failure).message
            #expect(words.count <= 135, "\(failure): \(words.count) letters")
            #expect(!words.contains("--"), "\(failure)")
            #expect(!words.contains("ratecue-remote-helper"), "\(failure)")
        }
        #expect(RemoteError(HomeFailure.developerNotKnown).message.contains("at Apple's developer site, and nothing is wrong at the Mac"))
        // A helper Apple does not know is no failure of the moment, and a search needs none of it:
        // a handset says it in plain words after its words for searching, as it does a Home that is off.
        #expect(RemoteError(HomeFailure.developerNotKnown).code == .homeNotAllowed)
        #expect(RemoteError(HomeFailure.leave(.refused)).message.contains("Privacy & Security"))
        let others: [HomeFailure] = [.notSignedIn, .privacyNoticeNotAgreed, .accountRefused, .notInThisHelper, .noAnswer("status 500"), .leave(.allowed)]
        for failure in others {
            let error = RemoteError(failure)
            #expect(error.code == .homeUnavailable, "\(failure)")
            #expect(error.message.count > 20)
        }
        // Every one says something of its own, so that the screen tells them apart.
        #expect(Set(others.dropLast().map { RemoteError($0).message }).count == others.count - 1)
        // The word for the log stays in the log.
        #expect(!RemoteError(HomeFailure.noAnswer("status 500")).message.contains("500"))
    }

    @Test func theLeaveIsNamedAsTheCommandsAtTheMacPrintIt() {
        #expect([HomeLeave.notAsked, .allowed, .refused, .restricted].map(\.rawValue) == ["notAsked", "allowed", "refused", "restricted"])
    }
}
