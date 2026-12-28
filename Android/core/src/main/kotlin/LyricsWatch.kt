// SPDX-License-Identifier: GPL-3.0-only
package org.ratecue.remote.core

/**
 * When the words of the track that plays are asked for, and what there is to show of them. The app
 * for the Apple TV has the same rules.
 *
 * They are asked for while their page is open and at no other time, once for each track. What came
 * is kept for the last tracks, so that going back to one, or closing the page and opening it again,
 * asks nothing.
 *
 * A track is known by its title, its artist and its album as well as by the name of its picture.
 * That name is a number of Music's, and Music gives its numbers anew when it is opened again: what
 * was kept under the name alone would then stand beside another song.
 *
 * The helper has them from a service on the web, which is told what plays. So the listener is asked
 * first, once on each device, and each asking names the services that the listener has said yes to.
 * Where it names none, the helper sends nothing out and says so, and the page then has the question.
 * What the helper has already it gives all the same.
 *
 * That no words are known for a track is no fault, and the page then waits for the next one. Where
 * the asking itself failed it is made again by itself, a few times and with a while between: nobody
 * is to get up for it. What still has none after that is asked for once more when Music goes on
 * after a pause. The helper asks Music for nothing, so the words come while Music stands still too.
 *
 * A helper built before the request says that it does not know it, and is not asked again until
 * there is a new connection, behind which the helper may be another.
 */
class LyricsWatch(private val timer: Timer, private val send: (Asking) -> Unit, private val changed: () -> Unit) {
    /** One asking of the helper for this track. `ask` names the services on the web that it may ask, by the listener's word. */
    data class Asking internal constructor(internal val of: PictureWatch.Of, internal val turn: Int, val ask: List<String>) {
        /** The name of the track's picture, by which the helper knows it. */
        val ref: String get() = of.ref
    }

    /** What there is to show. */
    sealed class Shown {
        /** Nothing plays, or it is not known what. */
        data object Nothing : Shown()

        /** An answer is on its way. */
        data object Asking : Shown()

        /** No words are known for this track. */
        data object None : Shown()

        /** Whoever had the words says that nothing is sung in this track. `by` is its name for a program, where the helper gave it. */
        data class NothingSung(val by: String?) : Shown()

        data class Words(val sheet: LyricsSheet) : Shown()

        /** The words would come from a service on the web, and the listener has not said on this device that it may be asked. */
        data object Leave : Shown()

        /** Why there are none, in words. `failed` is true for something that went wrong. */
        data class Said(val words: String, val failed: Boolean) : Shown()

        /** What the page says in place of the track's words. Null where it shows them, and where nothing plays, which is said elsewhere. */
        val inPlace: String?
            get() = when (this) {
                Nothing, is Words -> null
                Asking -> "Asking for the lyrics\u2026"
                None -> "No lyrics are known for this track."
                is NothingSung -> if (by == LRCLIB) "LRCLIB has this track as one in which nothing is sung." else "This track is listed as one in which nothing is sung."
                Leave -> OF_LRCLIB
                is Said -> words
            }
    }

    /** Why a track has no words, whether something went wrong, and how often it did. */
    private class Fault(val words: String, val failed: Boolean, val times: Int)

    /** The track that Music is on. Null where it is on none. */
    private var of: PictureWatch.Of? = null

    /** Whether Music plays it, or stands still. */
    private var plays = false
    private var turn = 0
    private var underWay: Asking? = null

    /** What came for the last tracks, the newest last: their words, that none are known, or that nothing is sung. */
    private val kept = LinkedHashMap<PictureWatch.Of, Shown>()

    /** True where the helper said that it would have to ask a service on the web, and this device named none. */
    private var wantsLeave = false
    private var fault: Fault? = null
    private var again: Timer.Pending? = null
    private var older = false

    /** True while the page is open. */
    var isOpen = false
        set(value) {
            if (value == field) return
            field = value
            fault = null
            // A page that is opened again asks the helper again, and the listener again where the helper still has to ask.
            wantsLeave = false
            if (value) ask() else wait(null)
        }

    /** The services on the web that the listener has said the helper may ask, on this device. Every asking names them. */
    var asks: List<String> = emptyList()
        set(value) {
            if (value == field) return
            field = value
            wantsLeave = false
            fault = null
            // An asking that is under way named the old ones, and what is refused of it is not held against the new.
            underWay = null
            ask()
        }

    val shown: Shown
        get() {
            val of = of ?: return Shown.Nothing
            kept[of]?.let { return it }
            if (older) return Shown.Said(OLDER_HELPER, failed = false)
            if (wantsLeave) return Shown.Leave
            return fault?.let { Shown.Said(it.words, it.failed) } ?: Shown.Asking
        }

    /** What Music is on now, as the state has it, and whether it plays. Without a connection there is no state, and so there is no track. */
    fun track(of: PictureWatch.Of?, plays: Boolean) {
        val goesOn = plays && !this.plays
        this.plays = plays
        if (of != this.of) {
            this.of = of
            underWay = null
        } else if (!goesOn) {
            return
        }
        fault = null
        ask()
    }

    private fun ask() {
        wait(null)
        val of = of ?: return
        if (!isOpen || older || underWay != null || of in kept) return
        turn += 1
        val asking = Asking(of, turn, asks)
        underWay = asking
        send(asking)
    }

