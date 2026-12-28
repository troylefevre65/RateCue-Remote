// SPDX-License-Identifier: GPL-3.0-only
package org.ratecue.remote

import android.app.Activity
import android.app.AlertDialog
import android.view.View
import org.ratecue.remote.core.Entry
import org.ratecue.remote.core.LouderNext
import org.ratecue.remote.core.Loudness
import org.ratecue.remote.core.Says

/**
 * The ways to play a song, offered from its line by the mark at its end or by a press held on the
 * line: after the track that plays, or now, as a tap on the line does. What the helper then says
 * is in the bar at the foot. Where a song put next makes the music louder at once, that is asked
 * about before anything is sent.
 */
class SongChoices(private val activity: Activity, private val question: Question) {
    /** Offers the ways to play this song. False for a line that has only the one: what is not a song, and a song that cannot be played. */
    fun offer(entry: Entry): Boolean {
        if (!entry.canPlayNext) return false
        val whose = Says.under(entry)
        val dialog = AlertDialog.Builder(activity)
            .setTitle(EditionMark.named(activity, Says.named(entry), entry.edition))
            .setMessage(whose.ifEmpty { null })
            .setView(R.layout.song_choices)
            .setNegativeButton(R.string.cancel, null)
            .create()
        question.ask(Question.Of.Song(entry), dialog)
        // The buttons are there once it is shown.
        dialog.findViewById<View>(R.id.song_next)?.setOnClickListener {
            dialog.dismiss()
            putNext(entry, said = null)
        }
        dialog.findViewById<View>(R.id.song_now)?.setOnClickListener {
            dialog.dismiss()
            activity.controller.play(entry)
        }
        return true
    }

    /** Has the song put next, or asks first. `said` is what the listener was told and chose to go on after. */
    private fun putNext(entry: Entry, said: LouderNext.Asked?) {
        activity.controller.playNext(entry, said)?.let { ask(entry, it) }
    }

    /** Asks whether the song is to be put next though the music gets louder. Only the second of the two ways on sends anything. */
    private fun ask(entry: Entry, asked: LouderNext.Asked) {
        val dialog = AlertDialog.Builder(activity)
            .setTitle(asked.title)
            // The number stays with its unit where a line ends.
            .setMessage(Loudness.ways(asked.words).first())
            .setNegativeButton(LouderNext.CANCEL, null)
            .setPositiveButton(LouderNext.GO_ON) { _, _ -> putNext(entry, asked) }
            .create()
        question.ask(Question.Of.Louder(entry, asked, helper), dialog, carefully = true)
    }

    /**
     * Asks again what was open as the screen was turned, or as it went from sight. Not when that is
     * long ago, since its words are of what played then, and not once another helper is paired,
     * which does not know the song. Nothing is sent then, as after Cancel.
     */
    fun askAgain(was: Question.Of.Louder) {
        if (was.helper == helper && activity.controller.timer.tick() - was.leftAt <= WAITS) ask(was.song, was.asked)
    }

    /** The helper that is paired, by its certificate. */
    private val helper: String? get() = activity.controller.pairing?.certificate?.hex

    private companion object {
        /** How long after its screen went from sight the question before a song is put next is asked again, in milliseconds. */
        const val WAITS = 5 * 60_000L
    }
}
