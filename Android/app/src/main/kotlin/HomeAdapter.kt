// SPDX-License-Identifier: GPL-3.0-only
package org.ratecue.remote

import android.content.Context
import android.view.LayoutInflater
import android.view.View
import android.view.ViewGroup
import android.widget.BaseAdapter
import android.widget.TextView
import org.ratecue.remote.core.HomeLine
import org.ratecue.remote.core.HomeListing
import org.ratecue.remote.core.HomeSection
import org.ratecue.remote.core.Says

/**
 * Apple Music's Home as one list: each section's title, and under it the section's lines. The
 * titles and the names are Apple Music's, as the helper passed them on. The library screen shows
 * it while nothing is searched for in Apple Music.
 *
 * An album has the mark of a line that opens. A playlist or a station that the helper gave no
 * reference for is dimmed and is not to be tapped: the helper does not play one. Where there is
 * such a line, the list begins with a few words that say so, which go up with it. A line carries
 * no picture and no format.
 */
class HomeAdapter(private val context: Context) : BaseAdapter() {
    private sealed class Row {
        class Note(val words: String) : Row()

        class Title(val section: HomeSection) : Row()

        class Line(val line: HomeLine) : Row()
    }

    private class Titled(view: View) {
        val title: TextView = view.findViewById(R.id.section_title)
        val reason: TextView = view.findViewById(R.id.section_reason)
    }

    private class Lined(view: View) {
        val title: TextView = view.findViewById(R.id.row_title)
        val under: TextView = view.findViewById(R.id.row_under)
        val beside: TextView = view.findViewById(R.id.row_beside)
        val opens: View = view.findViewById(R.id.row_opens)
    }

    private var shown: HomeListing? = null
    private var rows: List<Row> = emptyList()

    /** Shows this Home, or nothing. The same Home again draws nothing again, so the list stays where the listener has it. */
    fun show(listing: HomeListing?) {
        if (listing == shown) return
        shown = listing
        val note = if (listing != null && listing.offered < listing.lines) listOf(Row.Note(Says.HOME_NOT_ALL)) else emptyList()
        rows = note + listing?.sections.orEmpty().flatMap { section ->
            // A section that Apple Music gave no words for has its lines, and nothing over them.
            val title = if (section.title.isEmpty() && section.reason == null) emptyList() else listOf(Row.Title(section))
            title + section.lines.map { Row.Line(it) }
        }
        notifyDataSetChanged()
    }

    override fun getCount(): Int = rows.size

    /** The line at a place in the list. Null where a section's title is, and where the words at the head are. */
    override fun getItem(position: Int): HomeLine? = (rows[position] as? Row.Line)?.line

    override fun getItemId(position: Int): Long = position.toLong()

    override fun getViewTypeCount(): Int = 3

    override fun getItemViewType(position: Int): Int = when (rows[position]) {
        is Row.Note -> NOTE
        is Row.Title -> TITLE
        is Row.Line -> LINE
    }

    // Only a line is to be tapped, and of the lines only one the helper gave a reference for.
    override fun areAllItemsEnabled(): Boolean = false

    override fun isEnabled(position: Int): Boolean = getItem(position)?.offered == true

    override fun getView(position: Int, convertView: View?, parent: ViewGroup): View = when (val row = rows[position]) {
        is Row.Note -> ((convertView ?: LayoutInflater.from(context).inflate(R.layout.row_note, parent, false)) as TextView).apply { text = row.words }
        is Row.Title -> title(row.section, convertView, parent)
        is Row.Line -> line(row.line, convertView, parent)
    }

    private fun title(section: HomeSection, convertView: View?, parent: ViewGroup): View {
        val view = convertView ?: LayoutInflater.from(context).inflate(R.layout.row_section, parent, false).also { it.tag = Titled(it) }
        val titled = view.tag as Titled
        // With no title, what Apple Music says of the section stands where the title would.
        val reason = section.reason?.takeIf { section.title.isNotEmpty() }
        titled.title.text = section.title.ifEmpty { section.reason.orEmpty() }
        titled.reason.text = reason.orEmpty()
        titled.reason.visibility = if (reason == null) View.GONE else View.VISIBLE
        return view
    }

    private fun line(line: HomeLine, convertView: View?, parent: ViewGroup): View {
        val view = convertView ?: LayoutInflater.from(context).inflate(R.layout.row_entry, parent, false).also { it.tag = Lined(it) }
        val lined = view.tag as Lined
        val under = Says.under(line)
        val beside = line.trackCount?.let(Says::tracks).orEmpty()
        lined.title.text = line.title
        lined.under.text = under
        lined.beside.text = beside
        lined.opens.visibility = if (line.opens) View.VISIBLE else View.GONE
        view.alpha = if (line.offered) 1f else 0.5f

        // Read out as one thing, and with why where it is not to be tapped.
        view.contentDescription = listOfNotNull(line.title, under, beside, Says.HOME_NOT_PLAYED.takeIf { !line.offered })
            .map { it.trim().trimEnd('.') }.filter { it.isNotEmpty() }.joinToString(". ")
        return view
    }

    private companion object {
        const val NOTE = 0
        const val TITLE = 1
        const val LINE = 2
    }
}
