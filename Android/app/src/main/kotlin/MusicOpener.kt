// SPDX-License-Identifier: GPL-3.0-only
package org.ratecue.remote

import android.view.View
import android.widget.Button

/**
 * "Open Music", the button where the app says that Music is not open on the Mac: in the picture's
 * place on Now Playing, and in the bar at the foot of the library. The owner asked for it on
 * Dec 26, 2026, for a Mac with no screen, where nobody opens Music for a listener with a remote.
 *
 * From the tap it reads "Opening Music…" and takes no other, until Music is open or it is known
 * that nothing came of it. It plays nothing, and a song that was refused before is not sent again.
 *
 * `asked` is what it reads from the tap. In the bar that is "Opening…" alone, which leaves the
 * words beside it the room they had.
 */
class MusicOpener(private val button: Button, private val controller: Controller, private val asked: Int = R.string.open_music_asked) {
    init {
        button.setOnClickListener { controller.openMusic() }
    }

    /** Shows the button where it is `offered`, as it stands with Music now. */
    fun show(offered: Boolean) {
        button.visibility = if (offered) View.VISIBLE else View.GONE
        val opening = controller.musicOpening
        button.isEnabled = !opening
        button.alpha = if (opening) FADED else 1f
        // What the tap did is read out. That it can be tapped again is not: why is said in another place.
        button.say(button.context.getString(if (opening) asked else R.string.open_music), news = opening)
    }

    private companion object {
        /** Closed, and its words are still to be read. */
        const val FADED = 0.6f
    }
}
