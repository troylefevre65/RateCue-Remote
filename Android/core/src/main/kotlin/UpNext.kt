// SPDX-License-Identifier: GPL-3.0-only
package org.ratecue.remote.core

import kotlinx.serialization.json.JsonObject
import java.util.Locale

/** Which part of what is queued a line of Up Next stands in. */
enum class UpNextPart {
    /** A track that Play Next put there, from this remote, from another or at the Mac. It plays before the rest goes on. */
    PutNext,

    /** What follows in the album, the playlist or whatever else Music was handed. */
    Follows,

    /** What Music picks by itself, for when the rest has played. */
    Autoplay,
}

/**
 * One track that comes after the playing one, as the helper gives it. Of a line only the title is
 * sure to be there. It has no reference, so it is shown and not offered: a tap on it plays nothing.
 */
data class UpNextLine(
    val title: String,
    val artist: String = "",
    val album: String? = null,
    val duration: Double? = null,
    /** The helper's name for the line's cover, as a line of a list has one, where the helper has it. */
    val artwork: String? = null,
    val part: UpNextPart = UpNextPart.Follows,
) {
    /** True for a line with these names. Capitals and spaces do not count, and neither does an artist that one of the two does not name. */
    internal fun isNamed(title: String, artist: String): Boolean {
        if (plain(this.title) != plain(title)) return false
        val mine = plain(this.artist)
        val theirs = plain(artist)
        return mine == theirs || mine.isEmpty() || theirs.isEmpty()
    }

    companion object {
        /** Reads one line. One with no title is kept, since it takes a place in the order. */
        fun read(fields: JsonObject): UpNextLine = UpNextLine(
            title = fields.text("title").orEmpty(),
            artist = fields.text("artist").orEmpty(),
            album = fields.text("album")?.takeIf { it.isNotBlank() },
            duration = fields.number("duration")?.takeIf { it > 0 },
            artwork = Entry.coverName(fields),
            part = when {
                fields.flag("autoplay") == true -> UpNextPart.Autoplay
                fields.flag("putNext") == true -> UpNextPart.PutNext
                else -> UpNextPart.Follows
            },
        )

        private val SPACES = Regex("\\s+")

        private fun plain(words: String): String = words.trim().lowercase(Locale.ROOT).replace(SPACES, " ")
    }
}

/**
 * What comes after the playing track, the next one first, as the reply to `upNext` gives it.
 *
 * `fromMusic` is true for Music's own list. It is false for the helper's account of what it had
 * Music line up, which a change made at the Mac makes wrong, and the app says which of the two it
 * shows. A word this build does not know is taken as the lesser of the two.
 */
data class UpNextListing(val lines: List<UpNextLine>, val more: Boolean = false, val fromMusic: Boolean = true) {
    /** The place of the first line with these names, counted from 1. Null when no line has them. */
    fun place(title: String, artist: String): Int? = lines.indexOfFirst { it.isNamed(title, artist) }.takeIf { it >= 0 }?.plus(1)

    /**
     * The list without its first line, once that is what plays. Null when it had no other line. That
     * is not to say that nothing comes: Music lines up some lists one track at a time, and has the
     * next one when it is asked again.
     */
    internal fun withoutFirst(): UpNextListing? = if (lines.size > 1) copy(lines = lines.drop(1)) else null

    companion object {
        /** The helper sends no more lines than this. What one sends beyond it is left out, and said to be there. */
        const val MOST = 50

        /** Null when the answer has no list of tracks. */
        fun read(fields: JsonObject): UpNextListing? {
            val sent = fields.list("tracks") ?: return null
            val lines = sent.mapNotNull { (it as? JsonObject)?.let(UpNextLine::read) }
            return UpNextListing(lines.take(MOST), fields.flag("more") == true || lines.size > MOST, fields.text("from") == "music")
        }
    }
}

/** One row of the opened list. */
sealed class UpNextRow {
    /** Words over the lines, about all of them. */
    data class Note(val words: String) : UpNextRow()

    /** The heading over the lines of one part, and what there is to say of that part. */
    data class Title(val title: String, val reason: String? = null) : UpNextRow()

    /** One track that comes. */
    data class Line(val line: UpNextLine) : UpNextRow()

    /** Words after the last line. */
    data class Last(val words: String) : UpNextRow()
}

/** What stands in the list's place while it has no line. */
data class UpNextInstead(
    val words: String,
    /** What is to be typed in Music, under the words and large. */
    val digits: String? = null,
    /** Under the digits: what not to do in Music once they are typed, and how long they count. */
    val after: String? = null,
    /** What a button under the words says. It asks for such digits. */
    val offer: String? = null,
)

