// SPDX-License-Identifier: GPL-3.0-only
import Testing
@testable import RemoteModel
@testable import RemoteRules

/// What a line opens: an album of Apple Music, a list of the library with its pages and letters, an artist, and a playlist.
@MainActor @Suite struct OpeningTests {
    private let remote = HandRemote()
    private var controller: Controller { remote.controller }

    private let line = Entry.read(Listed.album("A Made-up Album"))
    private let playlist = Entry.read(Listed.playlist("The First Playlist"))

    private var tracks: JSONObject {
        [
            "album": [
                "title": "A Made-up Album", "artist": "The Made-up Quartet", "item": ["source": "catalog", "albumId": 100],
                "tracks": [.object(Listed.song("First Song", 1)), .object(Listed.song("Second Song", 2))]
            ]
        ]
    }

    /// The songs from `offset` on, each called by its place in the list, as a page of the library's.
    private func page(_ offset: Int, _ count: Int = 100, of total: Int = 250, letters: JSON = [], revision: String = "r1") -> JSONObject {
        let items = (offset..<offset + count).map { JSON.object(Listed.song("Song \($0)")) }
        return [
            "library": [
                "list": "songs", "items": .list(items), "letters": letters,
                "offset": .whole(offset), "total": .whole(total), "revision": .text(revision)
            ]
        ]
    }

    /// A list of the library's albums that ends with this one.
    private func albums(_ title: String) -> JSONObject {
        ["library": ["list": "albums", "items": [.object(Listed.part("album", title))], "offset": 0, "total": 1]]
    }

    private func tracks(_ titles: [String], offset: Int = 0, of total: Int? = nil) -> JSONObject {
        [
            "playlist": [
                "title": "The First Playlist, Renamed", "item": ["source": "playlist", "playlistId": "A1", "as": "given"],
                "tracks": .list(titles.map { .object(Listed.song($0)) }), "offset": .whole(offset), "total": .whole(total ?? titles.count)
            ]
        ]
    }

    // MARK: An album

    @Test func anAlbumOpensOnItsTracks() {
        remote.connect()
        let album = controller.open(line)
        #expect(album.asking)
        #expect(album.listing == nil)
        #expect(remote.asked("album").map { $0["album"] } == [["source": "catalog", "albumId": 100]])
        controller.shown(album)
        #expect(remote.asked("album").count == 1, "One asking is under way.")
        remote.answer("album", tracks)
        #expect(!album.asking)
        #expect(album.listing?.tracks.map(\.title) == ["First Song", "Second Song"])
        #expect(!album.failed)
        controller.shelvesHidden()
        controller.shown(album)
        controller.again(album)
        #expect(remote.asked("album").isEmpty, "What is there is not asked for again.")
    }

    @Test func anAlbumThatDidNotComeSaysWhyAndIsAskedForAgain() {
        remote.connect()
        let album = controller.open(line)
        remote.refuse("album", Errors.searchUnavailable, "Apple's search did not answer.")
        #expect(album.said == "Apple's search did not answer.")
        #expect(album.failed)
        controller.again(album)
        #expect(album.said == nil)
        remote.answer("album")
        #expect(album.said == "The helper's answer had no list in it.")
        #expect(album.failed)
        controller.again(album)
        remote.pass(13_000)
        #expect(album.said == "The helper did not answer.")
    }

    @Test func anAlbumThatDidNotComeIsAskedForAsItsScreenComesBack() {
        remote.connect()
        let album = controller.open(line)
        controller.shown(album)
        remote.refuse("album", Errors.searchUnavailable, "Apple's search did not answer.")
        controller.shelvesHidden()
        #expect(remote.asked("album").isEmpty)
        controller.shown(album)
        #expect(remote.asked("album").count == 1)
    }

    @Test func toldToWaitTheAlbumIsAskedForWhenTheWaitIsOver() {
        remote.connect()
        let album = controller.open(line)
        remote.refuse("album", Errors.searchLimited, "Too many searches in a short time.", retryAfter: 7)
        #expect(album.said == "Too many searches in a short time. Asking again in 7 seconds.")
        remote.pass(6_999)
        #expect(remote.asked("album").isEmpty)
        remote.pass(1)
        remote.answer("album", tracks)
        #expect(album.listing != nil)
    }

