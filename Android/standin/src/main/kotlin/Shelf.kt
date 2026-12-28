// SPDX-License-Identifier: GPL-3.0-only
package org.ratecue.remote.standin

import java.text.Normalizer

/**
 * What the made-up Mac has to choose from: a few albums that stand for Apple Music's catalog, and
 * the listener's own library and playlists.
 *
 * The albums are real ones, and their tracks are named as the albums name them. Everything else is
 * invented: the singles beside them and the album in two editions, the identifiers, the formats,
 * which track is not streamed, and what the library and the playlists hold. The lengths are near the real ones and no
 * more than that. The years, the genres and the composers in the library are there to be listed,
 * as recalled, and not to be relied on.
 */
object Shelf {
    /** The protocol's words for a track Music goes past. */
    const val UNTICKED = "unticked"
    const val NO_FILE = "noFile"

    /** The protocol's words for the original of a song or an album that has explicit words in it, and for the one without them. */
    const val EXPLICIT = "explicit"
    const val CLEAN = "clean"

    /** `bitDepth` is null for a lossy stream, and `atmos` names such a stream as Dolby Atmos. */
    class Track(
        val trackId: Int,
        val number: Int,
        val title: String,
        val duration: Double,
        val rateHz: Int,
        val bitDepth: Int?,
        val atmos: Boolean = false,
        val disc: Int = 1,
        /** False for a track Apple Music lists and does not stream. */
        val streamable: Boolean = true,
        /** The protocol's word for a track that is one of two editions, [EXPLICIT] or [CLEAN]. Null for any other. */
        val edition: String? = null,
    )

    class Album(val albumId: Int, val title: String, val artist: String, val tracks: List<Track>, val edition: String? = null)

    /**
     * A track of the listener's library, by Music's lasting identifier for it: 16 hexadecimal
     * digits. After its format comes what else Music has to list a track by, empty or 0 where it
     * has none.
     */
    data class Owned(
        val persistentId: String,
        val title: String,
        val artist: String,
        val album: String,
        val duration: Double,
        val rateHz: Int,
        val bitDepth: Int?,
        val albumArtist: String = "",
        val genre: String = "",
        val composer: String = "",
        val trackNumber: Int = 0,
        val discNumber: Int = 0,
        val year: Int = 0,
        /** True for a track of an album Music holds as a compilation. */
        val compilation: Boolean = false,
        /** Why Music goes past the track in a list, in the protocol's word: `unticked` or `noFile`. Null for a track it plays. */
        val passedOver: String? = null,
    )

    /** `takesTracks` is false for a playlist Music fills by a rule of its own, which nobody adds a track to. */
    class Playlist(val persistentId: String, val title: String, val tracks: List<Owned>, val takesTracks: Boolean = true)

    /** Builds an album whose tracks are numbered in order and share a format. */
    private fun album(
        albumId: Int, title: String, artist: String, firstTrackId: Int, rateHz: Int, bitDepth: Int?,
        vararg tracks: Pair<String, Double>,
    ) = Album(albumId, title, artist, tracks.mapIndexed { at, (name, length) -> Track(firstTrackId + at, at + 1, name, length, rateHz, bitDepth) })

    /**
     * The album the stand-in starts with. The formats are made up, one of each kind, so that every
     * form the screen has to show comes by when the album is played through.
     */
    val timeOut = Album(
        193_085_545, "Time Out", "The Dave Brubeck Quartet",
        listOf(
            Track(193_085_788, 1, "Blue Rondo à la Turk", 404.0, 192_000, 24),
            Track(193_085_789, 2, "Strange Meadow Lark", 442.0, 96_000, 24),
            Track(193_085_790, 3, "Take Five", 328.832, 96_000, 24),
            Track(193_085_791, 4, "Three to Get Ready", 324.0, 44_100, 16),
            Track(193_085_792, 5, "Kathy's Waltz", 288.0, 48_000, 24),
            Track(193_085_793, 6, "Everybody's Jumpin'", 263.0, 44_100, null),
            Track(193_085_794, 7, "Pick Up Sticks", 256.0, 48_000, null, atmos = true),
        ),
    )

