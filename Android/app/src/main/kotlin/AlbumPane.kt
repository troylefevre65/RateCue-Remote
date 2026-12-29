// SPDX-License-Identifier: GPL-3.0-only
package org.ratecue.remote

import android.app.Activity
import android.view.LayoutInflater
import android.view.View
import android.widget.Button
import android.widget.ImageView
import android.widget.ListView
import android.widget.TextView
import org.ratecue.remote.core.Link
import org.ratecue.remote.core.Says
import org.ratecue.remote.core.Wire

/**
 * An album from Apple Music's catalog: its names, its tracks in order, and the ways to play it.
 * The button plays it from its first track, and a tap on a track plays the album from that track.
 * The helper does that one skip at a time, and the bar at the foot says each stage as it happens.
 * The mark at the end of a track's line, or a press held on the line, offers to play that track
 * next instead: by itself, after the track that plays.
 *
 * The album and its tracks are the [Controller]'s. This screen shows the one that was open as it
 * was made.
 *
 * With `beside` it is on the library's side of a tablet's window, with Now Playing beside it.
 */
class AlbumPane(activity: Activity, root: View, private val moves: Moves, private val beside: Boolean = false) : Pane(activity, root) {
    private val link: TextView = findViewById(R.id.link)

    /** The cover is cut to the round corners of its place. */
    private val cover: ImageView = findViewById<ImageView>(R.id.album_cover).apply { clipToOutline = true }
    private val title: MarkedTitle = findViewById(R.id.album_title)
    private val artist: TextView = findViewById(R.id.album_artist)
    private val play: Button = findViewById(R.id.play_album)
    private val more: Button = findViewById(R.id.more)
    private val status: TextView = findViewById(R.id.status)
    private val list: ListView = findViewById(R.id.list)
    private val bar = PlayBar(activity, findViewById(R.id.bar), if (beside) null else moves::toNowPlaying)
    private val steady = Steady(list, controller.secondTap, ::lines)
    private val adapter = EntryAdapter(context, controller.covers) { song, place -> if (steady.meant(place, song)) ways.offer(song) }
    private val opened: Controller.Opened? = controller.album

    /** The words after the last track, where Apple Music lists fewer than the album has. */
    private var last: TextView? = null

    override val name: Int get() = R.string.album_title
    override val called: String get() = opened?.entry?.let(Says::named) ?: super.called

    // Put away, or never there: the app was started afresh behind this screen.
    override val stands: Boolean get() = opened != null && controller.album === opened

    init {
        list.adapter = adapter
        title.heading()
        // The line keeps its room, as in the library's lists.
        if (beside) link.visibility = View.INVISIBLE

        findViewById<View>(R.id.back).setOnClickListener { moves.back() }
        play.setOnClickListener { opened?.listing?.let(controller::play) }
        more.setOnClickListener {
            // An album names its artist and gives no reference for one. The artist is searched for by name, and opens on its albums.
            val by = opened?.let { it.listing?.artist ?: it.entry.artist }.orEmpty()
            if (by.isNotBlank()) {
                controller.albumsBy(by)
                moves.toSearch()
            }
        }
        list.setOnItemClickListener { _, _, position, _ -> adapter.getItem(position)?.takeIf { steady.meant(position, it) }?.let(controller::play) }
        // A press held on a track offers the ways to play it, as the mark at its end does.
        list.setOnItemLongClickListener { _, _, position, _ ->
            val track = adapter.getItem(position)
            !steady.meant(position, track) || track?.let(ways::offer) == true
        }
        // Where the tracks did not come, a tap on what says so asks for them again.
        status.setOnClickListener { controller.listAgain() }
    }

    override fun shown() {
        super.shown()
        controller.albumShown()
    }

    override fun hidden() {
        controller.albumHidden()
        question.hidden()
    }

    override fun closed() {
        opened?.let(controller::close)
    }

    /** What is in the list, line by line. */
    private fun lines(): List<Any> = adapter.rows

    override fun changed() {
        val paired = controller.pairing
        val opened = opened
        if (paired == null || controller.link == Link.Removed || opened == null || !stands) {
            // No helper, or no album. There is nothing to show.
            moves.back()
            return
        }
        steady.through { refresh(opened, paired.helper) }
    }

    /** Shows what there is now of this album, from this helper. */
    private fun refresh(opened: Controller.Opened, helper: String) {
        val controller = controller
        link.say(Says.link(controller.link, helper), news = settled)
        link.setTextColor(color(if (controller.link is Link.Connected) R.attr.remoteTextDim else R.attr.remoteWarning))

        val listing = opened.listing
        val by = listing?.artist ?: opened.entry.artist
        val edition = listing?.edition ?: opened.entry.edition
        title.show(EditionMark.named(context, listing?.title ?: opened.entry.title, edition))
        // An album of Apple Music's names its cover, from a helper that names covers: the line it was opened from, and then the
        // album itself. It is asked for in the size it is shown at, in hundreds of pixels, and the line's picture stands in until it comes.
        val named = listing?.artwork ?: opened.entry.artwork
        cover.visibility = if (named == null) View.GONE else View.VISIBLE
        val side = cover.layoutParams.width
        controller.covers.show(cover, named, Wire.artworkSize(side))
        val whose = Says.whose(by, edition)
        artist.say(whose)
        artist.visibility = if (whose.isEmpty()) View.GONE else View.VISIBLE
        more.visibility = if (by.isBlank()) View.GONE else View.VISIBLE
        val playable = listing != null && listing.tracks.any { it.streamable }
        play.isEnabled = playable
        play.alpha = if (playable) 1f else 0.4f

        val words = opened.said ?: if (opened.asking && listing == null) Says.ASKING else null
        status.say(words.orEmpty(), news = settled || opened.failed)
        status.setTextColor(color(if (opened.failed) R.attr.remoteWarning else R.attr.remoteTextDim))
        status.asksAgain(opened.failed)
        status.visibility = if (words == null) View.GONE else View.VISIBLE

        adapter.show(listing?.tracks.orEmpty(), controller.state?.track, ofAlbumBy = by, discs = listing?.discs == true, edition = edition)
        sayAtTheEnd(listing?.let { Says.cameShort(it.tracks.size, opened.entry.trackCount) })
        bar.show(controller, news = settled)
    }

    /** Puts words after the last track, where the listener looks for the ones that are missing, or takes them away. */
    private fun sayAtTheEnd(words: String?) {
        if (words == null) {
            last?.let(list::removeFooterView)
            last = null
            return
        }
        val line = last ?: (LayoutInflater.from(context).inflate(R.layout.row_last, list, false) as TextView).also {
            list.addFooterView(it, null, false)
            last = it
        }
        line.say(words)
    }
}
