// SPDX-License-Identifier: GPL-3.0-only
package org.ratecue.remote.core

import kotlinx.serialization.json.JsonObject

/** What a line of a list is. A kind this build does not know is left out of the list. */
enum class EntryKind { Song, Album, Playlist }

/**
 * One line of a search's results, of an album's tracks, or of the list of playlists, as the helper
 * gives it: what the screen shows, and the reference that is handed back to open it or to play it.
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
    /** How many tracks an album or a playlist has. */
    val trackCount: Int? = null,
    val duration: Double? = null,
    /** False for what Apple Music does not stream. The helper does not play it. */
    val streamable: Boolean = true,
    val item: ItemReference,
) {
    /**
     * False for a line a tap would play nothing of: what Apple Music does not stream, and a playlist
     * the helper counted no tracks in. The helper stops Music before it plays a choice, so one with
     * nothing in it would leave the listener in silence. A playlist with no count given is not
     * known to be empty.
     */
    val playable: Boolean get() = streamable && !(kind == EntryKind.Playlist && trackCount == 0)

    companion object {
        /** Reads one line. Null for a line with no reference, or of a kind this build does not know. */
        fun read(fields: JsonObject): Entry? {
            val kind = when (fields.text("kind")) {
                "song" -> EntryKind.Song
                "album" -> EntryKind.Album
                "playlist" -> EntryKind.Playlist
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
                duration = fields.number("duration")?.takeIf { it > 0 },
                streamable = fields.flag("streamable") ?: true,
                item = ItemReference(item),
            )
        }

        /** Reads a list of lines, leaving out what cannot be read. Null when there is no list. */
        internal fun list(fields: JsonObject, key: String): List<Entry>? =
            fields.list(key)?.mapNotNull { (it as? JsonObject)?.let(::read) }
    }
}

/** An album as the helper lists it: its names, the reference that plays it from the top, and its tracks in order. */
data class AlbumListing(val title: String, val artist: String, val item: ItemReference, val tracks: List<Entry>) {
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
            )
        }
    }
}