/** What the opened list shows, and in which order. */
object UpNextPage {
    /**
     * The rows of a list, in the order the helper gave its lines. A heading stands where a part
     * begins. What simply follows has one only where tracks were put before it: a list with
     * nothing put next begins with its first track. Empty when there is no line to show, and
     * [instead] then has the words for the list's place.
     */
    fun rows(listing: UpNextListing?, repeat: MusicRepeat? = null): List<UpNextRow> {
        if (listing == null || listing.lines.isEmpty()) return emptyList()
        val rows = ArrayList<UpNextRow>()
        if (repeat == MusicRepeat.One) rows.add(UpNextRow.Note(Says.ONE_REPEATS))
        if (!listing.fromMusic) rows.add(UpNextRow.Note(Says.HELPERS_ACCOUNT))
        var before: UpNextPart? = null
        for (line in listing.lines) {
            if (line.part != before) {
                when (line.part) {
                    UpNextPart.PutNext -> rows.add(UpNextRow.Title(Says.PUT_NEXT))
                    UpNextPart.Follows -> if (before != null) rows.add(UpNextRow.Title(Says.AFTER_THOSE))
                    UpNextPart.Autoplay -> rows.add(UpNextRow.Title(Says.AUTOPLAY, Says.AUTOPLAY_WHY))
                }
                before = line.part
            }
            rows.add(UpNextRow.Line(line))
        }
        if (listing.more) rows.add(UpNextRow.Last(Says.MORE_UP_NEXT))
        return rows
    }

    /**
     * What stands in the list's place when it has no line. Null when it has one. `passcode` is
     * how it stands with the passcode while Music does not know the helper, and null otherwise.
     */
    fun instead(listing: UpNextListing?, said: String?, repeat: MusicRepeat? = null, passcode: PasscodeWatch.Shown? = null): UpNextInstead? = when {
        listing == null -> when (passcode) {
            null -> UpNextInstead(said ?: Says.ASKING)
            PasscodeWatch.Shown.None -> UpNextInstead(Says.MUSIC_DOES_NOT_KNOW, offer = Says.SHOW_PASSCODE)
            PasscodeWatch.Shown.Asked -> UpNextInstead(Says.ASKING)
            is PasscodeWatch.Shown.Digits -> UpNextInstead(
                Says.typeIt(passcode.name),
                digits = passcode.digits,
                after = Says.onceTyped(passcode.minutes),
            )
            PasscodeWatch.Shown.RanOut -> UpNextInstead(Says.PASSCODE_RAN_OUT, offer = Says.SHOW_ANOTHER_PASSCODE)
            is PasscodeWatch.Shown.Failed -> UpNextInstead(passcode.words, offer = Says.SHOW_PASSCODE)
        }
        listing.lines.isNotEmpty() -> null
        repeat == MusicRepeat.One -> UpNextInstead(Says.NOTHING_BUT_THIS)
        else -> UpNextInstead(Says.NOTHING_UP_NEXT)
    }
}

/**
 * When Up Next is asked for, which answer counts, and what there is to show.
 *
 * The owner asked for it on Dec 25, 2026, so that a track put next can be seen to be next without
 * waiting to hear it begin. So what matters most is the look right after such a choice, and
 * [putNext] has it: it tells where the track stands in Music's list.
 *
 * Otherwise the list is asked for while Now Playing is in sight: a moment after the track has
 * changed, after Music's shuffle or repeat was, and after a connection was made. It is asked for
 * when Now Playing comes in sight and when the listener opens the list, unless the last answer
 * is seconds old. It is never asked for by the clock. A change somebody makes to the queue at the
 * Mac is therefore seen at the next of these and not before.
 *
 * While a play sequence is under way nothing is asked: Music is being handed things and skipped
 * through them, and the helper is at work in it.
 *
 * Music may take a moment to move its list on when a track begins. When an answer has the playing
 * track for its first line, that line is not shown, and the list is asked for once more. The
 * second answer is believed: the same track can be queued behind itself.
 *
 * A helper built before the request says that it does not know it. There is then no line and no
 * list, and it is not asked again until there is a new connection.
 */
