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
 * It sends nothing. It is told what was asked and what came, and it says what to show.
 */
class PlayWatch(private val timer: Timer, private val changed: () -> Unit) {
    /** What the screens show of the choice. `failed` is for the color of a warning. */
    data class Progress(val title: String, val words: String, val failed: Boolean, val underWay: Boolean)

    /** One choice of the listener's. */
    class Choice internal constructor(internal val title: String)

    var progress: Progress? = null
        private set

    private var current: Choice? = null

    /** The `id` of the current choice's request, once it is sent. */
    private var request: Int? = null
    private var ending: Timer.Pending? = null

    /** The listener chose something to play, by this name. It takes the place of any choice before it. */
    fun choose(title: String): Choice {
        val choice = Choice(title)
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

    /** How the request itself ended. Done means only that the helper accepted it: the events follow. */
    fun answered(choice: Choice, outcome: Outcome) {
        if (choice !== current) return
        when (outcome) {
            is Outcome.Done -> Unit
            is Outcome.Refused -> show(choice, outcome.error.message, failed = true, underWay = false)
            is Outcome.Lost -> {
                val words = when {
                    outcome.connected -> Says.PLAY_NO_ANSWER
                    // It was sent, and the connection went before the answer: the helper may have begun.
                    request != null -> Says.PLAY_LOST
                    else -> Says.PLAY_NOT_CONNECTED
                }
                show(choice, words, failed = true, underWay = false)
            }
        }
    }

    /** The helper reported a stage. One for another request than the current choice's is dropped. */
    fun event(event: PlayEvent) {
        val choice = current ?: return
        if (event.request != request || progress?.underWay != true) return
        show(
            choice,
            Says.stage(event),
            // Another choice in this one's place is no fault: somebody chose it.
            failed = event.stage == PlayStage.Failed && event.reason != Errors.REPLACED,
            underWay = !event.ends,
        )
    }

    /** The connection is gone. A sequence under way is then never heard of again. */
    fun lost() {
        val choice = current ?: return
        if (progress?.underWay == true) show(choice, Says.PLAY_LOST, failed = true, underWay = false)
    }

    /** Puts away what is shown, when the listener has read it. */
    fun dismiss() {
        if (progress?.underWay == true) return
        clear()
    }

    private fun show(choice: Choice, words: String, failed: Boolean, underWay: Boolean) {
        ending?.cancel()
        ending = null
        progress = Progress(choice.title, words, failed, underWay)
        val wait = when {
            underWay -> QUIET_FOR
            failed -> FAILURE_STAYS
            else -> END_STAYS
        }
        ending = timer.after(wait) {
            ending = null
            if (choice !== current) return@after
            if (underWay) {
                show(choice, Says.PLAY_NO_END, failed = true, underWay = false)
            } else {
                clear()
            }
        }
        changed()
    }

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

        /** How long the last stage stays on the screen after a sequence that ended well, and after one that did not. */
        const val END_STAYS = 4_000L
        const val FAILURE_STAYS = 15_000L
    }
}
