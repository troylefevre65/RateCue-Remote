// SPDX-License-Identifier: GPL-3.0-only
package org.ratecue.remote

import android.content.Context
import android.content.pm.ApplicationInfo
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.net.ConnectivityManager
import android.net.Network
import android.net.NetworkRequest
import android.util.Base64
import android.util.Log
import org.ratecue.remote.core.AlbumListing
import org.ratecue.remote.core.Entry
import org.ratecue.remote.core.EntryKind
import org.ratecue.remote.core.Errors
import org.ratecue.remote.core.HomeKind
import org.ratecue.remote.core.HomeLine
import org.ratecue.remote.core.HomeListing
import org.ratecue.remote.core.HomeWatch
import org.ratecue.remote.core.ItemReference
import org.ratecue.remote.core.LibraryList
import org.ratecue.remote.core.Link
import org.ratecue.remote.core.ListWatch
import org.ratecue.remote.core.MusicRepeat
import org.ratecue.remote.core.Notices
import org.ratecue.remote.core.Outcome
import org.ratecue.remote.core.PictureWatch
import org.ratecue.remote.core.PlayEvent
import org.ratecue.remote.core.PlayWatch
import org.ratecue.remote.core.PlaylistListing
import org.ratecue.remote.core.RemoteState
import org.ratecue.remote.core.Request
import org.ratecue.remote.core.Says
import org.ratecue.remote.core.SearchKind
import org.ratecue.remote.core.SearchScope
import org.ratecue.remote.core.SearchWatch
import org.ratecue.remote.core.Session
import org.ratecue.remote.core.Sighting
import org.ratecue.remote.core.Timer
import org.ratecue.remote.core.TransportAction
import org.ratecue.remote.core.Whereabouts
import org.ratecue.remote.core.Wire
import org.ratecue.remote.core.positionAt
import org.ratecue.remote.link.Endpoint
import org.ratecue.remote.link.HelperLine

/**
 * What every screen shows: the pairing, the connection to the helper, the state it last sent, the
 * picture of the playing track, and what the listener is choosing from: a search's results, an
 * album, the playlists, the library's lists, Apple Music's Home. The screens watch it and ask it
 * to do things. None of them talks to the helper itself.
 *
 * It is connected only while a screen of the app is on show. A remote that is not being looked at
 * holds no connection, and the helper then asks Music nothing.
 *
 * Everything here happens on the main thread.
 */
class Controller(private val context: Context) : Session.Listener {
    fun interface Watcher {
        /** Something a screen shows has changed. */
        fun changed()
    }

    /** The three lists the library screen has. */
    enum class Place { AppleMusic, Library, Playlists }

    /** An album the listener opened: the result it was opened from, and its tracks once the helper has listed them. */
    class Opened(val entry: Entry) {
        var listing: AlbumListing? = null
            internal set

        /** True while the helper is asked for the tracks. */
        var asking = false
            internal set

        /** Why there are no tracks to show. */
        var said: String? = null
            internal set

        /** True when [said] tells of something that went wrong. */
        var failed = false
            internal set
    }

    /**
     * One screen of the library's lists: a list of the whole library, what an artist, a genre or a
     * composer has, an album's songs, or a playlist's tracks. Its lines come a page at a time.
     */
    class Part internal constructor(
        /** The line this was opened from: an artist, an album, a genre, a composer or a playlist. Null for a list of the whole library. */
        val of: Entry?,
        /** The lists the screen offers, in the order it offers them. A playlist has its tracks, and no lists. */
        val lists: List<LibraryList>,
        list: LibraryList,
    ) {
        /** The list in front. */
        var list: LibraryList = list
            internal set

        internal lateinit var watch: ListWatch

        /** True for a playlist's tracks. */
        val playlist: Boolean get() = of?.kind == EntryKind.Playlist

        /** The lines that have come. */
        val lines: List<Entry> get() = watch.lines

        /** How many lines the list has. Null until the helper has said. */
        val total: Int? get() = watch.total

        /** True while a page is on its way. */
        val asking: Boolean get() = watch.asking

        /** True when every line of the list has come. */
        val complete: Boolean get() = watch.complete

        /** Why there is nothing to show, or why no more came. */
        var said: String? = null
            private set

        /** True when [said] tells of something that went wrong. */
        var failed = false
            private set

        /** A playlist's name, and the reference that plays it from its top, as the helper last gave them with its tracks. */
        var listing: PlaylistListing? = null
            internal set

        /**
         * True for a playlist that has tracks to play, as far as the helper has said. One with none
         * is not played: the helper would stop Music and have nothing to start.
         */
        val playable: Boolean get() = playlist && (total ?: of?.trackCount) != 0

        internal fun says(words: String?, failed: Boolean = false) {
            said = words
            this.failed = failed
        }
    }

