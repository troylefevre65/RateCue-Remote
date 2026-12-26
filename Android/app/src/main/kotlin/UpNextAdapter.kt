// SPDX-License-Identifier: GPL-3.0-only
package org.ratecue.remote

import android.content.Context
import android.view.LayoutInflater
import android.view.View
import android.view.ViewGroup
import android.widget.BaseAdapter
import android.widget.ImageView
import android.widget.TextView
import org.ratecue.remote.core.FormatWords
import org.ratecue.remote.core.Says
import org.ratecue.remote.core.UpNextLine
import org.ratecue.remote.core.UpNextRow

/**
 * The rows of Up Next, as [org.ratecue.remote.core.UpNextPage] gives them. None is to be tapped:
 * the list is shown and not changed. `cover` gives the helper's name for a line's cover, where
 * there is one. Where no line has one, no line has a place for it.
 */
class UpNextAdapter(private val context: Context, private val covers: Covers, private val cover: (UpNextLine) -> String?) : BaseAdapter() {
    private class Lined(view: View) {
        val picture: ImageView = view.findViewById<ImageView>(R.id.row_picture).apply { clipToOutline = true }
        val title: TextView = view.findViewById<TextView>(R.id.row_title).apply { if (context.largeLetters) atMost(2) }
        val under: TextView = view.findViewById(R.id.row_under)
        val beside: TextView = view.findViewById(R.id.row_beside)
    }

    private class Worded(view: View) {
        val title: TextView = view.findViewById(R.id.section_title)
        val reason: TextView = view.findViewById(R.id.section_reason)
    }

    /** A list narrower than this shows no lengths, and with large letters none does: they would cut the titles short, and the titles are what it is looked at for. */
    private val narrow = if (context.largeLetters) Int.MAX_VALUE else context.resources.getDimensionPixelSize(R.dimen.up_next_narrow)
    private var rows: List<UpNextRow> = emptyList()
    private var pictured = false

    /** Shows these rows. The same rows again draw nothing again, so the list stays where the listener has it. */
    fun show(rows: List<UpNextRow>) {
        if (rows == this.rows) return
        this.rows = rows
        pictured = rows.any { it is UpNextRow.Line && cover(it.line) != null }
        notifyDataSetChanged()
    }

    override fun getCount(): Int = rows.size

    override fun getItem(position: Int): UpNextRow = rows[position]

    override fun getItemId(position: Int): Long = position.toLong()

    override fun getViewTypeCount(): Int = 2

    override fun getItemViewType(position: Int): Int = if (rows[position] is UpNextRow.Line) LINE else WORDS

    override fun areAllItemsEnabled(): Boolean = false

    override fun isEnabled(position: Int): Boolean = false

    override fun getView(position: Int, convertView: View?, parent: ViewGroup): View = when (val row = rows[position]) {
        is UpNextRow.Line -> line(row.line, convertView, parent)
        is UpNextRow.Title -> words(row.title, row.reason, convertView, parent)
        is UpNextRow.Note -> words(null, row.words, convertView, parent)
        is UpNextRow.Last -> words(null, row.words, convertView, parent)
    }

    private fun line(line: UpNextLine, convertView: View?, parent: ViewGroup): View {
        val view = convertView ?: LayoutInflater.from(context).inflate(R.layout.row_up_next, parent, false).also { it.tag = Lined(it) }
        val row = view.tag as Lined
        val title = Says.named(line)
        val under = Says.under(line)
        val length = line.duration?.let(FormatWords::time).orEmpty()
        row.title.text = title
        row.under.text = under
        row.under.visibility = if (under.isEmpty()) View.GONE else View.VISIBLE
        row.beside.text = length
        row.beside.visibility = if (length.isEmpty() || parent.width in 1 until narrow) View.GONE else View.VISIBLE
        row.picture.visibility = if (pictured) View.VISIBLE else View.GONE
        covers.show(row.picture, if (pictured) cover(line) else null)
        // Read out as one thing.
        view.contentDescription = listOf(title, under, length).map { it.trim().trimEnd('.') }.filter { it.isNotEmpty() }.joinToString(". ")
        return view
    }

    private fun words(title: String?, reason: String?, convertView: View?, parent: ViewGroup): View {
        val view = convertView ?: LayoutInflater.from(context).inflate(R.layout.row_up_next_words, parent, false).also { it.tag = Worded(it) }
        val row = view.tag as Worded
        row.title.text = title.orEmpty()
        row.title.visibility = if (title == null) View.GONE else View.VISIBLE
        view.heading(title != null)
        row.reason.text = reason.orEmpty()
        row.reason.visibility = if (reason == null) View.GONE else View.VISIBLE
        return view
    }

    private companion object {
        const val LINE = 0
        const val WORDS = 1
    }
}