    private val kindOfBlue = album(
        268_443_092, "Kind of Blue", "Miles Davis", 268_443_097, 192_000, 24,
        "So What" to 562.0, "Freddie Freeloader" to 586.0, "Blue in Green" to 337.0, "All Blues" to 693.0, "Flamenco Sketches" to 566.0,
    )

    private val blueTrain = album(
        724_349_101, "Blue Train", "John Coltrane", 724_349_110, 96_000, 24,
        "Blue Train" to 643.0, "Moment's Notice" to 550.0, "Locomotion" to 434.0, "I'm Old Fashioned" to 478.0, "Lazy Bird" to 427.0,
    )

    /** Its second track is the one the stand-in says Apple Music does not stream. */
    private val getzGilberto = Album(
        1_440_857_781, "Getz/Gilberto", "Stan Getz & João Gilberto",
        listOf(
            "The Girl from Ipanema" to 324.0, "Doralice" to 166.0, "Para Machucar Meu Coração" to 305.0, "Desafinado" to 255.0,
            "Corcovado (Quiet Nights of Quiet Stars)" to 256.0, "Só Danço Samba" to 225.0, "O Grande Amor" to 327.0, "Vivo Sonhando" to 184.0,
        ).mapIndexed { at, (name, length) -> Track(1_440_857_790 + at, at + 1, name, length, 44_100, 24, streamable = at != 1) },
    )

    /** Two discs, so that a track's number alone does not place it. */
    private val bitchesBrew = Album(
        204_089_515, "Bitches Brew", "Miles Davis",
        listOf(
            Track(204_089_520, 1, "Pharaoh's Dance", 1_204.0, 44_100, 16, disc = 1),
            Track(204_089_521, 2, "Bitches Brew", 1_620.0, 44_100, 16, disc = 1),
            Track(204_089_522, 1, "Spanish Key", 1_054.0, 44_100, 16, disc = 2),
            Track(204_089_523, 2, "John McLaughlin", 266.0, 44_100, 16, disc = 2),
            Track(204_089_524, 3, "Miles Runs the Voodoo Down", 844.0, 44_100, 16, disc = 2),
            Track(204_089_525, 4, "Sanctuary", 654.0, 44_100, 16, disc = 2),
        ),
    )

    /**
     * Three singles of one name by three made-up artists, as a search of the real catalog often
     * finds them one under the other. A single has its song's name, so that the title and the album
     * of a track do not say whose it is.
     */
    private val singles = listOf("The Tin Lanterns", "Marlow Street Band", "Quay Lane Players").mapIndexed { at, artist ->
        album(900_100_010 + 10 * at, "Slow Tide - Single", artist, 900_100_011 + 10 * at, 44_100, 16, "Slow Tide" to 187.0 + 21 * at)
    }

    /**
     * A made-up album in two editions of one name, as Apple Music has many. The original has a
     * track more. One track of it has no explicit words, and is marked in neither.
     */
    private val plainSpoken = listOf(EXPLICIT, CLEAN).mapIndexed { at, edition ->
        val first = 900_200_011 + 100 * at
        val tracks = listOf("Say It Plain" to 214.0, "Kettle Song" to 187.0, "No Manners" to 241.0, "Last Orders" to 176.0)
        Album(
            900_200_010 + 100 * at, "Plain Spoken", "The Tin Lanterns",
            tracks.dropLast(at).mapIndexed { place, (name, length) ->
                Track(first + place, place + 1, name, length, 44_100, 16, edition = edition.takeIf { name != "Kettle Song" })
            },
            edition,
        )
    }

    /** A made-up single that there is only with its explicit words. The second title is as long as titles with guests in them get. */
    private val rudeAwakening = Album(
        900_200_310, "Rude Awakening - Single", "Marlow Street Band",
        listOf("Rude Awakening" to 203.0, "Rude Awakening (feat. The Tin Lanterns, Ada Quill & The Harbor Street Choir) [Extended Version]" to 412.0)
            .mapIndexed { at, (title, length) -> Track(900_200_311 + at, at + 1, title, length, 44_100, 24, edition = EXPLICIT) },
        EXPLICIT,
    )

