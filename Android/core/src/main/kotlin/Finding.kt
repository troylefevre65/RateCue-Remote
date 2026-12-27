// SPDX-License-Identifier: GPL-3.0-only
package org.ratecue.remote.core

/**
 * A search of Apple Music, or of the library: when it is sent, what it found, and what is said of
 * it. [SearchWatch] says when, and which answer still counts.
 *
 * Each of the two places has one of these. So what was found in the one, or is on its way there, is
 * still there after a look at the other, and is not asked for again: a search of the library takes
 * Music some seconds, and one of Apple Music is one of the twenty a minute that Apple's search
 * service allows.
 */
class Finding(timer: Timer, send: (SearchWatch.Asking) -> Unit) {
    private val watch = SearchWatch(timer, send)
    private var underWay = false

    /** What was searched for when the last answer came. Null until one has, and once nothing is searched for. */
    var query: SearchWatch.Query? = null
        private set

    /**
     * The songs, the albums or the artists of Apple Music, as it was searched for them. Of the
     * library these are the songs. Null when nothing is searched for, until an answer has come, and
     * when the search came to nothing.
     */
    var lines: List<Entry>? = null
        private set

    /**
     * The albums and the artists of the library. Null of Apple Music, and where the helper gave
     * none: one built before Dec 24, 2026 searches the library for songs.
     */
    var albums: List<Entry>? = null
        private set
    var artists: List<Entry>? = null
        private set

    /** Why the search has nothing to show, when it has nothing. */
    var said: String? = null
        private set

    /** True when [said] tells of something that went wrong, and not of a search that found nothing. */
    var failed = false
        private set

    /** True while a search is on its way, or waits to be sent. */
    val searching: Boolean get() = underWay || watch.waiting

    /**
     * Has these words searched for: at once when they were submitted, and once the typing has
     * paused when they were typed. What was found for the words before stays until the answer comes.
     */
    fun look(wanted: SearchWatch.Query, submitted: Boolean) {
        if (!(if (submitted) watch.submitted(wanted) else watch.typed(wanted))) {
            // Too little to search for: what was found for more is no longer wanted.
            empty()
            says(null)
            underWay = false
            return
        }
        val before = query
        if (before != null && before.kind != wanted.kind) {
            // Songs are not shown as albums.
            empty()
            says(null)
        }
    }

    /** The listener goes to another list. What waits to be searched for here waits until they are back, and what was sent is still answered. */
    fun left() = watch.rest()

    /** The listener is back, with these words in the field. What was found here for others is not shown for them. */
    fun back(text: String) {
        val before = query ?: return
        if (before.text == SearchWatch.words(text)) return
        empty()
        says(null)
    }

    /** The search has gone to the helper. Of one that is sent once more by itself nothing is said, and what is on show stays. */
    fun sent(asking: SearchWatch.Asking) {
        if (asking.byItself) return
        underWay = true
        says(null)
    }

    /** True when the answer is to the search last sent. */
    fun counts(asking: SearchWatch.Asking): Boolean = watch.counts(asking)

    /** The helper found these. `words` are what is said of them, and null where they speak for themselves. */
    fun found(asking: SearchWatch.Asking, lines: List<Entry>, albums: List<Entry>? = null, artists: List<Entry>? = null, words: String? = null) {
        // One that was sent once more is there to bring more, and takes nothing away.
        if (asking.byItself && lines.isEmpty() && !this.lines.isNullOrEmpty()) return
        came(asking, lines, albums, artists)
        says(words)
    }

    /** What was found lacks something that the same search may have in so many seconds. It is sent once more then, by itself. */
    fun lacks(asking: SearchWatch.Asking, seconds: Int) = watch.lacks(asking, seconds)

    /** The connection to the helper has come, or has gone. What was found lacks something for as long as there is none. */
    fun connected(there: Boolean) = watch.connected(there)

    /**
     * The search came to nothing for a reason that may pass, which `words` say. Asked for again, it
     * is sent again. Of the library the albums or the artists may have been found all the same.
     *
     * Where one that was sent once more by itself comes to nothing, what was found before it stands,
     * and nothing is said of it.
     */
    fun failed(asking: SearchWatch.Asking, words: String, albums: List<Entry>? = null, artists: List<Entry>? = null) {
        if (asking.byItself) return lacks(asking, SearchWatch.USUAL_WAIT)
        watch.failed(asking)
        came(asking, null, albums, artists)
        says(words, failed = true)
    }

    /**
     * The helper said to wait so many seconds. The search is sent again when they have passed, and
     * while its list is not in front it waits for the listener too.
     */
    fun limited(asking: SearchWatch.Asking, seconds: Int?, words: String) {
        if (asking.byItself) return lacks(asking, seconds ?: SearchWatch.USUAL_WAIT)
        watch.limited(asking, seconds)
        came(asking, null, null, null)
        says(words, failed = true)
    }

    /** Nothing is searched for here any more, and what was found is another helper's or nobody's. */
    fun forget() {
        watch.forget()
        empty()
        says(null)
        underWay = false
    }

    private fun came(asking: SearchWatch.Asking, lines: List<Entry>?, albums: List<Entry>?, artists: List<Entry>?) {
        underWay = false
        query = asking.query
        this.lines = lines
        this.albums = albums
        this.artists = artists
    }

    private fun empty() {
        query = null
        lines = null
        albums = null
        artists = null
    }

    private fun says(words: String?, failed: Boolean = false) {
        said = words
        this.failed = failed
    }
}
