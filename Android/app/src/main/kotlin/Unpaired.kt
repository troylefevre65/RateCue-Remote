// SPDX-License-Identifier: GPL-3.0-only
package org.ratecue.remote

import android.app.Activity
import android.content.Intent
import android.graphics.Typeface
import android.text.SpannableString
import android.text.Spanned
import android.text.style.StyleSpan
import android.view.View
import android.widget.Button
import android.widget.TextView
import org.ratecue.remote.core.Link
import org.ratecue.remote.core.Says

/**
 * What stands in Now Playing's place while there is no pairing.
 *
 * An app from a store is opened by somebody who may have nothing on the Mac yet, and does nothing
 * without that. So before the first pairing this screen has two steps: the two apps for the Mac,
 * with what each is for and the address of the page they are on, and then pairing. The owner asked
 * for it on Dec 27, 2026. The address can be typed at the Mac or sent there, and a tap opens it here.
 *
 * A remote that was removed at the Mac has a helper there, and so has one whose pairing can no
 * longer be read. They are told that alone.
 *
 * The button for pairing is in sight all the while. Whoever has both apps already goes past nothing.
 */
class Unpaired(private val activity: Activity, private val root: View) {
    private val title: OneLine = root.findViewById(R.id.unpaired_title)
    private val words: TextView = root.findViewById(R.id.unpaired_text)
    private val pair: Button = root.findViewById(R.id.pair)

    /** The first step, and the name of the second, whose button is there in any case. */
    private val steps: List<View> = listOf(R.id.first_install, R.id.first_card, R.id.first_pair).map(root::findViewById)
    private val gap: View = root.findViewById(R.id.unpaired_gap)

    init {
        title.goesOnBelow(TITLE_LEAST)
        put(R.id.first_install, activity.getString(R.string.step, 1, Says.FIRST_INSTALL))
        put(R.id.first_helper, named(Says.FIRST_HELPER, activity.getString(R.string.helper_app)))
        put(R.id.first_which_mac, Says.FIRST_WHICH_MAC)
        put(R.id.first_ratecue, named(Says.FIRST_RATE_CUE, activity.getString(R.string.ratecue_app)))
        put(R.id.first_where_words, Says.FIRST_WHERE)
        put(R.id.first_send, Says.FIRST_SEND)
        put(R.id.first_pair, activity.getString(R.string.step, 2, Says.FIRST_PAIR))

        // In large letters the address goes on in another line after one of its strokes, and at no other place.
        val address: OneLine = root.findViewById(R.id.first_address)
        address.goesOnBelow(ADDRESS_LEAST)
        address.text = Says.PROJECT_PAGE.replace("/", "/\u200B").replace('-', '\u2011')
        address.contentDescription = Says.PROJECT_PAGE

        val where: View = root.findViewById(R.id.first_where)
        where.accessibilityDelegate = Taps(R.string.first_where_tap)
        // An old device that is kept as a remote may have no browser left. The address can be sent from it all the same.
        where.setOnClickListener { if (!activity.browse(Says.PROJECT_LINK)) send() }
        root.findViewById<View>(R.id.first_send).setOnClickListener { send() }
        pair.setOnClickListener { activity.startActivity(Intent(activity, PairActivity::class.java)) }
    }

    /** Comes on show, and says why there is no pairing. */
    fun show(link: Link, helper: String?, unreadable: Boolean) {
        val removed = link == Link.Removed
        val first = !removed && !unreadable
        title.setText(if (removed) R.string.removed_title else if (unreadable) R.string.unreadable_title else R.string.not_paired_title)
        words.text = if (removed) Says.link(link, helper) else if (unreadable) activity.getString(R.string.unreadable_text) else Says.FIRST_WHAT
        pair.setText(if (first) R.string.pair else R.string.pair_again)
        for (one in steps) one.visibility = if (first) View.VISIBLE else View.GONE
        gap.visibility = if (first) View.GONE else View.VISIBLE
        root.visibility = View.VISIBLE
    }

    fun hide() {
        root.visibility = View.GONE
    }

    private fun send() = activity.send(Says.PROJECT_LINK, subject = activity.getString(R.string.first_send_subject), title = Says.FIRST_SEND)

    private fun put(id: Int, words: CharSequence) {
        root.findViewById<TextView>(id).text = words
    }

    /** A sentence about an app, with the app's name at its beginning in bold. */
    private fun named(sentence: String, app: String): CharSequence = SpannableString(sentence).apply {
        if (sentence.startsWith(app)) setSpan(StyleSpan(Typeface.BOLD), 0, app.length, Spanned.SPAN_EXCLUSIVE_EXCLUSIVE)
    }

    private companion object {
        /** The least share of their size that the title and the address are written in to stay on one line. */
        const val TITLE_LEAST = 0.75f
        const val ADDRESS_LEAST = 0.85f
    }
}
