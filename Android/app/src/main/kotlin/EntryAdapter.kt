// SPDX-License-Identifier: GPL-3.0-only
package org.ratecue.remote

import android.content.Context
import android.view.LayoutInflater
import android.view.View
import android.view.ViewGroup
import android.widget.BaseAdapter
import android.widget.ImageView
import android.widget.TextView
import org.ratecue.remote.core.Edition
import org.ratecue.remote.core.Entry
import org.ratecue.remote.core.EntryKind
import org.ratecue.remote.core.RemoteState
import org.ratecue.remote.core.Says
import kotlin.math.roundToInt

/**
 * The lines of a list: a search's results, an album's tracks, the playlists, or a list of the
 * library. Each is shown as the helper gave it. A line carries no format: RateCue has one for what
 * plays and for nothing else.
 *
 * `more` is called with a song and its place in the list when the mark at the end of its line is
 * tapped. A list made without it has no such mark.
 *
 * The lines may come in groups, each under a heading: what a search of the library found is so
 * shown, as artists, albums and songs. A group with no lines has no heading either.
 *
 * A list in which a line names its cover has a place for a picture on every line, so that the
 * words stand in one column. `covers` puts the pictures in. An album's tracks have none: they
 * share one cover, which the album's screen shows once.
 */
class EntryAdapter(private val context: Context, private val covers: Covers? = null, private val more: ((Entry, Int) -> Unit)? = null) : BaseAdapter() {
    private class Row(view: View) : Names(view) {
        val number: TextView = view.findViewById(R.id.row_number)

        /** The cover is cut to the round corners of its place. */
        val picture: ImageView = view.findViewById<ImageView>(R.id.row_picture).apply { clipToOutline = true }
        val opens: View = view.findViewById(R.id.row_opens)

        /**
         * The mark for more. A button makes itself able to take the focus when it is made, whatever
         * its layout says, and a line that holds such a view is no longer the list's to tap: a tap
         * on the line would then do nothing. So that is taken from it here.
         */
        val more: View = view.findViewById<View>(R.id.row_more).apply { isFocusable = false }

        /** The space at the line's end, which the mark for more takes the place of where it is shown. */
        val end: Int = view.paddingEnd
    }

    /** The least width of the place for a track's number, and the room it leaves before the title. */
    private val numbers = (40 * context.resources.displayMetrics.density).roundToInt()
    private val gap = (8 * context.resources.displayMetrics.density).roundToInt()

    private class Headed(view: View) {
        val title: TextView = view.findViewById(R.id.section_title)
    }

    /** The lines in order, and among them the headings: an [Entry] is a line, and a [String] is the heading over the lines after it. */
    var rows: List<Any> = emptyList()
        private set
    private var entries: List<Entry> = emptyList()

    /** The album whose tracks these are, when they are an album's: each then has its number, and its artist only where it is another. */
    private var ofAlbumBy: String? = null
    private var discs = false

    /** Which of two editions that album is, where it is one: its head says so, and a track says it only where it is another. */
    private var edition: Edition? = null

    /** The longest number of the album's tracks. The place of the numbers is as wide as this one needs, so that the titles stand in one column. */
    private var longest = ""
    private var playing: RemoteState.Track? = null

    /** True for a list in which some line names its cover, and which is not an album's tracks. */
    private var pictured = false

    /**
     * Shows these lines. `ofAlbumBy` is the album's artist when they are an album's tracks,
     * `discs` is true when that album has more than one disc, and `edition` is the album's.
     * `playing` is the track Music has, which is marked where it is among the lines.
     */
    fun show(entries: List<Entry>, playing: RemoteState.Track?, ofAlbumBy: String? = null, discs: Boolean = false, edition: Edition? = null) =
        show(entries, entries, playing, ofAlbumBy, discs, edition)

    /** Shows lines in groups, each under its heading. A group that has no lines is left out, heading and all. */
    fun show(groups: List<Pair<String, List<Entry>>>, playing: RemoteState.Track?) {
        val rows = groups.filter { it.second.isNotEmpty() }.flatMap { (heading, lines) -> listOf<Any>(heading) + lines }
        show(rows, groups.flatMap { it.second }, playing, null, false, null)
    }

    private fun show(rows: List<Any>, entries: List<Entry>, playing: RemoteState.Track?, ofAlbumBy: String?, discs: Boolean, edition: Edition?) {
        // The state comes once a second while Music plays, and a list is not drawn again for the same lines.
        val mark = playing?.takeIf { now -> entries.any { it.isPlaying(now) } }
        val marked = this.playing?.takeIf { now -> this.entries.any { it.isPlaying(now) } }
        val sameMark = mark?.title == marked?.title && mark?.artist == marked?.artist && mark?.album == marked?.album
        if ((rows === this.rows || rows == this.rows) && ofAlbumBy == this.ofAlbumBy && discs == this.discs && edition == this.edition && sameMark) {
            this.playing = playing
            return
        }
        this.rows = rows
        this.entries = entries
        this.ofAlbumBy = ofAlbumBy
        this.discs = discs
        this.edition = edition
        this.longest = if (ofAlbumBy == null) "" else entries.map(::number).maxByOrNull { it.length }.orEmpty()
        this.playing = playing
        this.pictured = covers != null && ofAlbumBy == null && entries.any { it.artwork != null }
        notifyDataSetChanged()
    }

