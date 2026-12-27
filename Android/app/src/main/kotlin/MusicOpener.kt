// SPDX-License-Identifier: GPL-3.0-only
package org.ratecue.remote

import android.annotation.SuppressLint
import android.view.View
import android.view.accessibility.AccessibilityNodeInfo
import android.widget.Button

/**
 * "Open Music", the button where the app says that Music is not open on the Mac: in the picture's
 * place on Now Playing, and in the bar at the foot of the library. The owner asked for it on
 * Dec 26, 2026, for a Mac with no screen, where nobody opens Music for a listener with a remote.
 *
 * From the tap it reads "Opening Music…" and takes no other, until Music is open or it is known
 * that nothing came of it. It plays nothing, and a song that was refused before is not sent again.
 * Meanwhile it looks like a button that is not the one to tap, in dim words on the ground of a
 * card. It is not faded: "Opening Music…" is what there is to read just then. Nor is it closed by
 * Android's own means, which would take the focus from it.
 *
 * `asked` is what it reads from the tap. In the bar that is "Opening…" alone, which leaves the
 * words beside it the room they had. `then` says what came of it, and has the focus when the
 * button goes with it.
 */
class MusicOpener(private val button: Button, private val then: View, private val controller: Controller, private val asked: Int = R.string.open_music_asked) : View.AccessibilityDelegate() {
    /** True while the button was last drawn as one that has been tapped. */
    private var drawnOpening = false

    init {
        // A second tap while Music is being opened does nothing.
        button.setOnClickListener { controller.openMusic() }
        button.accessibilityDelegate = this
    }

    /** A screen reader says that the button is not to be tapped meanwhile. */
    override fun onInitializeAccessibilityNodeInfo(host: View, info: AccessibilityNodeInfo) {
        super.onInitializeAccessibilityNodeInfo(host, info)
        if (controller.musicOpening) info.isEnabled = false
    }

    /**
     * Shows the button where it is `offered`, as it stands with Music now. True where it goes and
     * a screen reader was on it. The reader would go on from the first thing on the screen, and
     * that Music is starting would not be heard. So it is given `then`, and reads that out: it need
     * not be read out as news too. The focus of a device with keys goes the same way.
     *
     * Android's lint asks an app to leave a reader's place to the reader. Here that place is going.
     */
    @SuppressLint("AccessibilityFocus")
    fun show(offered: Boolean): Boolean {
        if (!offered && button.isFocused) then.requestFocus()
        val passed = !offered && button.isAccessibilityFocused && then.performAccessibilityAction(AccessibilityNodeInfo.ACTION_ACCESSIBILITY_FOCUS, null)
        button.visibility = if (offered) View.VISIBLE else View.GONE
        val opening = controller.musicOpening
        if (opening != drawnOpening) {
            drawnOpening = opening
            button.setBackgroundResource(if (opening) R.drawable.bg_button else R.drawable.bg_button_main)
            button.setTextColor(button.context.color(if (opening) R.attr.remoteTextDim else R.attr.remoteOnAccent))
        }
        // What the tap did is read out. That it can be tapped again is not: why is said in another place.
        button.say(button.context.getString(if (opening) asked else R.string.open_music), news = opening)
        return passed
    }
}
