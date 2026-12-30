// SPDX-License-Identifier: GPL-3.0-only
package org.ratecue.remote

import android.app.Activity
import android.content.Context
import android.os.Bundle
import android.text.Editable
import android.text.TextWatcher
import android.view.KeyEvent
import android.view.View
import android.view.inputmethod.EditorInfo
import android.view.inputmethod.InputMethodManager
import android.widget.AbsListView
import android.widget.EditText
import android.widget.ListView
import android.widget.RadioGroup
import android.widget.TextView
import org.ratecue.remote.core.Entry
import org.ratecue.remote.core.EntryKind
import org.ratecue.remote.core.HomeLine
import org.ratecue.remote.core.LibraryList
import org.ratecue.remote.core.Link
import org.ratecue.remote.core.Says
import org.ratecue.remote.core.SearchKind
import org.ratecue.remote.core.SearchScope
import org.ratecue.remote.core.SearchWatch
import org.ratecue.remote.core.StartPage
import org.ratecue.remote.core.StartRow

/**
 * The library: where the listener chooses what to play. It has three lists. Apple Music's catalog
 * is searched for songs, for albums or for artists, and while nothing is searched for it shows
 * the start page: Home, which is what Apple Music has picked for the listener, where the helper
 * has it, and under it the listener's own playlists. The
 * library on the Mac is searched for artists, albums and songs at once, shown in three groups,
 * and while nothing is searched for it offers its own lists: artists, albums, songs, genres and
 * composers. The listener's own playlists are listed.
 *
 * A tap on a song plays it. A tap on an album, an artist, a playlist or one of the library's
 * lists opens it. An artist of Apple Music opens on its albums.
 * Of Home's lines an album is opened. A playlist or a station of Apple Music's that the helper
 * gave a reference for is played, and one it gave none for is shown and is not to be tapped.
 * The mark at the end of a song's line, or a press held on the line, offers to play it next
 * instead: after the track that plays. What the helper then does is said in the bar at the foot,
 * a stage at a time, and the bar leads to Now Playing.
 *
 * The screen holds nothing itself. What is searched for, what was found and where each list was
 * left are the [Controller]'s, so they are still there when the phone is turned, or has slept.
 * Android may end the app while it is out of sight, and the controller with it. The screen has
 * then kept which list was in front and what was searched for, and that is searched for again.
 *
 * With `beside` it stands beside Now Playing in a tablet's window. That window says the state of
 * the connection over the two, and the bar is there only while there is something to say of a
 * choice.
 */
class LibraryPane(activity: Activity, root: View, private val moves: Moves, private val beside: Boolean = false, saved: Bundle? = null) : Pane(activity, root) {
    private val link: TextView = findViewById(R.id.link)
    private val places: RadioGroup = findViewById(R.id.places)
    private val searchRow: View = findViewById(R.id.search_row)
    private val search: EditText = findViewById(R.id.search)
    private val clear: View = findViewById(R.id.search_clear)
    private val kinds: RadioGroup = findViewById(R.id.kinds)
    private val status: TextView = findViewById(R.id.status)
    private val list: ListView = findViewById(R.id.list)
    private val bar = PlayBar(activity, findViewById(R.id.bar), if (beside) null else moves::toNowPlaying)
    private val steady = Steady(list, controller.secondTap, ::lines)
    private val adapter = EntryAdapter(context, controller.covers) { song, place -> if (steady.meant(place, song)) offer(song) }
    private val lists = ListsAdapter(context)
    private val home = HomeAdapter(context)

    /** True while the screen itself sets a view to what the controller has. It is then not the listener choosing. */
    private var setting = false

    /**
     * What is in the list on show: its [Controller.Place] where nothing is searched for, and else
     * what was searched for. Null while there is nothing in it. The controller keeps where each of
     * them was left.
     */
    private var inList: Any? = null

    /** What the lines on show were searched for with and whether there are any, once how many there are has been read out. What was there as the screen was made is not. */
    private var counted: Pair<SearchWatch.Query, Boolean>? = controller.foundFor.takeUnless { controller.searching }?.let { it to anyFound }

    /** True once a list, a playlist or an album was opened, until this screen is in front again. A second tap in that moment opens nothing. */
    private var opening = false

    override val name: Int get() = R.string.library_title

