// SPDX-License-Identifier: GPL-3.0-only
package org.ratecue.remote.core

import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.buildJsonObject
import kotlinx.serialization.json.jsonArray
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.put
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertIs
import kotlin.test.assertNotNull
import kotlin.test.assertNull
import kotlin.test.assertTrue

/**
 * The example messages in `Protocol/fixtures`, which the helper's tests read too. The requests there
 * must be exactly what this app writes, and the replies and events there must be read by it, so that
 * the two sides cannot drift apart unnoticed.
 *
 * Each test names every example in its file. An example the helper adds fails here until the app
 * has been made to read it.
 */
class FixtureTests {

    private fun reference(vararg fields: Pair<String, Any>) = ItemReference(buildJsonObject {
        for ((key, value) in fields) if (value is Int) put(key, value) else put(key, value.toString())
    })

    @Test
    fun theRequestsAreWhatTheAppWrites() {
        val catalogAlbum = reference("source" to "catalog", "albumId" to 193085545)
        val written = mapOf(
            "hello" to Request.Hello("0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef", "0.1.0 (1)").text(1),
            "state" to Request.State.text(2),
            "transportPlay" to Request.Transport(TransportAction.Play).text(3),
            "transportPause" to Request.Transport(TransportAction.Pause).text(4),
            "transportPlayPause" to Request.Transport(TransportAction.PlayPause).text(5),
            "transportNext" to Request.Transport(TransportAction.Next).text(6),
            "transportBack" to Request.Transport(TransportAction.Back).text(7),
            "transportPrevious" to Request.Transport(TransportAction.Previous).text(8),
            "transportSeek" to Request.Seek(61.5).text(9),
            "searchCatalogSongs" to Request.Search("take five", SearchScope.Catalog, SearchKind.Songs, 25).text(10),
            "searchCatalogAlbums" to Request.Search("time out", SearchScope.Catalog, SearchKind.Albums, 25).text(11),
            "searchLibrary" to Request.Search("blue", SearchScope.Library, SearchKind.Songs).text(12),
            "album" to Request.Album(catalogAlbum).text(13),
            "playlists" to Request.Playlists.text(14),
            "playCatalogAlbum" to Request.Play(catalogAlbum).text(15),
            "playCatalogTrack" to Request.Play(reference("source" to "catalog", "albumId" to 193085545, "trackId" to 193085790)).text(16),
            "playLibraryTrack" to Request.Play(reference("source" to "library", "libraryId" to "D1713CFD2CF13A31")).text(17),
            "playPlaylist" to Request.Play(reference("source" to "playlist", "playlistId" to "00000000000000AB")).text(18),
            "artwork" to Request.Artwork("track-13976", 600).text(19),
            "musicVolume" to Request.MusicVolume(100).text(20),
            "libraryArtists" to Request.Library(LibraryList.Artists).text(22),
            "libraryAlbumsOfAnArtist" to Request.Library(LibraryList.Albums, within = reference("source" to "librarySet", "artist" to "Miles Davis")).text(23),
            "librarySongsOfAnAlbum" to
                Request.Library(LibraryList.Songs, within = reference("source" to "librarySet", "artist" to "Miles Davis", "album" to "Kind of Blue")).text(24),
            "libraryGenresFresh" to Request.Library(LibraryList.Genres, fresh = true).text(25),
            "playlist" to Request.Playlist(reference("source" to "playlist", "playlistId" to "00000000000000AB")).text(26),
            "playPlaylistTrack" to Request.Play(
                reference("source" to "playlistTrack", "playlistId" to "00000000000000AB", "libraryId" to "D1713CFD2CF13A31", "index" to 2),
            ).text(27),
            "shuffleOn" to Request.Shuffle(true).text(28),
            "shuffleOff" to Request.Shuffle(false).text(29),
            "playShuffled" to Request.PlayShuffled(reference("source" to "playlist", "playlistId" to "00000000000000AB")).text(30),
            "playNext" to Request.PlayNext(reference("source" to "catalog", "albumId" to 193085545, "trackId" to 193085790)).text(31),
            "playNextLibraryTrack" to Request.PlayNext(reference("source" to "library", "libraryId" to "D1713CFD2CF13A31")).text(32),
            "playNextPlaylistTrack" to Request.PlayNext(
                reference("source" to "playlistTrack", "playlistId" to "00000000000000AB", "libraryId" to "D1713CFD2CF13A31", "index" to 3),
            ).text(33),
            "home" to Request.Home.text(34),
            "repeatOff" to Request.Repeat(MusicRepeat.Off).text(35),
            "searchCatalogArtists" to Request.Search("brubeck", SearchScope.Catalog, SearchKind.Artists, 25).text(35),
            "artist" to Request.Artist(reference("source" to "catalogArtist", "artistId" to 20425617)).text(36),
            "searchLibraryAlbums" to Request.Search("blue", SearchScope.Library, SearchKind.Albums, 25).text(37),
            "searchLibraryArtists" to Request.Search("miles", SearchScope.Library, SearchKind.Artists, 25).text(38),
            "artworkOfALine" to Request.Artwork("cover-193085545", CoverWatch.LINE).text(39),
            "favoriteOn" to Request.Favorite("track-4102", true).text(40),
            "favoriteOff" to Request.Favorite("track-4102", false).text(41),
            "addToPlaylist" to Request.AddToPlaylist("track-4102", reference("source" to "playlist", "playlistId" to "00000000000000AB")).text(42),
            "updates" to Request.Updates().text(43),
            "updatesFresh" to Request.Updates(fresh = true).text(44),
            // A station is played by the reference its line of Home has, which the app hands back as it came.
            "playStation" to Request.Play(reference("source" to "station", "stationId" to "ra.978194965")).text(45),
            "upNext" to Request.UpNext.text(45),
            "musicPairing" to Request.MusicPairing().text(46),
            "musicPairingOpen" to Request.MusicPairing(open = true).text(47),
            "musicPairingClose" to Request.MusicPairing(open = false).text(48),
            "openMusic" to Request.OpenMusic.text(49),
            "lyrics" to Request.Lyrics("track-4102", listOf(LyricsWatch.LRCLIB)).text(53),
            "lyricsWithNobodyToAsk" to Request.Lyrics("track-4102").text(54),
            "pairBySecret" to Request.Pair(Proof.Secret("0123456789abcdef0123456789abcdef"), "Living room remote").text(1),
            "pairByCode" to Request.Pair(Proof.Code("123456"), "Living room remote").text(1),
        )
        val kept = Fixtures.read("requests.json")
        // This one is for the helper: a field of a later version, which it must ignore.
        assertEquals(written.keys + "withAFieldOfALaterVersion", kept.keys)
        for ((name, text) in written) {
            val made = kotlinx.serialization.json.Json.parseToJsonElement(text)
            assertTrue(Fixtures.same(made, kept[name]), "requests.json: $name is not what the app writes: $text")
            assertTrue(text.toByteArray(Charsets.UTF_8).size <= Wire.LONGEST_REQUEST)
        }
    }