    val timer = MainTimer()
    val options = Options(context)
    private val vault = Vault(context)
    private val finder = Finder(context, ::helpersChanged)
    private val connectivity = context.getSystemService(Context.CONNECTIVITY_SERVICE) as? ConnectivityManager

    /** The helper this handset is paired with. Null when it is paired with none. */
    var pairing: Vault.Pairing? = vault.read()
        private set

    /** True when a pairing was kept and the phone's key store no longer opens its token. */
    val pairingUnreadable: Boolean get() = vault.unreadable

    private var whereabouts: Whereabouts? = pairing?.let { Whereabouts(it.certificate, it.host, it.port) }
    private val line = HelperLine(::endpoint, timer::post)
    private val session = Session(line, timer, "${BuildConfig.VERSION_NAME} (${BuildConfig.VERSION_CODE})", this)

    var link: Link = Link.Idle
        private set

    /** What the helper last sent. Null whenever there is no connection: an old state is never shown as the present one. */
    var state: RemoteState? = null
        private set

    /** The picture of the track in [state]. Null while there is none, and while it is being fetched. */
    var artwork: Bitmap? = null
        private set

    /** What the helper last would not do, in its own words, for a few seconds. */
    var said: String? = null
        private set

    /** Where the helper was last looked for. */
    var address: String? = null
        private set

    /** The helpers Bonjour shows on this network now. */
    val helpers: Collection<Sighting> get() = finder.seen.values

    private val watchers = ArrayList<Watcher>()
    private var onShow = 0
    private var running = false
    private var leaving: Timer.Pending? = null
    private var unsaying: Timer.Pending? = null
    private val pictures = PictureWatch(timer, ::askForPicture)

    /**
     * The picture last shown. [PictureWatch] says when its track is back, or another track of its
     * album has come, and it is shown again without a wait.
     */
    private var lastPicture: Bitmap? = null

    // What the listener is choosing from. It is kept here and not in a screen, so that it is still
    // there when the phone has been turned, has slept, or has been to Now Playing and back.

    /** Which list the library screen has in front. */
    var place = Place.AppleMusic
        private set

    /** The words in the search field. */
    var sought = ""
        private set

    /** What Apple Music is searched for. The library is searched for songs only. */
    var kind = SearchKind.Songs
        private set

    /** What the search found. Null when nothing is searched for, and until an answer has come. */
    var found: List<Entry>? = null
        private set

    /** Why the search has nothing to show, when it has nothing. */
    var searchSaid: String? = null
        private set

    /** True when [searchSaid] tells of something that went wrong, and not of a search that found nothing. */
    var searchFailed = false
        private set

    /** True while a search is on its way, or waits to be sent. */
    val searching: Boolean get() = searchUnderWay || searches.waiting

    /** The listener's own playlists. Null until the helper has listed them. */
    var playlists: List<Entry>? = null
        private set

    var playlistsAsking = false
        private set

    var playlistsSaid: String? = null
        private set

    var playlistsFailed = false
        private set

    /** Apple Music's Home, as the helper last gave it. Null until it has, and where the helper has none to give. */
    val home: HomeListing? get() = homes.listing

    /** True while the helper is asked for Home. */
    val homeAsking: Boolean get() = homes.asking

    /** Why there is no Home to show, or why what is shown was not read again. */
    val homeSaid: String? get() = homes.said

    /** True when [homeSaid] tells of something that went wrong. */
    val homeFailed: Boolean get() = homes.failed

    /** True for a helper built before Home, which has said so. */
    val homeOlder: Boolean get() = homes.older

    /** True when the helper last said that Home is not turned on at the Mac, or not allowed there. [homeSaid] has its words, and it is no fault. */
    val homeNotAllowed: Boolean get() = homes.notAllowed

    /** True when the helper last said that Apple Music gave it no Home. [homeSaid] has its words after the words for searching, and it is no fault of the list. */
    val homeUnavailable: Boolean get() = homes.unavailable

    /** True while the Apple Music list has nothing searched for. Home is what it shows then, where the helper has it. */
    val atHome: Boolean get() = place == Place.AppleMusic && sought.isBlank()

    /** The album the listener last opened. */
    var album: Opened? = null
        private set

    /**
     * What the helper says of the listener's last choice, while it happens and for a moment after.
     * What it says of a track asked to play next comes first: it is one answer and soon put away,
     * and a play sequence still under way is in sight again after it. A choice made after that
     * answer puts it away at once, so that the choice's own stages are what is seen.
     */
    val progress: PlayWatch.Progress? get() = nexts.progress ?: plays.progress

    private val searches = SearchWatch(timer, ::search)
    private val homes = HomeWatch(timer, ::askForHome)
    private val plays = PlayWatch(timer, ::spoke)

    /** A track asked to play next has a watch of its own. It replaces nothing that plays, and so does not take a sequence under way out of sight. */
    private val nexts = PlayWatch(timer, ::spoke)

