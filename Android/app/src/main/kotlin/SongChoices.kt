// SPDX-License-Identifier: GPL-3.0-only
package org.ratecue.remote

import android.app.Activity
import android.app.AlertDialog
import android.view.View
import org.ratecue.remote.core.Entry
import org.ratecue.remote.core.Says

/**
 * The ways to play a song, offered from its line by the mark at its end or by a press held on the
 * line: after the track that plays, or now, as a tap on the line does. What the helper then says
 * is in the bar at the foot.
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
            activity.controller.playNext(entry)
        }
        dialog.findViewById<View>(R.id.song_now)?.setOnClickListener {
            dialog.dismiss()
            activity.controller.play(entry)
        }
        return true
    }
}
