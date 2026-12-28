// SPDX-License-Identifier: GPL-3.0-only
package org.ratecue.remote

import android.accessibilityservice.AccessibilityServiceInfo
import android.annotation.SuppressLint
import android.content.Context
import android.os.Build
import android.util.AttributeSet
import android.view.View
import android.view.accessibility.AccessibilityEvent
import android.view.accessibility.AccessibilityManager
import android.view.accessibility.AccessibilityNodeInfo
import android.widget.ListView
import android.widget.TextView

// What a screen reader is told beyond the words on the screen. The app was gone through with TalkBack, Android's own, on
// Dec 26, 2026, and each of these stands for something that was missed there, or was too much.

/** Sets a line's words, only where they differ. The state comes once a second, and Android tells of words each time they are set. */
fun TextView.say(words: String) {
    if (text?.toString() != words) text = words
}

/**
 * Sets a line's words, only where they differ, and has them read out where they are news. What a
 * screen has as it comes is none: read out, it takes the place of the screen's own name.
 */
fun TextView.say(words: String, news: Boolean) {
    if (text?.toString() == words) return
    accessibilityLiveRegion = if (news) View.ACCESSIBILITY_LIVE_REGION_POLITE else View.ACCESSIBILITY_LIVE_REGION_NONE
    text = words
}


/** Says whether a line is among what is read out. One that only says again what the mark over it says is not. */
fun View.readOut(isRead: Boolean) {
    importantForAccessibility = if (isRead) View.IMPORTANT_FOR_ACCESSIBILITY_AUTO else View.IMPORTANT_FOR_ACCESSIBILITY_NO
}

/** Whether a screen reader has the touches, and reads out what is on the screen. */
val Context.isReadOut: Boolean
    get() = (getSystemService(Context.ACCESSIBILITY_SERVICE) as? AccessibilityManager)?.isTouchExplorationEnabled == true

/** Whether a service has the device's keys, as Switch Access does for whoever goes through the screen with a switch or two. */
val Context.isSwitched: Boolean
    get() = (getSystemService(Context.ACCESSIBILITY_SERVICE) as? AccessibilityManager)
        ?.getEnabledAccessibilityServiceList(AccessibilityServiceInfo.FEEDBACK_ALL_MASK).orEmpty()
        .any { it.flags and AccessibilityServiceInfo.FLAG_REQUEST_FILTER_KEY_EVENTS != 0 }

/** Has words read out for what the screen shows without any, such as that a list has opened. */
fun View.tell(words: String) {
    if (words.isNotEmpty()) announceForAccessibility(words)
}

/**
 * Gives a page the name of what it shows from now on, and has it read out. One step came in the
 * place of another, and what was tapped went with that, so without the name a listener would be
 * left with nothing. Android has a place for it since its version 9.
 *
 * It is for the whole page and not for the part that came. That is a line of a page that scrolls,
 * and with a name of its own a screen reader took all of its words together.
 */
fun View.becomes(name: CharSequence) {
    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) accessibilityPaneTitle = name else tell(name.toString())
}

/** Has a screen reader begin with this view as a page gets another name. That can be said since Android 14, and before it a screen reader begins at the top. */
object Begins : View.AccessibilityDelegate() {
    override fun onInitializeAccessibilityNodeInfo(host: View, info: AccessibilityNodeInfo) {
        super.onInitializeAccessibilityNodeInfo(host, info)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE) info.setRequestInitialAccessibilityFocus(true)
    }
}

/**
 * Gives `then` what is on a view that is about to go: a screen reader, which reads out where it
 * comes to, and the focus of a device with keys. The reader would else go on from the first thing
 * on the screen. True where one was on the view.
 *
 * Android's lint asks an app to leave a reader's place to the reader. Here that place is going.
 */
@SuppressLint("AccessibilityFocus")
fun View.givesWay(then: View): Boolean {
    if (isFocused) then.requestFocus()
    return isAccessibilityFocused && then.performAccessibilityAction(AccessibilityNodeInfo.ACTION_ACCESSIBILITY_FOCUS, null)
}

/** Says that a view is a heading, by which a screen can be gone through. Android has headings since its version 9. */
fun View.heading(isOne: Boolean = true) {
    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) isAccessibilityHeading = isOne
}