    private fun reply(name: String, replies: Map<String, JsonObject>): Incoming.Reply =
        assertIs<Incoming.Reply>(Messages.read(replies.getValue(name).toString()), "replies.json: $name")

    @Test
    fun everyExampleReplyIsRead() {
        val replies = Fixtures.read("replies.json")
        assertEquals(
            setOf(
                "accepted", "addedToAPlaylistAndTheLibrary", "album", "albumOfTheCleanEdition", "artist", "artwork", "hello", "home",
                "homeWithKeptStations", "homeWithKeptStationsAlone", "homeWithWhatIsNotPlayed",
                "libraryAlbumsOfAnArtist", "libraryArtists", "libraryGenres", "librarySongsOfAnAlbum",
                "lyrics", "lyricsNoneKnown", "lyricsNothingSung", "lyricsWithoutTimes", "musicPairing", "musicPairingAdded",
                "paired", "playlist", "playlistWithTracksPassedOver", "playlists", "playlistsThatTakeATrack",
                "refusedAddedToNoTrack", "refusedHomeNotAllowed", "refusedHomeUnavailable",
                "refusedLyricsNotAllowed", "refusedLyricsOfAnotherTrack", "refusedLyricsUnavailable",
                "refusedMusicNotOpened", "refusedMusicNotPaired", "refusedNotAdded",
                "refusedPairing", "refusedSearchLimited", "refusedTrackHasNoFile", "refusedUnauthorized", "refusedUnsupportedProtocol",
                "refusedUpNextUnavailable", "refusedUpdatesOff", "refusedUpdatesUnavailable", "refusedVolumeLocked",
                "searchAlbums", "searchArtists", "searchLibrary", "searchLibraryAlbums", "searchLibraryArtists", "searchSongs",
                "searchSongsBeforeTheOriginals", "searchSongsOfBothEditions", "state", "upNext", "upNextWithNothing", "updates", "updatesWithANewerHelperAndAnApp",
            ),
            replies.keys,
        )

        val paired = reply("paired", replies)
        assertTrue(paired.ok)
        assertEquals("0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef", paired.token)
        assertEquals("Hi-Fi Mac", paired.helper)
        assertEquals("5a1b2c3d", paired.handset)
        val refusedPairing = assertNotNull(reply("refusedPairing", replies).error)
        assertEquals(Errors.UNAUTHORIZED, refusedPairing.code)
        assertEquals("No pairing is open for this.", refusedPairing.message)

        val accepted = reply("accepted", replies)
        assertTrue(accepted.ok)
        assertEquals(3, accepted.id)

        val hello = reply("hello", replies)
        assertTrue(hello.ok)
        assertEquals("0.1.0", hello.helper)
        assertNull(hello.commit, "The example is of a helper whose build does not say which commit it is from.")
        checkThePlayingState(assertNotNull(hello.state))
        checkThePlayingState(assertNotNull(reply("state", replies).state))

        val artwork = reply("artwork", replies)
        assertEquals("image/jpeg", artwork.artworkMime)
        assertEquals("/9j/2Q==", artwork.artworkData)

        val timeOut = reference("source" to "catalog", "albumId" to 193085545)
        val takeFive = Entry(
            kind = EntryKind.Song, title = "Take Five", artist = "The Dave Brubeck Quartet", album = "Time Out",
            trackNumber = 3, discNumber = 1, duration = 328.832,
            // A line of the catalog names its cover, and a track has its album's name for it.
            artwork = "cover-193085545",
            item = reference("source" to "catalog", "albumId" to 193085545, "trackId" to 193085790),
        )
        assertEquals(listOf(takeFive), reply("searchSongs", replies).results)
        assertEquals(
            listOf(Entry(EntryKind.Album, "Time Out", "The Dave Brubeck Quartet", trackCount = 7, artwork = "cover-193085545", item = timeOut)),
            reply("searchAlbums", replies).results,
        )
        assertEquals(
            listOf(
                Entry(
                    EntryKind.Song, "Blue in Green", "Miles Davis", album = "Kind of Blue", duration = 337.0,
                    item = reference("source" to "library", "libraryId" to "D1713CFD2CF13A31"),
                ),
            ),
            reply("searchLibrary", replies).results,
        )
        // The album says its cover once more for itself, so that its screen asks for one picture.
        assertEquals(
            AlbumListing("Time Out", "The Dave Brubeck Quartet", timeOut, listOf(takeFive), artwork = "cover-193085545"),
            reply("album", replies).album,
        )
        // The original of a song, its clean edition, and a song that is neither. The helper looked for originals.
        val both = reply("searchSongsOfBothEditions", replies)
        assertEquals(listOf(Edition.Explicit, Edition.Clean, null), both.results?.map { it.edition })
        assertEquals(takeFive, both.results?.last())
        assertTrue(both.originals)
        // The clean edition alone, from a search that did not come to look for the original.
        val before = reply("searchSongsBeforeTheOriginals", replies)
        assertEquals(listOf<Edition?>(Edition.Clean), before.results?.map { it.edition })
        assertFalse(before.originals)
        // It says in how many seconds the same search may have it.
        assertEquals(12, before.retryAfter)
        assertNull(both.retryAfter)
        assertTrue(reply("searchSongs", replies).originals)
        assertTrue(reply("searchAlbums", replies).originals)
        assertFalse(reply("searchLibrary", replies).originals)
        // An album says it of itself, and of each of its tracks.
        val clean = assertNotNull(reply("albumOfTheCleanEdition", replies).album)
        assertEquals(Edition.Clean, clean.edition)
        assertEquals(listOf<Edition?>(Edition.Clean), clean.tracks.map { it.edition })
        assertEquals(
            listOf(
                Entry(
                    EntryKind.Playlist, "Evening", "", trackCount = 12,
                    item = reference("source" to "playlist", "playlistId" to "00000000000000AB"),
                ),
            ),
            reply("playlists", replies).playlists,
        )
        checkTheLibrarysLists(replies)
        checkArtistsAndTheLibrarySearched(replies, timeOut)
        checkHome(replies)
        checkAddingAndTheReleases(replies)
        checkUpNext(replies)

        // The tracks Music goes past are marked, each with its reason, and the one with no file is refused in the helper's words.
        val passed = assertNotNull(reply("playlistWithTracksPassedOver", replies).playlist).page
        assertEquals(listOf(3, 3, 3, 0), listOf(passed.lines.size, passed.count, passed.total, passed.offset))
        assertEquals(listOf(null, PassedOver.Unticked, PassedOver.NoFile), passed.lines.map { it.passedOver })
        assertEquals(listOf(true, true, false), passed.lines.map { it.playable })
        assertEquals(listOf(null, null, Says.NO_FILE), passed.lines.map(Says::unplayable))
        assertEquals(listOf(null, Says.UNTICKED, null), passed.lines.map(Says::goesPast))
        val noFile = assertNotNull(reply("refusedTrackHasNoFile", replies).error)
        assertEquals(Errors.PLAY_FAILED, noFile.code)
        assertEquals("Music has no file for that track, and does not play it. Nothing was sent to Music.", noFile.message)
        assertEquals(noFile.message, Says.notNext(noFile))

        // A reply to something else has none of these.
        assertNull(accepted.upNext)
        assertNull(accepted.passcode)
        assertNull(accepted.releases)
        assertFalse(accepted.addedToLibrary)
        assertNull(accepted.home)
        assertNull(accepted.results)
        assertNull(accepted.playlists)
        assertNull(accepted.album)
        assertNull(accepted.library)
        assertNull(accepted.playlist)
        assertNull(accepted.artist)
        // A result of a search names its artist in a word, and that is not an artist's listing.
        assertNull(reply("searchSongs", replies).artist)
        assertNull(reply("searchSongs", replies).album)
        assertNull(reply("playlists", replies).playlist)

        val limited = assertNotNull(reply("refusedSearchLimited", replies).error)
        assertEquals(Errors.SEARCH_LIMITED, limited.code)
        assertEquals(12, limited.retryAfter)
        assertEquals("Too many searches in a short time.", limited.message)

        assertEquals(Errors.UNAUTHORIZED, reply("refusedUnauthorized", replies).error?.code)
        val unsupported = assertNotNull(reply("refusedUnsupportedProtocol", replies).error)
        assertEquals(Errors.UNSUPPORTED_PROTOCOL, unsupported.code)
        assertEquals(listOf(0), unsupported.protocols)
        assertEquals(Errors.VOLUME_LOCKED, reply("refusedVolumeLocked", replies).error?.code)
        val notOpened = assertNotNull(reply("refusedMusicNotOpened", replies).error)
        assertEquals(Errors.MUSIC_NOT_OPENED, notOpened.code)
        assertEquals("macOS did not open Music. It has to be opened at the Mac.", notOpened.message)
    }

