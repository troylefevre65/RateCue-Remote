// SPDX-License-Identifier: GPL-3.0-only
package org.ratecue.remote.standin

import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.buildJsonArray
import kotlinx.serialization.json.buildJsonObject
import kotlinx.serialization.json.put
import java.text.Normalizer

/**
 * The made-up library, listed as the helper lists the real one: by artist, album, genre and
 * composer, and as songs. It follows `LibraryIndex` in `Helper/Sources/RemoteCore/Library.swift`
 * rule for rule, and where the two differ the helper is right.
 *
 * - An album is listed under a track's album artist when it has one, under "Various Artists" for
 *   a track of a compilation that has none, and otherwise under the track's artist.
 * - Names that differ only in capitals are one name, shown as the first track read spells it.
 * - A list is in the order of the names without a leading "The", "A" or "An". Capitals and accents
 *   make no difference, and a number counts as a number. The songs of one album are in the album's
 *   order. Music's own sort words, which the helper puts first, the made-up library does not have.
 * - Tracks with no artist or no album are under one artist and one album with an empty title,
 *   last. A track with no genre is in no genre, and one with no composer under no composer.
 * - A search looks for each word of what was typed, in any order. The helper folds a letter of full
 *   width into the common one as well, and the made-up library has none.
 */
internal class Index(tracks: List<Shelf.Owned>) {
    /** A part of the library: the tracks that match every name given. No name given is the whole library. */
    data class Scope(val artist: String? = null, val album: String? = null, val genre: String? = null, val composer: String? = null) {
        /** The reference a handset hands back to see what is in this part. */
        fun reference(): JsonObject = buildJsonObject {
            put("source", "librarySet")
            artist?.let { put("artist", it) }
            album?.let { put("album", it) }
            genre?.let { put("genre", it) }
            composer?.let { put("composer", it) }
        }

        companion object {
            /** The longest name the helper takes back from a handset, in characters. */
            private const val LONGEST_NAME = 300

            /**
             * Null when no name is given, or when one is not text or is longer than the helper
             * takes back. An empty name is a name: it stands for the tracks Music has none for.
             */
            fun read(fields: JsonObject): Scope? {
                val names = HashMap<String, String>()
                for (key in listOf("artist", "album", "genre", "composer")) {
                    val value = fields[key] ?: continue
                    val name = (value as? JsonPrimitive)?.takeIf { it.isString }?.content ?: return null
                    if (name.length > LONGEST_NAME) return null
                    names[key] = name
                }
                if (names.isEmpty()) return null
                return Scope(names["artist"], names["album"], names["genre"], names["composer"])
            }
        }
    }

    private class Row(val track: Shelf.Owned) {
        /** The artist the track's album is listed under. */
        val owner: String = when {
            key(track.albumArtist).isNotEmpty() -> track.albumArtist
            track.compilation -> VARIOUS_ARTISTS
            else -> track.artist
        }
        val ownerKey = key(owner)
        val ownerSort = sortWords(owner)
        val albumKey = key(track.album)
        val albumSort = sortWords(track.album)
        val genreKey = key(track.genre)
        val composerKey = key(track.composer)
        val titleSort = sortWords(track.title)

        /** The title as a search sees it, and with it everything else a song is found by. */
        val title = searched(track.title)
        val names = title + " " + searched(track.artist, track.album, track.albumArtist, track.composer, track.genre)
    }

    private class Group(val name: String, val sort: String) {
        var tracks = 0

        /** The albums the tracks are from, each by its artist and its title. */
        val albums = HashSet<String>()
    }

    private class Album(val name: String, val sort: String, val owner: String, val ownerSort: String) {
        var tracks = 0

        /** The latest year any of its tracks has. Null when none has one. */
        var year: Int? = null
    }

    private val rows = tracks.map(::Row)

