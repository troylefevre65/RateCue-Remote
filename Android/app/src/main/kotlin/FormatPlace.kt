// SPDX-License-Identifier: GPL-3.0-only
package org.ratecue.remote

import android.content.Context
import android.graphics.drawable.Drawable
import android.text.SpannableStringBuilder
import android.text.Spanned
import android.text.style.ForegroundColorSpan
import android.view.View
import android.widget.TextView
import org.ratecue.remote.core.DeviceMatch
import org.ratecue.remote.core.DeviceWatch
import org.ratecue.remote.core.FormatWords
import org.ratecue.remote.core.Loudness
import org.ratecue.remote.core.RemoteState
import org.ratecue.remote.core.Says

/** RateCue's mark of a warning for a device that differs, and a quiet one for a device that does so on purpose. */
fun Context.markOf(device: DeviceMatch): Drawable? = getDrawable(if (device == DeviceMatch.OnPurpose) R.drawable.ic_not_equal else R.drawable.ic_warning)

/** How high a mark among words is, against the size of their letters. */
private const val MARK_HIGH = 1.25f

/** The size of letters from which on names, and not what is said of the format, have the first place. Android 14 and later have such sizes. */
private const val LARGE = 1.5f

/** How small the letters under the format may get to stay on one line, as a share of their size. */
private const val LEAST = 0.85f

/** Words with a mark before them that is one of them. Beside them it would take its room from every line, and stand at the edge where the words are in the middle. */
fun marked(mark: Drawable?, words: String, gap: String): SpannableStringBuilder = SpannableStringBuilder().apply {
    mark?.let { append("\uFFFC", MarkSpan(it, MARK_HIGH), Spanned.SPAN_EXCLUSIVE_EXCLUSIVE).append(gap) }
    append(words)
}

/**
 * The format, in its small place, and the rest of what RateCue says of it. On Now Playing the rest
 * is behind a tap on the format. Where what plays is shown alone nothing is there to be tapped, and
 * it stands open.
 *
 * The format is RateCue's. Its text and its certainty are shown as they came. When RateCue gave
 * none, none is shown, and why is said without a tap.
 *
 * Where Music turns the track down or up by itself, how far stands after the format, and the rest
 * has it in words. It has a color of its own, which the owner asked for on Dec 26, 2026, so that
 * nobody takes it for Music's volume slider: that is a notice in the warning's color, with a button
 * that puts it back. Nor does it say how sure the format is.
 *
 * Right under the format stands how the track was mastered, where that is to be called out, and
 * what the level costs it of its bits. The owner asked on Dec 27, 2026 for the loudness war to be
 * called out, and the bits that it takes. That has the level's color. A dynamic master is good news,
 * and has the color of the names. The words behind the tap say the same and more, and the line gives
 * way to them. What plays alone is read from further away, and has the line and not the words.
 *
 * The device stands among the rest too, with RateCue's words on whether it has the track's format.
 * Where it has not, there is a mark before the format, unless the listener chose none. What the
 * mark is for is said by those words, or by the notice while there is one.
 */
class FormatPlace(root: View, private val standsOpen: Boolean = false) {
    private val context = root.context
    private val format: FormatLine = root.findViewById(R.id.format)

    /** With the largest letters the names come first, and there is no room for the line under the format where that has nothing to say. */
    private val large = context.resources.configuration.fontScale >= LARGE

    /** How the track was mastered, and how many of its bits get through. Where the names are under the format, it is under them with the largest letters. */
    val callOut: FormatLine = root.findViewById<FormatLine>(R.id.format_call_out_under)?.takeIf { large } ?: root.findViewById(R.id.format_call_out)
    private val details: View = root.findViewById(R.id.format_details)
    private val certainty: TextView = root.findViewById(R.id.format_certainty)
    private val level: FormatLine = root.findViewById(R.id.format_level)
    private val next: FormatLine = root.findViewById(R.id.format_next)
    private val device: FormatLine = root.findViewById(R.id.format_device)
    private val match: FormatLine = root.findViewById(R.id.format_match)

    /** What stands at the format: the mark before it, the format, and what stands after it. */
    private var given: Triple<DeviceMatch?, String, String?>? = null

    /** What the line under the format says, and what the words behind the tap say of the same. */
    private var called: String? = null
    private var told: String? = null

    init {
        if (large) {
            root.findViewById<View>(R.id.format_call_out).visibility = View.GONE
        } else if (!standsOpen) {
            // The room is that of one line, and words a little too long for it are written smaller. Its height stays what it was.
            // What plays alone has its letters written smaller all together, by the place they are in.
            callOut.staysOnOneLine(LEAST)
            callOut.minHeight = callOut.paint.fontMetricsInt.run { bottom - top } + callOut.paddingTop + callOut.paddingBottom
        }
    }

