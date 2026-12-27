// SPDX-License-Identifier: GPL-3.0-only
package org.ratecue.remote.core

import kotlinx.serialization.json.JsonObject

/** What a line of a list is. A kind this build does not know is left out of the list. */
enum class EntryKind { Song, Album, Playlist, Artist, Genre, Composer }

/**
 * Why Music goes past a track when it plays the list the track is in. A helper built before
 * Dec 24, 2026 says it of no track.
 */
enum class PassedOver {
    /** The track's tick is off in Music's library. Chosen by itself it is sent to Music like any other. */
    Unticked,

    /** Music holds the track as a file and has no file for it. The helper sends Music nothing for it, and says so. */
    NoFile;

    companion object {
        /** Null for a track Music plays, and for a word this build does not know: such a track is shown like any other. */
        fun of(word: String?): PassedOver? = when (word) {
            "unticked" -> Unticked
            "noFile" -> NoFile
            else -> null
        }
    }
}

/**
 * Which of two editions a song or an album of Apple Music's is, as Apple marks them: the original
 * with explicit words in it, or the clean one that they were taken out of. The two have one name.
 * Most of what Apple Music has is neither.
 */
enum class Edition(val wire: String) {
    Explicit("explicit"),
    Clean("clean");

    companion object {
        /** Null for a word this build does not know, and for none. */
        fun of(word: String?): Edition? = entries.firstOrNull { it.wire == word }
    }
}

/**
 * One line of a search's results, of an album's tracks, of the list of playlists, or of a list of
 * the library, as the helper gives it: what the screen shows, and the reference that is handed back
 * to open it or to play it.
 *
 * It carries no format. A format is RateCue's, and RateCue has one for what plays and for nothing
 * else.
 */