    /** What the phone's log last had of each of the two, in a build made for trying the app out. */
    private var notedPlay: PlayWatch.Progress? = null
    private var notedNext: PlayWatch.Progress? = null
    private var searchUnderWay = false

    /** What the results in [found] were searched for. */
    private var foundFor: SearchWatch.Query? = null
    private var albumAgain: Timer.Pending? = null

    /** The screens of the library's lists that are open: the first opened from the library screen, and each after it from a line of the one before. */
    private val parts = ArrayList<Part>()

    /** The one of [parts] that is on show, when one is. */
    private var inFront: Part? = null

    /** How many of the screens that choose what to play are on show. Nothing is searched for behind Now Playing. */
    private var choosing = 0

    /**
     * True in a build made for trying the app out. Such a build says in the phone's own log what it
     * did about pictures, what it asked and said of a choice, and how the helper says Music's shuffle
     * stands. It leaves out the name of what was chosen, and keeps the helper's own words as they came.
     */
    private val chatty = context.applicationInfo.flags and ApplicationInfo.FLAG_DEBUGGABLE != 0

    /** What the phone's log last had of Music's shuffle, in such a build. Null for a helper that does not say it, and before any state. */
    private var notedShuffle: Boolean? = null

    /** The same of Music's repeat. It begins as what no state says, so that the first state is noted whatever it has. */
    private var notedRepeat: String? = "not noted yet"

    private val network = object : ConnectivityManager.NetworkCallback() {
        override fun onAvailable(network: Network) {
            // The Wi-Fi is back: look for the helper now, and not when the next try comes due.
            timer.post { session.tryNow() }
        }
    }

    fun watch(watcher: Watcher) {
        watchers.add(watcher)
    }

    fun unwatch(watcher: Watcher) {
        watchers.remove(watcher)
    }

    /** A screen of the app has come on show. */
    fun shown() {
        onShow += 1
        leaving?.cancel()
        leaving = null
        if (running) return
        running = true
        finder.start()
        try {
            connectivity?.registerNetworkCallback(NetworkRequest.Builder().build(), network)
        } catch (_: Exception) {
            // Without it the session still tries again by itself, every few seconds.
        }
        pairing?.let { session.start(it.token) }
    }

    /** A screen has gone. When none is left, the connection is let go, after a moment in which another may come. */
    fun hidden() {
        onShow -= 1
        if (onShow > 0) return
        leaving = timer.after(LEAVE_AFTER) {
            leaving = null
            if (!running) return@after
            running = false
            session.stop()
            finder.stop()
            try {
                connectivity?.unregisterNetworkCallback(network)
            } catch (_: Exception) {
                // It was never registered.
            }
        }
    }

    /** Keeps a pairing that was just made, in place of any other, and connects. False when the phone could not keep it. */
    fun keep(made: Vault.Pairing): Boolean {
        if (!vault.keep(made)) return false
        pairing = made
        whereabouts = Whereabouts(made.certificate, made.host, made.port)
        // What was found at another helper is not this one's to play.
        putAwayTheLibrary()
        if (running) session.start(made.token)
        tell()
        return true
    }

    /** Forgets the helper. The Mac still lists this handset until it is removed there. */
    fun forget() {
        session.stop()
        vault.forget()
        pairing = null
        whereabouts = null
        address = null
        putAwayTheLibrary()
        tell()
    }

    fun transport(action: TransportAction) = ask(Request.Transport(action))

    fun seek(position: Double) = ask(Request.Seek(position))

    /** Sets Music's own volume to 100%, the one volume the app sets. */
    fun fullVolume() = ask(Request.MusicVolume(100))

    /**
     * Turns Music's own shuffle on or off. What is playing goes on. Nothing on the screen changes
     * until the helper's state says how the setting stands, and a refusal is said in its words.
     */
    fun shuffle(on: Boolean) {
        note { "music: asking for shuffle ${if (on) "on" else "off"}" }
        ask(Request.Shuffle(on))
    }

    /** Sets Music's own repeat, in the same way. */
    fun repeat(mode: MusicRepeat) {
        note { "music: asking for repeat ${mode.wire}" }
        ask(Request.Repeat(mode))
    }

    /** Where the playing track is now, worked out from when the helper read it. */
    fun position(): Double? = state?.positionAt(timer.tick(), session.clock)

    // MARK: Choosing what to play

    /** The library screen has come on show. The playlists may have changed at the Mac, so they are asked for again. */
    fun libraryShown() {
        choosing += 1
        if (place == Place.Playlists) wantPlaylists() else look(submitted = true)
    }

    /** The album screen has come on show. Tracks that never came are asked for again. */
    fun albumShown() {
        choosing += 1
        listAgain()
    }

    /** The library screen or the album screen has gone. */
    fun choosingHidden() {
        choosing -= 1
    }

    /** A screen of the library's lists has come on show. A list that did not come is asked for again. */
    fun partShown(part: Part) {
        choosing += 1
        // One that was put away behind its screen is asked nothing more. The screen goes when it sees that.
        if (part !in parts) return
        inFront = part
        if (part.total == null || part.failed) again(part, unasked = true)
    }

