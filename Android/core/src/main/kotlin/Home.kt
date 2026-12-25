// SPDX-License-Identifier: GPL-3.0-only
package org.ratecue.remote.core

import kotlinx.serialization.json.JsonObject

/** What a line of Home is. A kind this build does not know is left out of its section. */
enum class HomeKind { Album, Playlist, Station }

/**
 * One line of Apple Music's Home, as the helper gives it: an album, a playlist or a station that
 * Apple Music has picked for the listener whose account it is.
 *
 * It has a reference when the helper plays what it names, and none when it does not. Without one
 * the line is shown and not offered: the handset does not build a reference. With one, an album is
 * opened as an album found by a search is, and anything else is played at a tap.
 *
 * It carries no format, as no line of a list does.
 */
data class HomeLine(
    val kind: HomeKind,
    val title: String,
    /** An album's artist, or whose a playlist is. Empty where the helper gives none. */
    val by: String = "",
    val trackCount: Int? = null,
    val item: ItemReference? = null,
) {
    /** True for a line the listener can choose. */
    val offered: Boolean get() = item != null

    /** True for a line a tap opens, which is an album. What else is offered plays at a tap. */
    val opens: Boolean get() = offered && kind == HomeKind.Album

    /** The line as an album found by a search, for the screen that lists an album's tracks. Null for anything else. */
    val album: Entry?
        get() = item?.takeIf { kind == HomeKind.Album }?.let { Entry(EntryKind.Album, title, by, trackCount = trackCount, item = it) }

    companion object {
        /** Reads one line. Null for a line with no title, or of a kind this build does not know. */
        fun read(fields: JsonObject): HomeLine? {
            val kind = when (fields.text("kind")) {
                "album" -> HomeKind.Album
                "playlist" -> HomeKind.Playlist
                "station" -> HomeKind.Station
                else -> return null
            }
            val title = fields.text("title")?.takeIf { it.isNotBlank() } ?: return null
            return HomeLine(
                kind = kind,
                title = title,
                by = fields.text("artist").orEmpty(),
                trackCount = fields.whole("trackCount")?.takeIf { it >= 0 },
                item = fields.part("item")?.let(::ItemReference),
            )
        }
    }
}

/**
 * One part of Home, under the title Apple Music gives it: what was played lately, what was made
 * for the listener, and so on. `reason` is what Apple Music says under a title, where it says
 * anything. Both are Apple Music's own words, passed on.
 */
data class HomeSection(val title: String, val reason: String? = null, val lines: List<HomeLine>)

/**
 * Home as the reply to `home` gives it: its sections, in the order the helper has them, and in
 * `note` what the helper says of the whole, where it says anything.
 *
 * A helper that Apple gives no Home may still have a section of its own to give, such as the
 * listener's stations, which are kept at the Mac. It then answers with that section and says in
 * `note` why Apple's part is missing. The Hi-Fi Mac's session said on Dec 25, 2026 that the helper
 * is being written so. The words are the helper's, and the start page says them at its end.
 */
data class HomeListing(val sections: List<HomeSection>, val note: String? = null) {
    /** How many lines there are, and how many of them the listener can choose. */
    val lines: Int get() = sections.sumOf { it.lines.size }
    val offered: Int get() = sections.sumOf { section -> section.lines.count { it.offered } }

    companion object {
        /**
         * Null when the answer has no list of sections. A section with no line this build can
         * read is left out: a title over nothing says nothing.
         */
        fun read(fields: JsonObject): HomeListing? {
            val sent = fields.list("sections") ?: return null
            return HomeListing(
                sent.mapNotNull { one ->
                    val section = one as? JsonObject ?: return@mapNotNull null
                    val lines = section.list("items").orEmpty().mapNotNull { (it as? JsonObject)?.let(HomeLine::read) }
                    if (lines.isEmpty()) return@mapNotNull null
                    HomeSection(section.text("title").orEmpty().trim(), section.text("reason")?.trim()?.takeIf { it.isNotEmpty() }, lines)
                },
                fields.text("note")?.trim()?.takeIf { it.isNotEmpty() },
            )
        }
    }
}

/**
 * When Home is asked for, which answer counts, and what there is to show.
 *
 * Home is asked for when it comes in front, which is when the Apple Music list has nothing
 * searched for. What came is kept for a minute, as a list of the library is, so that going to an
 * album and back asks nothing. How long the helper keeps what Apple gave it is the helper's own.
 *
 * A helper built before the request says that it does not know it. It is then not asked again
 * until there is a new connection, behind which the helper may be another.
 *
 * Home is off until it is turned on at the Mac, and the helper then answers `homeNotAllowed`, in
 * words that say how it is turned on. That is how every helper begins, and a listener may leave it
 * so. It is no fault: the words are said after the words for searching, and not as a warning. The
 * helper answers it without asking Apple, so it is asked each time Home comes in front, and what
 * was said stays in sight meanwhile. Turned on at the Mac, Home is there the next time.
 *
 * A helper that Apple does not know yet answers `homeNotAllowed` too, since the evening of Dec 23,
 * 2026, and is said the same way.
 *
 * Apple Music can also give the helper no Home: Music is signed in to no account, the account has
 * no subscription, or Apple does not answer. The helper then answers `homeUnavailable`, in words
 * of its own, as the helpers released before that evening did where Apple did not know them.
 * Searching needs no Home, and searching is what the list is for, as the owner said that day on
 * reading such words alone and as a warning where the search is. So they too are said after the
 * words for searching and not as a warning, they stay in sight while the helper is asked again,
 * and a tap on them asks.
 *
 * Since Dec 25, 2026 the words for searching and the words about Home stand apart on the screen:
 * the first under the search field, and the second at the end of the start page, which see
 * [StartPage]. [why] has the second alone.
 */