    @Test func aHelperIsBelievedAboutAWaitOfAMinuteAndNoLonger() {
        remote.connect()
        _ = controller.open(line)
        remote.refuse("album", Errors.searchLimited, "Too many searches in a short time.", retryAfter: 3_600)
        remote.pass(59_999)
        #expect(remote.asked("album").isEmpty)
        remote.pass(1)
        #expect(remote.asked("album").count == 1)
    }

    @Test func anAlbumThatWasPutAwayIsNotAskedForAgain() {
        remote.connect()
        let album = controller.open(line)
        remote.refuse("album", Errors.searchLimited, "Too many searches in a short time.", retryAfter: 7)
        controller.close(album)
        remote.pass(60_000)
        #expect(remote.asked("album").isEmpty)
        controller.shelvesShown()
        remote.reconnect()
        #expect(remote.asked("album").isEmpty)
    }

    @Test func anAlbumTheConnectionWasLostForIsAskedForOnTheNext() {
        remote.connect()
        let album = controller.open(line)
        controller.shown(album)
        remote.lose()
        #expect(album.said == "Not connected to the helper.")
        remote.pass(500)
        remote.greet()
        #expect(remote.asked("album").count == 1)
        remote.answer("album", tracks)
        #expect(album.said == nil)
        #expect(album.listing != nil)
    }

    @Test func anAlbumOfTheLastHelperIsNotAskedOfTheNext() {
        remote.connect()
        let album = controller.open(line)
        remote.refuse("album", Errors.searchUnavailable, "Apple's search did not answer.")
        var another = HandDevice.pairing
        another.token = "another token"
        #expect(controller.keep(another))
        remote.greet()
        // Its screen is still there, under the one that paired.
        controller.shown(album)
        controller.again(album)
        #expect(remote.asked("album").isEmpty)
    }

    // MARK: A list of the library

    @Test func aListOfTheLibraryComesAPageAtATime() {
        remote.connect()
        let list = controller.open(.songs)
        controller.shown(list)
        #expect(list.title == "Songs")
        #expect(list.asking)
        #expect(remote.asked("library", ["list": "songs", "offset": 0, "limit": 100]).count == 1)
        let before = remote.told
        remote.answer("library", page(0))
        #expect(remote.told > before)
        #expect(list.lines.count == 100)
        #expect(list.total == 250)
        controller.again(list)
        #expect(remote.asked("library").isEmpty, "Nothing of it is missing yet.")
        controller.sees(list, 69)
        #expect(remote.asked("library").isEmpty)
        controller.sees(list, 70)
        #expect(remote.asked("library", ["offset": 100, "limit": 100]).count == 1)
        controller.sees(list, 90)
        #expect(remote.asked("library").count == 1, "One page is asked for at a time.")
        remote.answer("library", page(100))
        controller.sees(list, 199)
        remote.answer("library", page(200, 50))
        #expect(list.lines.last?.title == "Song 249")
        #expect(list.line(at: 249)?.title == "Song 249")
        controller.sees(list, 249)
        #expect(remote.asked("library").isEmpty)
    }

    @Test func aPlaceFarDownIsGoneToAtOnceAndItsLinesComeThere() {
        remote.connect()
        let list = controller.open(.songs)
        controller.shown(list)
        remote.answer("library", page(0, of: 1_000, letters: [["letter": "A", "offset": 0], ["letter": "M", "offset": 480]]))
        #expect(list.letters.map(\.letter) == ["A", "M"])
        // The listener chose M. The screen shows the places from there on, and tells of each.
        for place in 480..<492 { controller.sees(list, place) }
        #expect(remote.asked("library", ["offset": 450, "limit": 100]).count == 1, "With the lines just before it.")
        #expect(remote.asked("library").count == 1)
        #expect(list.line(at: 480) == nil)
        remote.answer("library", page(450, of: 1_000))
        #expect(list.line(at: 480)?.title == "Song 480")
        #expect(list.line(at: 449) == nil)
        // On the way up from there the page before it comes, and every line keeps its place.
        controller.sees(list, 479)
        #expect(remote.asked("library", ["offset": 350, "limit": 100]).count == 1)
        remote.answer("library", page(350, of: 1_000))
        #expect(list.line(at: 449)?.title == "Song 449")
        #expect(list.line(at: 480)?.title == "Song 480")
        #expect(list.total == 1_000)
    }

