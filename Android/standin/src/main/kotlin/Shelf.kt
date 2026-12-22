// SPDX-License-Identifier: GPL-3.0-only
package org.ratecue.remote.standin

import java.text.Normalizer

/**
 * What the made-up Mac has to choose from: a few albums that stand for Apple Music's catalog, and
 * the listener's own library and playlists.
 *
 * The albums are real ones, and their tracks are named as the albums name them. Everything else is
 * invented: the identifiers, the formats, which track is not streamed, and what the library and
 * the playlists hold. The lengths are near the real ones and no more than that.
 */
object Shelf {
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
    )

    class Album(val albumId: Int, val title: String, val artist: String, val tracks: List<Track>)

    /** A track of the listener's library, by Music's lasting identifier for it: 16 hexadecimal digits. */
    class Owned(
        val persistentId: String,
        val title: String,
        val artist: String,
        val album: String,
        val duration: Double,
        val rateHz: Int,
        val bitDepth: Int?,
    )

    class Playlist(val persistentId: String, val title: String, val tracks: List<Owned>)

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

    val catalog = listOf(timeOut, kindOfBlue, blueTrain, getzGilberto, bitchesBrew)

    private fun owned(album: Album, first: Long) = album.tracks.filter { it.streamable }.mapIndexed { at, track ->
        Owned(hex(first + at), track.title, album.artist, album.title, track.duration, track.rateHz, track.bitDepth)
    }

    private fun hex(number: Long) = number.toString(16).uppercase().padStart(16, '0')

    private val ownedTimeOut = owned(timeOut, 0x5A3C_91E0_0000_1000)
    private val ownedKindOfBlue = owned(kindOfBlue, 0x5A3C_91E0_0000_2000).map {
        // The identifier the protocol's own example has for this track.
        if (it.title == "Blue in Green") Owned("D1713CFD2CF13A31", it.title, it.artist, it.album, it.duration, it.rateHz, it.bitDepth) else it
    }
    private val ownedGetzGilberto = owned(getzGilberto, 0x5A3C_91E0_0000_3000)

    /** Two tracks that are in no catalog: a made-up recording of the listener's own. */
    private val ownedTape = listOf(
        Owned(hex(0x5A3C_91E0_0000_4000), "Evening Rain", "The Harbor Trio", "Live at the Boathouse", 371.0, 44_100, 16),
        Owned(hex(0x5A3C_91E0_0000_4001), "First Light", "The Harbor Trio", "Live at the Boathouse", 298.0, 44_100, 16),
    )

    val library = ownedTimeOut + ownedKindOfBlue + ownedGetzGilberto + ownedTape

    /** The last has no tracks: Music does not start playing one of those. */
    val playlists = listOf(
        Playlist("00000000000000AB", "Evening", ownedKindOfBlue + ownedTimeOut),
        Playlist("00000000000000AC", "Sunday Morning", ownedGetzGilberto),
        Playlist("00000000000000AD", "From the Boathouse", ownedTape),
        Playlist("00000000000000AE", "Not Yet Filled", emptyList()),
    )

    fun album(albumId: Int): Album? = catalog.firstOrNull { it.albumId == albumId }

    fun owned(persistentId: String): Owned? = library.firstOrNull { it.persistentId == persistentId }

    fun playlist(persistentId: String): Playlist? = playlists.firstOrNull { it.persistentId == persistentId }

    /** The catalog's songs that have every word of `text` in their title, their artist or their album. */
    fun songs(text: String, limit: Int): List<Pair<Album, Track>> =
        catalog.flatMap { album -> album.tracks.map { album to it } }
            .filter { (album, track) -> has(text, track.title, album.artist, album.title) }
            .take(limit)

    fun albums(text: String, limit: Int): List<Album> = catalog.filter { has(text, it.title, it.artist) }.take(limit)

    fun owned(text: String, limit: Int): List<Owned> = library.filter { has(text, it.title, it.artist, it.album) }.take(limit)

    /** True when every word of `text` is in one of `places`, whatever the case and the accents. */
    private fun has(text: String, vararg places: String): Boolean {
        val where = plain(places.joinToString(" "))
        return plain(text).split(' ').filter { it.isNotEmpty() }.all { it in where }
    }

    private fun plain(text: String): String =
        Normalizer.normalize(text.lowercase(), Normalizer.Form.NFD).filter { Character.getType(it) != Character.NON_SPACING_MARK.toInt() }
            .replace(Regex("\\s+"), " ")
}
