// SPDX-License-Identifier: GPL-3.0-only
package org.ratecue.remote.core

import kotlinx.serialization.json.JsonObject

/**
 * How it stands with the passcode that makes the helper one of Music's remotes, as the reply to
 * `musicPairing` gives it.
 */
data class Passcode(
    /** True while the helper waits for somebody to type the digits in Music. */
    val open: Boolean,
    /** True once Music has taken the helper by the passcode made last. */
    val added: Boolean = false,
    /** What to type, while it is open. */
    val digits: String? = null,
    /** What Music lists the helper as, below Devices in its sidebar. */
    val name: String? = null,
    /** For how many seconds more the digits count. */
    val seconds: Int? = null,
) {
    companion object {
        /** Null when the answer does not say how it stands, or waits for digits that it does not have. */
        fun read(fields: JsonObject): Passcode? {
            val open = fields.flag("open") ?: return null
            val digits = fields.text("passcode")?.trim()?.takeIf { it.isNotEmpty() }
            if (open && digits == null) return null
            return Passcode(open, fields.flag("added") == true, digits, fields.text("name")?.trim()?.takeIf { it.isNotEmpty() }, fields.whole("seconds"))
        }
    }
}

/**
 * The passcode on the screen, by which Music at the Mac comes to say what plays next.
 *
 * Music tells its queue to the remotes it knows and to nobody else. It comes to know one when
 * somebody at the Mac types the four digits which that remote shows, and Apple's Remote is added
 * so. Here the helper makes the digits, and the helper is what Music comes to know. This handset
 * shows them. They are good for nothing but to be typed in Music at that Mac.
 *
 * No event says that they were typed. So while they are shown the helper is asked every two
 * seconds how it stands, for the five minutes they count for at the most. Once Music has taken
 * the helper, `taken` is called.
 *
 * An offer is never ended from here. To put the list away does not end it, nor does leaving the
 * screen: the phone may be carried to the Mac dark, somebody may go there with the digits in mind,
 * and another remote may show the same ones. Nor does Music bear it well when an offer goes just as
 * somebody types: on Dec 25, 2026 the Music at the development Mac quit over that. So an offer is
 * left to run out.
 */
class PasscodeWatch(
    private val timer: Timer,
    private val send: (Asking) -> Unit,
    private val changed: () -> Unit,
    private val taken: () -> Unit,
) {
    /** One asking of the helper. `open` is what the request has by that name: true to have the digits, and null to hear how it stands. */
    class Asking internal constructor(internal val turn: Int, val open: Boolean?)

    /** What there is to show. */
    sealed class Shown {
        /** Nobody has asked for the digits. */
        data object None : Shown()

        /** They were asked for and have not come. */
        data object Asked : Shown()

        /** These are to be typed in Music, which lists the helper by this name, within so many minutes. */
        data class Digits(val digits: String, val name: String?, val minutes: Int?) : Shown()

        /** The helper waits no more and Music has not taken it: nobody typed the digits in time, or they were wrong too often. */
        data object RanOut : Shown()

        /** There are none to be had, and why. */
        data class Failed(val words: String) : Shown()
    }

    var shown: Shown = Shown.None
        private set

    /** True while the helper waits for digits this handset shows, or was asked for them. */
    val underWay: Boolean get() = shown == Shown.Asked || shown is Shown.Digits

    private var turn = 0
    private var isConnected = false
    private var pending: Timer.Pending? = null
    private val lookers = HashSet<Any>()

    /** The listener asked for the digits. Where the helper waits for some already, it gives the same ones. */
    fun begin() {
        if (underWay) return
        show(Shown.Asked)
        ask(true)
    }

    /**
     * The listener put the list away. Digits that the helper waits for are there again when it is
     * opened. Why there are none has been read, and is not said a second time.
     */
    fun putAway() {
        if (!underWay) show(Shown.None)
    }

    /** The screen the digits are on has come in sight. */
    fun seen(by: Any) {
        if (lookers.add(by) && lookers.size == 1) resume()
    }

    /** It has gone from sight. The digits count on meanwhile. */
    fun unseen(by: Any) {
        lookers.remove(by)
        if (lookers.isEmpty()) stop()
    }

    fun connected() {
        isConnected = true
        resume()
    }

    /** The connection is gone. The helper waits all the same, and is asked how it stands after the next hello. */
    fun lost() {
        isConnected = false
        rest()
        if (shown == Shown.Asked) show(Shown.None)
    }

    /** The helper is another, or there is none. */
    fun forget() {
        lost()
        show(Shown.None)
    }

    /** How an asking ended. An answer to an older one is dropped. */
    fun answered(asking: Asking, outcome: Outcome) {
        if (asking.turn != turn) return
        when (outcome) {
            is Outcome.Done -> took(outcome.reply.passcode)
            is Outcome.Refused -> show(Shown.Failed(outcome.error.message.trim().ifEmpty { Says.NO_PASSCODE }))
            is Outcome.Lost -> when {
                // The digits on the screen are good all the same.
                shown is Shown.Digits -> later()
                outcome.connected -> show(Shown.Failed(Says.unanswered(true)))
                else -> show(Shown.None)
            }
        }
    }

    private fun took(came: Passcode?) {
        val digits = came?.digits
        when {
            came == null -> show(Shown.Failed(Says.NO_PASSCODE))
            came.open && digits != null -> {
                show(Shown.Digits(digits, came.name, came.seconds?.let { maxOf(1, (it + 59) / 60) }))
                later()
            }
            came.added -> {
                show(Shown.None)
                taken()
            }
            else -> show(Shown.RanOut)
        }
    }

    private fun ask(open: Boolean?) {
        stop()
        turn += 1
        send(Asking(turn, open))
    }

    private fun resume() {
        if (shown is Shown.Digits && isConnected && lookers.isNotEmpty() && pending == null) ask(null)
    }

    private fun later() {
        stop()
        if (!isConnected || lookers.isEmpty()) return
        pending = timer.after(ASKS_AGAIN) {
            pending = null
            ask(null)
        }
    }

    private fun stop() {
        pending?.cancel()
        pending = null
    }

    /** What is still to be answered is of no matter any more. */
    private fun rest() {
        stop()
        turn += 1
    }

    private fun show(now: Shown) {
        if (now == shown) return
        shown = now
        changed()
    }

    companion object {
        /** How long after an answer the helper is asked how it stands, while the digits are in sight, in milliseconds. */
        const val ASKS_AGAIN = 2_000L
    }
}
