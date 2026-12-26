// SPDX-License-Identifier: GPL-3.0-only
package org.ratecue.remote

import android.content.Context
import android.view.LayoutInflater
import android.view.View
import android.view.ViewGroup
import android.widget.BaseAdapter
import android.widget.TextView
import org.ratecue.remote.core.Entry
import org.ratecue.remote.core.HomeLine
import org.ratecue.remote.core.Says
import org.ratecue.remote.core.StartPage
import org.ratecue.remote.core.StartRow

/**
 * The start page as one list: what the library screen shows while nothing is searched for in
 * Apple Music. [StartPage] says what is on it and in which order: the sections of Apple Music's
 * Home, each under its title, then the listener's own playlists, and at the end why there is no
 * Home where there is none.
 *
 * The titles and the names of Home are Apple Music's, as the helper passed them on. An album has
 * the mark of a line that opens. A playlist or a station that the helper gave no reference for is
 * dimmed and is not to be tapped: the helper does not play one. Where there is such a line, the
 * list begins with a few words that say so, which go up with it. A playlist of the listener's own
 * opens, as it does in the list of playlists. A line carries no picture and no format.
 */
class HomeAdapter(private val context: Context) : BaseAdapter() {
    private class Titled(view: View) {
        val title: TextView = view.findViewById(R.id.section_title)
        val reason: TextView = view.findViewById(R.id.section_reason)
    }

    private class Lined(view: View) {
        val title: TextView = view.findViewById(R.id.row_title)
        val under: TextView = view.findViewById(R.id.row_under)
        val beside: TextView = view.findViewById(R.id.row_beside)
        val opens: View = view.findViewById(R.id.row_opens)

        /** What is not to be tapped stands back, all but the words under its title: they say what it is, or why. */
        fun stands(back: Boolean) {
            val left = if (back) STANDS_BACK else 1f
            title.alpha = left
            beside.alpha = left
            opens.alpha = left
        }
    }

    private var rows: List<StartRow> = emptyList()

    /** Shows these rows. The same rows again draw nothing again, so the list stays where the listener has it. */
    fun show(rows: List<StartRow>) {
        if (rows == this.rows) return
        this.rows = rows
        notifyDataSetChanged()
    }

    override fun getCount(): Int = rows.size

    override fun getItem(position: Int): StartRow = rows[position]

    override fun getItemId(position: Int): Long = position.toLong()

    override fun getViewTypeCount(): Int = 4

    override fun getItemViewType(position: Int): Int = when (rows[position]) {
        is StartRow.Note -> NOTE
        is StartRow.Title -> TITLE
        is StartRow.Line, is StartRow.Own -> LINE
        is StartRow.Last -> LAST
    }

    // A title is not to be tapped. Of Home's lines only one the helper gave a reference for is, of
    // the playlists only one with tracks in it, and the words at the end only where they ask again.
    override fun areAllItemsEnabled(): Boolean = false

    override fun isEnabled(position: Int): Boolean = when (val row = rows[position]) {
        is StartRow.Line -> row.line.offered
        is StartRow.Own -> row.playlist.playable
        is StartRow.Last -> row.asks
        is StartRow.Note, is StartRow.Title -> false
    }

    override fun getView(position: Int, convertView: View?, parent: ViewGroup): View = when (val row = rows[position]) {
        is StartRow.Note -> ((convertView ?: LayoutInflater.from(context).inflate(R.layout.row_note, parent, false)) as TextView).apply { text = row.words }
        is StartRow.Title -> title(row, convertView, parent)
        is StartRow.Line -> line(row.line, convertView, parent)
        is StartRow.Own -> own(row.playlist, convertView, parent)
        is StartRow.Last -> ((convertView ?: LayoutInflater.from(context).inflate(R.layout.row_last, parent, false)) as TextView).apply {
            text = row.words
            // Where a tap asks the helper again, the row has the mark for that.
            setCompoundDrawablesRelativeWithIntrinsicBounds(0, 0, if (row.asks) R.drawable.ic_refresh else 0, 0)
        }
    }

    private fun title(row: StartRow.Title, convertView: View?, parent: ViewGroup): View {
        val view = convertView ?: LayoutInflater.from(context).inflate(R.layout.row_section, parent, false).also { it.tag = Titled(it) }
        val titled = view.tag as Titled
        titled.title.text = row.title
        titled.reason.text = row.reason.orEmpty()
        titled.reason.visibility = if (row.reason == null) View.GONE else View.VISIBLE
        return view
    }

    private fun lined(convertView: View?, parent: ViewGroup): View =
        convertView ?: LayoutInflater.from(context).inflate(R.layout.row_entry, parent, false).also { it.tag = Lined(it) }

    private fun line(line: HomeLine, convertView: View?, parent: ViewGroup): View {
        val view = lined(convertView, parent)
        val lined = view.tag as Lined
        val under = Says.under(line)
        val beside = line.trackCount?.let(Says::tracks).orEmpty()
        lined.title.text = line.title
        lined.under.text = under
        lined.under.visibility = View.VISIBLE
        lined.beside.text = beside
        lined.opens.visibility = if (line.opens) View.VISIBLE else View.GONE
        lined.stands(back = !line.offered)

        // Read out as one thing, and with why where it is not to be tapped.
        view.contentDescription = spoken(line.title, under, beside, Says.HOME_NOT_PLAYED.takeIf { !line.offered })
        return view
    }

    /** A playlist of the listener's own, drawn as the list of playlists draws it. */
    private fun own(playlist: Entry, convertView: View?, parent: ViewGroup): View {
        val view = lined(convertView, parent)
        val lined = view.tag as Lined
        val title = Says.named(playlist)
        // One with no tracks says so, and stands back with what is not to be tapped.
        val why = Says.unplayable(playlist)
        val beside = Says.beside(playlist)
        lined.title.text = title
        lined.under.text = why.orEmpty()
        lined.under.visibility = if (why == null) View.GONE else View.VISIBLE
        lined.beside.text = beside
        lined.opens.visibility = if (playlist.opens) View.VISIBLE else View.GONE
        lined.stands(back = why != null)
        view.contentDescription = spoken(title, why, beside)
        return view
    }

    private fun spoken(vararg parts: String?): String =
        parts.filterNotNull().map { it.trim().trimEnd('.') }.filter { it.isNotEmpty() }.joinToString(". ")

    private companion object {
        const val NOTE = 0
        const val TITLE = 1
        const val LINE = 2
        const val LAST = 3
    }
}