    /**
     * The same for the same tracks, in whatever order they are given, and different when one is
     * added, removed or named anew. A handset that pages through a list sees by it that the
     * library was read again between two pages.
     */
    val revision: String = StandInHelper.sha256(
        tracks.sortedBy { it.persistentId }.joinToString("\u001E") { track ->
            listOf(
                track.persistentId, track.title, track.artist, track.albumArtist, track.album, track.genre, track.composer,
                track.trackNumber, track.discNumber, track.year, track.duration, track.compilation,
            ).joinToString("\u001F")
        },
    ).take(12)

    /**
     * `limit` lines of one list from the one after `offset`, of the whole library or of the part
     * `scope` names, as the reply to `library` gives them. The reference of each artist, album,
     * genre and composer listed is `scope` with that name added, so that narrowing goes on from
     * where it was. Null for a list the helper does not have.
     */
    fun page(list: String, scope: Scope, offset: Int, limit: Int): JsonObject? {
        val chosen = rows.filter { row ->
            (scope.artist == null || row.ownerKey == key(scope.artist)) && (scope.album == null || row.albumKey == key(scope.album)) &&
                (scope.genre == null || row.genreKey == key(scope.genre)) && (scope.composer == null || row.composerKey == key(scope.composer))
        }
        // Each line with the words it is in order by, which its letter is taken from.
        val sorted: List<kotlin.Pair<String, JsonObject>> = lines(list, chosen, scope) ?: return null
        val lines = sorted.map { it.second }
        // An offset past the end gives no lines, and the offset of the end.
        val start = offset.coerceIn(0, lines.size)
        val end = (start + limit.coerceAtLeast(0)).coerceAtMost(lines.size)
        return buildJsonObject {
            put("list", list)
            put("items", buildJsonArray { for (line in lines.subList(start, end)) add(line) })
            put("total", lines.size)
            put("offset", start)
            put("revision", revision)
            // With the first page, and not for the songs of one album, which are in the album's order.
            if (start == 0 && !(list == "songs" && scope.album != null)) {
                put("letters", buildJsonArray {
                    for ((letter, at) in lettersOf(sorted.map { it.first })) add(buildJsonObject {
                        put("letter", letter)
                        put("offset", at)
                    })
                })
            }
        }
    }

    /**
     * The songs of the whole library that `text` finds. Each word of it has to be there, as a word
     * of a name or as a part of one, and in any order. A song is found by all that names it, and the
     * next word may be in another of its names. Those with every word in the title come first, and
     * then the others, each in the list's order, `limit` at most.
     */
    fun songs(text: String, limit: Int): List<Shelf.Owned> {
        val sought = words(text)
        if (sought.isEmpty()) return emptyList()
        val (byTitle, byMore) = rows.filter { has(sought, it.names) }.partition { has(sought, it.title) }
        return (songs(byTitle, inAlbumOrder = false) + songs(byMore, inAlbumOrder = false)).take(limit).map { it.track }
    }

    /**
     * The albums or the artists of the whole library that have every word of `text` in their title
     * or their name: what the list of that kind gives, in the list's order, `limit` at most. Null
     * for a kind that is not found so.
     */
    fun found(kind: String, text: String, limit: Int): List<JsonObject>? {
        if (kind != "albums" && kind != "artists") return null
        val sought = words(text)
        if (sought.isEmpty()) return emptyList()
        return lines(kind, rows, Scope()).orEmpty().map { it.second }
            .filter { line -> has(sought, searched((line["title"] as? JsonPrimitive)?.content.orEmpty())) }
            .take(limit)
    }

    private fun has(sought: List<String>, name: String): Boolean = sought.all { it in name }