    /// For whoever has the letters read out.
    @Test func aListStandsAtTheLetterOfItsFirstLineInSight() {
        remote.connect()
        let list = controller.open(.songs)
        controller.shown(list)
        #expect(list.letterInSight() == 0, "Nothing has come.")
        remote.answer("library", page(0, of: 1_000, letters: [["letter": "A", "offset": 0], ["letter": "M", "offset": 480], ["letter": "Z", "offset": 995]]))
        for place in 0..<12 { controller.sees(list, place) }
        #expect(list.letterInSight() == 0)
        // M was gone to. Its lines are not there yet, and it stands at M all the same.
        for place in 0..<12 { controller.loses(list, place) }
        for place in 480..<492 { controller.sees(list, place) }
        #expect(list.asking && list.letterInSight(gone: 1) == 1)
        remote.answer("library", page(450, of: 1_000))
        #expect(list.letterInSight(gone: 1) == 1)
        // On from there by hand, and back over M.
        for place in 470..<480 { controller.sees(list, place) }
        #expect(list.letterInSight() == 0)
        #expect(list.letterInSight(gone: 1) == 1, "The first line of M is still in sight.")
        for place in 480..<492 { controller.loses(list, place) }
        #expect(list.letterInSight(gone: 1) == 0)
        // The last letter's lines are too few to bring it to the top.
        for place in 470..<480 { controller.loses(list, place) }
        for place in 988..<1_000 { controller.sees(list, place) }
        #expect(list.letterInSight() == 1)
        #expect(list.letterInSight(gone: 2) == 2)
    }

    @Test func aListenerWhoWentOnWhileAPageWasOnItsWayHasTheLinesWhereTheyAre() {
        remote.connect()
        let list = controller.open(.songs)
        controller.shown(list)
        remote.answer("library", page(0, of: 1_000))
        controller.sees(list, 80)
        controller.loses(list, 80)
        for place in 700..<712 { controller.sees(list, place) }
        #expect(remote.asked("library").map { $0["offset"] } == [100], "One page is asked for at a time.")
        remote.answer("library", page(100, of: 1_000))
        #expect(remote.asked("library").map { $0["offset"] } == [681], "Around the one that came into sight last.")
        // And back to the top, before that page has come.
        for place in 700..<712 { controller.loses(list, place) }
        for place in (0..<12).reversed() { controller.sees(list, place) }
        remote.answer("library", page(681, of: 1_000))
        #expect(remote.asked("library").map { $0["offset"] } == [0], "What has come is one run of the list, and is now the one far down.")
        remote.answer("library", page(0, of: 1_000))
        #expect(list.line(at: 0)?.title == "Song 0")
        #expect(remote.asked("library").isEmpty)
    }

    /// The line that came into sight last has come, and one above it has not.
    @Test func ofThePlacesInSightTheOneThatIsMissingIsAskedFor() {
        remote.connect()
        let list = controller.open(.songs)
        controller.shown(list)
        remote.answer("library", page(0, of: 1_000))
        for place in 700..<712 { controller.sees(list, place) }
        remote.answer("library", page(670, of: 1_000))
        for place in 660..<672 { controller.sees(list, place) }
        remote.refuse("library", Errors.musicTimeout, "Music did not answer.")
        #expect(list.failed)
        #expect(remote.asked("library").isEmpty)
        controller.again(list)
        #expect(remote.asked("library").map { $0["offset"] } == [570])
    }

    @Test func aListWhosePagesNeverFitSaysSoAndIsReadFromItsTopAtATap() {
        remote.connect()
        let list = controller.open(.songs)
        controller.shown(list)
        remote.answer("library", page(0))
        controller.sees(list, 99)
        for round in 0..<ListWatch.mostMisfits {
            remote.answer("library", page(100, revision: "of the \(round)th reading"), to: ["offset": 100])
            #expect(list.said == nil)
            remote.answer("library", page(0), to: ["offset": 0])
        }
        remote.answer("library", page(100, revision: "of the last reading"), to: ["offset": 100])
        #expect(list.said == "The list changed on the Mac while it was being read.")
        #expect(list.failed)
        #expect(remote.asked("library").isEmpty)
        controller.sees(list, 98)
        #expect(remote.asked("library").isEmpty, "Nothing is asked again unasked.")
        controller.again(list)
        #expect(remote.asked("library").map { $0["offset"] } == [0])
        remote.answer("library", page(0, revision: "r2"))
        remote.answer("library", page(100, revision: "r2"))
        #expect(list.said == nil)
        #expect(list.line(at: 199)?.title == "Song 199")
    }