    /** What the helper has since the evening of Dec 24, 2026: Add to playlist, and the check for updates. */
    private fun checkAddingAndTheReleases(replies: Map<String, JsonObject>) {
        // The playlist the listener fills by hand takes a track, and the one Music fills by a rule does not say so.
        val playlists = assertNotNull(reply("playlistsThatTakeATrack", replies).playlists)
        assertEquals(listOf("Evening" to true, "Recently Played" to false), playlists.map { it.title to it.takesTracks })
        assertEquals(listOf(12, 25), playlists.map { it.trackCount })
        // The list from before that day says of no playlist that it takes a track.
        assertEquals(listOf(false), assertNotNull(reply("playlists", replies).playlists).map { it.takesTracks })

        // A track of Apple Music that was not in the library is in it now as well, and the app says so.
        val added = reply("addedToAPlaylistAndTheLibrary", replies)
        assertTrue(added.ok)
        assertTrue(added.addedToLibrary)
        assertEquals("Added to \"Evening\", and to the library.", Says.added(playlists[0], added.addedToLibrary))
        assertEquals("Added to \"Evening\".", Says.added(playlists[0], reply("accepted", replies).addedToLibrary))

        val already = assertNotNull(reply("refusedNotAdded", replies).error)
        assertEquals(Errors.NOT_ADDED, already.code)
        assertEquals("The track is in that playlist already. Nothing was added.", Says.notAdded(already))
        val late = assertNotNull(reply("refusedAddedToNoTrack", replies).error)
        assertEquals(Errors.WRONG_TRACK, late.code)
        assertEquals("Music has gone on to another track. Nothing was added.", Says.notAdded(late))

        // The helper that answers is the newest released, and no app is released.
        val newest = Releases.Release("0.3.4", 220, "bbbbbbb", "2026-12-20T16:42:05.120Z")
        val same = assertNotNull(reply("updates", replies).releases)
        assertEquals(Releases("2026-12-21T16:42:05.120Z", Releases.Release("0.3.4", 220, "bbbbbbb"), newest, helperNewer = false, newestApp = null), same)
        assertEquals("The helper on the Mac is 0.3.4 (build 220), built from bbbbbbb. No newer one is released.", Says.helperRelease(same))
        assertEquals("No app is released.", Says.appRelease(same, "0.1.0", "a18c304"))

        // A newer helper is released, and an app.
        val newer = assertNotNull(reply("updatesWithANewerHelperAndAnApp", replies).releases)
        assertEquals(
            Releases(
                "2026-12-21T16:42:05.120Z", Releases.Release("0.3.3", 210, "34e1f07"), newest, helperNewer = true,
                newestApp = Releases.Release("0.2.0", 12, "1234abc", "2026-12-21T15:42:05.120Z"),
            ),
            newer,
        )
        assertEquals(Releases.Standing.Newer, newer.app("0.1.0", "a18c304"))
        assertEquals(Releases.Standing.Same, newer.app("0.2.0", "1234abc"))

        val off = assertNotNull(reply("refusedUpdatesOff", replies).error)
        assertEquals(Errors.UPDATES_OFF, off.code)
        assertEquals("The check for updates is turned off at the Mac.", Says.noReleases(off))
        val limited = assertNotNull(reply("refusedUpdatesUnavailable", replies).error)
        assertEquals(Errors.UPDATES_UNAVAILABLE, limited.code)
        assertEquals(1200, limited.retryAfter)
        assertEquals("The releases were asked for too often from this network. They can be looked for again within the hour.", Says.noReleases(limited))
    }