data class Entry(
    val kind: EntryKind,
    val title: String,
    /** Empty for a playlist. */
    val artist: String,
    /** A song's album. */
    val album: String? = null,
    val trackNumber: Int? = null,
    val discNumber: Int? = null,
    /** How many tracks an album or a playlist has, or an artist, a genre or a composer of the library. */
    val trackCount: Int? = null,
    /** How many albums the tracks of an artist, a genre or a composer of the library are from. */
    val albumCount: Int? = null,
    /** For an album of the library: the latest year any of its tracks has. */
    val year: Int? = null,
    /** For an artist of Apple Music's catalog: its main genre, in the search service's words, where it gives one. */
    val genre: String? = null,
    val duration: Double? = null,
    /** False for what Apple Music does not stream. The helper does not play it. */
    val streamable: Boolean = true,
    /** Set for a track of the library or of a playlist that Music goes past when it plays the list. */
    val passedOver: PassedOver? = null,
    /** Set for a song or an album of Apple Music's catalog that Apple marks as one of two editions. An older helper says it of none. */
    val edition: Edition? = null,
    /**
     * The helper's name for the line's cover, which `artwork` gives by that name. A song and an
     * album of Apple Music's catalog have one, from a helper built since Dec 24, 2026, and an
     * album's tracks have the album's. It is handed back unchanged.
     */
    val artwork: String? = null,
    /**
     * True for a playlist the listener fills by hand, which a track can be added to. A playlist
     * Music fills by a rule of its own does not have it, and neither has any line from a helper
     * built before the evening of Dec 24, 2026: the app offers only the playlists that have it.
     */
    val takesTracks: Boolean = false,
    val item: ItemReference,
) {
    /**
     * False for a line a tap would play nothing of: what Apple Music does not stream, a track Music
     * has no file for, and a playlist the helper counted no tracks in. The helper stops Music
     * before it plays a choice, so one with nothing in it would leave the listener in silence. A
     * playlist with no count given is not known to be empty.
     *
     * A track that is not ticked is not among them. Music goes past it in a list, and the helper
     * sends it to Music like any other when it is chosen by itself.
     */
    val playable: Boolean get() = streamable && passedOver != PassedOver.NoFile && !(kind == EntryKind.Playlist && trackCount == 0)

    /** True for a line a tap opens: everything but a song, which a tap plays. */
    val opens: Boolean get() = kind != EntryKind.Song

    /** True for a line that can be asked to play after the track that plays: a song, and one that can be played. */
    val canPlayNext: Boolean get() = kind == EntryKind.Song && playable

    /**
     * True when this line is the track Music has, by its title, its artist and its album as the
     * helper gave them. A single has its song's name, and a search shows several singles of one
     * name one under the other, so the title and the album alone would mark them all. It is a mark
     * on a list and no more: where the two spell a name differently, the line is not marked.
     */
    fun isPlaying(track: RemoteState.Track?): Boolean =
        kind == EntryKind.Song && title.isNotEmpty() && track != null &&
            title == track.title && artist == track.artist && album.orEmpty() == track.album

    companion object {
        /** Reads one line. Null for a line with no reference, or of a kind this build does not know. */
        fun read(fields: JsonObject): Entry? {
            val kind = when (fields.text("kind")) {
                "song" -> EntryKind.Song
                "album" -> EntryKind.Album
                "playlist" -> EntryKind.Playlist
                "artist" -> EntryKind.Artist
                "genre" -> EntryKind.Genre
                "composer" -> EntryKind.Composer
                else -> return null
            }
            val item = fields.part("item") ?: return null
            return Entry(
                kind = kind,
                title = fields.text("title").orEmpty(),
                artist = fields.text("artist").orEmpty(),
                album = fields.text("album")?.takeIf { it.isNotEmpty() },
                trackNumber = fields.whole("trackNumber")?.takeIf { it > 0 },
                discNumber = fields.whole("discNumber")?.takeIf { it > 0 },
                trackCount = fields.whole("trackCount")?.takeIf { it >= 0 },
                albumCount = fields.whole("albumCount")?.takeIf { it >= 0 },
                year = fields.whole("year")?.takeIf { it > 0 },
                genre = fields.text("genre")?.trim()?.takeIf { it.isNotEmpty() },
                duration = fields.number("duration")?.takeIf { it > 0 },
                streamable = fields.flag("streamable") ?: true,
                passedOver = PassedOver.of(fields.text("passedOver")),
                edition = Edition.of(fields.text("edition")),
                artwork = coverName(fields),
                takesTracks = kind == EntryKind.Playlist && fields.flag("takesTracks") == true,
                item = ItemReference(item),
            )
        }

        /** The name of a cover, where one is given that can be handed back: not empty, and not longer than a name is. */
        internal fun coverName(fields: JsonObject): String? = fields.text("artwork")?.takeIf { it.isNotBlank() && it.length <= LONGEST_NAME }

        private const val LONGEST_NAME = 200

        /** Reads a list of lines, leaving out what cannot be read. Null when there is no list. */
        internal fun list(fields: JsonObject, key: String): List<Entry>? =
            fields.list(key)?.mapNotNull { (it as? JsonObject)?.let(::read) }
    }
}

/**
 * An album as the helper lists it: its names, the reference that plays it from the top, and its
 * tracks in order. `artwork` is the helper's name for its cover, as a line has one.
 */
data class AlbumListing(
    val title: String,
    val artist: String,
    val item: ItemReference,
    val tracks: List<Entry>,
    val artwork: String? = null,
    val edition: Edition? = null,
) {
    /** True when the album has tracks on more than one disc, and a track's number alone does not place it. */
    val discs: Boolean get() = tracks.mapNotNull { it.discNumber }.distinct().size > 1

    companion object {
        fun read(fields: JsonObject): AlbumListing? {
            val item = fields.part("item") ?: return null
            return AlbumListing(
                title = fields.text("title").orEmpty(),
                artist = fields.text("artist").orEmpty(),
                item = ItemReference(item),
                tracks = Entry.list(fields, "tracks").orEmpty(),
                artwork = Entry.coverName(fields),
                edition = Edition.of(fields.text("edition")),
            )
        }
    }
}

/**
 * An artist of Apple Music's catalog as the reply to `artist` gives it: its name, its reference,
 * and its albums in the order Apple's search service has them, 200 at most. Each album is as a
 * search for albums gives one, and opens as one does. An artist is listed and never played.
 */