    /** A screen of the library's lists has gone from sight. */
    fun partHidden(part: Part) {
        choosing -= 1
        if (inFront === part) inFront = null
    }

    /** The listener chose one of the three lists. */
    fun go(to: Place) {
        if (to == place) return
        place = to
        if (to == Place.Playlists) wantPlaylists() else look(submitted = true)
        tell()
    }

    /** The words in the search field changed. The search goes out when typing has paused. */
    fun typed(text: String) {
        if (text == sought) return
        sought = text
        look(submitted = false)
    }

    /** The listener submitted the search field. The search goes out now. */
    fun submitted(text: String) {
        sought = text
        look(submitted = true)
    }

    /** The listener chose what Apple Music is searched for: songs or albums. */
    fun choose(kind: SearchKind) {
        if (kind == this.kind) return
        this.kind = kind
        look(submitted = true)
    }

    /**
     * Searches Apple Music for an artist's albums, by the artist's name. The protocol has no list
     * of an artist's albums, and Apple's search finds albums by whose they are.
     */
    fun albumsBy(artist: String) {
        place = Place.AppleMusic
        kind = SearchKind.Albums
        sought = artist
        look(submitted = true)
    }

    /** Opens an album from a result, and asks the helper for its tracks. */
    fun open(entry: Entry) {
        if (entry.kind != EntryKind.Album) return
        albumAgain?.cancel()
        albumAgain = null
        val opened = Opened(entry)
        album = opened
        list(opened)
    }

    /**
     * Asks again for the list in front: the playlists afresh, a search that came to nothing, and a
     * Home that did not come. A search that was answered is left as it is.
     */
    fun again() {
        when {
            place == Place.Playlists -> wantPlaylists()
            atHome -> {
                homes.again()
                tell()
            }
            else -> look(submitted = true)
        }
    }

    /** Asks for the open album's tracks again, when there are none to show. */
    fun listAgain() {
        val opened = album ?: return
        if (opened.listing == null) list(opened)
    }

    /**
     * Plays a song or a playlist. What Apple Music does not stream is not asked for: the helper does
     * not play it. Nor is a playlist with no tracks: the helper would stop Music and have nothing to
     * start. An artist, an album, a genre or a composer of the library is opened, and never played:
     * the helper refuses one.
     */
    fun play(entry: Entry) {
        if (entry.kind != EntryKind.Song && entry.kind != EntryKind.Playlist) return
        if (entry.playable) choose(Says.named(entry), entry.item)
    }

    /**
     * Plays a line of Home that is not an album: a playlist or a station of Apple Music's that the
     * helper gave a reference for. The helper gives none yet, and a line without one is not offered.
     * An album of Home is opened, and played from its own screen.
     */
    fun play(line: HomeLine) {
        val item = line.item ?: return
        if (line.kind != HomeKind.Album) choose(line.title, item)
    }

    /**
     * Asks the helper to have a song play after the track that plays, with what Music was on going
     * on after it. Only a song is asked for so, and only one that can be played. Whether there is a
     * track to put it after is the helper's to say: it answers once, and the answer is said where a
     * choice's stages are.
     */
    fun playNext(entry: Entry) {
        if (!entry.canPlayNext) return
        val choice = nexts.next(Says.named(entry))
        val id = session.request(Request.PlayNext(entry.item)) {
            note { "choice: playNext, ${answer(it)}" }
            nexts.answered(choice, it)
        }
        if (id != null) note { "choice: playNext sent as request $id" }
        nexts.sent(choice, id)
    }

    // MARK: The library's lists

    /** The screen of the library's lists at `depth`, where 0 is the one opened from the library screen. Null when there is none. */
    fun part(depth: Int): Part? = parts.getOrNull(depth)

    /** Opens a list of the whole library as the first of the lists' screens, and gives back its depth. */
    fun browse(list: LibraryList): Int = shelve(0, null, listOf(list), list)

    /**
     * Opens a line as the screen after the one at `after`, and gives back its depth: an artist, an
     * album, a genre or a composer of the library, or a playlist. A playlist is opened from the
     * library screen, which is `after` -1. Null for a song, which is played and not opened.
     */
    fun browse(entry: Entry, after: Int): Int? {
        val lists = when (entry.kind) {
            EntryKind.Artist, EntryKind.Composer -> listOf(LibraryList.Albums, LibraryList.Songs)
            EntryKind.Genre -> listOf(LibraryList.Artists, LibraryList.Albums, LibraryList.Songs)
            EntryKind.Album -> listOf(LibraryList.Songs)
            EntryKind.Playlist -> emptyList()
            EntryKind.Song -> return null
        }
        return shelve(after + 1, entry, lists, if (LibraryList.Albums in lists) LibraryList.Albums else LibraryList.Songs)
    }

