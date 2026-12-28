// SPDX-License-Identifier: GPL-3.0-only
package org.ratecue.remote

import android.app.Activity
import android.app.AlertDialog
import org.ratecue.remote.core.DeviceMatch
import org.ratecue.remote.core.Entry
import org.ratecue.remote.core.LouderNext

/**
 * What a screen asks in a window over itself: how to play a song, whether it is to be put next
 * though that makes the music louder, which playlist to add a track to, whether Music's volume is
 * to go to 100%, whether the helper is to be forgotten, what is to be seen of a device that does
 * not have the track's format.
 *
 * One is open at a time. It is put away when its screen goes from sight, since what is chosen then
 * would be chosen unseen. When the device is turned Android makes the screen again, and the new one
 * asks what the old one had open.
 */
class Question(private val activity: Activity) {
    /** What is asked, so that a screen that is made again can ask the same. */
    sealed class Of {
        /** How to play this song. */
        class Song(val song: Entry) : Of()

        /** Whether this song is to be put next, though that makes the music louder. */
        class Louder(val song: Entry, val asked: LouderNext.Asked) : Of()

        /** Which playlist to add a track to. The track is known by the name of its picture. */
        class Playlist(val track: String) : Of()

        /** Whether Music's volume is to go to 100%. */
        data object FullVolume : Of()

        /** Whether the helper is to be forgotten. */
        data object Forgetting : Of()

        /** What is to be seen of a device that does not have the track's format, where RateCue says this of it. */
        class Way(val device: DeviceMatch) : Of()
    }

    private var dialog: AlertDialog? = null

    /** What is open now. Null while nothing is. */
    var open: Of? = null
        private set

    /** What was open as the device was turned, for the screen that takes this one's place. */
    var turned: Of? = null
        private set

    /**
     * Asks this, in place of what is open. With `carefully` a keyboard's Enter chooses the way that
     * changes nothing. Android would have it choose the one that goes on, or neither.
     */
    fun ask(of: Of, dialog: AlertDialog, carefully: Boolean = false) {
        close()
        dialog.setOnDismissListener { if (this.dialog === dialog) forget() }
        this.dialog = dialog
        open = of
        dialog.show()
        // Only once its window is there does the button know that keys are used, and not touches.
        if (carefully) dialog.getButton(AlertDialog.BUTTON_NEGATIVE).run { post { requestFocus() } }
    }

    /** Puts away what is open. */
    fun close() {
        dialog?.dismiss()
        forget()
    }

    /** The screen has gone from sight, for good, for another, or to be made again for a turned device. */
    fun hidden() {
        turned = open.takeIf { activity.isChangingConfigurations }
        close()
    }

    private fun forget() {
        dialog = null
        open = null
    }
}
