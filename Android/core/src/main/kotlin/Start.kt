// SPDX-License-Identifier: GPL-3.0-only
package org.ratecue.remote.core

/**
 * One row of the start page: what the Apple Music place shows while nothing is searched for.
 */
sealed class StartRow {
    /** A few words at the head, about the lines under them: that what is dimmed is not played. */
    data class Note(val words: String) : StartRow()

    /**
     * A title over lines. Over a section of Home it is Apple Music's, with what Apple Music says of
     * the section under it where it says anything. Over the listener's playlists it is the app's.
     */
    data class Title(val title: String, val reason: String? = null) : StartRow()

    /** A line of Home. One the helper gave a reference for is chosen at a tap. */
    data class Line(val line: HomeLine) : StartRow()

    /** A playlist of the listener's own. A tap opens it, as in the list of playlists. */
    data class Own(val playlist: Entry) : StartRow()

    /**
     * The words at the page's end: why there is no Home on it. With [asks], a tap asks the helper
     * whether there is one now.
     */
    data class Last(val words: String, val asks: Boolean) : StartRow()
}

/**
 * The start page: where a listening session is begun from the phone, away from the Mac. The owner
 * asked for one on Dec 25, 2026, with Apple Music's Home in mind.
 *
 * The search field stands over it, and the place says how to search before anything else, for
 * searching is what the place is for. Under that the page has what there is to begin with. Home's
 * sections come first, as the helper gives them and in its order: a section of the helper's own,
 * such as the listener's stations, is one of them and is shown like any other. The listener's own
 * playlists come after, under a title of the app's.
 *
 * Apple gives the helper no Home yet, and a helper may have Home turned off. Why there is none is
 * said once, at the page's end, in small plain words: it is no fault of the page, and nothing that
 * is on the page waits for it. Until that day those words stood under the search field, where
 * they were read as something being wrong with the search.
 */
object StartPage {
    /**
     * The page's rows. [home] is what the helper gave, or null. [playlists] are the listener's own,
     * under [playlistsTitle]. [why] says why there is no Home, where there is none and that is no
     * fault, and [asks] is true when the helper can be asked again about it.
     */
    fun rows(home: HomeListing?, playlists: List<Entry>, playlistsTitle: String, why: String?, asks: Boolean): List<StartRow> {
        val rows = ArrayList<StartRow>()
        if (home != null && home.offered < home.lines) rows.add(StartRow.Note(Says.HOME_NOT_ALL))
        for (section in home?.sections.orEmpty()) {
            // A section that Apple Music gave no words for has its lines, and nothing over them.
            // With no title, what Apple Music says of the section stands where the title would.
            if (section.title.isNotEmpty()) {
                rows.add(StartRow.Title(section.title, section.reason))
            } else if (section.reason != null) {
                rows.add(StartRow.Title(section.reason))
            }
            section.lines.mapTo(rows) { StartRow.Line(it) }
        }
        if (playlists.isNotEmpty()) {
            rows.add(StartRow.Title(playlistsTitle))
            playlists.mapTo(rows) { StartRow.Own(it) }
        }
        why?.trim()?.takeIf { it.isNotEmpty() }?.let { rows.add(StartRow.Last(it, asks)) }
        return rows
    }
}