    var catalog = listOf(timeOut, kindOfBlue, blueTrain, getzGilberto, bitchesBrew) + singles + plainSpoken + rudeAwakening
        private set

    /** The album Music has as the stand-in begins. */
    val first: Album get() = catalog.first()

    /**
     * How many tracks an album's line counts. That of "Blue Train" counts two more than the album has
     * songs, as a line does that counts music videos too. That of "Bitches Brew" counts more than the
     * 200 that Apple's search service gives of an album at most, and the album comes short of them.
     */
    fun counted(album: Album): Int = album.tracks.size + when {
        album === blueTrain -> 2
        album === bitchesBrew -> 200
        else -> 0
    }

    /** The album the stand-in says the search service gave no cover for: its lines name none. */
    val noCoverNamed = setOf(getzGilberto.albumId)

    /** The album whose cover is named and is not to be had: Apple's image host gives none for it. */
    val noCoverAtTheHost = setOf(bitchesBrew.albumId)

    /** The library's copy of an album of the catalog: what Apple Music streams of it, numbered as the album numbers it. */
    private fun owned(album: Album, first: Long, genre: String, year: Int, composer: (Track) -> String = { "" }) =
        album.tracks.filter { it.streamable }.mapIndexed { at, track ->
            Owned(
                hex(first + at), track.title, album.artist, album.title, track.duration, track.rateHz, track.bitDepth,
                genre = genre, composer = composer(track), trackNumber = track.number, discNumber = track.disc, year = year,
            )
        }

    private fun hex(number: Long) = number.toString(16).uppercase().padStart(16, '0')

    private val ownedTimeOut = owned(timeOut, 0x5A3C_91E0_0000_1000, "Jazz", 1959) { if (it.title == "Take Five") "Paul Desmond" else "Dave Brubeck" }
    private val ownedKindOfBlue = owned(kindOfBlue, 0x5A3C_91E0_0000_2000, "Jazz", 1959) { "Miles Davis" }.map {
        // The identifier the protocol's own example has for this track.
        if (it.title == "Blue in Green") it.copy(persistentId = "D1713CFD2CF13A31") else it
    }

    /** No composer is given for these, so that they are under none. */
    private val ownedGetzGilberto = owned(getzGilberto, 0x5A3C_91E0_0000_3000, "Bossa Nova", 1964)

    /**
     * Two tracks that are in no catalog: a made-up recording of the listener's own, with no genre.
     * The second track's artist is not the album's, and Music lists the album under the album's.
     */
    private val ownedTape = listOf(
        Owned(hex(0x5A3C_91E0_0000_4000), "Evening Rain", "The Harbor Trio", "Live at the Boathouse", 371.0, 44_100, 16, trackNumber = 1, year = 2019),
        Owned(
            hex(0x5A3C_91E0_0000_4001), "First Light", "The Harbor Trio and Friends", "Live at the Boathouse", 298.0, 44_100, 16,
            albumArtist = "The Harbor Trio", trackNumber = 2, year = 2019,
        ),
    )

    /**
     * A made-up compilation, which Music lists as one album under "Various Artists". The genre of
     * its second track differs from the others' only in a capital, and is the same genre.
     *
     * Its second track is not ticked, and Music has no file for its third. Music goes past both
     * when it plays a list they are in.
     */
    private val ownedCompilation = listOf(
        Owned(hex(0x5A3C_91E0_0000_5000), "Ferry Song", "Marlow Street Band", "Songs from the Quay", 204.0, 44_100, 16, genre = "Folk", trackNumber = 1, year = 2021, compilation = true),
        Owned(
            hex(0x5A3C_91E0_0000_5001), "Night Crossing", "The Tin Lanterns", "Songs from the Quay", 251.0, 44_100, 16,
            genre = "folk", trackNumber = 2, year = 2021, compilation = true, passedOver = UNTICKED,
        ),
        Owned(
            hex(0x5A3C_91E0_0000_5002), "Low Water", "Quay Lane Players", "Songs from the Quay", 187.0, 44_100, 16,
            genre = "Folk", trackNumber = 3, year = 2022, compilation = true, passedOver = NO_FILE,
        ),
    )