/** Says how a view stands, such as a slider. There is a place for it since Android 11, and before that it follows the view's name. */
fun AccessibilityNodeInfo.state(host: View, words: String) {
    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
        stateDescription = words
    } else {
        contentDescription = host.context.getString(R.string.row_spoken, host.contentDescription, words)
    }
}

/** Says what a tap on a view does, where the view's own words do not. A screen reader says it after "Double-tap to". */
class Taps(private val does: Int) : View.AccessibilityDelegate() {
    override fun onInitializeAccessibilityNodeInfo(host: View, info: AccessibilityNodeInfo) {
        super.onInitializeAccessibilityNodeInfo(host, info)
        info.addAction(AccessibilityNodeInfo.AccessibilityAction(AccessibilityNodeInfo.ACTION_CLICK, host.context.getString(does)))
    }
}

/**
 * For a view that only holds others. The library's screen can take the focus, so that its search
 * field does not, and a list listens for a press held on its lines. By either a screen reader took
 * the whole of it for something to stop at, and had nothing to say there but "List".
 */
object Holds : View.AccessibilityDelegate() {
    override fun onInitializeAccessibilityNodeInfo(host: View, info: AccessibilityNodeInfo) {
        super.onInitializeAccessibilityNodeInfo(host, info)
        info.isFocusable = false
        info.isLongClickable = false
        info.removeAction(AccessibilityNodeInfo.AccessibilityAction.ACTION_FOCUS)
        info.removeAction(AccessibilityNodeInfo.AccessibilityAction.ACTION_LONG_CLICK)
    }

    /** That one of its lines is the selected one is not told: see [Rows]. */
    override fun sendAccessibilityEvent(host: View, eventType: Int) {
        if (eventType != AccessibilityEvent.TYPE_VIEW_SELECTED) super.sendAccessibilityEvent(host, eventType)
    }
}

/**
 * A list, of which a screen reader is told its lines and nothing besides. A screen reader keeps the
 * touches to itself, and Android then has a list select one of its lines, as it does for a device
 * with keys. That line was read out as the list came and once more when it was gone to, and as
 * "selected", which it is not: Songs may be, out of Songs, Albums and Artists.
 */
class Rows(context: Context, attributes: AttributeSet?) : ListView(context, attributes) {
    init {
        accessibilityDelegate = Holds
    }

    override fun onInitializeAccessibilityNodeInfoForItem(view: View, position: Int, info: AccessibilityNodeInfo) {
        super.onInitializeAccessibilityNodeInfoForItem(view, position, info)
        info.isSelected = false
        info.removeAction(AccessibilityNodeInfo.AccessibilityAction.ACTION_CLEAR_SELECTION)
    }
}

/**
 * For the bar that shows how far a track has come. It is read out as a time, which `words` makes at
 * the moment it is asked for, and not as so many in a hundred.
 *
 * The bar moves by itself for as long as the track plays, and Android tells of each move. A screen
 * reader that rested on it said one number after another. So only the moves the listener makes are
 * told: `moving` says whether one is being made.
 */
class TimeBar(private val words: () -> String, private val moving: () -> Boolean) : View.AccessibilityDelegate() {
    /** True while the track itself moves the bar. */
    var byItself = false

    override fun onInitializeAccessibilityNodeInfo(host: View, info: AccessibilityNodeInfo) {
        super.onInitializeAccessibilityNodeInfo(host, info)
        val said = words()
        if (said.isNotEmpty()) info.state(host, said)
    }

    /** Up to Android 10 a bar tells that it has moved a moment after it did, by this, and as so many in a hundred. The time is said in its place. */
    override fun sendAccessibilityEvent(host: View, eventType: Int) {
        if (eventType != AccessibilityEvent.TYPE_VIEW_SELECTED) super.sendAccessibilityEvent(host, eventType) else if (moving()) host.tell(words())
    }

    /** From Android 11 on it tells of it by this, while it is being moved. */
    override fun sendAccessibilityEventUnchecked(host: View, event: AccessibilityEvent) {
        if (!byItself) super.sendAccessibilityEventUnchecked(host, event)
    }
}
