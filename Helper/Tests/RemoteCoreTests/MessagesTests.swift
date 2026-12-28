// SPDX-License-Identifier: GPL-3.0-only
import Foundation
import Testing
@testable import RemoteCore

@Suite struct MessagesTests {
    func request(_ text: String) throws -> (id: Int, request: Request) {
        try Messages.decode(text).get()
    }

    func refusal(_ text: String) -> Messages.Unreadable? {
        if case let .failure(unreadable) = Messages.decode(text) { return unreadable }
        return nil
    }

    @Test func eachRequestIsRead() throws {
        #expect(try request(#"{"type":"hello","id":1,"token":"abc","protocol":0,"app":"0.1.0 (1)"}"#).request == .hello(token: "abc", version: 0, app: "0.1.0 (1)"))
        #expect(try request(#"{"type":"state","id":2}"#).request == .state)
        #expect(try request(#"{"type":"transport","id":3,"action":"playpause"}"#).request == .transport(.playpause))
        #expect(try request(#"{"type":"transport","id":3,"action":"seek","position":61.5}"#).request == .transport(.seek(61.5)))
        #expect(try request(#"{"type":"search","id":4,"text":"take five","scope":"catalog","kind":"songs","limit":25}"#).request == .search(text: "take five", scope: .catalog, kind: .songs, limit: 25))
        #expect(try request(#"{"type":"album","id":5,"album":{"source":"catalog","albumId":193085545}}"#).request == .album(.catalog(albumID: 193085545, trackID: nil)))
        #expect(try request(#"{"type":"playlists","id":6}"#).request == .playlists)
        #expect(try request(#"{"type":"play","id":7,"item":{"source":"catalog","albumId":193085545,"trackId":193085790}}"#).request == .play(.catalog(albumID: 193085545, trackID: 193085790), shuffled: false))
        #expect(try request(#"{"type":"play","id":7,"item":{"source":"library","libraryId":"D1713CFD2CF13A31"}}"#).request == .play(.library(persistentID: "D1713CFD2CF13A31"), shuffled: false))
        #expect(try request(#"{"type":"play","id":7,"item":{"source":"playlist","playlistId":"00000000000000AB"}}"#).request == .play(.playlist(persistentID: "00000000000000AB"), shuffled: false))
        #expect(try request(#"{"type":"artwork","id":8,"ref":"track-13976","size":300}"#).request == .artwork(ref: "track-13976", size: 300))
        #expect(try request(#"{"type":"musicVolume","id":9,"percent":100}"#).request == .musicVolume(100))
        #expect(try request(#"{"type":"state","id":42,"aFieldOfALaterVersion":true}"#).id == 42)
    }

