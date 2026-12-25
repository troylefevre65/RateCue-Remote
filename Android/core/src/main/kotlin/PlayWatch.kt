// SPDX-License-Identifier: GPL-3.0-only
package org.ratecue.remote.core

/**
 * The play sequence the listener last asked for, as the screens show it: what was chosen, and what
 * the helper says is happening to it while it happens.
 *
 * The helper accepts a `play` at once and then reports each stage in an event that names the
 * request by its `id`. A new choice takes the place of one under way, and what the helper still
 * says of the old one is dropped. The specification has a sequence end within 30 seconds and two
 * more for each track skipped, so one that has said nothing for longer than that is told so.
 *
 * A playlist asked for shuffled is such a sequence, with the same stages. What differs is what is
 * said at its end, and of a helper that does not have the request.
 *
 * A track asked to play after the one that plays is a choice too, and one with no stages: the
 * helper answers once, when it has taken the track or cannot, and that answer is its end.
 *
 * It sends nothing. It is told what was asked and what came, and it says what to show.
 */
class PlayWatch(private val timer: Timer, private val changed: () -> Unit) {
    /** What the screens show of the choice. `failed` is for the color of a warning. */
    data class Progress(val title: String, val words: String, val failed: Boolean, val underWay: Boolean)

    /**
     * One choice of the listener's. `next` is true for a track to play after the one that plays,
     * and `shuffled` for a playlist to be played in an order Music makes up.
     */
    class Choice internal constructor(internal val title: String, internal val next: Boolean = false, internal val shuffled: Boolean = false)

    var progress: Progress? = null
        private set

    private var current: Choice? = null

    /** The `id` of the current choice's request, once it is sent. */
    private var request: Int? = null
    private var ending: Timer.Pending? = null

    /**
     * The listener chose something to play, by this name. It takes the place of any choice before
     * it. `shuffled` is true for a playlist chosen to be played in an order Music makes up.
     */
    fun choose(title: String, shuffled: Boolean = false): Choice {
        val choice = Choice(title, shuffled = shuffled)
        current = choice
        request = null
        show(choice, Says.PLAY_ASKED, failed = false, underWay = true)
        return choice
    }

    /**
     * The listener chose a track to play after the one that plays, by this name. Nothing that plays
     * is replaced by it. In this watch it takes the place of any choice before it, as every choice does.
     */
    fun next(title: String): Choice {
        val choice = Choice(title, next = true)
        current = choice
        request = null
        show(choice, Says.PLAY_ASKED, failed = false, underWay = true)
        return choice
    }

    /** The request was sent with this `id`, or with null could not be sent. */
    fun sent(choice: Choice, id: Int?) {
        if (choice !== current) return
        if (id == null) {
            // With no connection the answer has said so already.
            if (progress?.underWay == true) show(choice, Says.PLAY_NOT_CONNECTED, failed = true, underWay = false)
            return
        }
        request = id
    }

    /**
     * How the request itself ended. For a choice to play, done means only that the helper accepted
     * it: the events follow. For a track to play next, done is the end: the helper has taken it.
     */
    fun answered(choice: Choice, outcome: Outcome) {
        if (choice !== current) return
        when (outcome) {
            is Outcome.Done -> if (choice.next) show(choice, Says.NEXT_TAKEN, failed = false, underWay = false)
            is Outcome.Refused -> {
                // A helper that does not know the request is said in the app's words, and any other refusal in the helper's.
                val words = when {
                    choice.next -> Says.notNext(outcome.error)
                    choice.shuffled -> Says.notShuffled(outcome.error)
                    else -> outcome.error.message
                }
                show(choice, words, failed = true, underWay = false)
            }
            is Outcome.Lost -> {
                val words = when {
                    outcome.connected -> if (choice.next) Says.NEXT_NO_ANSWER else Says.PLAY_NO_ANSWER
                    // It was sent, and the connection went before the answer: the helper may have begun.
                    request != null -> lostWords(choice)
                    else -> Says.PLAY_NOT_CONNECTED
                }
                show(choice, words, failed = true, underWay = false)
            }
        }
    }

    /**
     * Up Next is being looked at for the track this choice put next. That the helper took it
     * stays said meanwhile, so that what the look finds is read beside the track's name.
     */
    fun looking(choice: Choice) {
        if (choice !== current || !choice.next || progress?.words != Says.NEXT_TAKEN) return
        show(choice, Says.NEXT_TAKEN, failed = false, underWay = false, stays = LOOK_STAYS)
    }

    /** What that look found. It is the end of the choice, as the helper's answer is where nothing is looked at. */
    fun looked(choice: Choice, found: UpNextWatch.Found) {
        if (choice !== current || !choice.next || progress?.words != Says.NEXT_TAKEN) return
        val missing = found == UpNextWatch.Found.Missing
        show(choice, Says.found(found), failed = false, underWay = false, stays = if (missing) FAILURE_STAYS else END_STAYS)
    }

    /** The helper reported a stage. One for another request than the current choice's is dropped, and a track to play next has no stages. */
    fun event(event: PlayEvent) {
        val choice = current ?: return
        if (choice.next || event.request != request || progress?.underWay != true) return
        // The station that is on already goes on. Nothing went wrong, and the helper's words say what happened.
        val wentOn = event.stage == PlayStage.Failed && event.reason == Errors.MUSIC_WENT_ON
        // Another choice in this one's place is no fault either: somebody chose it.
        val failed = event.stage == PlayStage.Failed && event.reason != Errors.REPLACED && !wentOn
        show(
            choice,
            Says.stage(event, choice.shuffled),
            failed = failed,
            underWay = !event.ends,
            // The words for the station are two sentences, and stay as long as a warning does.
            stays = if (failed || wentOn) FAILURE_STAYS else END_STAYS,
        )
    }

    /** The connection is gone. A sequence under way is then never heard of again. */
    fun lost() {
        val choice = current ?: return
        if (progress?.underWay == true) show(choice, lostWords(choice), failed = true, underWay = false)
    }

    /** Puts away what is shown, when the listener has read it. */
    fun dismiss() {
        if (progress?.underWay == true) return
        clear()
    }

    /** `stays` is how long the words are there once nothing more is awaited. */
    private fun show(choice: Choice, words: String, failed: Boolean, underWay: Boolean, stays: Long = if (failed) FAILURE_STAYS else END_STAYS) {
        ending?.cancel()
        ending = null
        progress = Progress(choice.title, words, failed, underWay)
        ending = timer.after(if (underWay) QUIET_FOR else stays) {
            ending = null
            if (choice !== current) return@after
            if (underWay) {
                show(choice, if (choice.next) Says.NEXT_NO_ANSWER else Says.PLAY_NO_END, failed = true, underWay = false)
            } else {
                clear()
            }
        }
        changed()
    }

    /** What is said of a choice whose connection went after it was sent. */
    private fun lostWords(choice: Choice): String = if (choice.next) Says.NEXT_LOST else Says.PLAY_LOST

    private fun clear() {
        ending?.cancel()
        ending = null
        current = null
        request = null
        if (progress == null) return
        progress = null
        changed()
    }

    companion object {
        /** A sequence that has said nothing for this long is taken to have been lost, in milliseconds. */
        const val QUIET_FOR = 45_000L

        /** How long the last stage stays on the screen after a sequence that ended well, and after one that did not or whose ending has more to read. */
        const val END_STAYS = 4_000L
        const val FAILURE_STAYS = 15_000L

        /** How long "Plays next." stays while Up Next is looked at. The look may be three askings, over some three seconds. */
        const val LOOK_STAYS = 12_000L
    }
}