    /** A made-up recording that Music has no artist and no album for. */
    private val ownedNameless = Owned(hex(0x5A3C_91E0_0000_6000), "Rehearsal Take", "", "", 143.0, 44_100, 16)

    var library = ownedTimeOut + ownedKindOfBlue + ownedGetzGilberto + ownedTape + ownedCompilation + ownedNameless
        private set

    /**
     * More of a made-up library, for lists longer than a page: 30 invented groups, each with three
     * albums of eight tracks. The albums are numbered so that a 10 has to come after a 2, one title
     * has an accent, and a third of the groups begin with an article.
     *
     * With more than those 720 asked for, as many further groups follow as are needed. Their names
     * and their titles begin with every letter, as in the library of a listener of many years.
     */
    fun large(tracks: Int = LARGE): List<Owned> {
        val woods = listOf("Amber", "Birch", "Cedar", "Dune", "Ember", "Fern")
        val groups = listOf("Quartet", "Assembly", "Collective", "Ensemble", "Players")
        val pieces = listOf("Aubade", "Étude", "Nocturne", "Prelude", "Reverie", "Study", "Waltz", "Zephyr")
        val genres = listOf("Chamber", "Ambient", "Jazz")
        val made = ArrayList<Owned>()
        var number = 0x7B00_0000_0000_0000
        fun add(names: List<String>, title: (group: String, piece: String) -> String) {
            for ((at, name) in names.withIndex()) {
                val artist = if (at % 3 == 0) "The $name" else name
                for ((volume, year) in listOf(1 to 2001, 2 to 2004, 10 to 2019)) {
                    for ((place, piece) in pieces.withIndex()) {
                        made.add(
                            Owned(
                                hex(number++), title(name, "$piece No. $volume"), artist, "Volume $volume", 180.0 + 7 * place, 44_100, 16,
                                genre = genres[at % genres.size], composer = if (at % 2 == 0) name else "", trackNumber = place + 1, year = year,
                            ),
                        )
                    }
                }
            }
        }
        add(woods.flatMap { wood -> groups.map { "$wood $it" } }) { _, piece -> piece }
        var round = 1
        while (made.size < tracks) {
            round += 1
            add(growing.flatMap { plant -> groups.map { "$plant $it $round" } }) { group, piece -> "${group.substringBefore(' ')} $piece" }
        }
        return made.take(tracks)
    }

    /** Sixty made-up tracks, each of another album: what Music lines up from a long playlist that is shuffled. */
    fun mixed(): List<Owned> = large().chunked(8).withIndex().map { (at, album) -> album[at % album.size] }.let { each -> List(60) { each[it * 37 % each.size] } }

    /** The albums of the library that no catalog has. No search finds their covers, and they have no number in Apple's store. */
    val inNoCatalog = setOf("Live at the Boathouse")

    /**
     * The number that an album of the library has in Apple's store, as Music's own Remote service
     * gives it with each track. It is the catalog's for an album that is here in both, and made up for
     * any other. Null for an album that is in no catalog.
     */
    fun numberInTheStore(artist: String, album: String): Int? {
        if (album.isBlank() || album in inNoCatalog) return null
        catalog.firstOrNull { it.title == album && it.artist == artist }?.let { return it.albumId }
        // A compilation is one album, whoever a track of it is by.
        val whose = if (library.any { it.compilation && it.album == album }) "" else artist
        return 700_000_000 + Math.floorMod("$whose\n$album".hashCode(), 100_000_000)
    }

    /** How many tracks the large library has more than the small one, unless another number is asked for. */
    const val LARGE = 720

