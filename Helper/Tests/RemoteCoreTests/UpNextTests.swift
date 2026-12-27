// SPDX-License-Identifier: GPL-3.0-only
import Foundation
import RemoteCore
import RemoteTestSupport
import Testing

@Suite struct DMAPTests {
    @Test func itemsAreReadInTheirOrderAndAContainerHasItsOwn() throws {
        let data = DMAP.item("mlog", DMAP.item("mstt", Int32(200)) + DMAP.item("mlid", Int32(686_799_903)) + DMAP.item("minm", "Björk"))
        #expect(data.prefix(8) == Data("mlog".utf8) + Data([0, 0, 0, 38]))
        let login = try #require(DMAP.items(in: data)?["mlog"]?.items)
        #expect(login.map(\.code) == ["mstt", "mlid", "minm"])
        #expect(login["mstt"]?.number == 200)
        #expect(login["mlid"]?.number == 686_799_903)
        #expect(login["minm"]?.text == "Björk")
        #expect(login["none"] == nil)
        #expect(DMAP.items(in: Data()) == [])
    }

    @Test func aNumberHasTheLengthOfOneAndItsSign() {
        func number(_ bytes: [UInt8]) -> Int64? { DMAP.Item(code: "abcd", body: Data(bytes)).number }
        #expect(number([7]) == 7)
        #expect(number([0xFF]) == -1)
        #expect(number([0x01, 0x00]) == 256)
        #expect(number([0xFF, 0xFF, 0xFF, 0x38]) == -200)
        #expect(number([0, 0, 0, 0, 0, 0, 0x01, 0x05]) == 261)
        #expect(number([]) == nil)
        #expect(number([1, 2, 3]) == nil)
        #expect(number([UInt8](repeating: 0, count: 16)) == nil)
    }

    @Test func whatIsNoRowOfWholeItemsIsRefused() {
        let whole = DMAP.item("mstt", Int32(200))
        #expect(DMAP.items(in: whole.dropLast()) == nil)
        #expect(DMAP.items(in: whole + Data([1, 2, 3])) == nil)
        #expect(DMAP.items(in: Data("<html><body>".utf8)) == nil)
        // A length that goes past the end, as long as a length can be.
        #expect(DMAP.items(in: Data("mstt".utf8) + Data([0xFF, 0xFF, 0xFF, 0xFF]) + Data([1])) == nil)
        // A piece of a larger whole is read by its own bytes.
        #expect(DMAP.items(in: (Data([9, 9]) + whole).dropFirst(2))?["mstt"]?.number == 200)
    }
}

