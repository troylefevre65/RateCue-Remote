// SPDX-License-Identifier: GPL-3.0-only
package org.ratecue.remote.core

import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonElement
import kotlinx.serialization.json.JsonObject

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

/**
 * When the start page asks the helper for the listener's playlists.
 *
 * The helper keeps no copy of that list. It asks Music each time, and at the Hi-Fi Mac on Dec 25,
 * 2026 Music took 1.6 seconds over twelve playlists. A tap of the listener's that comes meanwhile
 * waits behind the question, and the first tap after the app is opened is the one that matters
 * most. So the start page shows the playlists the app had last, which [KeptPlaylists] keeps on the
 * phone, and asks only when it has none or they are ten minutes old. Then it asks some seconds
 * after the hello and after a command of the listener's, and not while a choice is under way. The
 * list of playlists itself asks each time it comes in front, as it did.
 *
 * Since that evening the helper reads the list a column at a time, and Music took 0.27 seconds over
 * the same twelve. The wait stays: Music still counts each playlist's tracks by itself, so that two
 * hundred would take 3.4 seconds. And with the playlists that are kept, only the first opening after
 * a pairing has none to show meanwhile.
 */
object StartAsking {
    /** How long the playlists on the start page answer before the helper is asked again, in milliseconds. */
    const val KEPT_FOR = 600_000L

    /** How long after the hello the helper is first asked, in milliseconds. */
    const val AFTER_HELLO = 5_000L

    /** How long after a command of the listener's it is asked, in milliseconds. */
    const val AFTER_COMMAND = 5_000L

    /** How long until the page looks again while a choice of the listener's is under way, in milliseconds. */
    const val LOOK_AGAIN = 2_000L

    /**
     * How long the start page waits before it asks, in milliseconds: 0 to ask now, and null to ask
     * nothing and wait for nothing. After a wait the page looks again, since a tap may have come.
     *
     * [have] is true with playlists to show, and [age] is how long ago they came, by the phone's
     * clock, which is null when that is not known. [sinceHello] is how long the connection has
     * stood, and null with none. [sinceCommand] is how long ago the listener last had the helper
     * do something, and null when that was never. [busy] is true while a choice is under way.
     */
    fun wait(have: Boolean, age: Long?, sinceHello: Long?, sinceCommand: Long?, busy: Boolean): Long? = when {
        // With no connection there is nobody to ask. The page looks again when there is one.
        sinceHello == null -> null
        // A clock set back makes an age below nothing, and such a list is taken as old.
        have && age != null && age in 0 until KEPT_FOR -> null
        busy -> LOOK_AGAIN
        sinceHello < AFTER_HELLO || (sinceCommand != null && sinceCommand < AFTER_COMMAND) ->
            maxOf(AFTER_HELLO - sinceHello, sinceCommand?.let { AFTER_COMMAND - it } ?: 0L)
        else -> 0L
    }
}

/**
 * The listener's playlists as the app keeps them on the phone, so that the start page has them
 * when the app is started, with nothing asked of Music. What is kept is the helper they came
 * from, by the start of its certificate's mark; when they came, by the phone's clock; and the
 * lines as the helper sent them, which are read again as any reply is.
 */
class KeptPlaylists private constructor(val helper: String, val cameAt: Long, val lines: List<Entry>, private val sent: JsonElement) {
    /** What the file holds: the helper, the time, and the lines on one line of their own. */
    fun written(): String = "$helper\n$cameAt\n$sent"

    companion object {
        /** The largest file that is read, in bytes. */
        const val MOST = 512 * 1024L

        /** What a reply to `playlists` gave, to be kept. Null for a reply with no list in it. */
        fun of(helper: String, cameAt: Long, reply: Incoming.Reply): KeptPlaylists? {
            val sent = reply.fields["playlists"] ?: return null
            val lines = reply.playlists ?: return null
            return KeptPlaylists(helper, cameAt, lines, sent)
        }

        /** Reads what [written] wrote. Null for a file of another helper, and for one that is not one of these. */
        fun read(text: String, helper: String): KeptPlaylists? {
            val parts = text.split('\n', limit = 3)
            if (parts.size != 3 || parts[0] != helper) return null
            val cameAt = parts[1].toLongOrNull() ?: return null
            return try {
                val sent = Json.parseToJsonElement(parts[2])
                val lines = Entry.list(JsonObject(mapOf("playlists" to sent)), "playlists") ?: return null
                KeptPlaylists(helper, cameAt, lines, sent)
            } catch (_: Exception) {
                // What cannot be read is done without.
                null
            }
        }
    }
}