    private fun shelve(depth: Int, of: Entry?, lists: List<LibraryList>, list: LibraryList): Int {
        close(depth.coerceAtLeast(0))
        val part = Part(of, lists, list)
        part.watch = ListWatch { asking -> page(part, asking) }
        parts.add(part)
        part.watch.begin()
        return parts.size - 1
    }

    /** A screen of the library's lists was put away, and with it those opened from it. */
    fun close(part: Part) {
        val at = parts.indexOf(part)
        if (at >= 0) close(at)
    }

    private fun close(depth: Int) {
        while (parts.size > depth) {
            val gone = parts.removeAt(parts.size - 1)
            gone.watch.forget()
            if (inFront === gone) inFront = null
        }
    }

    /** The listener chose another of the lists a screen offers. */
    fun choose(part: Part, list: LibraryList) {
        if (list == part.list || list !in part.lists) return
        part.list = list
        part.watch.forget()
        part.says(null)
        part.watch.begin()
    }

    /** Has the helper read a list from Music again, for a listener who wants to see what was just added. */
    fun afresh(part: Part) {
        part.says(null)
        part.watch.begin(fresh = true)
    }

    /** The listener has the line at `position` in sight. Near the end of what has come, the page after it is asked for. */
    fun near(part: Part, position: Int) = part.watch.near(position)

    /** Asks again for what did not come of a list: the listener tapped what says so. */
    fun again(part: Part) = again(part, unasked = false)

    private fun again(part: Part, unasked: Boolean) {
        if (part.asking || (!unasked && !part.failed)) return
        part.says(null)
        part.watch.again()
        tell()
    }

    /**
     * Plays the playlist a screen shows: from its top and in its own order, or `shuffled`, which
     * is in an order Music makes up for the one playing. Shuffled is asked of the helper with a
     * request of its own. A helper built before that request says so and changes nothing, and
     * the app says that in its own words.
     */
    fun playWhole(part: Part, shuffled: Boolean = false) {
        val entry = part.of ?: return
        if (!part.playable) return
        val listing = part.listing
        choose(listing?.title?.takeIf { it.isNotBlank() } ?: entry.title, listing?.item ?: entry.item, shuffled)
    }

    /** Asks the helper for a page of a list. [ListWatch] says when to, and whether the answer still counts. */
    private fun page(part: Part, asking: ListWatch.Asking) {
        val of = part.of
        val request = if (of != null && part.playlist) {
            Request.Playlist(of.item, asking.offset, asking.limit, asking.fresh)
        } else {
            Request.Library(part.list, of?.item, asking.offset, asking.limit, asking.fresh)
        }
        session.request(request) { outcome ->
            when (outcome) {
                is Outcome.Done -> {
                    val listing = outcome.reply.playlist
                    val page = if (part.playlist) listing?.page else outcome.reply.library?.page
                    when {
                        page == null -> if (part.watch.failed(asking)) part.says(Says.NO_LIST, failed = true)
                        part.watch.answered(asking, page) == ListWatch.Then.SHOWN -> {
                            if (part.playlist) part.listing = listing
                            part.says(if (part.total == 0) nothing(part) else null)
                        }
                    }
                }
                // A helper built before the lists does not know the request, and the app says that in its own words.
                is Outcome.Refused -> if (part.watch.failed(asking)) part.says(Says.unlisted(outcome.error), failed = true)
                is Outcome.Lost -> if (part.watch.failed(asking)) part.says(Says.unanswered(outcome.connected), failed = true)
            }
            if (part in parts) tell()
        }
        if (part in parts) tell()
    }

    /** What a list with no lines says. */
    private fun nothing(part: Part): String =
        if (part.playlist) Says.EMPTY_PLAYLIST else Says.nothingListed(part.list, narrowed = part.of != null)

    /** Plays an album from its first track. */
    fun play(album: AlbumListing) = choose(album.title, album.item)

    /** Puts away what is said of the last choice, and of the last track asked to play next, once each has ended. */
    fun putAway() {
        nexts.dismiss()
        plays.dismiss()
    }

    /** Asks the helper to play what was chosen. Either request is accepted at once and followed in the same events. */
    private fun choose(title: String, item: ItemReference, shuffled: Boolean = false) {
        // What was said of a track asked to play next lies over a choice's stages. Once it has
        // ended, a new choice puts it away: the listener has gone on, and is to see this one.
        nexts.dismiss()
        val choice = plays.choose(title, shuffled)
        val request = if (shuffled) Request.PlayShuffled(item) else Request.Play(item)
        val kind = if (shuffled) "playShuffled" else "play"
        val id = session.request(request) {
            note { "choice: $kind, ${answer(it)}" }
            plays.answered(choice, it)
        }
        if (id != null) note { "choice: $kind sent as request $id" }
        plays.sent(choice, id)
    }