    override fun getCount(): Int = rows.size

    /** The line at a place in the list. Null where a heading is. */
    override fun getItem(position: Int): Entry? = rows[position] as? Entry

    override fun getItemId(position: Int): Long = position.toLong()

    override fun getViewTypeCount(): Int = 2

    override fun getItemViewType(position: Int): Int = if (rows[position] is Entry) LINE else HEADING

    // What Apple Music does not stream is listed, and is not to be tapped. Nor is a track Music has no file for, or a playlist with nothing in it. A heading is not a line.
    override fun areAllItemsEnabled(): Boolean = false

    override fun isEnabled(position: Int): Boolean = getItem(position)?.playable == true

    override fun getView(position: Int, convertView: View?, parent: ViewGroup): View {
        val entry = rows[position] as? Entry
        if (entry == null) {
            val view = convertView ?: LayoutInflater.from(context).inflate(R.layout.row_section, parent, false).also { it.tag = Headed(it) }
            (view.tag as Headed).title.text = rows[position].toString()
            return view
        }
        val view = convertView ?: LayoutInflater.from(context).inflate(R.layout.row_entry, parent, false).also { it.tag = Row(it) }
        val row = view.tag as Row
        val albumArtist = ofAlbumBy
        val now = playing?.takeIf(entry::isPlaying)

        // The artist and the album of the tracks Music has no name for come with no title, and are named here.
        val title = Says.named(entry)
        row.title.setTextColor(context.color(if (now != null) R.attr.remoteAccent else R.attr.remoteText))

        val number = if (albumArtist != null) number(entry) else ""
        row.number.text = number
        if (albumArtist != null) row.number.minWidth = maxOf(numbers, row.number.paint.measureText(longest).roundToInt() + gap)
        row.number.visibility = if (albumArtist != null) View.VISIBLE else View.GONE

        row.picture.visibility = if (pictured) View.VISIBLE else View.GONE
        covers?.show(row.picture, entry.artwork.takeIf { pictured })

        val why = Says.unplayable(entry)
        // A track Music goes past in a list says so where its artist would be, and stands back with what is not to be tapped.
        val past = Says.goesPast(entry)
        val under = when {
            why != null -> why
            past != null -> past
            // On its own album a track's artist is said only where it is not the album's, and that it is the clean version only where the album's head does not say it.
            albumArtist != null -> Says.whose(entry.artist.takeIf { it != albumArtist }.orEmpty(), entry.edition.takeIf { it != edition })
            else -> Says.under(entry)
        }
        val beside = Says.beside(entry)
        row.name(EditionMark.named(context, title, entry.edition), under, beside)
        row.opens.visibility = if (entry.opens) View.VISIBLE else View.GONE
        // A song that can be played can be played now or next. The mark at its end offers both, and reaches the line's end.
        val offers = more != null && entry.canPlayNext
        row.more.visibility = if (offers) View.VISIBLE else View.GONE
        row.more.contentDescription = if (offers) context.getString(R.string.row_more, title) else null
        row.more.setOnClickListener(if (offers) View.OnClickListener { more?.invoke(entry, position) } else null)
        view.setPaddingRelative(view.paddingStart, view.paddingTop, if (offers) 0 else row.end, view.paddingBottom)
        // The words under the title do not stand back with it: they say why, and are what is to be read there.
        val stands = if (why == null && past == null) 1f else STANDS_BACK
        row.number.alpha = stands
        row.picture.alpha = stands
        row.title.alpha = stands
        row.beside.alpha = stands
        row.opens.alpha = stands

        // Read out as one thing, and as the playing track where it is that.
        val explicit = if (entry.edition == Edition.Explicit) Says.EXPLICIT else ""
        val spoken = listOf(number, title, explicit, under, beside).map { it.trim().trimEnd('.') }.filter { it.isNotEmpty() }.joinToString(". ")
        view.contentDescription = if (now != null) context.getString(R.string.row_playing, spoken) else spoken
        return view
    }

    /** A track's number on its album, with its disc's before it where the album has more than one. */
    private fun number(entry: Entry): String {
        val number = entry.trackNumber ?: return ""
        return if (discs) "${entry.discNumber ?: 1}-$number" else number.toString()
    }

    private companion object {
        const val LINE = 0
        const val HEADING = 1
    }
}