    /** What the further groups of a library larger than that are named after: one for each letter. */
    private val growing = listOf(
        "Alder", "Bracken", "Clover", "Dogwood", "Elder", "Foxglove", "Gorse", "Hazel", "Ivy", "Juniper", "Kelp", "Linden", "Maple",
        "Nettle", "Oak", "Poplar", "Quince", "Rowan", "Sorrel", "Thistle", "Umbel", "Vetch", "Willow", "Xylem", "Yarrow", "Zinnia",
    )

    /**
     * The fourth has no tracks: Music does not start playing one of those. The fifth has one track
     * twice, so that a place in it is not the same as a track. The last has two tracks that Music
     * goes past, at its second and third places, so that played from its top it goes from its
     * first place to its fourth. After it comes one that Music fills by a rule, the one playlist
     * here that takes no track.
     */
    var playlists = listOf(
        Playlist("00000000000000AB", "Evening", ownedKindOfBlue + ownedTimeOut),
        Playlist("00000000000000AC", "Sunday Morning", ownedGetzGilberto),
        // A name too long for one line, as a listener's own often is.
        Playlist("00000000000000AD", "From the Boathouse, Late in the Summer", ownedTape),
        Playlist("00000000000000AE", "Not Yet Filled", emptyList()),
        Playlist("00000000000000AF", "Twice Over", listOf(ownedTape[0], ownedCompilation[0], ownedTape[0], ownedNameless)),
        Playlist("00000000000000B0", "Along the Quay", ownedCompilation + ownedTape),
        Playlist("00000000000000B1", "Played This Week", ownedTimeOut, takesTracks = false),
    )
        private set

    /**
     * One line of the made-up Home: an album of the catalog, a station, or something the helper
     * does not play, which has a name here and nothing to play. That is a playlist of Apple
     * Music's, or an album of the listener's own library, which no search finds. A station has
     * Apple Music's name for it in `station`, made up here, and the helper plays it since
     * Dec 25, 2026.
     */
    class Pick(
        val kind: String, val title: String, val by: String = "", val album: Album? = null, val trackCount: Int? = null,
        val station: String? = null,
    )

    private fun station(title: String, id: String) = Pick("station", title, station = id)

    /** One section of the made-up Home, under a title, with what is said under the title where anything is. */
    class Picked(val title: String, val reason: String? = null, val picks: List<Pick>)

    private fun pick(album: Album) = Pick("album", album.title, album.artist, album)

    /**
     * What the made-up Apple Music has picked for the listener. The titles, the playlists and the
     * stations are invented, and one playlist has a name too long for a line. The albums are the
     * catalog's, so that each can be opened and played, but for one, which stands for an album of
     * the library and has no reference. The helper gives the albums and the stations, which it
     * plays, and leaves the rest out, unless it is set to name them.
     */
    var home = listOf(
        Picked(
            "Picked for You",
            picks = listOf(
                pick(kindOfBlue), Pick("playlist", "Late Night Standards", "The Stand-in's Editors"),
                station("Brubeck and Others", "ra.stand-in-brubeck"),
            ),
        ),
        Picked(
            "Played Lately",
            picks = listOf(
                pick(timeOut), pick(getzGilberto),
                Pick("playlist", "Quiet Mornings, a Playlist with a Name Too Long for One Line", "The Stand-in's Editors"),
            ),
        ),
        Picked(
            "More Like Kind of Blue", "Because you played Kind of Blue",
            listOf(pick(blueTrain), pick(bitchesBrew), Pick("album", "Somethin' Else", "Cannonball Adderley", trackCount = 5)),
        ),
        Picked(
            "Stations for You",
            picks = listOf(station("Coltrane and Others", "ra.stand-in-coltrane"), station("Bossa Nova Hours", "ra.stand-in-bossa")),
        ),
    )
        private set

    /** The station kept at the made-up Mac for the remotes: a made-up title and a made-up name of Apple Music's. */
    const val KEPT_STATION_TITLE = "The Stand-in's Station"
    const val KEPT_STATION = "ra.stand-in"