    init {
        list.adapter = adapter
        root.accessibilityDelegate = Holds
        if (beside) link.visibility = View.GONE
        saved?.getString(SOUGHT)?.let { sought ->
            controller.goOnWith(
                Controller.Place.entries.firstOrNull { it.name == saved.getString(PLACE) } ?: Controller.Place.AppleMusic,
                SearchKind.entries.firstOrNull { it.name == saved.getString(KIND) } ?: SearchKind.Songs,
                sought,
            )
        }

        places.setOnCheckedChangeListener { _, id ->
            if (setting) return@setOnCheckedChangeListener
            hideKeyboard()
            controller.go(
                when (id) {
                    R.id.place_library -> Controller.Place.Library
                    R.id.place_playlists -> Controller.Place.Playlists
                    else -> Controller.Place.AppleMusic
                },
            )
        }
        kinds.setOnCheckedChangeListener { _, id ->
            if (setting) return@setOnCheckedChangeListener
            controller.choose(
                when (id) {
                    R.id.kind_albums -> SearchKind.Albums
                    R.id.kind_artists -> SearchKind.Artists
                    else -> SearchKind.Songs
                },
            )
        }
        search.addTextChangedListener(object : TextWatcher {
            override fun beforeTextChanged(text: CharSequence?, start: Int, count: Int, after: Int) = Unit

            override fun onTextChanged(text: CharSequence?, start: Int, before: Int, count: Int) = Unit

            // Not every key is a search: the controller sends one when typing has paused.
            override fun afterTextChanged(text: Editable?) {
                if (!setting) controller.typed(text?.toString().orEmpty())
            }
        })
        search.setOnEditorActionListener { _, action, event ->
            val enter = event?.keyCode == KeyEvent.KEYCODE_ENTER && event.action == KeyEvent.ACTION_DOWN
            if (action == EditorInfo.IME_ACTION_SEARCH || enter) {
                controller.submitted(search.text.toString())
                hideKeyboard()
                controller.secondTap.uncovered(search.rootView)
                true
            } else {
                false
            }
        }
        clear.setOnClickListener {
            search.setText("")
            search.requestFocus()
            (activity.getSystemService(Context.INPUT_METHOD_SERVICE) as? InputMethodManager)?.showSoftInput(search, 0)
        }
        list.setOnItemClickListener { _, _, position, _ ->
            when {
                // It is not the line that the finger came down on.
                !steady.meant(position, lines().getOrNull(position)) -> Unit
                list.adapter === lists -> browse(lists.getItem(position))
                list.adapter === home -> started(home.getItem(position))
                else -> adapter.getItem(position)?.let(::chosen)
            }
        }
        // A press held on a song offers the ways to play it, as the mark at its end does.
        list.setOnItemLongClickListener { _, _, position, _ ->
            !steady.meant(position, lines().getOrNull(position)) || (list.adapter === adapter && adapter.getItem(position)?.let(::offer) == true)
        }
        // Where a list did not come, a tap on what says so asks for it again.
        status.setOnClickListener { controller.again() }
        // The keyboard lies over the foot of the list. It goes when the list is moved.
        list.setOnScrollListener(object : AbsListView.OnScrollListener {
            override fun onScrollStateChanged(view: AbsListView?, state: Int) {
                if (state == AbsListView.OnScrollListener.SCROLL_STATE_TOUCH_SCROLL) hideKeyboard()
            }

            override fun onScroll(view: AbsListView?, first: Int, visible: Int, total: Int) = Unit
        })
    }

    override fun shown() {
        super.shown()
        controller.libraryShown()
    }

    override fun front() {
        opening = false
    }

    override fun hidden() {
        controller.libraryHidden()
        question.hidden()
        keepTheSpot()
    }

    override fun save(state: Bundle) {
        state.putString(PLACE, controller.place.name)
        state.putString(KIND, controller.kind.name)
        state.putString(SOUGHT, controller.sought)
    }

    /**
     * The listener may have searched for something else since the screen was left, from an album
     * that lay over it. So what is put back into the views is not taken for a choice, and they are
     * then set to what the controller has. Of what was put back the place in the words is left.
     */
    override fun putBack(views: () -> Unit) {
        setting = true
        views()
        setting = false
        changed()
        inList?.let { list.goTo(controller.spots.of(it)) }
    }

    /** Has the controller keep where the list on show is, for when it is come back to. */
    private fun keepTheSpot() {
        val of = inList ?: return
        list.spot?.let { controller.spots.keep(of, it) }
    }

    private fun chosen(entry: Entry) {
        hideKeyboard()
        // What a search found is Apple Music's or the library's by the list it was found in. A reference is not read to tell.
        val ofTheLibrary = controller.place == Controller.Place.Library
        when (entry.kind) {
            // An album of the library opens on its songs, as it does from the library's own list of albums.
            EntryKind.Album -> if (ofTheLibrary) {
                if (!opening) controller.browse(entry, after = -1)?.let(::show)
            } else {
                show(entry)
            }
            // An artist of the library opens on its albums and its songs, and one of Apple Music on its albums there.
            EntryKind.Artist -> if (!opening) {
                (if (ofTheLibrary) controller.browse(entry, after = -1) else controller.artist(entry))?.let(::show)
            }
            // A playlist opens on its tracks. It is played from its top there, or from one of them.
            EntryKind.Playlist -> if (!opening) controller.browse(entry, after = -1)?.let(::show)
            else -> controller.play(entry)
        }
    }

