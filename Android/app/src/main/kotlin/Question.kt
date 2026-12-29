// SPDX-License-Identifier: GPL-3.0-only
package org.ratecue.remote

import android.app.Activity
import android.app.AlertDialog
import android.os.SystemClock
import org.ratecue.remote.core.DeviceMatch
import org.ratecue.remote.core.Entry
import org.ratecue.remote.core.LouderNext

/**
 * What a screen asks in a window over itself: how to play a song, whether it is to be put next
 * though that makes the music louder, which playlist to add a track to, whether Music's volume is
 * to go to 100%, whether the helper is to be forgotten, what is to be seen of a device that does
 * not have the track's format, whether a service on the web may be asked for the words of what plays.
 *
 * One is open at a time. It is put away when its screen goes from sight, since what is chosen then
 * would be chosen unseen. When the device is turned Android makes the screen again, and the new one
 * asks what the old one had open. The question that says to turn the amplifier down is asked again
 * too when its screen is come back to: another app may be what turns it down.
 */
class Question(private val activity: Activity) {
    /** What is asked, so that a screen that is made again can ask the same. */
    sealed class Of {
        /** How to play this song. */
        class Song(val song: Entry) : Of()

        /**
         * Whether this song is to be put next, though that makes the music louder. `helper` is the
         * one the song was found at, by its certificate.
         */
        class Louder(val song: Entry, val asked: LouderNext.Asked, val helper: String?) : Of() {
            /** When its screen went from sight with it open, by the app's own clock, in milliseconds. */
            var leftAt = 0L
        }

        /** Which playlist to add a track to. The track is known by the name of its picture. */
        class Playlist(val track: String) : Of()

        /** Whether Music's volume is to go to 100%. */
        data object FullVolume : Of()

        /** Whether the helper is to be forgotten. */
        data object Forgetting : Of()

        /** What is to be seen of a device that does not have the track's format, where RateCue says this of it. */
        class Way(val device: DeviceMatch) : Of()

        /** Whether the helper may ask a service on the web for the words of what plays. */
        data object Lyrics : Of()
    }

    private var dialog: AlertDialog? = null

    /** What is open now. Null while nothing is. */
    var open: Of? = null
        private set

    /**
     * What was open as the device was turned, for the screen that takes this one's place. Also what
     * was open as the screen went from sight, where that is asked again when it is come back to.
     */
    var turned: Of? = null
        private set

    /**
     * Asks this, in place of what is open. The second of two taps on what opened it does nothing in
     * its window, and the second of two on an answer does nothing on the page beneath.
     *
     * With `carefully` a keyboard's Enter chooses the way that changes nothing, where Android would
     * have it choose the one that goes on, or neither. And at first the one that goes on takes no
     * tap, and a finger beside the question does not put it away: nobody has read it yet.
     */
    fun ask(of: Of, dialog: AlertDialog, carefully: Boolean = false) {
        close()
        val second = activity.controller.secondTap
        dialog.setOnDismissListener {
            if (this.dialog === dialog) forget()
            second.did()
        }
        this.dialog = dialog
        open = of
        dialog.show()
        dialog.window?.run { callback = Touches.Between(activity, second, callback) }
        second.did()
        // Where the app comes in front with a question open, that is what is there, and its screen beneath is told of nothing.
        second.came(SystemClock.uptimeMillis())
        if (!carefully) return
        // Only once its window is there does the button know that keys are used, and not touches.
        dialog.getButton(AlertDialog.BUTTON_NEGATIVE).run { post { requestFocus() } }
        dialog.setCanceledOnTouchOutside(false)
        dialog.getButton(AlertDialog.BUTTON_POSITIVE).run {
            isEnabled = false
            postDelayed({
                isEnabled = true
                dialog.setCanceledOnTouchOutside(true)
            }, SETTLES)
        }
    }

    /** Puts away what is open. */
    fun close() {
        dialog?.dismiss()
        forget()
    }

    /** The same where nobody has answered, and what was asked is over. A finger that was on its way to an answer does nothing beneath. */
    fun closeByItself() {
        dialog?.window?.decorView?.let(activity.controller.secondTap::changed)
        close()
    }

    /** The screen has gone from sight, for good, for another, or to be made again for a turned device. */
    fun hidden() {
        val was = open
        if (was is Of.Louder) was.leftAt = activity.controller.timer.tick()
        turned = was.takeIf { activity.isChangingConfigurations || it is Of.Louder }
        close()
    }

    private fun forget() {
        dialog = null
        open = null
    }

    private companion object {
        /** How long a question asked with care stands before the way that goes on can be tapped, and a tap beside it counts, in milliseconds. */
        const val SETTLES = 700L
    }
}