    @Test func aPictureIsGivenAt1200PixelsAtMostAndALargerSizeIsNoError() throws {
        func size(_ field: String) throws -> Int? {
            guard case let .artwork(_, size) = try request(#"{"type":"artwork","id":8,"ref":"track-13976"\#(field)}"#).request else { return nil }
            return size
        }
        #expect(try size(#","size":1200"#) == 1_200)
        // A handset can ask any helper for what it draws, and takes what comes. It was 600 at most
        // until Dec 25, 2026.
        #expect(try size(#","size":2560"#) == 1_200)
        #expect(try size(#","size":1"#) == 32)
        #expect(try size("") == 600)
    }

    @Test func artistsAreSearchedForAndAnArtistsAlbumsAskedFor() throws {
        #expect(try request(#"{"type":"search","id":4,"text":"brubeck","kind":"artists"}"#).request == .search(text: "brubeck", scope: .catalog, kind: .artists, limit: 25))
        #expect(try request(#"{"type":"search","id":4,"text":"miles","scope":"library","kind":"artists"}"#).request == .search(text: "miles", scope: .library, kind: .artists, limit: 25))
        // Until Dec 24, 2026 the library was searched for songs alone, and this was refused.
        #expect(try request(#"{"type":"search","id":4,"text":"blue","scope":"library","kind":"albums"}"#).request == .search(text: "blue", scope: .library, kind: .albums, limit: 25))
        #expect(try request(#"{"type":"artist","id":5,"artist":{"source":"catalogArtist","artistId":20425617}}"#).request == .artist(.catalogArtist(artistID: 20425617)))
        #expect(refusal(#"{"type":"artist","id":5}"#)?.error.code == .badRequest)
        #expect(refusal(#"{"type":"artist","id":5,"artist":{"source":"catalogArtist","artistId":0}}"#)?.error.code == .badRequest)
        #expect(refusal(#"{"type":"artist","id":5,"artist":{"source":"catalog","albumId":193085545}}"#)?.error.code == .badRequest)
        #expect(refusal(#"{"type":"search","id":4,"text":"blue","kind":"playlists"}"#)?.error.code == .badRequest)
        // An artist is listed and not played, to play or to play next.
        #expect(refusal(#"{"type":"play","id":7,"item":{"source":"catalogArtist","artistId":20425617}}"#)?.error.code == .badRequest)
        #expect(refusal(#"{"type":"playNext","id":7,"item":{"source":"catalogArtist","artistId":20425617}}"#)?.error.code == .badRequest)
        #expect(ItemReference(json: ItemReference.catalogArtist(artistID: 20425617).json) == .catalogArtist(artistID: 20425617))
    }

    @Test func theLibrarysListsAreAskedForByNameAndNarrowedByAReference() throws {
        #expect(try request(#"{"type":"library","id":1,"list":"artists"}"#).request
            == .library(list: .artists, within: LibraryScope(), offset: 0, limit: 100, fresh: false))
        #expect(try request(#"{"type":"library","id":1,"list":"albums","within":{"source":"librarySet","artist":"Miles Davis"},"offset":100,"limit":50,"fresh":true}"#).request
            == .library(list: .albums, within: LibraryScope(artist: "Miles Davis"), offset: 100, limit: 50, fresh: true))
        // 200 lines at most, and never from before the first.
        #expect(try request(#"{"type":"library","id":1,"list":"songs","offset":-5,"limit":5000}"#).request
            == .library(list: .songs, within: LibraryScope(), offset: 0, limit: 200, fresh: false))
        #expect(try request(#"{"type":"library","id":1,"list":"genres","within":null}"#).request
            == .library(list: .genres, within: LibraryScope(), offset: 0, limit: 100, fresh: false))
        for list in LibraryList.allCases {
            #expect(try request(#"{"type":"library","id":1,"list":"\#(list.rawValue)"}"#).request
                == .library(list: list, within: LibraryScope(), offset: 0, limit: 100, fresh: false))
        }
        #expect(refusal(#"{"type":"library","id":1}"#)?.error.code == .badRequest)
        #expect(refusal(#"{"type":"library","id":1,"list":"stations"}"#)?.error.code == .badRequest)
        // What narrows a list is a part of the library, and nothing else.
        #expect(refusal(#"{"type":"library","id":1,"list":"songs","within":{"source":"library","libraryId":"D1713CFD2CF13A31"}}"#)?.error.code == .badRequest)
        #expect(refusal(#"{"type":"library","id":1,"list":"songs","within":{"source":"librarySet"}}"#)?.error.code == .badRequest)
        #expect(refusal(#"{"type":"library","id":1,"list":"songs","within":"Miles Davis"}"#)?.error.code == .badRequest)

        #expect(try request(#"{"type":"playlist","id":2,"playlist":{"source":"playlist","playlistId":"00000000000000AB"}}"#).request
            == .playlist(.playlist(persistentID: "00000000000000AB"), offset: 0, limit: 100, fresh: false))
        #expect(refusal(#"{"type":"playlist","id":2,"playlist":{"source":"catalog","albumId":193085545}}"#)?.error.code == .badRequest)
        #expect(refusal(#"{"type":"playlist","id":2}"#)?.error.code == .badRequest)
    }

    @Test func aPartOfTheLibraryIsListedAndNotPlayed() throws {
        #expect(refusal(#"{"type":"play","id":7,"item":{"source":"librarySet","artist":"Miles Davis","album":"Kind of Blue"}}"#)?.error.code == .badRequest)
        // A playlist is played from one of its tracks, by the track and its place.
        #expect(try request(#"{"type":"play","id":7,"item":{"source":"playlistTrack","playlistId":"00000000000000AB","libraryId":"D1713CFD2CF13A31","index":3}}"#).request
            == .play(.playlistTrack(playlistID: "00000000000000AB", trackID: "D1713CFD2CF13A31", index: 3), shuffled: false))
        #expect(ItemReference(json: ["source": "playlistTrack", "playlistId": "00000000000000AB", "libraryId": "D1713CFD2CF13A31"]) == nil)
        #expect(ItemReference(json: ["source": "playlistTrack", "playlistId": "00000000000000AB", "libraryId": "D1713CFD2CF13A31", "index": 0]) == nil)
        #expect(ItemReference(json: ["source": "playlistTrack", "playlistId": "00000000000000AB", "libraryId": "d1713cfd2cf13a31", "index": 1]) == nil)
        #expect(ItemReference(json: ["source": "playlistTrack", "playlistId": "AB", "libraryId": "D1713CFD2CF13A31", "index": 1]) == nil)
        // A name is text of 300 characters at most. An empty one is a name: what Music has none for.
        #expect(ItemReference(json: ["source": "librarySet", "artist": ""]) == .librarySet(LibraryScope(artist: "")))
        #expect(ItemReference(json: ["source": "librarySet", "artist": 7]) == nil)
        #expect(ItemReference(json: ["source": "librarySet", "album": String(repeating: "a", count: 301)]) == nil)
        #expect(ItemReference(json: ["source": "librarySet", "album": String(repeating: "a", count: 300)]) != nil)
        #expect(ItemReference(json: ["source": "librarySet", "station": "ra.1"]) == nil)
    }

    @Test func playNextIsARequestOfItsOwnAndTakesOneTrack() throws {
        #expect(try request(#"{"type":"playNext","id":31,"item":{"source":"catalog","albumId":193085545,"trackId":193085790}}"#).request
            == .playNext(.catalog(albumID: 193085545, trackID: 193085790)))
        #expect(try request(#"{"type":"playNext","id":31,"item":{"source":"library","libraryId":"D1713CFD2CF13A31"}}"#).request
            == .playNext(.library(persistentID: "D1713CFD2CF13A31")))
        // A track of a playlist is taken as the track alone, and its place in the playlist is not used.
        let track = #"{"source":"playlistTrack","playlistId":"00000000000000AB","libraryId":"D1713CFD2CF13A31","index":3}"#
        #expect(try request(#"{"type":"playNext","id":31,"item":\#(track)}"#).request
            == .playNext(.playlistTrack(playlistID: "00000000000000AB", trackID: "D1713CFD2CF13A31", index: 3)))
        // An album, a playlist and a part of the library are more than one track, and are refused.
        let words = "playNext needs one track: a song from a result, or a track of an album or of a playlist."
        for item in [
            #"{"source":"catalog","albumId":193085545}"#, #"{"source":"playlist","playlistId":"00000000000000AB"}"#,
            #"{"source":"librarySet","artist":"Miles Davis"}"#, #""Take Five""#
        ] {
            let refused = refusal(#"{"type":"playNext","id":31,"item":\#(item)}"#)
            #expect(refused?.id == 31)
            #expect(refused?.error == RemoteError(.badRequest, words))
        }
        #expect(refusal(#"{"type":"playNext","id":31}"#)?.error.code == .badRequest)
        // It is not a word of `play`: a helper built before it would pass a word over and play the track at once.
        #expect(try request(#"{"type":"play","id":7,"item":{"source":"library","libraryId":"D1713CFD2CF13A31"},"next":true}"#).request
            == .play(.library(persistentID: "D1713CFD2CF13A31"), shuffled: false))
    }

    @Test func theStarNamesTheTrackTheStateNamed() throws {
        #expect(try request(#"{"type":"favorite","id":9,"ref":"track-13976","on":true}"#).request == .favorite(databaseID: 13976, on: true))
        #expect(try request(#"{"type":"favorite","id":9,"ref":"track-13976","on":false}"#).request == .favorite(databaseID: 13976, on: false))
        // Without the track's name a tap could mark whatever plays when it arrives, so it is refused.
        #expect(refusal(#"{"type":"favorite","id":9,"on":true}"#)?.error.code == .badRequest)
        #expect(refusal(#"{"type":"favorite","id":9,"ref":"track-13976"}"#)?.error.code == .badRequest)
        #expect(refusal(#"{"type":"favorite","id":9,"ref":"cover-193085545","on":true}"#)?.error.code == .badRequest)
        #expect(refusal(#"{"type":"favorite","id":9,"ref":"track-0","on":true}"#)?.error.code == .badRequest)
    }

    @Test func aRequestForTheLyricsNamesTheTrackAndWhoMayBeAsked() throws {
        #expect(try request(#"{"type":"lyrics","id":40,"ref":"track-4102","ask":["lrclib"]}"#).request == .lyrics(databaseID: 4102, ask: ["lrclib"]))
        // With nobody named, nobody outside the Mac is asked. That is how a remote asks whose listener has not said yes.
        #expect(try request(#"{"type":"lyrics","id":40,"ref":"track-4102"}"#).request == .lyrics(databaseID: 4102, ask: []))
        #expect(try request(#"{"type":"lyrics","id":40,"ref":"track-4102","ask":[]}"#).request == .lyrics(databaseID: 4102, ask: []))
        // One that this helper does not know is no fault of the remote's: it may be a later version's.
        #expect(try request(#"{"type":"lyrics","id":40,"ref":"track-4102","ask":["another"]}"#).request == .lyrics(databaseID: 4102, ask: ["another"]))
        // Anything else in its place is not taken for a yes.
        for ask in ["true", "\"lrclib\"", "[1]", "null", "{\"lrclib\":true}"] {
            #expect(refusal(#"{"type":"lyrics","id":40,"ref":"track-4102","ask":\#(ask)}"#)?.error.code == .badRequest, "ask: \(ask)")
        }
        for ref in ["", #","ref":"track-0""#, #","ref":"cover-193085545""#, #","ref":4102"#] {
            #expect(refusal(#"{"type":"lyrics","id":40\#(ref),"ask":["lrclib"]}"#)?.error.code == .badRequest, "ref: \(ref)")
        }
        // Only the helper's own Mac is let in by the socket for some requests. This is not one of them.
        #expect(!Request.lyrics(databaseID: 4102, ask: ["lrclib"]).isForTheMacOnly)
    }

    @Test func theCheckForUpdatesIsAskedForByAnyoneAndItsSwitchIsTheMacs() throws {
        #expect(try request(#"{"type":"updates","id":9}"#).request == .updates(fresh: false))
        #expect(try request(#"{"type":"updates","id":9,"fresh":true}"#).request == .updates(fresh: true))
        #expect(refusal(#"{"type":"updates","id":9,"fresh":"now"}"#)?.error.code == .badRequest)
        #expect(try request(#"{"type":"updatesSwitch","id":9}"#).request == .updatesSwitch(on: nil))
        #expect(try request(#"{"type":"updatesSwitch","id":9,"on":false}"#).request == .updatesSwitch(on: false))
        #expect(refusal(#"{"type":"updatesSwitch","id":9,"on":0}"#)?.error.code == .badRequest)
        #expect(Request.updatesSwitch(on: true).isForTheMacOnly)
        #expect(!Request.updates(fresh: true).isForTheMacOnly)
    }

    @Test func aTrackIsAddedToAPlaylistByTheTracksNameAndThePlaylistsReference() throws {
        let playlist = #"{"source":"playlist","playlistId":"00000000000000AB"}"#
        #expect(try request(#"{"type":"addToPlaylist","id":9,"ref":"track-13976","playlist":\#(playlist)}"#).request
            == .addToPlaylist(databaseID: 13976, playlistID: "00000000000000AB"))
        // Without the track's name whatever plays when the tap arrives would be added, so it is refused.
        #expect(refusal(#"{"type":"addToPlaylist","id":9,"playlist":\#(playlist)}"#)?.error.code == .badRequest)
        #expect(refusal(#"{"type":"addToPlaylist","id":9,"ref":"cover-193085545","playlist":\#(playlist)}"#)?.error.code == .badRequest)
        #expect(refusal(#"{"type":"addToPlaylist","id":9,"ref":"track-13976"}"#)?.error.code == .badRequest)
        // Nothing but a playlist's reference names where it goes.
        #expect(refusal(#"{"type":"addToPlaylist","id":9,"ref":"track-13976","playlist":{"source":"library","libraryId":"D1713CFD2CF13A31"}}"#)?.error.code == .badRequest)
        #expect(refusal(#"{"type":"addToPlaylist","id":9,"ref":"track-13976","playlist":{"source":"playlist","playlistId":"Evening"}}"#)?.error.code == .badRequest)
        #expect(refusal(#"{"type":"addToPlaylist","id":9,"ref":"track-13976","playlist":"00000000000000AB"}"#)?.error.code == .badRequest)
    }

    @Test func shuffleIsARequestOfItsOwnAndSoIsAPlaylistPlayedShuffled() throws {
        #expect(try request(#"{"type":"shuffle","id":7,"on":true}"#).request == .shuffle(true))
        #expect(try request(#"{"type":"shuffle","id":7,"on":false}"#).request == .shuffle(false))
        #expect(refusal(#"{"type":"shuffle","id":7}"#)?.error.code == .badRequest)
        #expect(refusal(#"{"type":"shuffle","id":7,"on":1}"#)?.error.code == .badRequest)
        #expect(refusal(#"{"type":"shuffle","id":7,"on":"true"}"#)?.id == 7)

        let evening = ItemReference.playlist(persistentID: "00000000000000AB")
        let item = #""item":{"source":"playlist","playlistId":"00000000000000AB"}"#
        #expect(try request(#"{"type":"playShuffled","id":41,\#(item)}"#).request == .play(evening, shuffled: true))
        // Every `play` is in its order, whatever else it carries.
        #expect(try request(#"{"type":"play","id":7,\#(item)}"#).request == .play(evening, shuffled: false))
        #expect(try request(#"{"type":"play","id":7,\#(item),"shuffle":true}"#).request == .play(evening, shuffled: false))
        // A playlist is what is shuffled: a track, an album and a part of the library are refused.
        let words = RemoteError(.badRequest, "playShuffled needs the reference of a playlist.")
        for other in [
            #"{"source":"playlistTrack","playlistId":"00000000000000AB","libraryId":"D1713CFD2CF13A31","index":3}"#,
            #"{"source":"library","libraryId":"D1713CFD2CF13A31"}"#, #"{"source":"catalog","albumId":193085545}"#,
            #"{"source":"librarySet","album":"Kind of Blue"}"#
        ] {
            let refused = refusal(#"{"type":"playShuffled","id":41,"item":\#(other)}"#)
            #expect(refused?.id == 41)
            #expect(refused?.error == words)
        }
        #expect(refusal(#"{"type":"playShuffled","id":41}"#)?.error == words)
    }

    @Test func searchHasDefaultsAndLimits() throws {
        #expect(try request(#"{"type":"search","id":1,"text":"blue"}"#).request == .search(text: "blue", scope: .catalog, kind: .songs, limit: 25))
        #expect(try request(#"{"type":"search","id":1,"text":"blue","limit":500}"#).request == .search(text: "blue", scope: .catalog, kind: .songs, limit: 50))
        #expect(refusal(#"{"type":"search","id":1,"text":"   "}"#)?.error.code == .badRequest)
        // The library was searched for songs alone until Dec 24, 2026. A kind nobody has is still refused.
        #expect(refusal(#"{"type":"search","id":1,"text":"blue","scope":"library","kind":"genres"}"#)?.error.code == .badRequest)
        #expect(refusal(#"{"type":"search","id":1,"text":"\#(String(repeating: "a", count: 201))"}"#)?.error.code == .badRequest)
    }

    @Test func whatIsNotARequestIsRefusedWithItsIdWhenItHasOne() {
        #expect(refusal("not json")?.id == nil)
        #expect(refusal("[1,2]")?.error.code == .badRequest)
        #expect(refusal(#"{"type":"state"}"#)?.id == nil)
        #expect(refusal(#"{"type":"state","id":"7"}"#)?.id == nil)
        #expect(refusal(#"{"type":"state","id":true}"#)?.id == nil)
        #expect(refusal(#"{"type":"dance","id":7}"#)?.id == 7)
        #expect(refusal(#"{"id":7}"#)?.error.code == .badRequest)
        #expect(refusal(#"{"type":"transport","id":7,"action":"eject"}"#)?.id == 7)
        #expect(refusal(#"{"type":"transport","id":7,"action":"seek","position":-1}"#)?.error.code == .badRequest)
        #expect(refusal(#"{"type":"musicVolume","id":7,"percent":101}"#)?.error.code == .badRequest)
        #expect(refusal(#"{"type":"hello","id":1,"token":"abc"}"#)?.error.code == .badRequest)
        #expect(refusal(String(repeating: " ", count: Wire.longestRequest + 1))?.error.code == .badRequest)
    }

    @Test func aReferenceThatTheHelperDidNotMakeIsRefused() {
        // What is handed back to Music is checked again: numbers above 0, and 16 hexadecimal digits.
        #expect(ItemReference(json: ["source": "catalog", "albumId": 0]) == nil)
        #expect(ItemReference(json: ["source": "catalog", "albumId": 12, "trackId": -3]) == nil)
        #expect(ItemReference(json: ["source": "catalog", "albumId": "12"]) == nil)
        #expect(ItemReference(json: ["source": "catalog", "albumId": 1.5]) == nil)
        #expect(ItemReference(json: ["source": "library", "libraryId": "D1713CFD2CF13A3"]) == nil)
        #expect(ItemReference(json: ["source": "library", "libraryId": "D1713CFD2CF13A31\" of x"]) == nil)
        #expect(ItemReference(json: ["source": "library", "libraryId": "d1713cfd2cf13a31"]) == nil)
        #expect(ItemReference(json: ["source": "station", "id": "ra.1"]) == nil)
        #expect(ItemReference(json: ["source": "station", "stationId": "ra.1\" to beep"]) == nil)
        #expect(ItemReference(json: "catalog") == nil)
        #expect(refusal(#"{"type":"album","id":5,"album":{"source":"library","libraryId":"D1713CFD2CF13A31"}}"#)?.error.code == .badRequest)
        #expect(refusal(#"{"type":"play","id":5,"item":{"source":"catalog"}}"#)?.error.code == .badRequest)
    }

    @Test func aReferenceComesBackAsItWent() {
        for reference in [ItemReference.catalog(albumID: 5, trackID: nil), .catalog(albumID: 5, trackID: 9),
                          .library(persistentID: "D1713CFD2CF13A31"), .playlist(persistentID: "00000000000000AB"),
                          .playlistTrack(playlistID: "00000000000000AB", trackID: "D1713CFD2CF13A31", index: 12),
                          .librarySet(LibraryScope(artist: "Miles Davis", album: "Kind of Blue")),
                          .librarySet(LibraryScope(genre: "Jazz", composer: "Miles Davis & Bill Evans")),
                          .station(id: "ra.978194965")] {
            #expect(ItemReference(json: reference.json) == reference)
        }
    }

    @Test func repliesAndFailuresCarryTheId() throws {
        func fields(_ text: String) throws -> [String: Any] {
            try #require(JSONSerialization.jsonObject(with: Data(text.utf8)) as? [String: Any])
        }
        let reply = try fields(Messages.reply(id: 7, ["results": []]))
        #expect(reply["id"] as? Int == 7)
        #expect(reply["ok"] as? Bool == true)

        let failure = try fields(Messages.failure(id: 8, RemoteError(.searchLimited, "Too many searches.", retryAfter: 12)))
        #expect(failure["id"] as? Int == 8)
        #expect(failure["ok"] as? Bool == false)
        #expect(failure["error"] as? String == "searchLimited")
        #expect(failure["retryAfter"] as? Int == 12)

        let unsupported = try fields(Messages.failure(id: 1, RemoteError(.unsupportedProtocol, "The helper speaks protocol 0.")))
        #expect(unsupported["protocols"] as? [Int] == [0])
        #expect(try fields(Messages.failure(id: nil, RemoteError(.badRequest, "x")))["id"] == nil)
    }

    @Test func aPlayEventSaysTheStageAndWhatWentWrong() throws {
        func fields(_ text: String) throws -> [String: Any] {
            try #require(JSONSerialization.jsonObject(with: Data(text.utf8)) as? [String: Any])
        }
        let skipping = try fields(Messages.playEvent(request: 7, stage: .skipping(track: 2, of: 3)))
        #expect(skipping["type"] as? String == "play")
        #expect(skipping["request"] as? Int == 7)
        #expect(skipping["stage"] as? String == "skipping")
        #expect(skipping["track"] as? Int == 2)
        #expect(skipping["of"] as? Int == 3)

        let left = TrackInfo(title: "Take Five", artist: "", album: "Time Out", databaseID: 1)
        let failed = try fields(Messages.playEvent(
            request: 7, stage: .failed(.wrongTrack), reason: RemoteError(.wrongTrack, "Not the one chosen."), leftOn: left
        ))
        #expect(failed["stage"] as? String == "failed")
        #expect(failed["reason"] as? String == "wrongTrack")
        #expect((failed["playingInstead"] as? [String: String])?["title"] == "Take Five")
    }

    @Test func aResultCarriesWhatIsShownAndTheReferenceThatPlaysIt() {
        let track = CatalogTrack(trackID: 193085790, albumID: 193085545, title: "Take Five", artist: "The Dave Brubeck Quartet", album: "Time Out", trackNumber: 3, duration: 328.8)
        let song = ResultItem(track: track).json
        #expect(song["kind"] as? String == "song")
        #expect(song["title"] as? String == "Take Five")
        #expect(song["trackNumber"] as? Int == 3)
        #expect(ItemReference(json: song["item"]) == .catalog(albumID: 193085545, trackID: 193085790))
        #expect(song["streamable"] == nil)

        let unstreamable = CatalogTrack(trackID: 1, albumID: 2, title: "A", artist: "", album: "B", trackNumber: 1, streamable: false)
        #expect(ResultItem(track: unstreamable).json["streamable"] as? Bool == false)

        let album = ResultItem(album: CatalogAlbumSummary(albumID: 193085545, title: "Time Out", artist: "The Dave Brubeck Quartet", trackCount: 7)).json
        #expect(album["kind"] as? String == "album")
        #expect(ItemReference(json: album["item"]) == .catalog(albumID: 193085545, trackID: nil))

        let playlist = ResultItem(playlist: LibraryEntry(persistentID: "00000000000000AB", title: "Evening", trackCount: 12)).json
        #expect(playlist["kind"] as? String == "playlist")
        #expect(playlist["trackCount"] as? Int == 12)

        // A song and an album of the catalog name their cover, by one name for the album, when the
        // search service gave its address. A line with none, and a playlist, name no picture.
        let address = "https://is1-ssl.mzstatic.com/image/thumb/Music/aa/bb/cc/cover.jpg/100x100bb.jpg"
        let pictured = CatalogTrack(trackID: 193085790, albumID: 193085545, title: "Take Five", artist: "", album: "Time Out", trackNumber: 3, artworkURL: address)
        #expect(ResultItem(track: pictured).json["artwork"] as? String == "cover-193085545")
        #expect(ResultItem(album: CatalogAlbumSummary(albumID: 193085545, title: "Time Out", artist: "", artworkURL: address)).json["artwork"] as? String == "cover-193085545")
        #expect(ResultItem(track: unstreamable).json["artwork"] == nil)
        #expect(album["artwork"] == nil)
        #expect(playlist["artwork"] == nil)
        #expect(CoverName.albumID(inRef: "cover-193085545") == 193085545)
        for ref in ["cover-", "cover-0", "cover--5", "cover-12x", "cover-007", "track-12", ""] { #expect(CoverName.albumID(inRef: ref) == nil, "\(ref)") }
    }

    @Test func anAlbumWithNoNumberIsNamedByItsArtistAndItsNameAndTheNameTellsNeither() throws {
        let name = try #require(CoverName.name(artist: "The Dave Brubeck Quartet", album: "Time Out"))
        // It is the same whenever it is made, so that a handset may keep a picture under it.
        #expect(name == "words-e14b4de02d4b4b94")
        #expect(CoverName.isOfWords(name))
        #expect(CoverName.albumID(inRef: name) == nil)
        #expect(CoverName.name(artist: "THE DAVE BRUBECK  QUARTET", album: "time out") == name)
        // Another album, another artist, and words that only stand differently are other names.
        let others = [("The Dave Brubeck Quartet", "Time Further Out"), ("Somebody Else", "Time Out"), ("The Dave Brubeck", "Quartet Time Out")]
        for (artist, album) in others { #expect(CoverName.name(artist: artist, album: album) != name) }
        for (artist, album) in [("", "Time Out"), ("The Dave Brubeck Quartet", ""), (" ", "Time Out")] { #expect(CoverName.name(artist: artist, album: album) == nil) }
        for ref in ["words-", "words-c1d1", name + "0", name.uppercased(), String(name.dropLast()) + "g", "cover-193085545", ""] { #expect(!CoverName.isOfWords(ref), "\(ref)") }
    }

    @Test func albumsInASearchAnswerAreRead() throws {
        let answer = #"{"results": [{"wrapperType": "collection", "collectionType": "Album", "collectionId": 193085545, "collectionName": "Time Out", "artistName": "The Dave Brubeck Quartet", "trackCount": 7}, {"wrapperType": "track", "kind": "song"}]}"#
        let albums = try CatalogParser.albums(fromSearch: Data(answer.utf8))
        #expect(albums == [CatalogAlbumSummary(albumID: 193085545, title: "Time Out", artist: "The Dave Brubeck Quartet", trackCount: 7)])
    }

    @Test func repeatIsReadWithOneOfMusicsThreeModes() throws {
        #expect(try request(#"{"type":"repeat","id":35,"mode":"off"}"#).request == .setRepeat(.off))
        #expect(try request(#"{"type":"repeat","id":35,"mode":"one"}"#).request == .setRepeat(.one))
        #expect(try request(#"{"type":"repeat","id":35,"mode":"all"}"#).request == .setRepeat(.all))
        #expect(!Request.setRepeat(.off).isForTheMacOnly)
        for bad in [#"{"type":"repeat","id":7}"#, #"{"type":"repeat","id":7,"mode":"sometimes"}"#, #"{"type":"repeat","id":7,"mode":true}"#, #"{"type":"repeat","id":7,"on":false}"#] {
            #expect(refusal(bad)?.error.code == .badRequest, "\(bad)")
        }
    }

    @Test func theAccessToMusicsWindowIsAskedAboutFromTheMacOnly() throws {
        #expect(try request(#"{"type":"windowAccess","id":3}"#).request == .windowAccess)
        #expect(Request.windowAccess.isForTheMacOnly)
        #expect(try request(#"{"type":"homeCheck","id":4}"#).request == .homeCheck)
        #expect(Request.homeCheck.isForTheMacOnly)
    }
}