    /** Asks once more after this many milliseconds, or with null not by itself. */
    private fun wait(millis: Long?) {
        again?.cancel()
        again = millis?.let { timer.after(it) { ask() } }
    }

    /** How an asking ended. One that a newer one has taken the place of still tells of its own track. */
    fun answered(asking: Asking, outcome: Outcome) {
        val counts = asking == underWay
        if (counts) underWay = null
        when (outcome) {
            is Outcome.Done -> {
                val lyrics = outcome.reply.lyrics
                if (lyrics != null) keep(lyrics, asking.of) else if (counts) failed(Says.NO_LIST)
            }
            is Outcome.Refused -> {
                // That the helper is the older of the two is so for whatever plays by now.
                if (outcome.error.unknownRequest) older = true else if (counts) refused(asking, outcome.error)
            }
            // With no connection, the page says that, and the track is asked for again once there is one.
            is Outcome.Lost -> if (counts && outcome.connected) failed(Says.unanswered(connected = true))
        }
        changed()
    }

    private fun refused(asking: Asking, error: RemoteError) {
        when (error.code) {
            // Music has gone on, and the state that says so is on its way.
            Errors.WRONG_TRACK -> wait(WAITS)
            // Nothing was sent anywhere. Where this device named no service, the listener is asked. Where it named one, the
            // helper has none of that name, and its words say what it has.
            Errors.LYRICS_NOT_ALLOWED -> if (asking.ask.isEmpty()) wantsLeave = true else fault = Fault(error.message, failed = false, times = 0)
            else -> failed(error.message, error.retryAfter)
        }
    }

    private fun keep(lyrics: Lyrics, of: PictureWatch.Of) {
        kept.remove(of)
        kept[of] = if (lyrics.nothingSung) Shown.NothingSung(lyrics.from) else LyricsSheet.of(lyrics)?.let { Shown.Words(it) } ?: Shown.None
        if (kept.size > KEEPS) kept.remove(kept.keys.first())
    }

    private fun failed(words: String, seconds: Int? = null) {
        val times = (fault?.times ?: 0) + 1
        fault = Fault(words, failed = true, times = times)
        if (times < TRIES) wait(maxOf(WAITS, (seconds ?: 0) * 1_000L))
    }

    /** There is a new connection. The helper behind it may be another build than the one that had no words. What plays is told after this. */
    fun connected() {
        older = false
    }

    /** Another helper's words are not this one's. */
    fun forget() {
        kept.clear()
        fault = null
        wantsLeave = false
        older = false
        underWay = null
        of = null
        wait(null)
    }

    companion object {
        /** For how many tracks what came is kept. */
        const val KEEPS = 20

        /** How often one track is asked for when nothing comes of it. */
        const val TRIES = 3

        /** How long after a try that failed the next one is made, in milliseconds. */
        const val WAITS = 10_000L

        // What the page and Settings say. The app for the Apple TV has the same sentences.

        const val OLDER_HELPER = "The helper on the Mac is older than this, and has no lyrics. A newer one does."

        /** The one service on the web that this app asks its listener about. */
        const val LRCLIB = "lrclib"

        /** The question to the listener, before the Mac tells that service what plays. */
        const val LEAVE_TITLE = "Get lyrics from LRCLIB?"
        const val OF_LRCLIB =
            "The lyrics come from LRCLIB, a free service on the web. While this page is open, the Mac sends it the title, artist, album and length of each track that plays, one of your own library too."

        /** The two answers. The first is the one that is ready, and with it nothing is sent. */
        const val LEAVE_NO = "Not now"
        const val LEAVE_YES = "Get lyrics"

        /** What Settings says under the switch that takes the answer back, or gives it. */
        const val OF_THE_SWITCH =
            "The lyrics come from LRCLIB, a free service on the web. With this on, the Mac sends it the title, artist, album and length of each track that plays while the lyrics are open here, one of your own library too. With it off, nothing new is looked up for this device. Lyrics that the Mac has already are shown either way."
    }
}

/**
 * Whether the words go by with the music, or are where the listener has moved them.
 *
 * With times they go back to the music by themselves once they have been left alone for [WAITS].
 * Words without times stay where they were put, since there is nothing to go back to. While a finger
 * is on them they stay under it.
 */
class LyricsPlace(private val timer: Timer, private val changed: () -> Unit) {
    private var waiting: Timer.Pending? = null

    /** True from when the listener moved the words until they go with the music again. */
    var isMoved = false
        private set

    /** True while a finger is on them. */
    var isHeld = false
        private set

    /** A finger has come down on the words, or has gone from them. */
    fun held(on: Boolean, isTimed: Boolean) {
        if (on == isHeld) return
        isHeld = on
        if (on) waiting?.cancel() else if (isMoved) waits(isTimed)
        changed()
    }

    /** The listener has moved the words by some way, or they still go on from that. */
    fun moved(isTimed: Boolean) {
        waits(isTimed)
        if (isMoved) return
        isMoved = true
        changed()
    }

    private fun waits(isTimed: Boolean) {
        waiting?.cancel()
        waiting = if (isTimed && !isHeld) timer.after(WAITS) { back() } else null
    }

    /** Back to the music: the listener chose a line, or another track plays. */
    fun back() {
        waiting?.cancel()
        waiting = null
        if (!isMoved) return
        isMoved = false
        changed()
    }

    companion object {
        /** How long they are left alone before they go back to the music, in milliseconds. */
        const val WAITS = 5_000L
    }
}