@Suite struct UpNextTests {
    @Test func theListIsReadAfterTheTrackThatPlaysAndInItsOrder() throws {
        let list = try #require(UpNext(playQueueContents: MusicsQueue.answer(
            parts: [("hist", -2, 2), ("curr", 0, 1), ("manu", 1, 1), ("main", 2, 2), ("auto", 4, 1)],
            tracks: [
                (-1, "An earlier one", "Somebody", "Somewhere"), (0, "Blue Rondo À la Turk", "The Dave Brubeck Quartet", "Time Out"),
                (3, "Three to Get Ready", "The Dave Brubeck Quartet", "Time Out"), (1, "So What", "Miles Davis", "Kind of Blue"),
                (2, "Strange Meadow Lark", "The Dave Brubeck Quartet", "Time Out"), (4, "Moanin'", "Art Blakey", "Moanin'")
            ]
        )))
        #expect(list.lines.map(\.title) == ["So What", "Strange Meadow Lark", "Three to Get Ready", "Moanin'"])
        #expect(list.lines.map(\.putNext) == [true, false, false, false])
        #expect(list.lines.map(\.autoplay) == [false, false, false, true])
        #expect(list.lines[0].artist == "Miles Davis")
        #expect(list.lines[0].album == "Kind of Blue")
        #expect(list.lines[0].duration == 324.5)
        #expect(!list.more)
    }

    @Test func whereATrackIsFromIsReadFromMusicsFourNumbers() throws {
        func origin(_ four: [Int32]) throws -> UpNext.Origin? {
            let fields = DMAP.item("ceQs", MusicsQueue.numbers(four)) + DMAP.item("ceQn", "Take Five") + DMAP.item("ceQI", Int32(2))
            let list = UpNext(playQueueContents: DMAP.item("ceQR", DMAP.item("mlcl", DMAP.item("mlit", fields))))
            return try #require(list?.lines.first).origin
        }
        #expect(try origin([0, 0, 0, 1_234]) == .catalog)
        #expect(try origin([61, 7, 3, 13_106]) == .library(database: 61, item: 13_106))
        #expect(try origin([61, 0, 0, 13_106]) == .library(database: 61, item: 13_106))
        // Of no database and yet with a list or a place in one, or with no number of its own: nobody can say.
        for four: [Int32] in [[0, 7, 0, 1_234], [0, 0, 3, 1_234], [0, 0, 0, 0], [61, 7, 3, 0]] { #expect(try origin(four) == nil, "\(four)") }
        // Neither can anybody where they are missing, or are not four.
        let none = DMAP.item("ceQn", "Take Five") + DMAP.item("ceQI", Int32(2))
        for fields in [none, DMAP.item("ceQs", MusicsQueue.numbers([0, 0, 0])) + none, DMAP.item("ceQs", MusicsQueue.numbers([0, 0, 0, 1_234, 7])) + none] {
            let list = try #require(UpNext(playQueueContents: DMAP.item("ceQR", DMAP.item("mlcl", DMAP.item("mlit", fields)))))
            #expect(list.lines.map(\.origin) == [nil])
        }
    }

    /// The answer of Music 1.7.3 at the Hi-Fi Mac on Dec 25, 2026, with one track lined up. The words
    /// in it were changed for others of the same length, and so were two numbers.
    @Test func anAnswerOfMusicsOwnIsRead() throws {
        let answer = try #require(Data(base64Encoded: """
            Y2VRUgAAAXVtc3R0AAAABAAAAMhtdGNvAAAABAAAADJtcmNvAAAABAAAAAFjZVF1AAAAAQBtbGNsAAABLmNlUVMAAACEbWxpdAAA
            ACRjZVFrAAAABGhpc3RjZVFpAAAABP///zhjZVFtAAAABAAAAMhtbGl0AAAAJGNlUWsAAAAEY3VycmNlUWkAAAAEAAAAAGNlUW0A
            AAAEAAAAAW1saXQAAAAkY2VRawAAAARtYWluY2VRaQAAAAQAAAABY2VRbQAAAAQAAAABbWxpdAAAAJpjZVFzAAAAEAAAAAAAAAAA
            AAAAAAAABNJjZVFuAAAADFNlY29uZCBUcmFja2NlUXIAAAAKVGhlIEFydGlzdGNlUWEAAAAGUmVjb3JkY2VRZwAAAARGb2xrY21t
            awAAAAQAAAABYXN0bQAAAAQAAw1AY2FzYwAAAAEBY2FrcwAAAAEGY2FzYQAAAAQAAAABY2VRSQAAAAQAAAACYXBzbQAAAAEAYXBy
            bQAAAAEA
            """, options: .ignoreUnknownCharacters))
        #expect(answer.count == 381)
        let next = UpNext.Line(title: "Second Track", artist: "The Artist", album: "Record", duration: 200, origin: .catalog)
        #expect(UpNext(playQueueContents: answer) == UpNext(lines: [next]))

        // The same track in a part of its own is marked by that part, and the part's one track is all of it.
        var putNext = answer
        let kind = try #require(putNext.range(of: Data("main".utf8)))
        putNext.replaceSubrange(kind, with: Data("manu".utf8))
        #expect(UpNext(playQueueContents: putNext)?.lines.map(\.putNext) == [true])
        #expect(UpNext(playQueueContents: putNext)?.more == false)
    }

    /// The answer of Music 1.7.3 at the development Mac on Dec 25, 2026, paused, with two tracks put
    /// next and the six of the album that was chosen after them. The words in it were changed for
    /// others, and nothing else.
    @Test func twoTracksPutNextComeFirstAndHaveTheMark() throws {
        let answer = try #require(Data(base64Encoded: """
            Y2VRUgAABedtc3R0AAAABAAAAMhtdGNvAAAABAAAADJtcmNvAAAABAAAAAhjZVF1AAAAAQBtbGNsAAAFoGNlUVMAAACwbWxpdAAA
            ACRjZVFrAAAABGhpc3RjZVFpAAAABP///zhjZVFtAAAABAAAAMhtbGl0AAAAJGNlUWsAAAAEY3VycmNlUWkAAAAEAAAAAGNlUW0A
            AAAEAAAAAW1saXQAAAAkY2VRawAAAARtYW51Y2VRaQAAAAQAAAABY2VRbQAAAAQAAAACbWxpdAAAACRjZVFrAAAABG1haW5jZVFp
            AAAABAAAAANjZVFtAAAABAAAAAZtbGl0AAAAlWNlUXMAAAAQAAAAAAAAAAAAAAAAAAAD6GNlUW4AAAAHVHJhY2sgMWNlUXIAAAAI
            QXJ0aXN0IDFjZVFhAAAACFJlY29yZCAxY2VRZwAAAARKYXp6Y21tawAAAAQAAAABYXN0bQAAAAQABPGgY2FzYwAAAAEBY2FrcwAA
            AAEGY2FzYQAAAAQAAAABY2VRSQAAAAQAAAACbWxpdAAAAJVjZVFzAAAAEAAAAAAAAAAAAAAAAAAAA+ljZVFuAAAAB1RyYWNrIDJj
            ZVFyAAAACEFydGlzdCAyY2VRYQAAAAhSZWNvcmQgMmNlUWcAAAAESmF6emNtbWsAAAAEAAAAAWFzdG0AAAAEAAhcz2Nhc2MAAAAB
            AWNha3MAAAABBmNhc2EAAAAEAAAAAWNlUUkAAAAEAAAAA21saXQAAACVY2VRcwAAABAAAAAAAAAAAAAAAAAAAAPqY2VRbgAAAAdU
            cmFjayAzY2VRcgAAAAhBcnRpc3QgM2NlUWEAAAAIUmVjb3JkIDNjZVFnAAAABEphenpjbW1rAAAABAAAAAFhc3RtAAAABAAG0Sdj
            YXNjAAAAAQFjYWtzAAAAAQZjYXNhAAAABAAAAAFjZVFJAAAABAAAAARtbGl0AAAAlWNlUXMAAAAQAAAAAAAAAAAAAAAAAAAD62Nl
            UW4AAAAHVHJhY2sgNGNlUXIAAAAIQXJ0aXN0IDRjZVFhAAAACFJlY29yZCA0Y2VRZwAAAARKYXp6Y21tawAAAAQAAAABYXN0bQAA
            AAQABQFAY2FzYwAAAAEBY2FrcwAAAAEGY2FzYQAAAAQAAAABY2VRSQAAAAQAAAAFbWxpdAAAAJVjZVFzAAAAEAAAAAAAAAAAAAAA
            AAAAA+xjZVFuAAAAB1RyYWNrIDVjZVFyAAAACEFydGlzdCA1Y2VRYQAAAAhSZWNvcmQgNWNlUWcAAAAESmF6emNtbWsAAAAEAAAA
            AWFzdG0AAAAEAAT5cGNhc2MAAAABAWNha3MAAAABBmNhc2EAAAAEAAAAAWNlUUkAAAAEAAAABm1saXQAAACVY2VRcwAAABAAAAAA
            AAAAAAAAAAAAAAPtY2VRbgAAAAdUcmFjayA2Y2VRcgAAAAhBcnRpc3QgNmNlUWEAAAAIUmVjb3JkIDZjZVFnAAAABEphenpjbW1r
            AAAABAAAAAFhc3RtAAAABAAEcLhjYXNjAAAAAQFjYWtzAAAAAQZjYXNhAAAABAAAAAFjZVFJAAAABAAAAAdtbGl0AAAAlWNlUXMA
            AAAQAAAAAAAAAAAAAAAAAAAD7mNlUW4AAAAHVHJhY2sgN2NlUXIAAAAIQXJ0aXN0IDdjZVFhAAAACFJlY29yZCA3Y2VRZwAAAARK
            YXp6Y21tawAAAAQAAAABYXN0bQAAAAQABAdAY2FzYwAAAAEBY2FrcwAAAAEGY2FzYQAAAAQAAAABY2VRSQAAAAQAAAAIbWxpdAAA
            AJVjZVFzAAAAEAAAAAAAAAAAAAAAAAAAA+9jZVFuAAAAB1RyYWNrIDhjZVFyAAAACEFydGlzdCA4Y2VRYQAAAAhSZWNvcmQgOGNl
            UWcAAAAESmF6emNtbWsAAAAEAAAAAWFzdG0AAAAEAAPzuGNhc2MAAAABAWNha3MAAAABBmNhc2EAAAAEAAAAAWNlUUkAAAAEAAAA
            CWFwc20AAAABAGFwcm0AAAABAA==
            """, options: .ignoreUnknownCharacters))
        #expect(answer.count == 1_519)
        let list = try #require(UpNext(playQueueContents: answer))
        #expect(list.lines.map(\.title) == (1...8).map { "Track \($0)" })
        #expect(list.lines.map(\.putNext) == [true, true, false, false, false, false, false, false])
        #expect(list.lines.allSatisfy { !$0.autoplay })
        #expect(list.lines[0] == UpNext.Line(title: "Track 1", artist: "Artist 1", album: "Record 1", duration: 324, origin: .catalog, putNext: true))
        #expect(list.lines.allSatisfy { $0.origin == .catalog })
        #expect(list.lines[1].duration == 548.047)
        #expect(!list.more)

        // Stopped, Music names no track that plays, and gives the same list.
        let stopped = try #require(UpNext(playQueueContents: MusicsQueue.answer(
            parts: [("hist", -200, 200), ("manu", 1, 1), ("main", 2, 1)], tracks: [(1, "So What", "Miles Davis", "Kind of Blue"), (2, "Take Five", "", "")]
        )))
        #expect(stopped.lines.map(\.title) == ["So What", "Take Five"])
        #expect(stopped.lines.map(\.putNext) == [true, false])
    }

    /// What Music 1.7.3 gave at the development Mac on Dec 25, 2026 for 0.7 seconds after an album
    /// was chosen: no part but what was played and what plays, and one track with no words at a
    /// place after them. Nothing in it was changed but the track's number.
    @Test func aTrackWithNoWordsAtAPlaceOfNoPartIsLeftOut() throws {
        let answer = try #require(Data(base64Encoded: """
            Y2VRUgAAAR1tc3R0AAAABAAAAMhtdGNvAAAABAAAADJtcmNvAAAABAAAAAFjZVF1AAAAAQBtbGNsAAAA1mNlUVMAAABYbWxpdAAA
            ACRjZVFrAAAABGhpc3RjZVFpAAAABP///zhjZVFtAAAABAAAAMhtbGl0AAAAJGNlUWsAAAAEY3VycmNlUWkAAAAEAAAAAGNlUW0A
            AAAEAAAAAW1saXQAAABuY2VRcwAAABAAAAAAAAAAAAAAAAAAAAPoY2VRbgAAAABjZVFyAAAAAGNlUWEAAAAAY2VRZwAAAABjbW1r
            AAAABAAAAAFjYXNjAAAAAQFjYWtzAAAAAQRjYXNhAAAABAAAAAFjZVFJAAAABAAAAANhcHNtAAAAAQBhcHJtAAAAAQA=
            """, options: .ignoreUnknownCharacters))
        #expect(answer.count == 293)
        #expect(UpNext(playQueueContents: answer) == UpNext(lines: []))

        // Where a part has its place it is a track that comes, and is given with no title.
        #expect(try #require(UpNext(playQueueContents: MusicsQueue.answer(
            parts: [("curr", 0, 1), ("main", 1, 1)], tracks: [(1, "", "", ""), (2, "", "", "")]
        ))).lines == [UpNext.Line(title: "", duration: 324.5, origin: .catalog)])
        // And so is one that has an artist and no part.
        #expect(try #require(UpNext(playQueueContents: MusicsQueue.answer(
            parts: [("curr", 0, 1)], tracks: [(1, "", "Somebody", "")]
        ))).lines == [UpNext.Line(title: "", artist: "Somebody", duration: 324.5, origin: .catalog)])
    }

    @Test func aPartWithMoreThanWasGivenSaysThatThereIsMore() throws {
        let tracks = (1...3).map { (place: $0, title: "Track \($0)", artist: "", album: "") }
        #expect(try #require(UpNext(playQueueContents: MusicsQueue.answer(parts: [("curr", 0, 1), ("main", 1, 9)], tracks: tracks))).more)
        #expect(try #require(UpNext(playQueueContents: MusicsQueue.answer(parts: [("curr", 0, 1), ("main", 1, 4)], tracks: tracks))).more)
        #expect(try !#require(UpNext(playQueueContents: MusicsQueue.answer(parts: [("curr", 0, 1), ("main", 1, 3)], tracks: tracks))).more)
    }

    @Test func nothingLinedUpIsAnEmptyListAndAnotherAnswerIsNone() throws {
        #expect(try #require(UpNext(playQueueContents: MusicsQueue.answer(parts: [("curr", 0, 1)], tracks: [(0, "Take Five", "", "")]))) == UpNext(lines: []))
        #expect(try #require(UpNext(playQueueContents: MusicsQueue.answer(parts: [], tracks: []))) == UpNext(lines: []))
        // A track with no title has its place in the order, and is given with none.
        #expect(try #require(UpNext(playQueueContents: MusicsQueue.answer(
            parts: [("main", 1, 2)], tracks: [(1, "", "Somebody", ""), (2, "Take Five", "", "")]
        ))).lines == [
            UpNext.Line(title: "", artist: "Somebody", duration: 324.5, origin: .catalog), UpNext.Line(title: "Take Five", duration: 324.5, origin: .catalog)
        ])
        #expect(UpNext(playQueueContents: Data()) == nil)
        #expect(UpNext(playQueueContents: DMAP.item("mlog", DMAP.item("mstt", Int32(200)))) == nil)
        #expect(UpNext(playQueueContents: Data("Not Found".utf8)) == nil)
    }

    @Test func aHandsetIsGivenFiftyLinesAtMostAndOnlyWhatIsKnownOfEach() throws {
        let long = UpNext(lines: (1...60).map { UpNext.Line(title: "Track \($0)") })
        #expect(long.lines.count == 50)
        #expect(long.more)
        #expect(!UpNext(lines: long.lines).more)

        // Where a track is from is the helper's to know, and is not sent.
        let list = UpNext(lines: [
            UpNext.Line(
                title: "Take Five", artist: "The Dave Brubeck Quartet", album: "Time Out", duration: 324, artwork: "cover-193085545",
                origin: .library(database: 61, item: 13_106), putNext: true
            ),
            UpNext.Line(title: "So What", origin: .catalog, autoplay: true)
        ], more: true)
        let sent = try #require(try JSONSerialization.jsonObject(with: Data(Messages.reply(id: 41, ["upNext": list.json]).utf8)) as? NSDictionary)
        #expect(sent == ["id": 41, "ok": true, "upNext": ["from": "music", "more": true, "tracks": [
            ["title": "Take Five", "artist": "The Dave Brubeck Quartet", "album": "Time Out", "duration": 324, "artwork": "cover-193085545", "putNext": true],
            ["title": "So What", "autoplay": true]
        ]]] as NSDictionary)
    }

    @Test func theRequestHasNoFieldsAndThePairingTakesOne() throws {
        #expect(try Messages.decode(#"{"type":"upNext","id":41}"#).get().request == .upNext)
        #expect(!Request.upNext.isForTheMacOnly)
        #expect(try Messages.decode(#"{"type":"musicPairing","id":42}"#).get().request == .musicPairing(open: nil))
        #expect(try Messages.decode(#"{"type":"musicPairing","id":42,"open":true}"#).get().request == .musicPairing(open: true))
        #expect(try Messages.decode(#"{"type":"musicPairing","id":42,"open":false}"#).get().request == .musicPairing(open: false))
        #expect(throws: Messages.Unreadable.self) { try Messages.decode(#"{"type":"musicPairing","id":42,"open":1}"#).get() }
        #expect(!Request.musicPairing(open: true).isForTheMacOnly)
    }

    /// Music 1.7.3 quits when the OK it shows after the passcode is pressed with Return or Enter, so
    /// whoever shows the passcode says with it to click that OK, and names the page by Music's words.
    @Test func thePasscodeComesWithWhatToDoAndWhatNot() {
        let how = MusicPairingWords.how(name: "RateCue Remote", passcode: "0042")
        #expect(how.hasPrefix("In Music, select RateCue Remote below Devices in the sidebar and type the passcode 0042. Type nothing after the four digits."))
        #expect(how.contains("Music then says \"Your Remote is now able to control Music.\" Click OK there with the mouse."))
        #expect(how.hasSuffix("Do not press Return or Enter: Music 1.7.3 quits when that OK is pressed with a key."))
        #expect(MusicPairingWords.inShort(passcode: "0042") == "Type 0042 in Music, then click OK with the mouse")
        #expect(MusicPairingWords.musicQuit.hasPrefix("Music has quit."))
    }

    @Test func eachReasonForNoListHasItsWords() {
        #expect(RemoteError(UpNextFailure.musicNotOpen) == RemoteError(.musicNotRunning, "Music is not open on the Mac."))
        #expect(RemoteError(UpNextFailure.notInThisHelper).code == .upNextUnavailable)
        #expect(RemoteError(UpNextFailure.noAnswer("Music answered 500")).code == .upNextUnavailable)
        // The one of them that somebody can mend has a code of its own.
        #expect(RemoteError(UpNextFailure.notPaired).code == .musicNotPaired)
        // What went wrong inside is for the helper's log, and not for a handset.
        #expect(!RemoteError(UpNextFailure.noAnswer("Music answered 500")).message.contains("500"))
    }
}
