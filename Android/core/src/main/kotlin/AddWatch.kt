// SPDX-License-Identifier: GPL-3.0-only
package org.ratecue.remote.core

/**
 * The adding of the track that plays to a playlist, from the choice until it is known what came
 * of it.
 *
 * Where the connection goes after the request went out, the Mac may have added the track all the
 * same. The app says so, and reads the playlists again once the helper is back, since they say
 * which it was. It never sends the request a second time by itself: that could add the track
 * twice. One that could not be sent has changed nothing, and that is said. QA's review found on
 * Dec 28, 2026 that the app said nothing of either.
 *
 * It is the same where the helper has told Music to add the track and could not see it in the
 * playlist, for which every helper after 0.3.18 answers [Errors.NOT_CONFIRMED]. Its words send the
 * listener to the playlist, so the app reads the playlists again then too, and sends nothing twice.
 *
 * It sends nothing. It is told what was asked and what came.
 */
class AddWatch {
    /** True from the choice of a playlist until the request has ended. No other is chosen meanwhile. */
    var isAsked = false
        private set

    /** True from a request that may have been done and was not seen to be, until the playlists have been read again. */
    var isInDoubt = false
        private set

    /** A playlist is chosen. False while another one is asked for, and nothing is to be sent then. */
    fun asks(): Boolean {
        if (isAsked) return false
        isAsked = true
        return true
    }

    /** The request has ended. What is given back is what to say of one with no answer, and null for one that the helper has answered: that is said by its answer. */
    fun ended(outcome: Outcome): String? {
        isAsked = false
        // One that is in doubt stays so when another, chosen meanwhile, was refused or could not be sent.
        if (outcome is Outcome.Refused && outcome.error.code == Errors.NOT_CONFIRMED) isInDoubt = true
        if (outcome !is Outcome.Lost) return null
        if (outcome.connected) return Says.ADD_UNANSWERED
        if (outcome.sent) isInDoubt = true
        return if (outcome.sent) Says.ADD_LOST else Says.PLAY_NOT_CONNECTED
    }

    /** The helper has listed the playlists, as Music has them by now. */
    fun looked() {
        isInDoubt = false
    }
}