    @Test func aLineOfTheLibraryOpensTheListsItHas() throws {
        remote.connect()
        let artist = try #require(controller.openList(.read(Listed.part("artist", "The Made-up Quartet"))))
        #expect(artist.title == "The Made-up Quartet")
        #expect(artist.offers == [.albums, .songs])
        #expect(artist.list == .albums)
        #expect(remote.asked("library", ["list": "albums", "within": ["source": "librarySet", "artist": "The Made-up Quartet"]]).count == 1)
        remote.answer("library", albums("A Made-up Album"))
        #expect(artist.lines.map(\.title) == ["A Made-up Album"])
        controller.choose(.songs, on: artist)
        #expect(artist.lines.isEmpty, "Albums are not shown as songs.")
        #expect(artist.asking)
        #expect(remote.asked("library", ["list": "songs", "within": ["source": "librarySet", "artist": "The Made-up Quartet"]]).count == 1)
        controller.choose(.genres, on: artist)
        #expect(artist.list == .songs, "It has no list of genres.")
        #expect(controller.openList(.read(Listed.part("genre", "Made-up Music")))?.offers == [.artists, .albums, .songs])
        #expect(controller.openList(.read(Listed.part("composer", "Nobody at All")))?.offers == [.albums, .songs])
        let album = try #require(controller.openList(artist.lines.first ?? .read(Listed.part("album", "A Made-up Album"))))
        #expect(album.isAlbum)
        #expect(album.offers == [.songs])
        #expect(controller.openList(.read(Listed.song("First Song"))) == nil, "A song is played and not opened.")
    }

    @Test func anAnswerForTheListThatWasLeftIsNotShown() throws {
        remote.connect()
        let artist = try #require(controller.openList(.read(Listed.part("artist", "The Made-up Quartet"))))
        controller.choose(.songs, on: artist)
        remote.answer("library", albums("Late"), to: ["list": "albums"])
        #expect(artist.lines.isEmpty)
        #expect(artist.total == nil)
        remote.answer("library", page(0, 2, of: 2))
        #expect(artist.lines.map(\.title) == ["Song 0", "Song 1"])
    }

    @Test func whatWentWrongWithTheListThatWasLeftIsNotSaidOfTheNext() throws {
        remote.connect()
        let artist = try #require(controller.openList(.read(Listed.part("artist", "The Made-up Quartet"))))
        remote.refuse("library", Errors.musicTimeout, "Music did not answer.")
        #expect(artist.said == "Music did not answer.")
        controller.choose(.songs, on: artist)
        #expect(artist.said == nil)
        #expect(!artist.failed)
        controller.choose(.albums, on: artist)
        remote.refuse("library", Errors.musicTimeout, "Music did not answer.", to: ["list": "songs"])
        #expect(artist.said == nil, "It was said of the songs, and too late.")
        #expect(!artist.failed)
        remote.answer("library", albums("A Made-up Album"))
        #expect(artist.lines.map(\.title) == ["A Made-up Album"])
    }

    @Test func aListThatDidNotComeIsAskedForAgainByTheListener() {
        remote.connect()
        let list = controller.open(.artists)
        controller.again(list)
        #expect(remote.asked("library").count == 1, "It is on its way.")
        remote.refuse("library", Errors.musicTimeout, "Music did not answer.")
        #expect(list.said == "Music did not answer.")
        #expect(list.failed)
        controller.sees(list, 0)
        #expect(remote.asked("library").isEmpty, "Nothing is asked again unasked.")
        controller.again(list)
        #expect(list.said == nil)
        #expect(remote.asked("library").count == 1)
        remote.doesNotKnow("library")
        #expect(list.said == "The helper on the Mac is older than this app and does not have this list. With a newer helper it is here.")
        controller.again(list)
        remote.answer("library")
        #expect(list.said == "The helper's answer had no list in it.")
        controller.again(list)
        remote.pass(13_000)
        #expect(list.said == "The helper did not answer.")
        #expect(list.failed)
    }

    @Test func anEmptyListSaysWhatIsMissing() throws {
        remote.connect()
        let genres = controller.open(.genres)
        remote.answer("library", page(0, 0, of: 0))
        #expect(genres.said == "No track in the library has a genre.")
        #expect(!genres.failed)
        let artist = try #require(controller.openList(.read(Listed.part("artist", "The Made-up Quartet"))))
        remote.answer("library", page(0, 0, of: 0))
        #expect(artist.said == "The library no longer has anything here.")
    }

