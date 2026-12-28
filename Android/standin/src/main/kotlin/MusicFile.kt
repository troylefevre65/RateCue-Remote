// SPDX-License-Identifier: GPL-3.0-only
package org.ratecue.remote.standin

import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.contentOrNull
import kotlinx.serialization.json.intOrNull
import kotlinx.serialization.json.jsonArray
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive

/**
 * Made-up music from a file, to be on the [Shelf] in place of the shelf's own. It is for pictures
 * of the app that are shown to others, with titles and covers that are nobody's:
 * `Android/pictures/music.json` is such a file.
 *
 * All its albums are in the catalog and in the library both. A title that a playlist or a line of
 * Home names, and that is not in the file, ends the reading and is said.
 */
class MusicFile(text: String) {
    val albums: List<Shelf.Album>
    val library: List<Shelf.Owned>
    val playlists: List<Shelf.Playlist>
    val home: List<Shelf.Picked>

    /** What each station plays, by Apple Music's name for it, made up here. */
    val stations: Map<String, Shelf.Album>

    /** The name of each album's cover, by the album's title. */
    val covers: Map<String, String>

    init {
        val file = Json.parseToJsonElement(text).jsonObject
        val read = file.list("albums").mapIndexed { at, one ->
            val number = FIRST_ALBUM + 100 * at
            val tracks = one.list("tracks").mapIndexed { place, track ->
                Shelf.Track(number + 1 + place, place + 1, track.text("title"), track.whole("seconds").toDouble(), one.whole("rateHz"), one.whole("bitDepth"))
            }
            one to Shelf.Album(number, one.text("title"), one.text("artist"), tracks)
        }
        albums = read.map { it.second }
        covers = read.associate { (one, album) -> album.title to one.text("cover") }
        library = read.flatMap { (one, album) ->
            album.tracks.map { track ->
                Shelf.Owned(
                    (FIRST_OWNED + track.trackId).toString(16).uppercase(), track.title, album.artist, album.title, track.duration, track.rateHz, track.bitDepth,
                    genre = one.text("genre"), trackNumber = track.number, year = one.whole("year"),
                )
            }
        }
        playlists = file.list("playlists").mapIndexed { at, one ->
            val tracks = one.getValue("tracks").jsonArray.map { named ->
                val title = named.jsonPrimitive.content
                library.firstOrNull { it.title == title } ?: throw IllegalArgumentException("No album of the file has a track \"$title\".")
            }
            Shelf.Playlist((FIRST_PLAYLIST + at).toString(16).uppercase(), one.text("title"), tracks)
        }
        val plays = LinkedHashMap<String, Shelf.Album>()
        home = file.list("home").map { section ->
            val picks = section.list("picks").map { one ->
                val station = one["station"]?.jsonPrimitive?.content
                if (station == null) {
                    val album = album(one.text("album"))
                    Shelf.Pick("album", album.title, album.artist, album)
                } else {
                    val id = "ra.stand-in-${plays.size + 1}"
                    plays[id] = album(one.text("plays"))
                    Shelf.Pick("station", station, station = id)
                }
            }
            Shelf.Picked(section.text("title"), section["reason"]?.jsonPrimitive?.contentOrNull, picks)
        }
        stations = plays
    }

    private fun album(title: String) = albums.firstOrNull { it.title == title } ?: throw IllegalArgumentException("The file has no album \"$title\".")

    private companion object {
        /** Numbers and identifiers that nothing on the shelf has. */
        const val FIRST_ALBUM = 900_400_000
        const val FIRST_OWNED = 0x5A3C_91E1_0000_0000
        const val FIRST_PLAYLIST = 0x5A3C_91E2_0000_0000

        fun JsonObject.list(name: String): List<JsonObject> = getValue(name).jsonArray.map { it.jsonObject }
        fun JsonObject.text(name: String): String = this[name]?.jsonPrimitive?.contentOrNull ?: throw IllegalArgumentException("The file has a part without \"$name\".")
        fun JsonObject.whole(name: String): Int = this[name]?.jsonPrimitive?.intOrNull ?: throw IllegalArgumentException("The file has a part without a whole number for \"$name\".")
    }
}