    /** What the helper has since Dec 25, 2026: what Music plays next, and the passcode by which Music comes to say it. */
    private fun checkUpNext(replies: Map<String, JsonObject>) {
        // A track that was put next, one that follows, and one Music picked. Of the last only the names are known.
        val listing = assertNotNull(reply("upNext", replies).upNext)
        assertEquals(
            UpNextListing(
                listOf(
                    UpNextLine("Take Five", "The Dave Brubeck Quartet", "Time Out", 324.5, "cover-193085545", UpNextPart.PutNext),
                    UpNextLine("So What", "Miles Davis", "Kind of Blue", 562.0),
                    UpNextLine("Moanin'", "Art Blakey", part = UpNextPart.Autoplay),
                ),
                more = true,
                fromMusic = true,
            ),
            listing,
        )
        assertEquals(1, listing.place("Take Five", "The Dave Brubeck Quartet"))
        assertEquals("Take Five", Says.comes(listing, null))
        assertEquals(
            listOf("Put next", "Take Five", "Then", "So What", "Autoplay", "Moanin'", Says.MORE_UP_NEXT),
            UpNextPage.rows(listing).map {
                when (it) {
                    is UpNextRow.Line -> it.line.title
                    is UpNextRow.Title -> it.title
                    is UpNextRow.Note -> it.words
                    is UpNextRow.Last -> it.words
                }
            },
        )
        val nothing = assertNotNull(reply("upNextWithNothing", replies).upNext)
        assertEquals(UpNextListing(emptyList()), nothing)
        assertEquals(UpNextInstead("Nothing comes after this track."), UpNextPage.instead(nothing, null))

        val unavailable = assertNotNull(reply("refusedUpNextUnavailable", replies).error)
        assertEquals(Errors.UP_NEXT_UNAVAILABLE, unavailable.code)
        assertEquals("Music did not say what plays next.", unavailable.message)
        assertEquals(Errors.MUSIC_NOT_PAIRED, assertNotNull(reply("refusedMusicNotPaired", replies).error).code)

        assertEquals(Passcode(open = true, digits = "4821", name = "RateCue Remote", seconds = 300), reply("musicPairing", replies).passcode)
        assertEquals(Passcode(open = false, added = true), reply("musicPairingAdded", replies).passcode)
    }

    /** What the helper has since Dec 24, 2026: artists found in Apple Music, an artist's albums, and the library searched for albums and artists. */
    private fun checkArtistsAndTheLibrarySearched(replies: Map<String, JsonObject>, timeOut: ItemReference) {
        val brubeck = reference("source" to "catalogArtist", "artistId" to 20425617)
        val found = Entry(EntryKind.Artist, "The Dave Brubeck Quartet", "", genre = "Jazz", item = brubeck)
        assertEquals(listOf(found), reply("searchArtists", replies).results)
        // An artist of Apple Music has its genre where one of the library has how many albums it has. A tap opens it, and nothing plays it.
        assertEquals("Jazz", Says.under(found))
        assertEquals("", Says.beside(found))
        assertTrue(found.opens)
        assertFalse(found.canPlayNext)

        val timeOutListed = Entry(EntryKind.Album, "Time Out", "The Dave Brubeck Quartet", trackCount = 7, artwork = "cover-193085545", item = timeOut)
        // An artist has no cover, and nothing of the library has one.
        assertEquals(null, found.artwork)
        assertTrue(reply("searchLibrary", replies).results.orEmpty().all { it.artwork == null })
        assertEquals(ArtistListing("The Dave Brubeck Quartet", brubeck, listOf(timeOutListed)), reply("artist", replies).artist)
        // Each album is as a search for albums gives it, and so it opens as one does.
        assertEquals(reply("searchAlbums", replies).results, reply("artist", replies).artist?.albums)

        // What the library has is found as its lists give it: with the references that open it.
        val listedAlbum = assertNotNull(reply("libraryAlbumsOfAnArtist", replies).library).page.lines.single()
        assertEquals(listOf(listedAlbum), reply("searchLibraryAlbums", replies).results)
        val listedArtist = assertNotNull(reply("libraryArtists", replies).library).page.lines[1]
        assertEquals(listOf(listedArtist), reply("searchLibraryArtists", replies).results)
        assertEquals("1 album", Says.under(listedArtist))
    }

