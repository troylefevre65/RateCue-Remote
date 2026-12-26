// SPDX-License-Identifier: GPL-3.0-only
import Testing
@testable import RemoteRules

@Suite struct EntryTests {
    private func fields(_ text: String) throws -> JSONObject { try #require(JSON(parsing: text)?.asObject, "\(text)") }

    private func entry(_ text: String) throws -> Entry { try #require(Entry(try fields(text)), "\(text)") }

    private func reply(_ text: String) throws -> Reply {
        guard case let .reply(reply) = Incoming(reading: text) else { throw Fixtures.NotAReply(name: text) }
        return reply
    }

    private func but(_ entry: Entry, _ change: (inout Entry) -> Void) -> Entry {
        var entry = entry
        change(&entry)
        return entry
    }

    @Test func whatCannotBeReadIsLeftOutOfAListAndTheRestIsKept() throws {
        let results = try #require(try reply("""
            {"id": 4, "ok": true, "results": [
              {"kind": "song", "title": "One", "artist": "A", "item": {"source": "library", "libraryId": "1"}},
              {"kind": "station", "title": "A kind of a later version", "artist": "", "item": {"source": "station"}},
              {"kind": "song", "title": "No reference", "artist": "A"},
              "not a result",
              {"kind": "album", "title": "Two", "artist": "B", "trackCount": 9, "soon": true, "item": {"source": "catalog", "albumId": 2}}
            ]}
            """).results)
        #expect(results.map(\.title) == ["One", "Two"])
        #expect(results.last?.kind == .album)
    }

    @Test func onlyASongThatCanBePlayedCanBeAskedToPlayNext() throws {
        #expect(try entry(#"{"kind": "song", "title": "T", "artist": "A", "item": {"source": "catalog", "albumId": 2, "trackId": 3}}"#).canPlayNext)
        #expect(try entry(
            #"{"kind": "song", "title": "T", "artist": "A", "item": {"source": "playlistTrack", "playlistId": "1", "libraryId": "2", "index": 1}}"#
        ).canPlayNext)
        #expect(try !entry(#"{"kind": "song", "title": "T", "artist": "A", "streamable": false, "item": {"source": "catalog"}}"#).canPlayNext)
        // One track is put after the one that plays, and not an album, a playlist or a part of the library.
        #expect(try !entry(#"{"kind": "album", "title": "A", "artist": "B", "item": {"source": "catalog", "albumId": 2}}"#).canPlayNext)
        #expect(try !entry(
            #"{"kind": "playlist", "title": "P", "artist": "", "trackCount": 3, "item": {"source": "playlist", "playlistId": "1"}}"#
        ).canPlayNext)
        #expect(try !entry(#"{"kind": "artist", "title": "A", "artist": "", "item": {"source": "librarySet"}}"#).canPlayNext)
    }

    @Test func aSearchThatFoundNothingIsAnEmptyListAndNotTheLackOfOne() throws {
        #expect(try reply(#"{"id": 4, "ok": true, "results": []}"#).results == [])
        #expect(try reply(#"{"id": 4, "ok": true}"#).results == nil)
        #expect(try reply(#"{"id": 4, "ok": true, "results": "many"}"#).results == nil)
    }

    @Test func aTrackMusicGoesPastIsMarkedAndOneWithNoFileIsNotToBeTapped() throws {
        func line(_ more: String) throws -> Entry {
            try entry(#"{"kind": "song", "title": "T", "artist": "A", "album": "B"\#(more), "item": {"source": "library", "libraryId": "2"}}"#)
        }

        let usual = try line("")
        #expect(usual.passedOver == nil)
        #expect(usual.playable && usual.canPlayNext)
        #expect(Says.unplayable(usual) == nil)
        #expect(Says.goesPast(usual) == nil)

        // Not ticked: Music goes past it in a list, and a tap sends it like any other.
        let unticked = try line(#", "passedOver": "unticked""#)
        #expect(unticked.passedOver == .unticked)
        #expect(unticked.playable && unticked.canPlayNext)
        #expect(Says.unplayable(unticked) == nil)
        #expect(Says.goesPast(unticked) == "Not ticked: a list goes past it.")

        // No file: the helper sends Music nothing for it, to play or to play next, so the line is not to
        // be tapped.
        let noFile = try line(#", "passedOver": "noFile""#)
        #expect(noFile.passedOver == .noFile)
        #expect(!noFile.playable)
        #expect(!noFile.canPlayNext)
        #expect(Says.unplayable(noFile) == "Music has no file for it.")
        #expect(Says.goesPast(noFile) == nil)

        // A word this build does not know is passed over, and so is what is no word. The track is then like
        // any other.
        for later in [#""somethingLater""#, #""""#, "3", "true", "null"] {
            let read = try line(#", "passedOver": \#(later)"#)
            #expect(read.passedOver == nil, "\(later)")
            #expect(read.playable && read.canPlayNext, "\(later)")
            #expect(read == usual, "\(later)")
        }
    }

    @Test func whatIsNotStreamedIsMarkedAndTheRestIsTakenToBe() throws {
        #expect(try !entry(#"{"kind": "song", "title": "T", "artist": "A", "streamable": false, "item": {"source": "catalog"}}"#).streamable)
        #expect(try entry(#"{"kind": "song", "title": "T", "artist": "A", "item": {"source": "catalog"}}"#).streamable)
    }

    @Test func aPlaylistTheHelperCountedNoTracksInIsListedAndIsNotToBePlayed() throws {
        func playlist(_ count: String) throws -> Entry {
            try entry(#"{"kind": "playlist", "title": "P", "artist": ""\#(count), "item": {"source": "playlist", "playlistId": "1"}}"#)
        }

        let empty = try playlist(#", "trackCount": 0"#)
        #expect(empty.trackCount == 0)
        #expect(!empty.playable)
        #expect(Says.unplayable(empty) == Says.emptyPlaylist)
        #expect(Says.beside(empty) == "0 tracks")

        #expect(try playlist(#", "trackCount": 3"#).playable)
        let uncounted = try playlist("")
        #expect(uncounted.playable, "A playlist with no count given is not known to be empty.")
        #expect(Says.unplayable(uncounted) == nil)

        // The count is a playlist's reason only. An album is opened by a tap, and a song has no count.
        #expect(try entry(#"{"kind": "album", "title": "A", "artist": "B", "trackCount": 0, "item": {"source": "catalog", "albumId": 2}}"#).playable)
        let unstreamed = try entry(#"{"kind": "song", "title": "T", "artist": "A", "streamable": false, "item": {"source": "catalog"}}"#)
        #expect(!unstreamed.playable)
        #expect(Says.unplayable(unstreamed) == Says.notStreamed)
    }

    @Test func numbersThatMakeNoSenseAreReadAsAbsent() throws {
        let entry = try entry("""
            {"kind": "song", "title": "T", "artist": "A", "album": "", "trackNumber": 0, "discNumber": -1,
             "duration": 0, "trackCount": "seven", "item": {"source": "catalog"}}
            """)
        #expect(entry.album == nil)
        #expect(entry.trackNumber == nil)
        #expect(entry.discNumber == nil)
        #expect(entry.duration == nil)
        #expect(entry.trackCount == nil)
    }

    @Test func theReferenceIsHandedBackAsItCame() throws {
        let item = #"{"source":"catalog","albumId":193085545,"trackId":193085790,"ofALaterVersion":[1,2]}"#
        let entry = try entry(#"{"kind": "song", "title": "T", "artist": "A", "item": \#(item)}"#)
        let sent = try fields(Request.play(entry.item).text(id: 9))
        #expect(sent.part("item") == (try fields(item)))
        #expect(sent.text("type") == "play")
    }

    @Test func anAlbumIsReadWithItsTracksInOrder() throws {
        let album = try #require(try reply("""
            {"id": 7, "ok": true, "album": {"title": "Two Discs", "artist": "A", "item": {"source": "catalog", "albumId": 5}, "tracks": [
              {"kind": "song", "title": "First", "artist": "A", "trackNumber": 1, "discNumber": 1, "item": {"source": "catalog", "albumId": 5, "trackId": 51}},
              {"kind": "song", "title": "Second", "artist": "A", "trackNumber": 1, "discNumber": 2, "item": {"source": "catalog", "albumId": 5, "trackId": 52}}
            ]}}
            """).album)
        #expect(album.tracks.map(\.title) == ["First", "Second"])
        #expect(album.discs)
        // An album with no reference cannot be played from the top, and is not one.
        #expect(try reply(#"{"id": 7, "ok": true, "album": {"title": "T", "artist": "A", "tracks": []}}"#).album == nil)
        let one = try #require(try reply(#"{"id": 7, "ok": true, "album": {"title": "T", "artist": "A", "item": {"source": "catalog"}}}"#).album)
        #expect(one.tracks.isEmpty)
        #expect(!one.discs)
    }

    @Test func whatIsWrittenUnderAndBesideAResult() {
        let item = ItemReference([:])
        let song = Entry(kind: .song, title: "Take Five", artist: "The Dave Brubeck Quartet", album: "Time Out", duration: 328.832, item: item)
        #expect(Says.under(song) == "The Dave Brubeck Quartet \u{2014} Time Out")
        #expect(Says.beside(song) == "5:28")
        #expect(Says.under(but(song) { $0.artist = "" }) == "Time Out")
        #expect(Says.under(but(song) { $0.album = nil }) == "The Dave Brubeck Quartet")
        #expect(Says.beside(but(song) { $0.duration = nil }) == "")

        let album = Entry(kind: .album, title: "Time Out", artist: "The Dave Brubeck Quartet", trackCount: 7, item: item)
        #expect(Says.under(album) == "The Dave Brubeck Quartet")
        #expect(Says.beside(album) == "7 tracks")
        #expect(Says.beside(but(album) { $0.trackCount = 1 }) == "1 track")
        #expect(Says.beside(but(album) { $0.trackCount = nil }) == "")

        let playlist = Entry(kind: .playlist, title: "Evening", trackCount: 12, item: item)
        #expect(Says.under(playlist) == "")
        #expect(Says.beside(playlist) == "12 tracks")
    }

    // MARK: Not in the Kotlin

    @Test func aPageCountsWhatCameBeforeItAndHasSixtyFourLettersAtTheMost() throws {
        let letters = (0..<70).map { #"{"letter":"A","offset":\#($0)}"# }.joined(separator: ",")
        let page = try #require(try reply("""
            {"id": 7, "ok": true, "library": {"list": "albums", "offset": 200, "letters": [\(letters)], "items": [
              {"kind": "album", "title": "One", "year": 0, "albumCount": 0, "item": {}},
              {"kind": "album", "title": "Two", "year": 1, "albumCount": -1, "item": {}}
            ]}}
            """).library).page
        #expect(page.total == 202, "A helper that does not say how many there are has sent all it has.")
        #expect(page.letters.map(\.offset) == Array(0..<64))
        #expect(page.lines.map(\.year) == [nil, 1])
        #expect(page.lines.map(\.albumCount) == [0, nil])
    }
}