    /**
     * What is said of a choice has changed. The words stay on the screen for a quarter of a minute
     * at most, so a build made for trying the app out keeps them in the phone's log, for whoever
     * looks later. The name of what was chosen is left out, and the helper's own words are kept.
     */
    private fun spoke() {
        if (chatty) {
            val play = plays.progress
            if (play != notedPlay) {
                notedPlay = play
                Log.d(TAG, "choice, to play: ${words(play)}")
            }
            val next = nexts.progress
            if (next != notedNext) {
                notedNext = next
                Log.d(TAG, "choice, to play next: ${words(next)}")
            }
        }
        tell()
    }

    private fun words(progress: PlayWatch.Progress?): String =
        if (progress == null) "no more is said" else "\"${progress.words}\"${if (progress.failed) ", as a warning" else ""}"

    /** How the request for a choice ended, for the phone's log. */
    private fun answer(outcome: Outcome): String = when (outcome) {
        is Outcome.Done -> "accepted"
        is Outcome.Refused -> "refused, ${outcome.error.code}, \"${outcome.error.message}\""
        is Outcome.Lost -> if (outcome.connected) "no answer" else "not sent, no connection"
    }

    private fun query() = SearchWatch.Query(
        text = sought,
        scope = if (place == Place.Library) SearchScope.Library else SearchScope.Catalog,
        kind = if (place == Place.Library) SearchKind.Songs else kind,
    )

    /** Has the search field's words searched for, where the list in front is one that is searched. */
    private fun look(submitted: Boolean) {
        if (place == Place.Playlists) return
        val query = query()
        val wanted = if (submitted) searches.submitted(query) else searches.typed(query)
        val shown = foundFor
        if (!wanted) {
            // Too little to search for: what was found for more is no longer wanted.
            found = null
            foundFor = null
            searchSays(null)
            searchUnderWay = false
        } else if (shown != null && (shown.scope != query.scope || shown.kind != query.kind)) {
            // What Apple Music has is not shown as what the library has, nor songs as albums.
            found = null
            foundFor = null
            searchSays(null)
        }
        // With nothing searched for, the Apple Music list is where Home is.
        if (atHome && choosing > 0) homes.wanted()
        tell()
    }

    /** Asks the helper for Home. [HomeWatch] says when to, and whether the answer still counts. */
    private fun askForHome(asking: HomeWatch.Asking) {
        val id = session.request(Request.Home) { outcome ->
            if (!homes.answered(asking, outcome)) return@request
            // What Home holds is the listener's own, and the phone's log has how much of it came and none of its names.
            note {
                when (outcome) {
                    is Outcome.Done ->
                        homes.listing?.let { "home: ${it.sections.size} sections, ${it.lines} lines, ${it.offered} of them to choose" }
                            ?: "home: an answer with no list in it"
                    is Outcome.Refused ->
                        if (outcome.error.unknownRequest) "home: the helper does not have it" else "home: refused, ${outcome.error.code}, \"${outcome.error.message}\""
                    is Outcome.Lost -> if (outcome.connected) "home: no answer" else "home: not asked, no connection"
                }
            }
            tell()
        }
        if (id != null) note { "home: asked for, as request $id" }
    }

    /** Sends a search. [SearchWatch] says when to, and whether the answer still counts. */
    private fun search(asking: SearchWatch.Asking) {
        val query = asking.query
        searchUnderWay = true
        searchSays(null)
        session.request(Request.Search(query.text, query.scope, query.kind, MOST_RESULTS)) { outcome ->
            if (!searches.counts(asking)) return@request
            searchUnderWay = false
            found = null
            foundFor = null
            when (outcome) {
                is Outcome.Done -> {
                    val results = outcome.reply.results
                    if (results == null) {
                        searches.failed(asking)
                        searchSays(Says.NO_LIST, failed = true)
                    } else {
                        found = results
                        foundFor = query
                        searchSays(if (results.isEmpty()) Says.nothingFound(query.text, query.scope, query.kind) else null)
                    }
                }
                is Outcome.Refused -> {
                    searchSays(Says.refused(outcome.error), failed = true)
                    // Told to wait, the search is sent again when the wait is over.
                    if (outcome.error.code == Errors.SEARCH_LIMITED) searches.limited(asking, outcome.error.retryAfter) else searches.failed(asking)
                }
                is Outcome.Lost -> {
                    searches.failed(asking)
                    searchSays(Says.unanswered(outcome.connected), failed = true)
                }
            }
            tell()
        }
        tell()
    }

    /** What the search says of itself. */
    private fun searchSays(words: String?, failed: Boolean = false) {
        searchSaid = words
        searchFailed = failed
    }