    private fun checkHome(replies: Map<String, JsonObject>) {
        val kindOfBlue = HomeLine(HomeKind.Album, "Kind of Blue", "Miles Davis", 5, reference("source" to "catalog", "albumId" to 268443092))
        val blueTrain = HomeLine(HomeKind.Album, "Blue Train", "John Coltrane", 5, reference("source" to "catalog", "albumId" to 724349101))

        // A station has a reference since helper 0.3.5, of Dec 25, 2026. It is played at a tap, and has no tracks to list.
        val brubeck = HomeLine(HomeKind.Station, "Brubeck and Others", item = reference("source" to "station", "stationId" to "ra.978194965"))
        assertTrue(brubeck.offered)
        assertFalse(brubeck.opens)
        assertNull(brubeck.album)

        // Home as the helper gives it: the lines it plays, each with the reference it is opened and played by.
        val home = assertNotNull(reply("home", replies).home)
        assertEquals(
            listOf(
                HomeSection("Picked for You", lines = listOf(kindOfBlue, brubeck)),
                HomeSection("More Like Kind of Blue", "Because you played Kind of Blue", listOf(blueTrain)),
            ),
            home.sections,
        )
        assertEquals(3, home.lines)
        assertEquals(3, home.offered)
        assertNull(home.note)
        assertEquals(
            Entry(EntryKind.Album, "Kind of Blue", "Miles Davis", trackCount = 5, item = reference("source" to "catalog", "albumId" to 268443092)),
            home.sections[0].lines[0].album,
        )

        // And as a helper set to name what it does not play gives it. Such a line has no reference, and is shown and not offered.
        val named = assertNotNull(reply("homeWithWhatIsNotPlayed", replies).home)
        assertEquals(
            listOf(
                HomeSection(
                    "Picked for You",
                    lines = listOf(
                        kindOfBlue,
                        HomeLine(HomeKind.Playlist, "Late Night Standards", "The Stand-in's Editors"),
                        brubeck,
                    ),
                ),
                HomeSection(
                    "More Like Kind of Blue", "Because you played Kind of Blue",
                    // An album of the listener's own library is an album the helper does not play from Home.
                    listOf(blueTrain, HomeLine(HomeKind.Album, "Somethin' Else", "Cannonball Adderley", 5)),
                ),
            ),
            named.sections,
        )
        assertEquals(5, named.lines)
        assertEquals(3, named.offered)
        val notPlayed = named.sections[1].lines[1]
        assertFalse(notPlayed.offered || notPlayed.opens)
        assertNull(notPlayed.album)

        // The stations kept at the Mac come first, in a section of the helper's own. It is marked `kept`, which the app
        // reads nothing from: the section is shown under its title as any other is.
        val withKept = assertNotNull(reply("homeWithKeptStations", replies).home)
        assertEquals(listOf("Your stations", "Picked for You", "More Like Kind of Blue"), withKept.sections.map { it.title })
        val own = withKept.sections[0]
        assertNull(own.reason)
        assertEquals(listOf("Somebody's Station", "Brubeck and Others"), own.lines.map { it.title })
        assertTrue(own.lines.all { it.kind == HomeKind.Station && it.offered && !it.opens && it.by.isEmpty() && it.trackCount == null })
        assertEquals(brubeck, own.lines[1])
        assertEquals(listOf(kindOfBlue, brubeck), withKept.sections[1].lines)
        assertEquals(5, withKept.lines)
        assertEquals(5, withKept.offered)
        assertNull(withKept.note)
        // A listener's own station has a name that stands for the listener. It is handed back as it came, and written nowhere else.
        val theirs = replies.getValue("homeWithKeptStations").getValue("home").jsonObject.getValue("sections").jsonArray[0]
            .jsonObject.getValue("items").jsonArray[0].jsonObject.getValue("item")
        val asked = kotlinx.serialization.json.Json.parseToJsonElement(Request.Play(assertNotNull(own.lines[0].item)).text(9))
        assertTrue(Fixtures.same(asked.jsonObject.getValue("item"), theirs))

        // And they come alone where Apple Music's part is missing, with why it is missing in a note, which the start page says at its end.
        val alone = assertNotNull(reply("homeWithKeptStationsAlone", replies).home)
        assertEquals(listOf(own), alone.sections)
        assertEquals(2, alone.offered)
        assertEquals("Apple Music's own picks are not here yet: Apple does not know this helper. Nothing is wrong at the Mac.", alone.note)
        val page = StartPage.rows(alone, emptyList(), "Playlists", alone.note, asks = true)
        assertEquals(StartRow.Title("Your stations", null), page.first())
        assertEquals(StartRow.Last(assertNotNull(alone.note), asks = true), page.last())
        assertEquals(4, page.size)

        // Home is off until it is turned on at the Mac, and the helper says where that is done, with no command in its words: a phone breaks one at its hyphens.
        val notAllowed = assertNotNull(reply("refusedHomeNotAllowed", replies).error)
        assertEquals(Errors.HOME_NOT_ALLOWED, notAllowed.code)
        assertEquals("Apple Music's Home is off at the Mac. The helper's setup turns it on there.", notAllowed.message)
        assertFalse(notAllowed.unknownRequest)
        val unavailable = assertNotNull(reply("refusedHomeUnavailable", replies).error)
        assertEquals(Errors.HOME_UNAVAILABLE, unavailable.code)
        assertEquals("Apple Music did not answer.", unavailable.message)
        assertNull(reply("refusedHomeUnavailable", replies).home)
    }

