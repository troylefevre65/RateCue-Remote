// SPDX-License-Identifier: GPL-3.0-only
package org.ratecue.remote

import android.text.SpannableStringBuilder
import android.text.Spanned
import android.text.style.ForegroundColorSpan
import android.view.View
import android.widget.Button
import android.widget.ListView
import android.widget.TextView
import org.ratecue.remote.core.RemoteState
import org.ratecue.remote.core.Says
import org.ratecue.remote.core.UpNextInstead
import org.ratecue.remote.core.UpNextPage

/**
 * Up Next on Now Playing: a line that names the track that comes after the playing one, and the
 * list of what is queued, which a tap on the line puts in the picture's place. The owner asked for
 * it on Dec 25, 2026, so that a track put next can be seen to be next without waiting to hear it.
 *
 * On a phone the line is under the state of the connection, between the way to the library and
 * the way to Settings, where it takes nothing from the picture. On a tablet, with `beside`, that
 * line is over the whole window, and Up Next is under the track's names.
 *
 * It is there only for a helper that has answered the request. What it says is Music's own list,
 * or the helper's account of it, and the opened list says which.
 *
 * While Music does not know the helper it has no list, and the opened panel has a button for the
 * passcode that mends it. The digits are then in the list's place until somebody has typed them
 * in Music, and the list follows by itself.
 */
class UpNextPanel(private val controller: Controller, root: View, beside: Boolean, asked: Boolean, private val turned: () -> Unit) {
    private val context = root.context
    private val line: TextView = root.findViewById<TextView>(if (beside) R.id.up_next_under else R.id.up_next_top).apply {
        // On a phone the line is between two marks and as high as they are. Beside the library it has room for a second.
        if (beside && context.largeLetters) atMost(2)
    }

    /** What is tapped: the line, and on a phone the whole of the place it is in, which is higher. */
    private val place: View = if (beside) line else root.findViewById(R.id.middle)
    private val panel: View = root.findViewById(R.id.up_next)
    private val list: ListView = root.findViewById(R.id.up_next_list)
    private val instead: View = root.findViewById(R.id.up_next_instead)
    private val words: TextView = root.findViewById(R.id.up_next_words)
    private val digits: TextView = root.findViewById(R.id.up_next_digits)
    private val after: TextView = root.findViewById(R.id.up_next_after)
    private val offer: Button = root.findViewById(R.id.up_next_offer)
    private val adapter = UpNextAdapter(context, controller.covers, controller::coverOf)

    /** What the line was last given: the words, and whether the list was open. */
    private var given: Pair<String, Boolean>? = null

    /** What stands in the list's place, as it was last given. */
    private var insteadGiven: UpNextInstead? = null

    /** True from when there are digits to type in Music until the list has come. */
    private var typing = false

    /** The listener opened the list, and has not put it away. */
    var asked = asked
        private set

    /** True while the list is in the picture's place. It is not while no track plays, and comes back with one. */
    var open = false
        private set

    init {
        // What is moved under the panel's round corners is cut off by them.
        panel.clipToOutline = true
        list.adapter = adapter
        // The property, and not the value this was made with, which has the same name here.
        place.setOnClickListener { turn(!this.asked) }
        place.isClickable = false
        offer.setOnClickListener { controller.showPasscode() }
    }

    private fun turn(to: Boolean) {
        asked = to
        if (to) {
            list.setSelection(0)
            controller.upNextOpened()
        } else {
            controller.upNextPutAway()
        }
        turned()
        // The line that was tapped goes on naming the same track, so that the list has come is said.
        if (open == to) place.tell(context.getString(if (to) R.string.up_next_opened else R.string.up_next_closed))
    }

    /** Puts the list away, and gives the picture its place back. */
    fun close() = turn(false)

    /** Puts it away without a word to anybody: Now Playing was left for so long that its picture is what it is come back to. */
    fun forget() {
        asked = false
    }

    /** Shows what there is now. */
    fun changed(state: RemoteState?) {
        val there = state?.track != null && controller.upNextKnown
        line.visibility = if (there) View.VISIBLE else View.GONE
        place.isClickable = there
        val now = asked && there
        if (now != open) {
            open = now
            panel.animate().cancel()
            panel.visibility = if (now) View.VISIBLE else View.GONE
            if (now) {
                panel.alpha = 0f
                panel.animate().alpha(1f).setDuration(COMES_IN).start()
            }
        }
        if (!there) return

        val listing = controller.upNext
        val said = controller.upNextSaid
        val repeat = state?.music?.repeat
        val passcode = controller.passcode
        name(Says.comes(listing, said, repeat, notPaired = passcode != null))
        if (!now) {
            typing = false
            return
        }
        adapter.show(UpNextPage.rows(listing, repeat))
        val other = UpNextPage.instead(listing, said, repeat, passcode)
        if (other != null) inPlace(other) else listed()
        instead.visibility = if (other == null) View.GONE else View.VISIBLE
        list.visibility = if (other == null) View.VISIBLE else View.INVISIBLE
    }

    /** Puts the words, the digits with what goes under them, and the button in the list's place. What is the same as before is not written again, since it would be read out again. */
    private fun inPlace(now: UpNextInstead) {
        if (now == insteadGiven) return
        insteadGiven = now
        typing = now.digits != null || typing && now.offer == null
        if (now.words != words.text?.toString()) words.text = now.words
        // The button goes with the tap on it. Android then gave the focus to the first thing on the
        // screen, a screen reader went there, and the digits were never heard. So the words have it.
        if (now.offer == null && offer.isFocused) words.requestFocus()
        // Apart from each other, so that they are read out one by one too.
        val apart = now.digits?.toList()?.joinToString(" ").orEmpty()
        if (apart != digits.text?.toString()) digits.text = apart
        digits.visibility = if (now.digits == null) View.GONE else View.VISIBLE
        val then = now.after.orEmpty()
        if (then != after.text?.toString()) after.text = then
        after.visibility = if (now.after == null) View.GONE else View.VISIBLE
        offer.text = now.offer
        offer.visibility = if (now.offer == null) View.GONE else View.VISIBLE
    }

    /**
     * The list has lines to show, and the words go. Where they had the focus, the line that names
     * the track that comes has it then, and is read out with it. That the digits were typed at the
     * Mac and brought the list is said to a listener in any case.
     */
    private fun listed() {
        insteadGiven = null
        val read = words.isFocused && place.requestFocus()
        if (typing && !read) place.tell(context.getString(R.string.up_next_opened))
        typing = false
    }

    /** Writes the line: the words Up Next, dimmed, the title that comes, and the mark for what a tap does. */
    private fun name(comes: String) {
        if (given == comes to open) return
        given = comes to open
        val words = SpannableStringBuilder(context.getString(R.string.up_next_begins)).append(' ')
        val dim = words.length
        words.append(comes)
        words.setSpan(ForegroundColorSpan(context.color(R.attr.remoteTextDim)), 0, dim, Spanned.SPAN_EXCLUSIVE_EXCLUSIVE)
        line.text = words
        line.setCompoundDrawablesRelativeWithIntrinsicBounds(0, 0, if (open) R.drawable.ic_chevron_up else R.drawable.ic_chevron_down, 0)
        // On a phone it is read out after the state of the connection, which is in the same place to tap.
        line.contentDescription = context.getString(if (open) R.string.up_next_tap_closes else R.string.up_next_tap_opens, comes)
    }

    private companion object {
        /** How long the list takes to come, in milliseconds. */
        const val COMES_IN = 160L
    }
}
