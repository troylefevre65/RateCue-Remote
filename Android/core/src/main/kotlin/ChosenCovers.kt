// SPDX-License-Identifier: GPL-3.0-only
package org.ratecue.remote.core

import java.util.Locale

/**
 * The covers of what the listener chose from Apple Music's lines on this handset: a song played
 * or put next, and the tracks of an album played from its top. Each is kept under the song's
 * title, its artist and its album, with the name the helper gave the line for its cover.
 *
 * It is here because Music gives a track that was put next the cover of what played as it was put
 * in, and goes on giving it. The helper mends that for a track whose album it looked up, and a
 * helper that was started again has looked nothing up. A cover's name stays good. So when the
 * state has a track with the words of a line that was chosen, the app asks for the picture by
 * that line's cover, and not by the track's own name, under which the helper may give Music's.
 *
 * The words have to be the same, but for capitals and spaces. A track that Music has in other
 * words is asked about by its own name, as every track was before. So is one chosen from the
 * library or from a playlist, whose line names no cover: its picture is the one Music holds.
 *
 * It holds no file. [written] gives what is kept as text and [read] takes it back, so that the app
 * can keep it on the phone: a track put next may come to play after Android has closed the app.
 */
class ChosenCovers(private val most: Int = MOST) {
    private val named = object : LinkedHashMap<String, String>(32, 0.75f, true) {
        override fun removeEldestEntry(eldest: MutableMap.MutableEntry<String, String>): Boolean = size > most
    }

    /**
     * These lines were chosen. Each song among them that names a cover is kept, and the rest are
     * not. True when one was kept.
     */
    fun chose(lines: List<Entry>): Boolean {
        var kept = false
        for (line in lines) {
            if (line.kind != EntryKind.Song) continue
            val cover = line.artwork?.takeIf { name -> name.isNotEmpty() && name.none { it == FIELD || it == '\n' || it == '\r' } } ?: continue
            val key = key(line.title, line.artist, line.album.orEmpty()) ?: continue
            named[key] = cover
            kept = true
        }
        return kept
    }

    /** The cover's name for a track with these words. Null when no line that was chosen had them. */
    fun of(title: String, artist: String, album: String): String? = key(title, artist, album)?.let(named::get)

    /** The pairing is another, or there is none. A name is one helper's. */
    fun forget() = named.clear()

    /** What is kept, as text: a line for each song, the one chosen or played longest ago first. */
    fun written(): String = named.entries.joinToString("") { (key, cover) -> "$cover$FIELD${key.replace('\n', FIELD)}\n" }

    /** Takes back what [written] gave. A line that is not one of its lines is passed over. */
    fun read(text: String) {
        for (line in text.lineSequence()) {
            val fields = line.split(FIELD)
            if (fields.size != 4 || fields[0].isEmpty()) continue
            val key = key(fields[1], fields[2], fields[3]) ?: continue
            named[key] = fields[0]
        }
    }

    /** Null for words that tell too little to go by: a track with no title or with no album. */
    private fun key(title: String, artist: String, album: String): String? {
        val words = listOf(title, artist, album).map { it.trim().lowercase(Locale.ROOT).replace(SPACES, " ") }
        return if (words[0].isEmpty() || words[2].isEmpty()) null else words.joinToString("\n")
    }

    companion object {
        /** How many songs are kept. The one that was chosen or played longest ago gives way. */
        const val MOST = 200

        /** Between the parts of a line of [written]. No word has one in it: a word's spaces are made plain ones. */
        private const val FIELD = '\t'
        private val SPACES = Regex("\\s+")
    }
}