    /** Asks for the playlists. The ones on show stay until the answer has come. */
    private fun wantPlaylists() {
        if (playlistsAsking) return
        playlistsAsking = true
        playlistsSaid = null
        playlistsFailed = false
        session.request(Request.Playlists) { outcome ->
            playlistsAsking = false
            playlistsFailed = outcome !is Outcome.Done || outcome.reply.playlists == null
            when (outcome) {
                is Outcome.Done -> {
                    val listed = outcome.reply.playlists
                    playlists = listed
                    playlistsSaid = when {
                        listed == null -> Says.NO_LIST
                        listed.isEmpty() -> Says.NO_PLAYLISTS
                        else -> null
                    }
                }
                is Outcome.Refused -> playlistsSaid = Says.refused(outcome.error)
                is Outcome.Lost -> playlistsSaid = Says.unanswered(outcome.connected)
            }
            tell()
        }
        tell()
    }

    private fun list(opened: Opened) {
        if (opened.asking) return
        opened.asking = true
        opened.said = null
        opened.failed = false
        session.request(Request.Album(opened.entry.item)) { outcome ->
            opened.asking = false
            opened.failed = outcome !is Outcome.Done || outcome.reply.album == null
            when (outcome) {
                is Outcome.Done -> {
                    opened.listing = outcome.reply.album
                    if (opened.listing == null) opened.said = Says.NO_LIST
                }
                is Outcome.Refused -> {
                    opened.said = Says.refused(outcome.error, Says.ASKING_AGAIN)
                    // The helper looks an album up at Apple's search service, and is held to the same limit there.
                    val wait = outcome.error.retryAfter
                    if (outcome.error.code == Errors.SEARCH_LIMITED && wait != null && wait > 0 && album === opened) {
                        albumAgain?.cancel()
                        albumAgain = timer.after(wait.coerceAtMost(SearchWatch.LONGEST_WAIT) * 1_000L) {
                            albumAgain = null
                            if (album === opened && opened.listing == null) list(opened)
                        }
                    }
                }
                is Outcome.Lost -> opened.said = Says.unanswered(outcome.connected)
            }
            if (album === opened) tell()
        }
        if (album === opened) tell()
    }

    /** Connected again: what a screen on show asked for and never got is asked for again. */
    private fun resume() {
        if (choosing <= 0) return
        when {
            place == Place.Playlists -> if (playlists == null) wantPlaylists()
            found == null && !searching -> look(submitted = true)
        }
        album?.let { if (it.listing == null) list(it) }
        inFront?.let { if (it.total == null || it.failed) again(it, unasked = true) }
    }

    /**
     * Music was not there to ask, and now is. The library and the playlists are Music's to give, so
     * one of them that was refused is asked for again, and what was said of the refusal goes with
     * the answer. Apple Music is searched without Music.
     */
    private fun musicIsBack() {
        if (choosing <= 0) return
        when (place) {
            Place.Playlists -> if (playlistsFailed) wantPlaylists()
            Place.Library -> if (searchFailed) look(submitted = true)
            Place.AppleMusic -> Unit
        }
        // The library's lists and a playlist's tracks are Music's to give too.
        inFront?.let { if (it.failed) again(it, unasked = true) }
    }

    /** True when the helper's state has Music open, allowed to it, and answering. */
    private fun hasMusic(state: RemoteState?): Boolean =
        state != null && state.music.running && state.music.allowed && !state.says(Notices.MUSIC_NOT_ANSWERING)

    private fun putAwayTheLibrary() {
        searches.forget()
        searchUnderWay = false
        sought = ""
        found = null
        foundFor = null
        searchSays(null)
        playlists = null
        playlistsSaid = null
        playlistsFailed = false
        homes.forget()
        albumAgain?.cancel()
        albumAgain = null
        album = null
        close(0)
    }

    override fun played(event: PlayEvent) {
        note { "play: request ${event.request}, ${event.stage}${event.reason?.let { ", $it" }.orEmpty()}" }
        plays.event(event)
    }

    /** A connection of its own for a pairing, which never shares the session's. */
    fun pairingLine(to: Endpoint): HelperLine = HelperLine({ to }, timer::post)

    private fun ask(request: Request) {
        session.request(request) { outcome ->
            when (outcome) {
                is Outcome.Done -> Unit
                is Outcome.Refused -> say(outcome.error.message)
                // With no connection, the line at the top of the screen already says so.
                is Outcome.Lost -> if (outcome.connected) say("The helper did not answer.")
            }
        }
    }

    private fun say(words: String) {
        said = words
        unsaying?.cancel()
        unsaying = timer.after(SAID_FOR) {
            said = null
            tell()
        }
        tell()
    }

    private fun endpoint(): Endpoint? {
        val paired = pairing ?: return null
        val place = whereabouts?.next(finder.seen.values)
        address = place?.let { "${it.host}:${it.port}" }
        return place?.let { Endpoint(it.host, it.port, paired.certificate) }
    }

    private fun helpersChanged() {
        // A helper has appeared or gone. If the session is waiting to try again, it need not wait.
        session.tryNow()
        tell()
    }