    private fun checkTheLibrarysLists(replies: Map<String, JsonObject>) {
        fun part(vararg names: Pair<String, Any>) = reference("source" to "librarySet", *names)

        val artists = assertNotNull(reply("libraryArtists", replies).library)
        assertEquals(LibraryList.Artists, artists.list)
        assertEquals(
            ListPage(
                lines = listOf(
                    Entry(EntryKind.Artist, "The Dave Brubeck Quartet", "", trackCount = 1, albumCount = 1, item = part("artist" to "The Dave Brubeck Quartet")),
                    Entry(EntryKind.Artist, "Miles Davis", "", trackCount = 2, albumCount = 1, item = part("artist" to "Miles Davis")),
                    // The tracks Music has no artist for. The helper lists them last, under no name.
                    Entry(EntryKind.Artist, "", "", trackCount = 1, albumCount = 1, item = part("artist" to "")),
                ),
                count = 3, total = 3, offset = 0, revision = "de94706d886f",
                // Music sorts the quartet without its "The", so it stands under D. The artist with no name stands under the mark for no letter.
                letters = listOf(Letter("D", 0), Letter("M", 1), Letter("#", 2)),
            ),
            artists.page,
        )
        assertEquals(Says.NO_ARTIST, Says.named(artists.page.lines[2]))
        assertEquals("1 album", Says.under(artists.page.lines[1]))
        assertEquals("2 tracks", Says.beside(artists.page.lines[1]))

        val albums = assertNotNull(reply("libraryAlbumsOfAnArtist", replies).library)
        assertEquals(LibraryList.Albums, albums.list)
        val kindOfBlue = Entry(
            EntryKind.Album, "Kind of Blue", "Miles Davis", trackCount = 2, year = 1959,
            item = part("artist" to "Miles Davis", "album" to "Kind of Blue"),
        )
        assertEquals(
            ListPage(listOf(kindOfBlue), count = 1, total = 1, offset = 0, revision = "de94706d886f", letters = listOf(Letter("K", 0))),
            albums.page,
        )
        assertEquals("Miles Davis — 1959", Says.under(kindOfBlue))
        assertTrue(kindOfBlue.opens)

        val genres = assertNotNull(reply("libraryGenres", replies).library)
        assertEquals(LibraryList.Genres, genres.list)
        assertEquals(
            listOf(Entry(EntryKind.Genre, "Jazz", "", trackCount = 3, albumCount = 2, item = part("genre" to "Jazz"))),
            genres.page.lines,
        )
        assertEquals(listOf(Letter("J", 0)), genres.page.letters)

        val soWhat = Entry(
            EntryKind.Song, "So What", "Miles Davis", album = "Kind of Blue", trackNumber = 1, discNumber = 1, duration = 562.0,
            item = reference("source" to "library", "libraryId" to "00000000000000A1"),
        )
        val blueInGreen = Entry(
            EntryKind.Song, "Blue in Green", "Miles Davis", album = "Kind of Blue", trackNumber = 3, discNumber = 1, duration = 337.0,
            item = reference("source" to "library", "libraryId" to "D1713CFD2CF13A31"),
        )
        val songs = assertNotNull(reply("librarySongsOfAnAlbum", replies).library)
        assertEquals(LibraryList.Songs, songs.list)
        // The songs of one album are in the album's order, and have no letters.
        assertEquals(ListPage(listOf(soWhat, blueInGreen), count = 2, total = 2, offset = 0, revision = "de94706d886f"), songs.page)
        assertFalse(soWhat.opens)

        // A playlist's tracks have no number: their place in the playlist is in the reference, which plays the playlist from there.
        val playlist = assertNotNull(reply("playlist", replies).playlist)
        assertEquals("Evening", playlist.title)
        assertEquals(reference("source" to "playlist", "playlistId" to "00000000000000AB"), playlist.item)
        fun placed(song: Entry, libraryId: String, index: Int) = song.copy(
            trackNumber = null, discNumber = null,
            item = reference("source" to "playlistTrack", "playlistId" to "00000000000000AB", "libraryId" to libraryId, "index" to index),
        )
        assertEquals(
            ListPage(
                listOf(placed(soWhat, "00000000000000A1", 1), placed(blueInGreen, "D1713CFD2CF13A31", 2)),
                count = 2, total = 2, offset = 0,
            ),
            playlist.page,
        )
    }

    private fun checkThePlayingState(state: RemoteState) {
        assertEquals(Stamp.millis("2026-12-21T16:42:05.120Z"), state.atMillis)
        assertEquals(
            RemoteState.Music(running = true, allowed = true, player = Player.Playing, volume = 100, soundCheckLevel = 58, shuffle = false, repeat = MusicRepeat.Off),
            state.music,
        )
        val track = assertNotNull(state.track)
        assertEquals("Take Five", track.title)
        assertEquals("The Dave Brubeck Quartet", track.artist)
        assertEquals("Time Out", track.album)
        assertEquals(328.832, track.duration)
        assertEquals(12.5, track.position)
        assertEquals(state.atMillis, track.positionAtMillis)
        assertTrue(track.fromCatalog)
        assertEquals("track-13976", track.artwork)
        // The star, as the helper says it since 0.3.3.
        assertEquals(false, track.favorite)
        assertEquals(
            RemoteState.Format(
                available = true, text = "96 kHz / 24-bit", rateHz = 96_000, bitDepth = 24, lossy = false, dolbyAtmos = false,
                level = "decoderConfirmed", confirmed = true, certainty = "Confirmed by Music's decoder",
            ),
            state.format,
        )
        assertEquals(RemoteState.Upcoming("prebuffered", 44_100, 16, false), state.next)
        assertEquals(RemoteState.Device(96_000, 24, switching = true, DeviceMatch.Matches, "Device matches the track format"), state.device)
        // How the track was mastered goes with what Music turns it to: it brings one of -11.25 LUFS down by 4.75 dB, to -16.
        assertEquals(RemoteState.Master(loudness = -11.25, truePeak = 0.25, loudestPassage = -8.5), state.master)
        assertEquals("23.2 of 24 bits get through", Loudness.callOut(state))
        assertEquals(
            "Mastered at −11.3 LUFS, with its peaks 11.5 dB above its average and 8.8 dB above its loudest passage. " +
                "Music turns it down to 58%, so by arithmetic 23.2 of its 24 bits reach the device. With Sound Check off, Music does this with stations only.",
            Says.level(state),
        )
        assertEquals(emptyList(), state.notices)
    }