    private fun lines(list: String, chosen: List<Row>, scope: Scope): List<kotlin.Pair<String, JsonObject>>? = when (list) {
        "songs" -> songs(chosen, inAlbumOrder = scope.album != null).map { it.titleSort to song(it.track) }
        "albums" -> albums(chosen).map { album ->
            album.sort to part("album", album.name, album.owner, album.tracks, null, album.year, scope.copy(artist = album.owner, album = album.name))
        }
        "artists" -> groups(chosen, { it.ownerKey }, { it.owner }, { it.ownerSort }, keepsUnnamed = true).map {
            it.sort to part("artist", it.name, "", it.tracks, it.albums.size, null, scope.copy(artist = it.name))
        }
        "genres" -> groups(chosen, { it.genreKey }, { it.track.genre }, { it.track.genre }, keepsUnnamed = false).map {
            it.sort to part("genre", it.name, "", it.tracks, it.albums.size, null, scope.copy(genre = it.name))
        }
        "composers" -> groups(chosen, { it.composerKey }, { it.track.composer }, { sortWords(it.track.composer) }, keepsUnnamed = false).map {
            it.sort to part("composer", it.name, "", it.tracks, it.albums.size, null, scope.copy(composer = it.name))
        }
        else -> null
    }

    private fun songs(rows: List<Row>, inAlbumOrder: Boolean): List<Row> {
        if (!inAlbumOrder) return rows.sortedWith(ordered({ it.titleSort }, { it.ownerSort }, { it.albumSort }, { it.track.persistentId }))
        // By disc and then by track number, with a track that has no number after those that have.
        val byName = ordered<Row>({ it.titleSort }, { it.track.persistentId })
        return rows.sortedWith(
            compareBy<Row> { maxOf(it.track.discNumber, 1) }
                .thenBy { if (it.track.trackNumber > 0) it.track.trackNumber else Int.MAX_VALUE }
                .then(byName),
        )
    }

    /** The rows gathered by `key`, in order. Rows with no name are one group when `keepsUnnamed`, and otherwise are left out. */
    private fun groups(rows: List<Row>, key: (Row) -> String, name: (Row) -> String, sort: (Row) -> String, keepsUnnamed: Boolean): List<Group> {
        val found = LinkedHashMap<String, Group>()
        for (row in rows) {
            val of = key(row)
            if (!keepsUnnamed && of.isEmpty()) continue
            val group = found.getOrPut(of) { Group(if (of.isEmpty()) "" else name(row), if (of.isEmpty()) "" else sort(row)) }
            group.tracks += 1
            group.albums.add(row.ownerKey + "\u001F" + row.albumKey)
        }
        return found.values.sortedWith(ordered({ it.sort }, { it.name }))
    }

    private fun albums(rows: List<Row>): List<Album> {
        val found = LinkedHashMap<String, Album>()
        for (row in rows) {
            val album = found.getOrPut(row.ownerKey + "\u001F" + row.albumKey) {
                Album(
                    name = if (row.albumKey.isEmpty()) "" else row.track.album, sort = if (row.albumKey.isEmpty()) "" else row.albumSort,
                    owner = if (row.ownerKey.isEmpty()) "" else row.owner, ownerSort = if (row.ownerKey.isEmpty()) "" else row.ownerSort,
                )
            }
            album.tracks += 1
            if (row.track.year > 0) album.year = maxOf(album.year ?: 0, row.track.year)
        }
        return found.values.sortedWith(ordered({ it.sort }, { it.ownerSort }, { it.name }, { it.owner }))
    }

    /** A track in a list of the library. It is played as a library search's result is. */
    private fun song(track: Shelf.Owned) = buildJsonObject {
        put("kind", "song")
        put("title", track.title)
        put("artist", track.artist)
        put("album", track.album)
        if (track.trackNumber > 0) put("trackNumber", track.trackNumber)
        if (track.discNumber > 0) put("discNumber", track.discNumber)
        put("duration", track.duration)
        track.passedOver?.let { put("passedOver", it) }
        put("item", buildJsonObject {
            put("source", "library")
            put("libraryId", track.persistentId)
        })
    }

    /** An artist, an album, a genre or a composer of the library. `artist` is given for an album. */
    private fun part(kind: String, title: String, artist: String, trackCount: Int, albumCount: Int?, year: Int?, scope: Scope) = buildJsonObject {
        put("kind", kind)
        put("title", title)
        put("artist", artist)
        put("trackCount", trackCount)
        albumCount?.let { put("albumCount", it) }
        year?.let { put("year", it) }
        put("item", scope.reference())
    }

