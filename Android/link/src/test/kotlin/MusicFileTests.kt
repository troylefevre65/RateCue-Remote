// SPDX-License-Identifier: GPL-3.0-only
package org.ratecue.remote.link

import org.ratecue.remote.standin.MusicFile
import java.io.File
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFailsWith

/** The made-up music in `Android/pictures`, which the pictures of the app are taken with. */
class MusicFileTests {
    private val folder = File(System.getProperty("ratecue.pictures") ?: error("ratecue.pictures is not set"))
    private val text = folder.resolve("music.json").readText()
    private val music = MusicFile(text)

    @Test
    fun everyAlbumHasACoverAndEveryCoverAnAlbum() {
        assertEquals(music.albums.map { it.title }, music.covers.keys.toList())
        assertEquals(folder.resolve("covers").list().orEmpty().sorted(), music.covers.values.map { "$it.svg" }.sorted())
    }

    /** A playlist names its tracks by their titles alone. */
    @Test
    fun noTitleIsThereTwice() {
        val titles = music.albums.flatMap { album -> album.tracks.map { it.title } }
        assertEquals(titles.distinct(), titles)
    }

    /** So one search fills a phone's screen, with another cover in each line. */
    @Test
    fun theSearchInThePictureFindsASongOnEachAlbum() {
        for (album in music.albums) assertEquals(1, album.tracks.count { "light" in it.title.lowercase() }, album.title)
    }

    @Test
    fun aNameThatIsNotInTheFileEndsTheReading() {
        val track = assertFailsWith<IllegalArgumentException> { MusicFile(text.replace("\"tracks\": [\"First Light\", ", "\"tracks\": [\"Last Light\", ")) }
        assertEquals("No album of the file has a track \"Last Light\".", track.message)
        val album = assertFailsWith<IllegalArgumentException> { MusicFile(text.replace("{\"album\": \"Glasshouse\"}", "{\"album\": \"Hothouse\"}")) }
        assertEquals("The file has no album \"Hothouse\".", album.message)
    }
}
