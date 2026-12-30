// SPDX-License-Identifier: GPL-3.0-only
package org.ratecue.remote

import android.app.Activity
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
 *
 * With `beside` it is on the library's side of a tablet's window, with Now Playing beside it.
 */
class BrowsePane(activity: Activity, root: View, private val moves: Moves, private val depth: Int, private val beside: Boolean = false) : Pane(activity, root) {
    private val link: TextView = findViewById(R.id.link)
    private val refresh: View = findViewById(R.id.refresh)
    private val title: TextView = findViewById(R.id.part_title)
    private val by: TextView = findViewById(R.id.part_by)
    private val count: TextView = findViewById(R.id.part_count)
    private val buttons: View = findViewById(R.id.playlist_buttons)
    private val play: Button = findViewById(R.id.play_playlist)
    private val shuffle: Button = findViewById(R.id.shuffle_playlist)
    private val note: TextView = findViewById(R.id.part_note)
    private val lists: RadioGroup = findViewById(R.id.lists)
    private val choices: List<Pair<View, LibraryList>> = listOf(
        findViewById<View>(R.id.list_artists) to LibraryList.Artists,
        findViewById<View>(R.id.list_albums) to LibraryList.Albums,
        findViewById<View>(R.id.list_songs) to LibraryList.Songs,
    )
    private val status: TextView = findViewById(R.id.status)
    private val list: ListView = findViewById(R.id.list)
    private val strip: LetterStrip = findViewById(R.id.letters)
    private val bar = PlayBar(activity, findViewById(R.id.bar), if (beside) null else moves::toNowPlaying)
    private val steady = Steady(list, controller.secondTap, ::lines)
    private val adapter = EntryAdapter(context, controller.covers) { song, place -> if (steady.meant(place, song)) ways.offer(song) }

    /** The list this screen shows. It is the same one for as long as the screen lasts. */
    private val part: Controller.Part? = controller.part(depth)

    /**
     * Which run of lines the list last showed, and how many had been put before its first. By them the screen keeps the
     * listener's place. One made again for a turned phone has the lines it had, and keeps the place Android gives back to it.
     */
    private var seenRun = part?.run ?: 0
    private var seenBefore = part?.before ?: 0

    /** True while the screen itself sets a view to what the controller has. It is then not the listener choosing. */
    private var setting = false

    /** True once a line was opened, until this screen is in front again. A second tap in that moment opens nothing. */
    private var opening = false

    override val name: Int get() = R.string.browse_title

    /** The name of the list that was opened, or of what it was opened from: an artist, an album, a playlist. */
    override val called: String get() = part?.let { it.of?.let(Says::named) ?: context.getString(ListsAdapter.name(it.list)) } ?: super.called

    // Put away, or never there: the app was started afresh behind this screen.
    override val stands: Boolean get() = part != null && controller.part(depth) === part

    init {
        list.adapter = adapter
        title.heading()
        // The line keeps its room, which is what holds the two marks at its ends apart.
        if (beside) link.visibility = View.INVISIBLE
        note.text = Says.PLAYS_ALONE
        // A letter whose lines have come is gone to under the finger. Any other is asked for when the finger is lifted, and not at every letter it passes.
        strip.onLetter = { at, lifted ->
            val shown = part
            val letter = shown?.letters?.getOrNull(at)
            if (shown != null && letter != null) controller.to(shown, letter, ask = lifted)?.let { list.setSelection(it) }
        }
        strip.stands = ::letterInSight
        strip.list = list

        findViewById<View>(R.id.back).setOnClickListener { moves.back() }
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
            // It may not be the line that the finger was on its way to.
            if (!steady.meant(position, entry)) return@setOnItemClickListener
            if (entry.opens) open(entry) else controller.play(entry)
        }
        // A press held on a song offers the ways to play it, as the mark at its end does. Held on any other line it does what a tap does.
        list.setOnItemLongClickListener { _, _, position, _ ->
            val entry = adapter.getItem(position)
            !steady.meant(position, entry) || entry?.let(ways::offer) == true
        }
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

    override fun shown() {
        super.shown()
        part?.let(controller::partShown)
    }

    override fun front() {
        opening = false
    }

    override fun hidden() {
        part?.let(controller::partHidden)
        question.hidden()
    }

    override fun closed() {
        part?.let(controller::close)
    }

    /**
     * The letter the list stands at. It is the one last gone to for as long as that letter's lines
     * are on their way or its first is in sight, which near the list's end is not at the top. Else
     * it is the one the first line in sight is under.
     */
    private fun letterInSight(gone: Int): Int {
        val part = part ?: return 0
        val letter = part.letters.getOrNull(gone)
        val line = letter?.let { controller.to(part, it, ask = false) }
        val there = line != null && line in list.firstVisiblePosition..list.lastVisiblePosition
        return if (letter != null && (part.asking || there)) gone else part.letterAt(list.firstVisiblePosition)
    }

    /** Opens an artist, an album, a genre or a composer as the screen after this one. */
    private fun open(entry: Entry) {
        if (opening) return
        if (part?.catalog == true) {
            // An album of an artist of Apple Music opens as one found by a search does.
            if (entry.kind != EntryKind.Album) return
            opening = true
            controller.open(entry)
            moves.toAlbum()
            return
        }
        val next = controller.browse(entry, after = depth) ?: return
        opening = true
        moves.toPart(next)
    }

    /** What is in the list, line by line. */
    private fun lines(): List<Any> = adapter.rows

    override fun changed() {
        val paired = controller.pairing
        val part = part
        if (paired == null || controller.link == Link.Removed || part == null || !stands) {
            // No helper, or no list. There is nothing to show.
            moves.back()
            return
        }
        // Lines come over the first one as the listener goes up, others take the place of all of them after a letter, and words over the list come and go.
        steady.through { refresh(part, paired.helper) }
    }

    /** Shows what there is now of this list, from this helper. */
    private fun refresh(part: Controller.Part, helper: String) {
        val controller = controller
        link.say(Says.link(controller.link, helper), news = settled)
        link.setTextColor(color(if (controller.link is Link.Connected) R.attr.remoteTextDim else R.attr.remoteWarning))

        val of = part.of
        val total = part.total
        val album = of?.kind == EntryKind.Album
        title.say(
            when {
                of == null -> context.getString(ListsAdapter.name(part.list))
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
        status.say(words.orEmpty(), news = settled || part.failed)
        status.setTextColor(color(if (part.failed) R.attr.remoteWarning else R.attr.remoteTextDim))
        status.asksAgain(part.failed)
        status.visibility = if (words == null) View.GONE else View.VISIBLE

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
        bar.show(controller, news = settled)
    }

    private companion object {
        /** How many lines before the end of what has come the screen says the listener is near it. */
        const val AHEAD = 30

        /** The fewest lines a list has for letters to be shown at its edge. */
        const val LETTERS_FROM = 20
    }
}