class HomeWatch(private val timer: Timer, private val send: (Asking) -> Unit) {
    /** One asking of the helper. */
    class Asking internal constructor(internal val turn: Int)

    /** What the helper last gave. Null until it has, after it has refused, and for a helper that has no Home. */
    var listing: HomeListing? = null
        private set

    /** True while an answer is on its way. */
    var asking = false
        private set

    /** Why there is nothing to show, or why what is shown was not read again. Null with nothing to say. */
    var said: String? = null
        private set

    /** True when [said] tells of something that went wrong. */
    var failed = false
        private set

    /** True once the helper has said it does not know the request. */
    var older = false
        private set

    /** True when the helper last said that Home is not turned on at the Mac, or not allowed there. [said] has its words. */
    var notAllowed = false
        private set

    /** True when the helper last said that Apple Music gave it no Home. [said] has its words, after the words for searching. */
    var unavailable = false
        private set

    /**
     * Why there is no Home to show, or why a part of it is missing, where that is no fault: the
     * helper's words for a Home that is not turned on or that Apple Music did not give, its note
     * beside the sections it does give, and the app's words for a helper built before Home and for
     * a Home with nothing in it that the helper plays. It is [said] without the words for
     * searching. Null with a whole Home to show, with a fault, and while the helper is asked at a tap.
     */
    val why: String? get() = if (older) Says.HOME_OLDER_HELPER else reason

    private var reason: String? = null
    private var turn = 0

    /** When [listing] came, by the timer's clock. Null when it is to be asked for again whatever its age. */
    private var cameAt: Long? = null

    /** Home has come in front. */
    fun wanted() {
        if (asking || older) return
        val came = cameAt
        if (listing != null && came != null && timer.tick() - came < KEPT_FOR) return
        // Of a Home that is not turned on, the words stay while the helper is asked whether it is now. The same of one that Apple Music did not give, and of one that came with a note.
        ask(keep = notAllowed || unavailable || listing?.note != null)
    }

    /** The listener asked for it again, with a tap on what says that it did not come. */
    fun again() {
        if (asking) return
        older = false
        ask(keep = false)
    }

    private fun ask(keep: Boolean) {
        turn += 1
        asking = true
        // What is on show stays until the answer has come. What was said of the last asking goes, unless it is to be kept.
        if (!keep) {
            said = null
            failed = false
            reason = null
        }
        send(Asking(turn))
    }

    /** How an asking ended. False when it is no longer the one that counts, and nothing has changed. */
    fun answered(asking: Asking, outcome: Outcome): Boolean {
        if (asking.turn != turn || !this.asking) return false
        this.asking = false
        notAllowed = false
        unavailable = false
        reason = null
        when (outcome) {
            is Outcome.Done -> {
                val came = outcome.reply.home
                if (came == null) {
                    cameAt = null
                    says(Says.NO_LIST, failed = true)
                } else {
                    listing = came
                    cameAt = timer.tick()
                    // The helper's own words for what is missing come before the app's.
                    reason = came.note ?: Says.HOME_EMPTY.takeIf { came.sections.isEmpty() }
                    says(if (came.sections.isEmpty()) Says.noHome(reason) else null)
                }
            }
            is Outcome.Refused -> {
                // What the helper will not give is no longer shown as what it gives.
                listing = null
                cameAt = null
                if (outcome.error.unknownRequest) {
                    older = true
                    says(null)
                } else if (outcome.error.code == Errors.HOME_NOT_ALLOWED) {
                    notAllowed = true
                    reason = outcome.error.message.trim().takeIf { it.isNotEmpty() }
                    says(Says.noHome(outcome.error.message))
                } else if (outcome.error.code == Errors.HOME_UNAVAILABLE) {
                    // Searching needs no Home, and searching is what the list is for. So this is no warning.
                    unavailable = true
                    reason = outcome.error.message.trim().takeIf { it.isNotEmpty() }
                    says(Says.noHome(outcome.error.message))
                } else {
                    says(outcome.error.message, failed = true)
                }
            }
            is Outcome.Lost -> {
                cameAt = null
                // With no connection, the line at the top of the screen already says so.
                if (outcome.connected) says(Says.unanswered(true), failed = true) else says(null)
            }
        }
        return true
    }

    /** A connection was made. The helper behind it may be another build than the one that had no Home. */
    fun connected() {
        older = false
    }

    /** Home is another helper's, or nobody's. An answer still on its way is dropped. */
    fun forget() {
        turn += 1
        asking = false
        listing = null
        cameAt = null
        older = false
        notAllowed = false
        unavailable = false
        reason = null
        says(null)
    }

    private fun says(words: String?, failed: Boolean = false) {
        said = words
        this.failed = failed
    }

    companion object {
        /** How long what came answers before the helper is asked again, in milliseconds. A list of the library is kept as long. */
        const val KEPT_FOR = 60_000L
    }
}