    /** Shows what this state has. `seen` is what is seen of a device that does not have the format, and `open` whether the rest is to stand under it. */
    fun show(state: RemoteState?, seen: DeviceWatch.Shown?, open: Boolean) {
        val mark = seen?.mark
        callOut(state?.takeIf { Says.noFormat(it) == null && (standsOpen || !open) })
        if (state == null) {
            format.visibility = View.GONE
            details.visibility = View.GONE
            return
        }
        format.visibility = View.VISIBLE
        val given = state.format
        val why = Says.noFormat(state)
        if (why != null) {
            badge(mark, context.getString(R.string.format_none), null)
            format.setTextColor(context.color(R.attr.remoteTextDim))
            certainty.text = why
            certainty.visibility = View.VISIBLE
            level.visibility = View.GONE
            next.visibility = View.GONE
            device.visibility = View.GONE
            match.visibility = View.GONE
            details.visibility = View.VISIBLE
            format.contentDescription = spoken(context.getString(R.string.format_spoken, context.getString(R.string.format_none)), why)
            return
        }
        val text = given.text
        badge(mark, text ?: context.getString(R.string.format_dash), FormatWords.level(state))
        format.setTextColor(
            context.color(
                when {
                    text == null -> R.attr.remoteTextDim
                    given.confirmed -> R.attr.remoteConfirmed
                    else -> R.attr.remoteEstimate
                },
            ),
        )
        // While Music does not play RateCue has no format, and the line says so in place of
        // RateCue's word for a format it could not find.
        val sure = Says.idleFormat(state) ?: given.certainty
        certainty.text = sure.orEmpty()
        certainty.visibility = if (sure.isNullOrBlank()) View.GONE else View.VISIBLE
        val levelled = Says.level(state)
        if (levelled != told) level.put(Loudness.ways(levelled.orEmpty()))
        told = levelled
        level.setTextColor(context.color(if (Loudness.warns(state)) R.attr.remoteLevel else R.attr.remoteText))
        level.visibility = if (levelled == null || standsOpen) View.GONE else View.VISIBLE

        // What Music has prepared, marked as that and not as what is playing.
        val then = state.next?.let(FormatWords::upNext)?.let { context.getString(R.string.format_next, it) }
        line(next, then)
        val beside = if (standsOpen) DeviceWatch.standingAlone(state, seen) else DeviceWatch.behindTheTap(state, noticed = seen?.notice != null)
        val had = beside?.format?.let { context.getString(R.string.format_device, it) }
        line(device, had)
        line(match, beside?.match)
        // Where RateCue has a word on the device, that has the room of two lines, whichever of them there are. So nothing moves while a device follows to the next track, or in a pause.
        if (standsOpen && state.device?.let { it.switching || it.matchText != null } == true) {
            match.roomOf = if (had == null) 2 else 1
            if (beside?.match == null) match.visibility = View.INVISIBLE
        }
        val more = !sure.isNullOrBlank() || levelled != null || then != null || beside != null
        details.visibility = if (open && more) View.VISIBLE else View.GONE

        // Spoken as RateCue speaks it: the format, then its certainty.
        val said = if (text == null) context.getString(R.string.format_none) else context.getString(R.string.format_spoken, text)
        format.contentDescription = spoken(said, sure, levelled, then, had, beside?.match)
    }

    /**
     * Puts the format in its small place, with the mark of a device that does not have it before
     * it and what Music turns the track to after it. They are the words of one line, and in large
     * letters or beside the library they go on in as many lines as they need. The mark stands in the
     * format's first line, or over it where that line has no room for it.
     */
    private fun badge(mark: DeviceMatch?, words: String, level: String?) {
        val given = Triple(mark, words, level)
        if (given == this.given) return
        this.given = given
        val drawn = mark?.let(context::markOf)
        fun way(format: String, gap: String) = marked(drawn, format, gap).apply {
            level?.let { append("  ").append(it, ForegroundColorSpan(context.color(R.attr.remoteLevel)), Spanned.SPAN_EXCLUSIVE_EXCLUSIVE) }
        }
        val ways = FormatWords.ways(words)
        format.put(ways.dropLast(1).map { way(it, gap = "\u00A0\u00A0") } + ways.map { way(it, gap = "  ") })
    }

    /** Puts on the line under the format what is to be called out in this state, or leaves its room empty. Without a state it has none. */
    private fun callOut(state: RemoteState?) {
        val words = state?.let(Loudness::callOut)
        if (words != called) {
            called = words
            callOut.put(Loudness.ways(words.orEmpty()))
        }
        if (words != null) callOut.setTextColor(context.color(if (Loudness.warns(state)) R.attr.remoteLevel else R.attr.remoteText))
        callOut.visibility = if (words != null) View.VISIBLE else if (large || state?.track == null) View.GONE else View.INVISIBLE
    }

    /** A line with a format in it, or none. */
    private fun line(line: FormatLine, words: String?) {
        line.words = words.orEmpty()
        line.visibility = if (words == null) View.GONE else View.VISIBLE
    }

    /** The parts as sentences, one after another, for a screen reader. */
    private fun spoken(vararg parts: String?): String =
        parts.filterNotNull().map { it.trim().trimEnd('.') }.filter { it.isNotEmpty() }.joinToString(". ") + "."
}