    @Test func aListReadAfreshStaysOnShowUntilItHasCome() {
        remote.connect()
        let list = controller.open(.songs)
        remote.answer("library", page(0, 2, of: 2))
        controller.afresh(list)
        #expect(remote.asked("library", ["fresh": true, "offset": 0]).count == 1)
        #expect(list.lines.count == 2)
        controller.afresh(list)
        #expect(remote.asked("library").count == 1, "It is on its way already.")
        remote.answer("library", page(0, 3, of: 3, revision: "r2"))
        #expect(list.lines.count == 3)
        controller.afresh(list)
        remote.refuse("library", Errors.musicTimeout, "Music did not answer.")
        #expect(list.said == "Music did not answer.")
        #expect(list.lines.count == 3)
        controller.afresh(list)
        #expect(list.said == nil, "It is being asked for.")
    }

    @Test func aLibraryThatChangedBetweenTwoPagesIsBegunAgain() {
        remote.connect()
        let list = controller.open(.songs)
        remote.answer("library", page(0))
        controller.sees(list, 99)
        remote.answer("library", page(100, of: 251, revision: "r2"))
        #expect(remote.asked("library", ["offset": 0]).count == 1)
        #expect(list.lines.count == 100)
        remote.answer("library", page(0, of: 251, revision: "r2"))
        #expect(list.total == 251)
    }

    @Test func aListInSightIsAskedForOnTheNextConnectionAndOneOutOfSightIsNot() {
        remote.connect()
        let behind = controller.open(.artists)
        controller.shown(behind)
        controller.hidden(behind)
        let list = controller.open(.songs)
        controller.shown(list)
        remote.lose()
        #expect(list.said == "Not connected to the helper.")
        #expect(behind.failed)
        remote.pass(500)
        remote.greet()
        #expect(remote.asked("library").map { $0["list"] } == ["songs"])
        controller.hidden(list)
        controller.shown(behind)
        #expect(remote.asked("library", ["list": "artists"]).count == 1, "It is asked for when it comes on show again.")
    }

    /// It would go on saying that there is no connection.
    @Test func aListIsAskedForOnTheNextConnectionAlsoWhereMusicIsClosed() {
        remote.connect()
        let list = controller.open(.songs)
        controller.shown(list)
        remote.reconnect(.closed)
        #expect(remote.asked("library").count == 1)
        #expect(list.said == nil)
        remote.refuse("library", Errors.musicNotRunning, "Music is not open on the Mac.")
        #expect(list.said == "Music is not open on the Mac.")
    }

    @Test func behindNowPlayingNothingIsAskedOnTheNextConnection() {
        remote.connect()
        let list = controller.open(.songs)
        controller.shown(list)
        remote.answer("library", page(0))
        controller.hidden(list)
        remote.reconnect()
        #expect(remote.asked("library").isEmpty)
        #expect(remote.asked("home").isEmpty, "No screen that chooses what to play is on show.")
    }

    @Test func aListOfTheLastHelperIsNotAskedOfTheNext() {
        remote.connect()
        let list = controller.open(.songs)
        controller.shown(list)
        remote.answer("library", page(0))
        var another = HandDevice.pairing
        another.token = "another token"
        #expect(controller.keep(another))
        #expect(list.lines.isEmpty)
        remote.greet()
        // Its screen is still there, under the one that paired.
        controller.hidden(list)
        controller.shown(list)
        controller.sees(list, 0)
        controller.again(list)
        #expect(remote.asked("library").isEmpty)
    }

    @Test func aListThatMusicWasNotThereForIsAskedForWhenItIsBack() {
        remote.connect(.closed)
        let list = controller.open(.songs)
        controller.shown(list)
        remote.refuse("library", Errors.musicNotRunning, "Music is not open on the Mac.")
        remote.tell(.nothing)
        #expect(remote.asked("library").count == 1)
        #expect(list.said == nil)
    }

    @Test func aListThatWasPutAwayIsAskedForNoMore() {
        remote.connect()
        let list = controller.open(.songs)
        controller.shown(list)
        remote.answer("library", page(0))
        controller.close(list)
        controller.hidden(list)
        controller.shown(list)
        controller.sees(list, 180)
        controller.sees(list, 99)
        #expect(remote.asked("library").isEmpty)
        #expect(list.lines.isEmpty)
    }

    // MARK: An artist of Apple Music

