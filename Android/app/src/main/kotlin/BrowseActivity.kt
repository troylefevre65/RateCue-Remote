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
 *
 * A long list of the library has letters down its right edge, where the helper says where each
 * letter begins. A letter chosen there is gone to: at once when its lines have come, and otherwise
 * by asking for the page at it, whose lines then take the place of those on show. From there the
 * pages before and after come as the listener nears either end.
 *
 * The albums of an artist of Apple Music are shown here too. A tap on one opens it as an album
 * found by a search opens.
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
    private lateinit var strip: LetterStrip
    private lateinit var bar: PlayBar
    private lateinit var adapter: EntryAdapter
    private lateinit var ways: SongChoices

    private var light = false
    private var depth = 0

    /** Which run of lines the list last showed, and how many had been put before its first. By them the screen keeps the listener's place. */
    private var seenRun = 0
    private var seenBefore = 0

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
        // A screen made again for a turned phone has the lines it had, and keeps the place Android gives back to it.
        seenRun = part?.run ?: 0
        seenBefore = part?.before ?: 0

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
        strip = findViewById(R.id.letters)
        ways = SongChoices(this)
        adapter = EntryAdapter(this, controller.covers) { ways.offer(it) }
        list.adapter = adapter
        note.text = Says.PLAYS_ALONE
        // A letter whose lines have come is gone to under the finger. Any other is asked for when the finger is lifted, and not at every letter it passes.
        strip.onLetter = { at, lifted ->
            val shown = part
            val letter = shown?.letters?.getOrNull(at)
            if (shown != null && letter != null) controller.to(shown, letter, ask = lifted)?.let { list.setSelection(it) }
        }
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
            val entry = adapter.getItem(position) ?: return@setOnItemClickListener
            if (entry.opens) open(entry) else controller.play(entry)
        }
        // A press held on a song offers the ways to play it, as the mark at its end does. Held on any other line it does what a tap does.
        list.setOnItemLongClickListener { _, _, position, _ -> adapter.getItem(position)?.let(ways::offer) == true }
        // Where the list or its next page did not come, a tap on what says so asks for it again.
        status.setOnClickListener { part?.let(controller::again) }
        list.setOnScrollListener(object : AbsListView.OnScrollListener {
            override fun onScrollStateChanged(view: AbsListView?, state: Int) = Unit

            override fun onScroll(view: AbsListView?, first: Int, visible: Int, total: Int) {
                val shown = part ?: return
                if (total == 0 || shown.asking) return
                // Asked once this pass over the list is done: asking tells the screen, which is in the middle of drawing the list.
                if (!shown.complete && first + visible >= total - AHEAD) {
                    list.post { controller.near(shown, first + visible - 1) }
                } else if (!shown.topped && first < AHEAD) {
                    // After a letter far down was gone to, the lines before it come as the listener goes up.
                    list.post { controller.nearTop(shown, first) }
                }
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
        if (part?.catalog == true) {
            // An album of an artist of Apple Music opens as one found by a search does.
            if (entry.kind != EntryKind.Album) return
            opening = true
            controller.open(entry)
            startActivity(Intent(this, AlbumActivity::class.java))
            slide(toTheRight = true)
            return
        }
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
        // Under an album's title is whose it is, and under an artist of Apple Music its genre, where the helper gave one.
        val whose = if (of != null && (album || part.catalog)) Says.under(of) else ""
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
        // Where the list stands now, before its lines are changed under it.
        val first = list.firstVisiblePosition
        val top = (list.getChildAt(0)?.top ?: list.paddingTop) - list.paddingTop
        // An album's songs have their numbers, and their artist only where it is not the album's.
        val ofAlbum = of != null && album && part.list == LibraryList.Songs
        adapter.show(
            lines,
            controller.state?.track,
            ofAlbumBy = if (ofAlbum) of?.artist.orEmpty() else null,
            discs = ofAlbum && lines.mapNotNull { it.discNumber }.distinct().size > 1,
        )
        if (part.run != seenRun) {
            // Other lines than before: the list from its top, or the page at a letter. They are shown from their first.
            seenRun = part.run
            seenBefore = part.before
            list.setSelection(0)
        } else if (part.before != seenBefore) {
            // Lines were put before the first. The line the listener has at the top stays there.
            val added = part.before - seenBefore
            seenBefore = part.before
            list.setSelectionFromTop(first + added, top)
        }
        // A list of a screen or two needs no letters, and a helper built before Dec 24, 2026 gives none.
        val letters = part.letters.takeIf { it.size > 1 && (total ?: 0) >= LETTERS_FROM }.orEmpty()
        strip.show(letters.map { it.letter })
        strip.visibility = if (letters.isEmpty()) View.GONE else View.VISIBLE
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

        /** The fewest lines a list has for letters to be shown at its edge. */
        private const val LETTERS_FROM = 20
    }
}
