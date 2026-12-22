// SPDX-License-Identifier: GPL-3.0-only
package org.ratecue.remote

import android.app.Activity
import android.content.Intent
import android.os.Bundle
import android.view.View
import android.widget.AbsListView
import android.widget.Button
import android.widget.ListView
import android.widget.RadioGroup
import android.widget.TextView
import org.ratecue.remote.core.Entry
import org.ratecue.remote.core.EntryKind
import org.ratecue.remote.core.LibraryList
import org.ratecue.remote.core.Link
import org.ratecue.remote.core.Says

/**
 * One screen of the library's lists: a list of the whole library, what an artist, a genre or a
 * composer has, an album's songs, or a playlist's tracks.
 *
 * A tap on a song plays it, and a tap on any other line opens it as the next screen, to the right.
 * The mark at the end of a song's line, or a press held on the line, offers to play it next
 * instead: by itself, after the track that plays. A playlist has two buttons: one plays it from
 * its top, and one shuffled, in an order Music makes up. A tap on one of its tracks plays it from
 * that track. An album of the library has no button: the helper plays a track of the library and
 * not an album of it, and the screen says so.
 *
 * The lines come a page at a time, and the next page is asked for as the listener nears the end of
 * what has come. The list is the [Controller]'s. This screen shows the one at its depth.
 */
class BrowseActivity : Activity(), Controller.Watcher {
    private lateinit var link: TextView
    private lateinit var refresh: View
    private lateinit var title: TextView
    private lateinit var by: TextView
    private lateinit var count: TextView
    private lateinit var buttons: View
    private lateinit var play: Button
    private lateinit var shuffle: Button
    private lateinit var note: TextView
    private lateinit var lists: RadioGroup
    private lateinit var choices: List<Pair<View, LibraryList>>
    private lateinit var status: TextView
    private lateinit var list: ListView
    private lateinit var bar: PlayBar
    private lateinit var adapter: EntryAdapter
    private lateinit var ways: SongChoices

    private var light = false
    private var depth = 0

    /** The list this screen shows. It is the same one for as long as the screen lasts. */
    private var part: Controller.Part? = null

    /** True while the screen itself sets a view to what the controller has. It is then not the listener choosing. */
    private var setting = false

    /** True once a line was opened, until this screen is in front again. A second tap in that moment opens nothing. */
    private var opening = false

    override fun onCreate(savedInstanceState: Bundle?) {
        dress()
        light = controller.options.light
        super.onCreate(savedInstanceState)
        setContentView(R.layout.browse)
        depth = intent.getIntExtra(DEPTH, 0)
        part = controller.part(depth)

        link = findViewById(R.id.link)
        refresh = findViewById(R.id.refresh)
        title = findViewById(R.id.part_title)
        by = findViewById(R.id.part_by)
        count = findViewById(R.id.part_count)
        buttons = findViewById(R.id.playlist_buttons)
        play = findViewById(R.id.play_playlist)
        shuffle = findViewById(R.id.shuffle_playlist)
        note = findViewById(R.id.part_note)
        lists = findViewById(R.id.lists)
        choices = listOf(
            findViewById<View>(R.id.list_artists) to LibraryList.Artists,
            findViewById<View>(R.id.list_albums) to LibraryList.Albums,
            findViewById<View>(R.id.list_songs) to LibraryList.Songs,
        )
        status = findViewById(R.id.status)
        list = findViewById(R.id.list)
        ways = SongChoices(this)
        adapter = EntryAdapter(this) { ways.offer(it) }
        list.adapter = adapter
        note.text = Says.PLAYS_ALONE
        bar = PlayBar(this, findViewById(R.id.bar)) {
            // Now Playing comes over the list, which is still here when the listener comes back from it.
            startActivity(Intent(this, NowPlayingActivity::class.java).putExtra(NowPlayingActivity.OVER, true))
            slide(toTheRight = true)
        }

        findViewById<View>(R.id.back).setOnClickListener { finish() }
        refresh.setOnClickListener { part?.let(controller::afresh) }
        play.setOnClickListener { part?.let { controller.playWhole(it) } }
        shuffle.setOnClickListener { part?.let { controller.playWhole(it, shuffled = true) } }
        lists.setOnCheckedChangeListener { _, id ->
            val chosen = choices.firstOrNull { it.first.id == id }?.second
            val shown = part
            if (!setting && chosen != null && shown != null) controller.choose(shown, chosen)
        }
        list.setOnItemClickListener { _, _, position, _ ->
            val entry = adapter.getItem(position)
            if (entry.opens) open(entry) else controller.play(entry)
        }
        // A press held on a song offers the ways to play it, as the mark at its end does. Held on any other line it does what a tap does.
        list.setOnItemLongClickListener { _, _, position, _ -> ways.offer(adapter.getItem(position)) }
        // Where the list or its next page did not come, a tap on what says so asks for it again.
        status.setOnClickListener { part?.let(controller::again) }
        list.setOnScrollListener(object : AbsListView.OnScrollListener {
            override fun onScrollStateChanged(view: AbsListView?, state: Int) = Unit

            override fun onScroll(view: AbsListView?, first: Int, visible: Int, total: Int) {
                val shown = part ?: return
                if (total == 0 || shown.asking || shown.complete || first + visible < total - AHEAD) return
                // Asked once this pass over the list is done: asking tells the screen, which is in the middle of drawing the list.
                list.post { controller.near(shown, first + visible - 1) }
            }
        })
    }