    @Test func anArtistOfAppleMusicOpensOnItsAlbums() throws {
        remote.connect()
        let artist = try #require(controller.openList(.read(Listed.artist("The Made-up Quartet")), catalog: true))
        #expect(artist.offers.isEmpty)
        #expect(remote.asked("artist").map { $0["artist"] } == [["source": "catalogArtist", "artistId": 7]])
        remote.answer("artist", ["artist": ["title": "The Made-up Quartet", "item": [:], "albums": [.object(Listed.album("A Made-up Album"))]]])
        #expect(artist.lines.map(\.title) == ["A Made-up Album"])
        #expect(artist.total == 1)
        #expect(controller.openList(line, catalog: true) == nil, "Only an artist opens so.")
    }

    @Test func anArtistWithNoAlbumsOrAnOlderHelperSaysSo() throws {
        remote.connect()
        let artist = try #require(controller.openList(.read(Listed.artist("The Made-up Quartet")), catalog: true))
        remote.doesNotKnow("artist")
        #expect(artist.said == "The helper on the Mac does not list an artist's albums yet. With a newer helper they are here.")
        controller.again(artist)
        remote.answer("artist", ["artist": ["item": [:], "albums": []]])
        #expect(artist.said == "Apple Music lists no albums for this artist.")
        #expect(!artist.failed)
    }

    @Test func toldToWaitTheArtistIsAskedForWhenTheWaitIsOver() throws {
        remote.connect()
        let artist = try #require(controller.openList(.read(Listed.artist("The Made-up Quartet")), catalog: true))
        remote.refuse("artist", Errors.searchLimited, "Too many searches in a short time.", retryAfter: 9)
        #expect(artist.said == "Too many searches in a short time. Asking again in 9 seconds.")
        remote.pass(8_999)
        #expect(remote.asked("artist").isEmpty)
        remote.pass(1)
        remote.refuse("artist", Errors.searchLimited, "Too many searches in a short time.", retryAfter: 9)
        controller.close(artist)
        remote.pass(60_000)
        #expect(remote.asked("artist").isEmpty)
    }

    // MARK: A playlist

    @Test func aPlaylistOpensOnItsTracks() throws {
        remote.connect()
        let list = try #require(controller.openList(playlist))
        #expect(list.isPlaylist)
        #expect(list.title == "The First Playlist")
        #expect(remote.asked("playlist", ["playlist": ["source": "playlist", "playlistId": "A1"], "offset": 0, "limit": 100]).count == 1)
        remote.answer("playlist", tracks((0..<100).map { "Track \($0)" }, of: 120))
        #expect(list.title == "The First Playlist, Renamed")
        controller.sees(list, 80)
        #expect(remote.asked("playlist", ["offset": 100]).count == 1)
        remote.answer("playlist", tracks((100..<120).map { "Track \($0)" }, offset: 100, of: 120))
        #expect(list.line(at: 119)?.title == "Track 119")
    }

    @Test func aPlaylistIsPlayedWholeAndShuffled() throws {
        remote.connect()
        let list = try #require(controller.openList(playlist))
        controller.playWhole(list)
        #expect(remote.asked("play").map { $0["item"] } == [["source": "playlist", "playlistId": "A1"]], "By the line it was opened from.")
        remote.answer("playlist", tracks(["First Song", "Second Song"]))
        controller.playWhole(list)
        #expect(remote.asked("play").last?["item"] == ["source": "playlist", "playlistId": "A1", "as": "given"], "By the helper's own reference.")
        #expect(remote.asked("playShuffled").isEmpty)
        controller.playWhole(list, shuffled: true)
        #expect(remote.asked("playShuffled").map { $0["item"] } == [["source": "playlist", "playlistId": "A1", "as": "given"]])
        #expect(controller.progress?.title == "The First Playlist, Renamed")
        remote.answer("playShuffled")
        remote.stage("playing")
        #expect(controller.progress?.words == "Playing, shuffled.")
    }

    @Test func aPlaylistWithNothingInItIsNotPlayed() throws {
        remote.connect()
        let list = try #require(controller.openList(playlist))
        #expect(list.playable)
        remote.answer("playlist", tracks([]))
        #expect(list.said == "It has no tracks to play.")
        #expect(!list.playable)
        controller.playWhole(list)
        controller.playWhole(list, shuffled: true)
        #expect(remote.asked("play").isEmpty)
        #expect(remote.asked("playShuffled").isEmpty)
        let songs = controller.open(.songs)
        controller.playWhole(songs)
        #expect(remote.asked("play").isEmpty, "A list of the library is not played as one.")
    }
}