    /** The helper's answers to `lyrics`, and what the page makes of each. The lines in them are made up. */
    @Test
    fun theWordsOfATrackAreRead() {
        val replies = Fixtures.read("replies.json")
        val timed = assertNotNull(reply("lyrics", replies).lyrics)
        assertEquals(
            Lyrics(
                listOf(Lyrics.Line(12.4, "This line is made up"), Lyrics.Line(17.0, ""), Lyrics.Line(26.5, "And so is this one")),
                credit = "Lyrics from LRCLIB", from = LyricsWatch.LRCLIB,
            ),
            timed,
        )
        val sheet = assertNotNull(LyricsSheet.of(timed))
        assertTrue(sheet.isTimed)
        assertEquals("Lyrics from LRCLIB", sheet.credit)
        // Nothing is sung before the first line, nor for the nine seconds before the second.
        assertEquals(listOf("", "This line is made up", "", "And so is this one"), sheet.rows.map { it.text })

        val plain = assertNotNull(reply("lyricsWithoutTimes", replies).lyrics)
        assertEquals(listOf(Lyrics.Line(null, "This line is made up"), Lyrics.Line(null, ""), Lyrics.Line(null, "And so is this one")), plain.lines)
        assertEquals(false, LyricsSheet.of(plain)?.isTimed)

        val none = assertNotNull(reply("lyricsNoneKnown", replies).lyrics)
        assertEquals(Lyrics(emptyList(), from = LyricsWatch.LRCLIB), none)
        assertNull(LyricsSheet.of(none))
        assertEquals(
            Lyrics(emptyList(), credit = "Lyrics from LRCLIB", from = LyricsWatch.LRCLIB, nothingSung = true),
            reply("lyricsNothingSung", replies).lyrics,
        )

        val notAllowed = assertNotNull(reply("refusedLyricsNotAllowed", replies).error)
        assertEquals(Errors.LYRICS_NOT_ALLOWED, notAllowed.code)
        assertNull(notAllowed.retryAfter)
        assertFalse(notAllowed.unknownRequest)
        assertEquals(
            RemoteError(Errors.LYRICS_UNAVAILABLE, "The lyrics could not be looked up just now.", 60),
            reply("refusedLyricsUnavailable", replies).error,
        )
        assertEquals(Errors.WRONG_TRACK, reply("refusedLyricsOfAnotherTrack", replies).error?.code)
    }

    private fun event(name: String, events: Map<String, JsonObject>): Incoming = Messages.read(events.getValue(name).toString())

    @Test
    fun everyExampleEventIsRead() {
        val events = Fixtures.read("events.json")
        assertEquals(
            setOf(
                "bye", "byeRemoved", "playFailed", "playFailedStationIsOn", "playFailedVolumeZero", "playOpening", "playPlaying", "playSkipping",
                "playStarting", "state", "stateMusicCanBeOpened", "stateMusicNotAllowed", "stateMusicNotAnswering", "stateMusicNotRunning",
                "stateMusicDoesNotPlayTheTrack", "stateWithoutRateCue",
            ),
            events.keys,
        )

        assertEquals(Incoming.Bye("stopping"), event("bye", events))
        assertEquals(Incoming.Bye("removed"), event("byeRemoved", events))
        assertEquals(PlayEvent(7, PlayStage.Opening), assertIs<Incoming.Play>(event("playOpening", events)).event)
        assertEquals(PlayEvent(7, PlayStage.Starting), assertIs<Incoming.Play>(event("playStarting", events)).event)
        assertEquals(PlayEvent(7, PlayStage.Skipping, track = 2, of = 3), assertIs<Incoming.Play>(event("playSkipping", events)).event)
        val playing = assertIs<Incoming.Play>(event("playPlaying", events)).event
        assertEquals(PlayEvent(7, PlayStage.Playing), playing)
        assertTrue(playing.ends)

        val failed = assertIs<Incoming.Play>(event("playFailed", events)).event
        assertEquals(PlayStage.Failed, failed.stage)
        assertEquals(Errors.WRONG_TRACK, failed.reason)
        assertEquals(PlayEvent.Left("So What", "Kind of Blue"), failed.playingInstead)
        assertTrue(assertNotNull(failed.message).startsWith("Music started another album"))
        // A station that was on already: Music goes on with it, and the helper says so and names what plays.
        val stationOn = assertIs<Incoming.Play>(event("playFailedStationIsOn", events)).event
        assertEquals(PlayStage.Failed, stationOn.stage)
        assertEquals(Errors.MUSIC_WENT_ON, stationOn.reason)
        assertEquals(PlayEvent.Left("So What", "Kind of Blue"), stationOn.playingInstead)
        assertEquals("Music goes on with what it was playing. It does that when the station chosen is on already.", Says.stage(stationOn))
        assertTrue(stationOn.ends)
        val silent = assertIs<Incoming.Play>(event("playFailedVolumeZero", events)).event
        assertEquals(Errors.MUSIC_VOLUME_ZERO, silent.reason)
        assertNull(silent.playingInstead)

        checkThePlayingState(assertIs<Incoming.State>(event("state", events)).state)

        val withoutRateCue = assertIs<Incoming.State>(event("stateWithoutRateCue", events)).state
        assertEquals(Player.Paused, withoutRateCue.music.player)
        assertEquals(70, withoutRateCue.music.volume)
        assertEquals(true, withoutRateCue.music.shuffle)
        assertEquals(false, withoutRateCue.track?.favorite)
        // Music set to play the one track again and again, which is what the owner heard on Dec 22.
        assertEquals(MusicRepeat.One, withoutRateCue.music.repeat)
        assertFalse(withoutRateCue.format.available)
        assertNull(withoutRateCue.format.text)
        assertNull(withoutRateCue.next)
        assertNull(withoutRateCue.device)
        assertEquals(listOf(Notices.MUSIC_VOLUME_BELOW_FULL, Notices.RATECUE_NOT_RUNNING), withoutRateCue.notices)
        assertEquals("Take Five", withoutRateCue.track?.title)
        assertNull(withoutRateCue.master)

        // Music stands at a track that it came to by itself and does not play. Any other state leaves that out.
        val stands = assertIs<Incoming.State>(event("stateMusicDoesNotPlayTheTrack", events)).state
        assertEquals(RemoteState.Standstill("Music came to this track and does not play it. Play goes on to the next one.", over = false), stands.standstill)
        assertEquals(Player.Paused, stands.music.player)
        assertEquals("Take Five", stands.track?.title)
        assertEquals(0.0, stands.track?.position)
        assertNull(withoutRateCue.standstill)

        val notRunning = assertIs<Incoming.State>(event("stateMusicNotRunning", events)).state
        assertFalse(notRunning.music.running)
        assertTrue(notRunning.music.allowed)
        assertNull(notRunning.track)
        assertNull(notRunning.music.volume)
        // A Music that was not read has no shuffle to say and no repeat, and the state leaves them out.
        assertNull(notRunning.music.shuffle)
        assertNull(notRunning.music.repeat)
        // An older helper says no more of a Music that is closed, and the app has no button for it.
        assertFalse(notRunning.music.canOpen)

        val canBeOpened = assertIs<Incoming.State>(event("stateMusicCanBeOpened", events)).state
        assertFalse(canBeOpened.music.running)
        assertTrue(canBeOpened.music.canOpen)
        assertEquals("Music is not open on the Mac.", Says.noTrack(canBeOpened))
        // And the state that follows once macOS has opened it, until Music has answered a look.
        val notAnswering = assertIs<Incoming.State>(event("stateMusicNotAnswering", events)).state
        assertTrue(notAnswering.music.running)
        assertFalse(notAnswering.music.canOpen)
        assertEquals(Says.MUSIC_STARTING, Says.noTrack(notAnswering, sinceClosed = 300))
        assertEquals("Music is not answering the helper.", Says.noTrack(notAnswering))

        val notAllowed = assertIs<Incoming.State>(event("stateMusicNotAllowed", events)).state
        assertTrue(notAllowed.music.running)
        assertFalse(notAllowed.music.allowed)
        assertNull(notAllowed.track)
        assertNull(notAllowed.music.shuffle)
        assertNull(notAllowed.music.repeat)
    }

