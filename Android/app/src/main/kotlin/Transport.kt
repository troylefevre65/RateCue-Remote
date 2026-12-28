// SPDX-License-Identifier: GPL-3.0-only
package org.ratecue.remote

import android.view.View
import android.widget.ImageButton
import org.ratecue.remote.core.Player
import org.ratecue.remote.core.TransportAction

/** The transport: back, play or pause, and the next track. Now Playing has it, and so has the page with the track's words. */
class Transport(root: View, private val controller: Controller) {
    private val back: ImageButton = root.findViewById(R.id.back)
    private val play: ImageButton = root.findViewById(R.id.play)
    private val next: ImageButton = root.findViewById(R.id.next)

    init {
        back.setOnClickListener { controller.transport(TransportAction.Back) }
        next.setOnClickListener { controller.transport(TransportAction.Next) }
        play.setOnClickListener {
            // Play or pause is said outright, by what the screen shows. A toggle sent twice, or
            // sent on an old state, would undo itself.
            controller.transport(if (isPlaying) TransportAction.Pause else TransportAction.Play)
        }
    }

    private val isPlaying: Boolean get() = controller.state?.music?.player == Player.Playing

    /** Shows how it stands with Music now. `canAct` is false while Music cannot be told anything. */
    fun changed(canAct: Boolean) {
        for (button in listOf(back, play, next)) {
            button.isEnabled = canAct
            button.alpha = if (canAct) 1f else 0.35f
        }
        play.setImageResource(if (isPlaying) R.drawable.ic_pause else R.drawable.ic_play)
        play.contentDescription = play.context.getString(if (isPlaying) R.string.pause else R.string.play)
    }
}