    companion object {
        const val VARIOUS_ARTISTS = "Various Artists"

        /** The lists the helper has. */
        val LISTS = setOf("artists", "albums", "songs", "genres", "composers")

        /**
         * Where each letter begins among lines that are in order by these words: A to Z by a
         * line's first letter with its accent set aside, and `#` once, at the first line that
         * begins with anything else or has no name.
         */
        fun lettersOf(sortWords: List<String>): List<kotlin.Pair<String, Int>> {
            val found = LinkedHashMap<String, Int>()
            sortWords.forEachIndexed { at, words ->
                val first = folded(words.trim()).firstOrNull()?.uppercaseChar()
                val letter = if (first != null && first in 'A'..'Z') first.toString() else "#"
                if (letter !in found) found[letter] = at
            }
            return found.entries.sortedBy { it.value }.map { it.key to it.value }
        }

        /** What two names are compared by to say whether they are the same one. */
        fun key(name: String): String = name.trim().lowercase()

        /** The words a name is put in order by: the name without a leading article. */
        fun sortWords(name: String): String {
            val plain = name.trim()
            for (article in listOf("the ", "an ", "a ")) {
                if (plain.length > article.length && plain.lowercase().startsWith(article)) return plain.substring(article.length)
            }
            return plain
        }

        /** Puts two lines in order by the first of `words` that differs between them. */
        private fun <Line> ordered(vararg words: (Line) -> String): Comparator<Line> = Comparator { first, second ->
            for (word in words) {
                val by = order(word(first), word(second))
                if (by != 0) return@Comparator by
            }
            0
        }

        /** Below 0 when `first` comes before `second`. An empty name, which is no name, comes last. */
        fun order(first: String, second: String): Int {
            if (first.isEmpty() != second.isEmpty()) return if (second.isEmpty()) -1 else 1
            return natural(folded(first), folded(second))
        }

        private fun folded(text: String): String =
            Normalizer.normalize(text, Normalizer.Form.NFD).filter { Character.getType(it) != Character.NON_SPACING_MARK.toInt() }.lowercase()

        /** The words of a name or of a text, as a search sees them: with case and accents set aside, and a round apostrophe made straight. */
        private fun words(name: String): List<String> =
            folded(name).map { STRAIGHT[it] ?: it }.joinToString("").split(Regex("\\s+")).filter { it.isNotEmpty() }

        /** What a keyboard makes round or long by itself, and what the name has in its place. */
        private val STRAIGHT: Map<Char, Char> =
            "\u2018\u2019\u02BC\u2032".associateWith { '\'' } + "\u201C\u201D\u2033".associateWith { '"' } + "\u2010\u2011\u2012\u2013\u2014".associateWith { '-' }

        /**
         * What a word is looked for in: the words of `names`, and behind each that has more in it
         * than letters and figures the same word without the rest. So "dont" finds "Don't" as
         * "don't" does.
         */
        private fun searched(vararg names: String): String = words(names.joinToString(" ")).flatMap { word ->
            val bare = word.filter(Char::isLetterOrDigit)
            if (bare.isEmpty() || bare == word) listOf(word) else listOf(word, bare)
        }.joinToString(" ")

        /** Compares letter by letter, and a run of digits as the number it writes. */
        private fun natural(first: String, second: String): Int {
            var at = 0
            var other = 0
            while (at < first.length && other < second.length) {
                if (first[at].isDigit() && second[other].isDigit()) {
                    val from = at
                    while (at < first.length && first[at].isDigit()) at += 1
                    val otherFrom = other
                    while (other < second.length && second[other].isDigit()) other += 1
                    val number = first.substring(from, at).trimStart('0')
                    val otherNumber = second.substring(otherFrom, other).trimStart('0')
                    if (number.length != otherNumber.length) return number.length - otherNumber.length
                    val by = number.compareTo(otherNumber)
                    if (by != 0) return by
                } else {
                    if (first[at] != second[other]) return first[at].compareTo(second[other])
                    at += 1
                    other += 1
                }
            }
            return (first.length - at) - (second.length - other)
        }
    }
}