class UpNextWatch(
    private val timer: Timer,
    /** True while a play sequence is under way. */
    private val busy: () -> Boolean,
    private val send: (Asking) -> Unit,
    private val changed: () -> Unit,
) {
    /** One asking of the helper. */
    class Asking internal constructor(internal val turn: Int)

    /** What a look at the list found of a track that was put next. */
    sealed class Found {
        /** Music's list has it at this place, counted from 1. */
        data class At(val place: Int) : Found()

        /** Music's list was read, three times over, and has no line with its names. */
        data object Missing : Found()

        /** Music's list was not read, or it was the helper's own account, which says nothing of what Music did. */
        data object NotRead : Found()
    }

    private class Look(val title: String, val artist: String, val found: (Found) -> Unit) {
        /** How many answers did not have the track. */
        var misses = 0
    }

    /** What the state says of the playing track: the name of its picture, which changes with the track, and its names. */
    private data class Playing(val ref: String?, val title: String, val artist: String)

    /** What comes after the playing track. Null until the helper has said, and after it has refused. */
    var listing: UpNextListing? = null
        private set

    /** Why there is no list, in words for the list's place. Null with nothing to say. */
    var said: String? = null
        private set

    /** True while Music does not know the helper as one of its remotes, by the last answer. A passcode mends it: [PasscodeWatch]. */
    var notPaired = false
        private set

    /** True once the helper has said it does not know the request. */
    var older = false
        private set

    /** True once this helper has answered the request, with a list or with why there is none. There is then something to open. */
    var known = false
        private set

    /** True while an answer is on its way. */
    var asking = false
        private set

    private var isConnected = false
    private var playing: Playing? = null
    private var settings: Pair<Boolean?, MusicRepeat?>? = null
    private val lookers = HashSet<Any>()
    private var look: Look? = null
    private var turn = 0
    private var pending: Timer.Pending? = null

    /** True when something has changed since the list was last asked for. */
    private var stale = true

    /** When the last answer came, by the timer's clock. */
    private var cameAt: Long? = null

    /** True when the list is being asked for a second time, since the first answer had the playing track for its first line. */
    private var twice = false

    /** Now Playing has come in sight, on this screen. */
    fun shown(by: Any) {
        if (lookers.add(by) && lookers.size == 1) opened()
    }

    /** Now Playing on this screen has gone out of sight. */
    fun hidden(by: Any) {
        lookers.remove(by)
        if (!wanted) stop()
    }

    /** The listener opened the list, or Now Playing came in sight: it is asked for, unless the last answer is seconds old. */
    fun opened() {
        val came = cameAt
        if (!stale && came != null && timer.tick() - came < FRESH_FOR) return
        // One that is due already comes when it is due: Music is left its moment after a change.
        if (pending == null && !asking) due(0)
    }

    /** A connection was made. The helper behind it may be another build than the one that did not know the request. */
    fun connected() {
        older = false
        isConnected = true
        stale = true
        due(AFTER_HELLO)
    }

    /** What the state says now. Told of every state, it asks for the list when the track or a setting is another than before. */
    fun state(state: RemoteState) {
        val now = state.track?.let { Playing(it.artwork, it.title, it.artist) }
        val set = state.music.shuffle to state.music.repeat
        val moved = now != playing
        val reset = settings != null && set != settings
        playing = now
        settings = set
        if (moved) {
            // An answer on its way was asked for while another track played.
            turn += 1
            asking = false
            twice = false
            // What was next plays now, and the rest has moved up. Anything else is another list.
            listing = now?.let { listing?.takeIf { list -> list.lines.firstOrNull()?.isNamed(now.title, now.artist) == true }?.withoutFirst() }
        }
        if (now == null) {
            // With nothing playing there is nothing to come after it.
            said = null
            notPaired = false
            stale = true
            stop()
            end(Found.NotRead)
        } else if (moved || reset) {
            stale = true
            // After a hello the first state is no change. What is due then is left as it is due.
            if (pending == null || cameAt != null) due(AFTER_CHANGE)
        }
    }

    /** What this handset chose has ended, one way or the other, and the queue may be another. */
    fun choiceEnded() {
        stale = true
        due(AFTER_CHANGE)
    }

    /** Music has taken the helper for one of its remotes, so there is a list to be had. */
    fun mended() {
        notPaired = false
        said = null
        stale = true
        due(0)
    }

    /**
     * The helper has taken a track to play next, one with these names. Music's list is asked for at
     * once, whatever is in sight, and `found` is told once where the track stands in it.
     *
     * Music has such a track in its order some 600 ms after it was put there, and the helper's
     * answer can come before that. So when the first answer does not have the track, the list is
     * asked for a second later, and once more two seconds after that, before it is said to be missing.
     *
     * False when there is nothing to look at: `found` is then not told anything.
     */
    fun putNext(title: String, artist: String, found: (Found) -> Unit): Boolean {
        end(Found.NotRead)
        stale = true
        if (older || !isConnected || playing == null) return false
        look = Look(title, artist, found)
        turn += 1
        asking = false
        twice = false
        due(0)
        return true
    }

    /** True while there is somebody to ask for: Now Playing is in sight, or a track that was put next is looked for. */
    private val wanted: Boolean get() = lookers.isNotEmpty() || look != null

    private fun due(wait: Long) {
        if (!wanted || older || !isConnected) return
        pending?.cancel()
        pending = null
        if (wait <= 0 && !busy()) return ask()
        pending = timer.after(if (wait <= 0) LOOKS_AGAIN else wait) {
            pending = null
            due(0)
        }
    }

    private fun ask() {
        if (playing == null) return
        turn += 1
        asking = true
        stale = false
        send(Asking(turn))
    }

    /** Nothing is asked until something changes or somebody looks. What was due then is asked first. */
    private fun stop() {
        val due = pending ?: return
        due.cancel()
        pending = null
        stale = true
    }

    /** How an asking ended. An answer to an older one is dropped. */
    fun answered(asking: Asking, outcome: Outcome) {
        if (asking.turn != turn || !this.asking) return
        this.asking = false
        cameAt = timer.tick()
        when (outcome) {
            is Outcome.Done -> {
                known = true
                notPaired = false
                val came = outcome.reply.upNext
                if (came == null) refused(Says.NO_LIST) else took(came)
            }
            is Outcome.Refused -> {
                notPaired = outcome.error.code == Errors.MUSIC_NOT_PAIRED
                if (outcome.error.unknownRequest) {
                    older = true
                    known = false
                    stop()
                    refused(null)
                } else {
                    known = true
                    refused(outcome.error.message)
                }
            }
            is Outcome.Lost -> {
                stale = true
                // What was read before is of the same track, and stays. With no connection, the line at the top of the screen says so.
                if (listing == null && outcome.connected) said = Says.unanswered(true)
                end(Found.NotRead)
            }
        }
        changed()
    }

    private fun took(came: UpNextListing) {
        said = null
        val now = playing
        val first = came.lines.firstOrNull()
        if (!twice && now != null && first != null && first.isNamed(now.title, now.artist)) {
            // Music has not moved its list on yet.
            twice = true
            listing = came.withoutFirst()
            due(ONCE_MORE)
        } else {
            twice = false
            listing = came
        }
        val looked = look ?: return
        val shown = listing ?: return
        val place = shown.place(looked.title, looked.artist)
        when {
            !shown.fromMusic -> end(Found.NotRead)
            place != null -> end(Found.At(place))
            // It plays already. Nothing is left to look for.
            now != null && UpNextLine(looked.title, looked.artist).isNamed(now.title, now.artist) -> end(Found.NotRead)
            looked.misses == 2 -> end(Found.Missing)
            else -> {
                looked.misses += 1
                due(if (looked.misses == 1) ONCE_MORE else A_LAST_TIME)
            }
        }
    }

    private fun refused(words: String?) {
        listing = null
        twice = false
        said = words?.trim()?.takeIf { it.isNotEmpty() }
        end(Found.NotRead)
    }

    private fun end(found: Found) {
        val ended = look ?: return
        look = null
        ended.found(found)
    }

    /** The connection is gone, and what was queued may change unseen. */
    fun lost() {
        turn += 1
        isConnected = false
        asking = false
        twice = false
        listing = null
        said = null
        notPaired = false
        cameAt = null
        stale = true
        stop()
        end(Found.NotRead)
    }

    /** The helper is another, or there is none. */
    fun forget() {
        lost()
        older = false
        known = false
        playing = null
        settings = null
    }

    companion object {
        /** How long after a track, or a setting of Music's, has changed the list is asked for, in milliseconds. */
        const val AFTER_CHANGE = 1_000L

        /** The same after a connection was made: the state, the picture and what is on the screen are asked for first. */
        const val AFTER_HELLO = 2_000L

        /** How long after an answer that Music may have given too early the list is asked for once more. */
        const val ONCE_MORE = 1_000L

        /** How long after a second answer without a track that was put next it is looked for a last time. */
        const val A_LAST_TIME = 2_000L

        /** How long is waited, again and again, for a play sequence to end. */
        const val LOOKS_AGAIN = 1_000L

        /** An answer this young answers for the list that is opened, too. */
        const val FRESH_FOR = 5_000L
    }
}