    /**
     * A row of the start page was tapped: a line of Home, a playlist of the listener's own, which
     * opens as it does in the list of playlists, or the words at the end, which ask the helper
     * whether there is a Home now. Over a title there is nothing to do.
     */
    private fun started(row: StartRow) {
        when (row) {
            is StartRow.Line -> picked(row.line)
            is StartRow.Own -> chosen(row.playlist)
            is StartRow.Last -> if (row.asks) controller.again()
            is StartRow.Note, is StartRow.Title -> Unit
        }
    }

    /**
     * A line of Home was tapped. An album is opened, as one found by a search is. What else the
     * helper gave a reference for is played.
     */
    private fun picked(line: HomeLine) {
        hideKeyboard()
        val album = line.album
        if (album == null) {
            controller.play(line)
        } else {
            show(album)
        }
    }

    /** Offers the ways to play a song: next, or now. False for a line that is not a song to play. */
    private fun offer(entry: Entry): Boolean {
        if (!entry.canPlayNext) return false
        hideKeyboard()
        return ways.offer(entry)
    }

    /** Opens one of the library's own lists. */
    private fun browse(list: LibraryList) {
        hideKeyboard()
        if (!opening) show(controller.browse(list))
    }

    private fun show(depth: Int) {
        opening = true
        moves.toPart(depth)
    }

    /** Opens an album of Apple Music's. */
    private fun show(album: Entry) {
        if (opening) return
        opening = true
        controller.open(album)
        moves.toAlbum()
    }

    override fun changed() {
        val controller = controller
        val paired = controller.pairing
        if (paired == null || controller.link == Link.Removed) {
            // There is no helper to choose from. Now Playing says why, and what to do.
            moves.back()
            return
        }
        steady.through { refresh(paired.helper) }
    }