    @Test
    fun theHelpersCommitIsReadFromItsHelloWhenItIsOneWordOfFortyCharactersAtTheMost() {
        fun read(commit: String) = assertIs<Incoming.Reply>(Messages.read("""{"id":1,"ok":true,"helper":"0.2.0"$commit,"protocols":[0]}""")).commit
        assertEquals("77c95fa", read(""","commit":"77c95fa""""))
        assertEquals("77c95fa-dirty", read(""","commit":"77c95fa-dirty""""))
        // One word is kept as it came. For a few hours the helper's build named a commit with a tag before it.
        assertEquals("v0.2.0-3-g77c95fa", read(""","commit":"v0.2.0-3-g77c95fa""""))
        assertEquals("a".repeat(40), read(""","commit":"${"a".repeat(40)}""""))
        // A helper whose build does not say leaves it out. Nothing else is shown as a commit.
        assertNull(read(""))
        assertNull(read(""","commit":"""""))
        assertNull(read(""","commit":"${"a".repeat(41)}""""))
        assertNull(read(""","commit":"77c95fa and more""""))
        assertNull(read(""","commit":"77c95fa\n""""))
        assertNull(read(""","commit":7"""))
        assertNull(read(""","commit":true"""))
    }

    @Test
    fun musicsRepeatIsReadInItsThreeWordsAndWrittenInThem() {
        fun read(music: String) = assertIs<Incoming.State>(Messages.read("""{"type":"state","music":{"running":true,"allowed":true,"player":"playing"$music}}""")).state.music.repeat
        assertEquals(MusicRepeat.Off, read(""","repeat":"off""""))
        assertEquals(MusicRepeat.One, read(""","repeat":"one""""))
        assertEquals(MusicRepeat.All, read(""","repeat":"all""""))
        // A helper built before the state said it leaves it out, and a word this build does not know says nothing. Neither is taken for off.
        assertNull(read(""))
        assertNull(read(""","repeat":"sometimes""""))
        assertNull(read(""","repeat":true"""))

        for (mode in MusicRepeat.entries) {
            val written = kotlinx.serialization.json.Json.parseToJsonElement(Request.Repeat(mode).text(9))
            val wanted = buildJsonObject {
                put("id", 9)
                put("type", "repeat")
                put("mode", mode.wire)
            }
            assertTrue(Fixtures.same(wanted, written), "repeat is written as ${Request.Repeat(mode).text(9)}")
        }
    }

    @Test
    fun aMessageOfALaterVersionIsReadAsFarAsItIsUnderstood() {
        val state = Fixtures.read("events.json").getValue("state")
        val later = JsonObject(state + ("notKnownYet" to JsonPrimitive(true)) + ("format" to JsonObject(
            (state.getValue("format") as JsonObject) + ("alsoNew" to JsonPrimitive("x")),
        )))
        checkThePlayingState(assertIs<Incoming.State>(Messages.read(later.toString())).state)
        assertIs<Incoming.Unread>(Messages.read("""{"type":"dance"}"""))
        assertIs<Incoming.Unread>(Messages.read("not JSON"))
        assertIs<Incoming.Unread>(Messages.read("[1, 2]"))
        // A player state this build does not know is not taken for playing or for stopped.
        val other = assertIs<Incoming.State>(Messages.read("""{"type":"state","music":{"running":true,"allowed":true,"player":"rewinding"}}"""))
        assertEquals(Player.Other, other.state.music.player)
        // A helper built before the state said Music's shuffle leaves it out, and that is not taken for off.
        assertNull(other.state.music.shuffle)
        assertNull(other.state.music.repeat)

        // The star of the track that plays, as Music has it.
        fun track(more: String) = assertNotNull(
            assertIs<Incoming.State>(
                Messages.read("""{"type":"state","music":{"running":true,"allowed":true,"player":"playing"},"track":{"title":"t","artist":"a","album":"b","artwork":"track-4102"$more}}"""),
            ).state.track,
        )
        assertEquals(true, track(""","favorite":true""").favorite)
        assertEquals(false, track(""","favorite":false""").favorite)
        // A helper built before the star leaves it out, and so does one whose Music did not say. That is not taken for no favorite.
        assertNull(track("").favorite)
        // A word where true or false belongs is not read as either.
        assertNull(track(""","favorite":"true"""").favorite)
        assertEquals("track-4102", track(""","favorite":"true"""").artwork)
    }
}