    /**
     * What each station plays: an album of the catalog from its top, since something must sound
     * like a station here. A real station plays what Apple Music picks, track by track.
     */
    var stations: Map<String, Album> = mapOf(
        KEPT_STATION to kindOfBlue,
        "ra.stand-in-brubeck" to timeOut,
        "ra.stand-in-coltrane" to blueTrain,
        "ra.stand-in-bossa" to getzGilberto,
    )
        private set

    /** An artist of the made-up catalog: a number, the name its albums have, and a genre in the service's word. */
    class Artist(val artistId: Int, val name: String, val genre: String)

    /** The catalog's artists, each as its albums name it. The numbers and the genre are made up. */
    val artists: List<Artist> get() = catalog.map { it.artist }.distinct().mapIndexed { at, name -> Artist(20_425_617 + at, name, "Jazz") }

    /** Puts the music of a file here in place of all of this. It is for before a helper is made, which begins with what is here then. */
    fun fill(music: MusicFile) {
        catalog = music.albums
        library = music.library
        playlists = music.playlists
        home = music.home
        stations = music.stations + (KEPT_STATION to music.albums.first())
    }

    fun artist(artistId: Int): Artist? = artists.firstOrNull { it.artistId == artistId }

    /** The catalog's artists that have every word of `text` in their name. */
    fun artists(text: String, limit: Int): List<Artist> = artists.filter { has(text, it.name) }.take(limit)

    /** An artist's albums, in the catalog's order. */
    fun albumsBy(artist: Artist): List<Album> = catalog.filter { it.artist == artist.name }

    fun album(albumId: Int): Album? = catalog.firstOrNull { it.albumId == albumId }

    fun playlist(persistentId: String): Playlist? = playlists.firstOrNull { it.persistentId == persistentId }

    /**
     * The catalog's songs that have every word of `text` in their title, their artist or their album.
     * Apple's public search leaves out every explicit one, and has the clean edition where there is
     * one: so it was found on Dec 26, 2026. With `originals` they are there as a helper has them that
     * looks for them by itself: each in the place of its clean edition, which goes to the end.
     */
    fun songs(text: String, limit: Int, originals: Boolean): List<Pair<Album, Track>> {
        val found = catalog.flatMap { album -> album.tracks.map { album to it } }.filter { (album, track) -> has(text, track.title, album.artist, album.title) }
        if (!originals) return found.filter { (_, track) -> track.edition != EXPLICIT }.take(limit)
        val (clean, others) = found.partition { (album, track) ->
            track.edition == CLEAN && found.any { (other, one) -> one.edition == EXPLICIT && one.title == track.title && other.title == album.title && other.artist == album.artist }
        }
        return (others + clean).take(limit)
    }

    /** The catalog's albums, in the same way. */
    fun albums(text: String, limit: Int, originals: Boolean): List<Album> {
        val found = catalog.filter { has(text, it.title, it.artist) }
        if (!originals) return found.filter { it.edition != EXPLICIT }.take(limit)
        val (clean, others) = found.partition { album -> album.edition == CLEAN && found.any { it.edition == EXPLICIT && it.title == album.title && it.artist == album.artist } }
        return (others + clean).take(limit)
    }

    /**
     * The tracks among `among` that have every word of `text` in their title, their artist or their
     * album: a search of the library by a helper that had Music do it. One built since is answered
     * for by `Index.songs`.
     */
    fun owned(text: String, limit: Int, among: List<Owned> = library): List<Owned> =
        among.filter { has(text, it.title, it.artist, it.album) }.take(limit)

    /** True when every word of `text` is in one of `places`, whatever the case and the accents. */
    private fun has(text: String, vararg places: String): Boolean {
        val where = plain(places.joinToString(" "))
        return plain(text).split(' ').filter { it.isNotEmpty() }.all { it in where }
    }

    private fun plain(text: String): String =
        Normalizer.normalize(text.lowercase(), Normalizer.Form.NFD).filter { Character.getType(it) != Character.NON_SPACING_MARK.toInt() }
            .replace(Regex("\\s+"), " ")
}