    override fun linkChanged(link: Link) {
        this.link = link
        note { "link: ${link::class.simpleName}" }
        if (link is Link.Connected) {
            note { "link: the helper's version is ${link.helperVersion.ifBlank { "not said" }}, its commit ${link.helperCommit ?: "not said"}" }
            pictures.anew()
            // The address that answered as the helper is the one to start from next time.
            val reached = whereabouts?.reached()
            val paired = pairing
            if (reached != null && paired != null && (reached.host != paired.host || reached.port != paired.port)) {
                vault.moved(reached.host, reached.port)
                pairing = paired.copy(host = reached.host, port = reached.port)
            }
            // The helper behind a new connection may be another build, which has what the last had not.
            homes.connected()
            resume()
        } else {
            // A play sequence under way is never heard of again on another connection, nor is a track asked to play next.
            plays.lost()
            nexts.lost()
        }
        tell()
    }

    override fun stateChanged(state: RemoteState?) {
        val had = hasMusic(this.state)
        this.state = state
        if (chatty && state != null && state.music.shuffle != notedShuffle) {
            notedShuffle = state.music.shuffle
            val stands = when (state.music.shuffle) {
                true -> "the helper says Music's shuffle is on"
                false -> "the helper says Music's shuffle is off"
                // Music was not read, or the helper was built before its state said it.
                null -> "the helper does not say how Music's shuffle stands"
            }
            Log.d(TAG, "music: $stands")
        }
        // At One a track that ends begins again, which was heard on Dec 22 and could not be read from the phone.
        if (chatty && state != null && state.music.repeat?.wire != notedRepeat) {
            notedRepeat = state.music.repeat?.wire
            // Music was not read, or the helper was built before its state said it.
            Log.d(TAG, "music: " + (state.music.repeat?.let { "the helper says Music's repeat is ${it.wire}" } ?: "the helper does not say how Music's repeat stands"))
        }
        picture()
        if (!had && hasMusic(state)) musicIsBack()
        tell()
    }

    /** Has the playing track's picture asked for when the track has changed. The old one is not shown for the new track. */
    private fun picture() {
        val track = state?.track
        val of = track?.artwork?.let { PictureWatch.Of(it, track.title, track.artist, track.album) }
        val then = pictures.track(of)
        when (then) {
            PictureWatch.Then.STAYS -> return
            PictureWatch.Then.GOES -> artwork = null
            PictureWatch.Then.RETURNS -> artwork = lastPicture
        }
        note {
            val now = state
            when {
                of != null && then == PictureWatch.Then.RETURNS ->
                    "picture: the track is ${of.ref}, words ${of.copy(ref = "").hashCode()}, and the picture last shown is its own or its album's"
                of != null -> "picture: the track is now ${of.ref}, words ${of.copy(ref = "").hashCode()}"
                now == null -> "picture: no state, and so no track"
                now.track != null -> "picture: the track has no name for its picture"
                else -> "picture: the state has no track. Music running ${now.music.running}, allowed ${now.music.allowed}, ${now.music.player}"
            }
        }
    }

    /** Asks the helper for a picture. [PictureWatch] says when to, and whether what comes is shown. */
    private fun askForPicture(asking: PictureWatch.Asking) {
        val of = asking.of
        val size = minOf(Wire.LARGEST_ARTWORK, context.resources.displayMetrics.widthPixels)
        session.request(Request.Artwork(of.ref, size)) { outcome ->
            val bytes = try {
                (outcome as? Outcome.Done)?.reply?.artworkData?.let { Base64.decode(it, Base64.DEFAULT) }
            } catch (_: Exception) {
                null
            }
            val picture = bytes?.let { BitmapFactory.decodeByteArray(it, 0, it.size) }
            val mark = if (picture == null) null else bytes.contentHashCode()
            val show = pictures.answered(asking, mark)
            note {
                val came = when (outcome) {
                    is Outcome.Done -> if (picture == null) "nothing that is a picture" else "${bytes.size} bytes, mark $mark"
                    is Outcome.Refused -> "refused, \"${outcome.error.message}\""
                    is Outcome.Lost -> "no answer"
                }
                "picture: ${of.ref}, asking ${asking.attempt + 1}: $came. ${if (show) "Shown." else "Not shown."}"
            }
            if (show) {
                artwork = picture
                lastPicture = picture
                tell()
            }
        }
    }

    /** Words for the phone's own log, from a build made for trying the app out, and from no other. */
    private inline fun note(words: () -> String) {
        if (chatty) Log.d(TAG, words())
    }

    private fun tell() {
        for (watcher in watchers.toList()) watcher.changed()
    }

    private companion object {
        /** The name its lines have in the phone's log. */
        const val TAG = "RateCueRemote"

        /** Long enough for one screen to give way to another, or for the phone to be turned. */
        const val LEAVE_AFTER = 1_500L
        const val SAID_FOR = 7_000L

        /** How many results a search is asked for: the most the helper gives. */
        const val MOST_RESULTS = 50
    }
}