    override fun onStart() {
        super.onStart()
        dress()
        controller.watch(this)
        controller.shown()
        part?.let(controller::partShown)
        if (light != controller.options.light) {
            recreate()
            return
        }
        changed()
    }

    override fun onResume() {
        super.onResume()
        opening = false
    }

    override fun onStop() {
        super.onStop()
        controller.unwatch(this)
        part?.let(controller::partHidden)
        controller.hidden()
        ways.close()
    }

    override fun onDestroy() {
        super.onDestroy()
        // Put away for good, and not to be made again for a turned phone: its list is no longer wanted.
        if (isFinishing) part?.let(controller::close)
    }

    /** What a list was opened from is to its left. */
    override fun finish() {
        super.finish()
        slide(toTheRight = false)
    }

    /** Opens an artist, an album, a genre or a composer as the screen after this one. */
    private fun open(entry: Entry) {
        if (opening) return
        val next = controller.browse(entry, after = depth) ?: return
        opening = true
        startActivity(Intent(this, BrowseActivity::class.java).putExtra(DEPTH, next))
        slide(toTheRight = true)
    }

    override fun changed() {
        val controller = controller
        val paired = controller.pairing
        val part = part
        if (paired == null || controller.link == Link.Removed || part == null || controller.part(depth) !== part) {
            // No helper, or no list: it was put away, or the app was started afresh behind this screen. There is nothing to show.
            finish()
            return
        }
        link.say(Says.link(controller.link, paired.helper))
        link.setTextColor(color(if (controller.link is Link.Connected) R.attr.remoteTextDim else R.attr.remoteWarning))

        val of = part.of
        val total = part.total
        val album = of?.kind == EntryKind.Album
        title.say(
            when {
                of == null -> getString(ListsAdapter.name(part.list))
                // A playlist's name as the helper gave it with the tracks, which is its name now.
                part.playlist -> part.listing?.title?.takeIf { it.isNotBlank() } ?: Says.named(of)
                else -> Says.named(of)
            },
        )
        val whose = if (of != null && album) Says.under(of) else ""
        by.say(whose)
        by.visibility = if (whose.isEmpty()) View.GONE else View.VISIBLE
        val counted = when {
            total == null -> ""
            part.playlist -> Says.tracks(total)
            else -> Says.listed(part.list, total)
        }
        count.say(counted)
        count.visibility = if (counted.isEmpty()) View.GONE else View.VISIBLE
        buttons.visibility = if (part.playlist) View.VISIBLE else View.GONE
        // A playlist with no tracks is neither played nor shuffled: the helper would have nothing to start.
        for (button in listOf(play, shuffle)) {
            button.isEnabled = part.playable
            button.alpha = if (part.playable) 1f else 0.4f
        }
        note.visibility = if (album) View.VISIBLE else View.GONE
        // While a page is on its way the list is not asked for afresh as well.
        refresh.isEnabled = !part.asking
        refresh.alpha = if (part.asking) 0.4f else 1f

        setting = true
        lists.visibility = if (part.lists.size > 1) View.VISIBLE else View.GONE
        for ((choice, offered) in choices) choice.visibility = if (offered in part.lists) View.VISIBLE else View.GONE
        choices.firstOrNull { it.second == part.list }?.let { lists.check(it.first.id) }
        setting = false

        // The lines on show stay while they are asked for again.
        val words = part.said ?: if (part.asking && total == null) Says.ASKING else null
        status.say(words.orEmpty())
        status.setTextColor(color(if (part.failed) R.attr.remoteWarning else R.attr.remoteTextDim))
        status.visibility = if (words == null) View.GONE else View.VISIBLE
        status.isClickable = part.failed

        val lines = part.lines
        // An album's songs have their numbers, and their artist only where it is not the album's.
        val ofAlbum = of != null && album && part.list == LibraryList.Songs
        adapter.show(
            lines,
            controller.state?.track,
            ofAlbumBy = if (ofAlbum) of?.artist.orEmpty() else null,
            discs = ofAlbum && lines.mapNotNull { it.discNumber }.distinct().size > 1,
        )
        bar.show(controller)
    }

    /** Sets a line's words only when they differ. The state comes once a second, and a line that is read out is read each time it is set. */
    private fun TextView.say(words: String) {
        if (text?.toString() != words) text = words
    }

    companion object {
        /** The extra that says which of the lists' screens this is: 0 for the one opened from the library screen. */
        const val DEPTH = "depth"

        /** How many lines before the end of what has come the screen says the listener is near it. */
        private const val AHEAD = 30
    }
}
