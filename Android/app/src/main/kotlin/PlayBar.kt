// SPDX-License-Identifier: GPL-3.0-only
package org.ratecue.remote

import android.app.Activity
import android.graphics.Rect
import android.view.View
import android.view.ViewGroup
import android.widget.TextView
import org.ratecue.remote.core.Says

/**
 * The bar at the foot of the library and of an album. While the helper is playing what was chosen
 * it names the choice and says each stage as it happens, as the specification asks. Otherwise it
 * names what Music plays. A tap leads to Now Playing.
 */
class PlayBar(private val activity: Activity, private val bar: View, toNowPlaying: () -> Unit) {
    private val title: TextView = bar.findViewById(R.id.bar_title)
    private val words: TextView = bar.findViewById(R.id.bar_words)

    /** What the bar last said of a choice. It is brought into sight when that changes, and at no other time. */
    private var saidOfChoice: String? = null

    init {
        bar.setOnClickListener {
            // What was said of a choice that has ended has been read by now.
            activity.controller.putAway()
            toNowPlaying()
        }
    }

    fun show(controller: Controller) {
        val progress = controller.progress
        val state = controller.state
        val track = state?.track
        val said: String
        // What the bar names, where it names a choice or a track.
        var named = ""
        when {
            progress != null -> {
                title.text = progress.title
                named = progress.title
                said = progress.words
                words.setTextColor(
                    activity.color(
                        when {
                            progress.failed -> R.attr.remoteWarning
                            progress.underWay -> R.attr.remoteAccent
                            else -> R.attr.remoteTextDim
                        },
                    ),
                )
            }
            track != null -> {
                title.text = track.title
                named = track.title
                said = listOf(track.artist, track.album).filter(String::isNotBlank).joinToString(" — ")
                words.setTextColor(activity.color(R.attr.remoteTextDim))
            }
            else -> {
                // With no connection the line at the top says so, and there is nothing to add here.
                title.setText(R.string.now_playing)
                said = state?.let(Says::noTrack).orEmpty()
                words.setTextColor(activity.color(R.attr.remoteTextDim))
            }
        }
        words.text = said
        words.visibility = if (said.isEmpty()) View.GONE else View.VISIBLE
        val spoken = listOf(activity.getString(R.string.bar_spoken), named, said).map { it.trim().trimEnd('.') }.filter { it.isNotEmpty() }.joinToString(". ")
        // Set only when it differs: it is read out each time it is set.
        if (spoken != bar.contentDescription?.toString()) bar.contentDescription = spoken

        // With the phone on its side the bar is at the foot of a side that scrolls, and its last
        // lines can be below the edge. What becomes of a tap is to be read without looking for it,
        // so the side is asked to show the whole bar and the space under it, once the bar has the
        // height of its new words.
        val ofChoice = progress?.words
        if (ofChoice != null && ofChoice != saidOfChoice) {
            bar.post {
                val under = (bar.layoutParams as? ViewGroup.MarginLayoutParams)?.bottomMargin ?: 0
                bar.requestRectangleOnScreen(Rect(0, 0, bar.width, bar.height + under))
            }
        }
        saidOfChoice = ofChoice
    }
}