    /** Shows what there is now, from this helper. */
    private fun refresh(helper: String) {
        val controller = controller
        link.say(Says.link(controller.link, helper), news = settled)
        link.setTextColor(color(if (controller.link is Link.Connected) R.attr.remoteTextDim else R.attr.remoteWarning))

        val place = controller.place
        setting = true
        places.check(
            when (place) {
                Controller.Place.AppleMusic -> R.id.place_apple_music
                Controller.Place.Library -> R.id.place_library
                Controller.Place.Playlists -> R.id.place_playlists
            },
        )
        kinds.check(
            when (controller.kind) {
                SearchKind.Albums -> R.id.kind_albums
                SearchKind.Artists -> R.id.kind_artists
                SearchKind.Songs -> R.id.kind_songs
            },
        )
        if (search.text.toString() != controller.sought) {
            search.setText(controller.sought)
            search.setSelection(search.text.length)
        }
        setting = false

        val searched = place != Controller.Place.Playlists
        searchRow.visibility = if (searched) View.VISIBLE else View.GONE
        kinds.visibility = if (place == Controller.Place.AppleMusic) View.VISIBLE else View.GONE
        search.setHint(if (place == Controller.Place.Library) R.string.search_library else R.string.search_apple_music)
        clear.visibility = if (controller.sought.isEmpty()) View.GONE else View.VISIBLE

        // With nothing searched for, the library shows the lists it can be looked through by, and Apple Music shows the start page.
        val listing = place == Controller.Place.Library && controller.sought.isBlank()
        val start = controller.atHome
        val picks = controller.home.takeIf { start }
        val entries: List<Entry>
        val words: String?
        val failed: Boolean
        if (listing) {
            entries = emptyList()
            failed = false
            words = null
        } else if (start) {
            entries = emptyList()
            failed = controller.homeFailed
            // Without a Home to show, the place says how to search, and nothing else: why there is
            // no Home is said at the end of the page. Only a fault is said here.
            words = when {
                failed -> controller.homeSaid
                picks != null && picks.sections.isNotEmpty() -> null
                controller.homeAsking && controller.homeWhy == null -> Says.ASKING
                else -> Says.toSearch(SearchScope.Catalog)
            }
        } else if (searched) {
            entries = controller.found.orEmpty()
            // Before the app's first connection it could not be sent, and is on its way as soon as there is one.
            val waits = controller.connecting && controller.searchFailed
            failed = controller.searchFailed && !waits
            words = controller.searchSaid.takeUnless { waits } ?: when {
                controller.searching || waits -> Says.SEARCHING
                controller.found == null -> Says.toSearch(if (place == Controller.Place.Library) SearchScope.Library else SearchScope.Catalog)
                else -> null
            }
        } else {
            entries = controller.playlists.orEmpty()
            val waits = controller.connecting && controller.playlistsFailed
            failed = controller.playlistsFailed && !waits
            // The playlists on show stay while they are asked for again.
            words = controller.playlistsSaid.takeUnless { waits }
                ?: if ((controller.playlistsAsking || waits) && controller.playlists == null) Says.ASKING else null
        }
        status.say(words.orEmpty(), news = settled || failed)
        status.setTextColor(color(if (failed) R.attr.remoteWarning else R.attr.remoteTextDim))
        // Where a list did not come, a tap on what says so asks for it again.
        status.asksAgain(failed)
        status.visibility = if (words == null) View.GONE else View.VISIBLE
        val now: Any? = if (listing || start || !searched) place else controller.foundFor
        val another = now != inList
        val show = {
            val others = controller.foundArtists.orEmpty().size + controller.foundAlbums.orEmpty().size
            if (place == Controller.Place.Library && !listing && others > 0) {
                // What the library has for the words, in three groups. The short ones come first, so that none is under a long list of songs.
                // Songs alone need no heading: a helper built before Dec 24, 2026 finds nothing else.
                adapter.show(
                    listOf(
                        context.getString(R.string.list_artists) to controller.foundArtists.orEmpty(),
                        context.getString(R.string.list_albums) to controller.foundAlbums.orEmpty(),
                        context.getString(R.string.list_songs) to entries,
                    ),
                    controller.state?.track,
                )
            } else {
                adapter.show(entries, controller.state?.track)
            }
            // A Home that is not turned on at the Mac is no fault, nor is one that Apple Music did not give. It is said at the page's end, and a tap there asks whether there is a Home now.
            home.show(
                if (start) {
                    StartPage.rows(
                        picks,
                        controller.playlists.orEmpty(),
                        context.getString(R.string.place_playlists),
                        controller.homeWhy.takeIf { !failed },
                        asks = controller.homeNotAllowed || controller.homeUnavailable || picks?.note != null,
                    )
                } else {
                    emptyList()
                },
            )
        }
        if (another) {
            keepTheSpot()
            // What was found for the words as they are now takes the place of what was found for fewer of them. It comes when it comes, and maybe under a finger.
            if (!typedOn(from = inList, to = now)) steady.chosen()
            show()
            inList = now
            // A list whose size changes as other lines come into it, as when a row over it comes or goes, stays where
            // the lines before were. Given its lines anew it does not know of those.
            list.adapter = when {
                listing -> lists
                start -> home
                else -> adapter
            }
            // Another list is where it was left, and one that is new begins at its top.
            if (now != null) list.goTo(controller.spots.of(now))
        } else {
            // The same list may have more by itself: the explicit songs that a search had not come to look for, or Home over the playlists.
            steady.keeping(show)
        }
        count(controller.foundFor.takeIf { searched && !listing && !start && !controller.searching && controller.found != null })
        bar.show(controller, news = settled)
    }

    /** What is in the list, line by line. */
    private fun lines(): List<Any> = when {
        list.adapter === adapter -> adapter.rows
        list.adapter === home -> home.rows
        else -> emptyList()
    }

    /** True for what a search found where the listener has only typed on since the one before it. What they chose another list or another kind for is what they expect there. */
    private fun typedOn(from: Any?, to: Any?): Boolean =
        from is SearchWatch.Query && to is SearchWatch.Query && from.scope == to.scope && from.kind == to.kind

    private val anyFound: Boolean
        get() = listOf(controller.found, controller.foundArtists, controller.foundAlbums).any { !it.isNullOrEmpty() }

    /**
     * Has it read out how much a search found, once, as it comes. On the screen that is seen. That
     * nothing was found is said in the line over the list. What the same search has some seconds
     * later is read out where it had nothing before.
     */
    private fun count(found: SearchWatch.Query?) {
        val now = found?.let { it to anyFound }
        if (now != null && now != counted && settled) {
            list.tell(Says.searchFound(now.first, controller.found.orEmpty().size, controller.foundArtists.orEmpty().size, controller.foundAlbums.orEmpty().size))
        }
        counted = now
    }

    private fun hideKeyboard() {
        (activity.getSystemService(Context.INPUT_METHOD_SERVICE) as? InputMethodManager)?.hideSoftInputFromWindow(search.windowToken, 0)
        search.clearFocus()
    }

    private companion object {
        const val PLACE = "place"
        const val KIND = "kind"
        const val SOUGHT = "sought"
    }
}