data class ArtistListing(val title: String, val item: ItemReference, val albums: List<Entry>) {
    companion object {
        fun read(fields: JsonObject): ArtistListing? {
            val item = fields.part("item") ?: return null
            return ArtistListing(
                title = fields.text("title").orEmpty(),
                item = ItemReference(item),
                albums = Entry.list(fields, "albums").orEmpty(),
            )
        }
    }
}

/**
 * Where a letter begins in a list of the library: `offset` lines of the whole list come before
 * the first line under it. The letter is the helper's: A to Z by the words the list is in order
 * by, and `#` for every line that begins with anything else.
 */
data class Letter(val letter: String, val offset: Int) {
    companion object {
        /** No list has more letters than this. What a helper sends beyond it is left out. */
        const val MOST = 64

        /**
         * Reads the letters of a list's first page. One with no letter or no place is left out, and
         * so is one that does not come after the one before it: the edge of a list goes downward.
         */
        internal fun list(fields: JsonObject): List<Letter> {
            val read = ArrayList<Letter>()
            for (one in fields.list("letters").orEmpty()) {
                val told = one as? JsonObject ?: continue
                val letter = told.text("letter")?.trim()?.takeIf { it.isNotEmpty() } ?: continue
                val offset = told.whole("offset")?.takeIf { it >= 0 } ?: continue
                if (read.isNotEmpty() && offset <= read.last().offset) continue
                // One letter as it is written: a mark of two code units stays whole.
                read.add(Letter(letter.substring(0, letter.offsetByCodePoints(0, 1)), offset))
                if (read.size == MOST) break
            }
            return read
        }
    }
}

/**
 * Some lines of a list that comes a page at a time: a list of the library, or a playlist's tracks.
 *
 * `count` is how many lines the helper sent. It is more than [lines] has when some were of a kind
 * this build does not know, and the page after this one begins after all of them. `revision` is
 * the same for the same library, and a list of the library has one. `letters` comes with the first
 * page of a list of the library, from a helper built since Dec 24, 2026.
 */
data class ListPage(
    val lines: List<Entry>,
    val count: Int,
    val total: Int,
    val offset: Int,
    val revision: String? = null,
    val letters: List<Letter> = emptyList(),
) {
    companion object {
        /** Null when the answer has no list under `key`. */
        internal fun read(fields: JsonObject, key: String): ListPage? {
            val sent = fields.list(key) ?: return null
            val offset = fields.whole("offset")?.takeIf { it >= 0 } ?: 0
            return ListPage(
                lines = sent.mapNotNull { (it as? JsonObject)?.let(Entry::read) },
                count = sent.size,
                // A helper that does not say how many there are has sent all it has.
                total = fields.whole("total")?.takeIf { it >= 0 } ?: (offset + sent.size),
                offset = offset,
                revision = fields.text("revision")?.takeIf { it.isNotEmpty() },
                letters = Letter.list(fields),
            )
        }
    }
}

/** A page of one list of the library, as the reply to `library` gives it. `list` is null for a list this build does not know. */
data class LibraryPage(val list: LibraryList?, val page: ListPage) {
    companion object {
        fun read(fields: JsonObject): LibraryPage? = ListPage.read(fields, "items")?.let { LibraryPage(LibraryList.of(fields.text("list")), it) }
    }
}

/**
 * One of the listener's playlists as the reply to `playlist` gives it: its name, the reference
 * that plays it from its top, and a page of its tracks. Each track's own reference says its place
 * in the playlist. What a choice of one plays is the helper's to say: the first track plays the
 * playlist on since Dec 24, 2026, and since Dec 26 so does one further down, where Music knows the
 * helper as one of its remotes. Otherwise that one plays by itself.
 */
data class PlaylistListing(val title: String, val item: ItemReference?, val page: ListPage) {
    companion object {
        fun read(fields: JsonObject): PlaylistListing? = ListPage.read(fields, "tracks")?.let {
            PlaylistListing(fields.text("title").orEmpty(), fields.part("item")?.let(::ItemReference), it)
        }
    }
}
