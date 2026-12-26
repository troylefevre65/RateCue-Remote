// SPDX-License-Identifier: GPL-3.0-only
import Testing
@testable import RemoteRules

/// Add to playlist: which playlists take a track, what the request is, and what the app says of the
/// answer. The answers here are written out. The helper's own examples are read from the files in
/// `FixtureTests`.
@Suite struct AddTests {
    private func fields(_ text: String) throws -> JSONObject { try #require(JSON(parsing: text)?.asObject, "\(text)") }

    private func reply(_ text: String) throws -> Reply {
        guard case let .reply(reply) = Incoming(reading: text) else { throw Fixtures.NotAReply(name: text) }
        return reply
    }

    private func refusal(_ text: String) throws -> RemoteError { try #require(try reply(text).error, "\(text)") }

    @Test func aPlaylistTakesATrackOnlyWhereTheHelperSaysSo() throws {
        let playlists = try #require(try reply("""
            {"id":41,"ok":true,"playlists":[
            {"artist":"","item":{"playlistId":"00000000000000AB","source":"playlist"},"kind":"playlist","takesTracks":true,"title":"Evening","trackCount":12},
            {"artist":"","item":{"playlistId":"00000000000000AC","source":"playlist"},"kind":"playlist","title":"Recently Played","trackCount":25},
            {"artist":"","item":{"playlistId":"00000000000000AD","source":"playlist"},"kind":"playlist","takesTracks":false,"title":"Said Not To","trackCount":3},
            {"artist":"","item":{"playlistId":"00000000000000AE","source":"playlist"},"kind":"playlist","takesTracks":"true","title":"Said in a Word","trackCount":3}
            ]}
            """).playlists)
        // One Music fills by a rule has no such field, and neither has any line of an older helper. A word
        // is not a flag.
        #expect(playlists.map(\.takesTracks) == [true, false, false, false])
        #expect(playlists.map(\.trackCount) == [12, 25, 3, 3])

        // A song's line is no playlist, whatever it has.
        let song = try #require(Entry(try fields(
            #"{"kind":"song","title":"So What","artist":"Miles Davis","takesTracks":true,"item":{"source":"library","libraryId":"D1713CFD2CF13A31"}}"#
        )))
        #expect(!song.takesTracks)
    }

    @Test func theRequestNamesTheTrackByItsPictureAndHandsThePlaylistsReferenceBack() throws {
        let playlist = ItemReference(try fields(#"{"source":"playlist","playlistId":"00000000000000AB"}"#))
        let text = Request.addToPlaylist(ref: "track-4102", playlist: playlist).text(id: 42)
        let wanted = #"{"type":"addToPlaylist","id":42,"ref":"track-4102","playlist":{"source":"playlist","playlistId":"00000000000000AB"}}"#
        #expect(try fields(text) == (try fields(wanted)))
        #expect(text.utf8.count <= Wire.longestRequest)
    }

    @Test func whatTheHelperSaysOfATrackItDidNotAddIsSaidInItsWords() throws {
        let already = try refusal(#"{"error":"notAdded","id":42,"message":"The track is in that playlist already. Nothing was added.","ok":false}"#)
        #expect(already.code == Errors.notAdded)
        #expect(Says.notAdded(already) == "The track is in that playlist already. Nothing was added.")

        let late = try refusal(#"{"error":"wrongTrack","id":42,"message":"Music has gone on to another track. Nothing was added.","ok":false}"#)
        #expect(late.code == Errors.wrongTrack)
        #expect(Says.notAdded(late) == "Music has gone on to another track. Nothing was added.")

        // A helper that was replaced by an older build after it had listed its playlists.
        let older = try refusal(#"{"error":"badRequest","id":42,"message":"The helper does not know the request \"addToPlaylist\".","ok":false}"#)
        #expect(Says.notAdded(older) == "The helper on the Mac does not have Add to playlist. Nothing was changed.")
    }

    @Test func whatWasAddedIsSaidWithThePlaylistsName() throws {
        let item = ItemReference(try fields(#"{"source":"playlist","playlistId":"00000000000000AB"}"#))
        let evening = Entry(kind: .playlist, title: "Evening", trackCount: 12, takesTracks: true, item: item)
        #expect(Says.added(to: evening) == #"Added to "Evening"."#)

        // A track of Apple Music that was not in the library is in it now as well.
        let both = try reply(#"{"id":42,"ok":true,"addedToLibrary":true}"#)
        #expect(both.addedToLibrary)
        #expect(Says.added(to: evening, andLibrary: both.addedToLibrary) == #"Added to "Evening", and to the library."#)
        // A reply without the field means that the library was not added to, and a word is no flag.
        #expect(try !reply(#"{"id":42,"ok":true}"#).addedToLibrary)
        #expect(try !reply(#"{"id":42,"ok":true,"addedToLibrary":"true"}"#).addedToLibrary)

        // When the track was not in the library in time, the helper's words say what was and was not done.
        let words = "Music was asked to put the track in the library, and it was not there after 12 seconds. "
            + "Nothing was added to the playlist. Asking again adds it once Music has it."
        #expect(Says.notAdded(try refusal(#"{"error":"notAdded","id":42,"ok":false,"message":"\#(words)"}"#)) == words)
    }
}
