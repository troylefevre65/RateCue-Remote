// SPDX-License-Identifier: GPL-3.0-only
package org.ratecue.remote

import android.content.Context
import android.content.pm.ApplicationInfo
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.net.ConnectivityManager
import android.net.Network
import android.net.NetworkRequest
import android.os.Build
import android.util.Base64
import android.util.Log
import android.view.accessibility.AccessibilityManager
import org.ratecue.remote.core.AddWatch
import org.ratecue.remote.core.AlbumListing
import org.ratecue.remote.core.ChosenCovers
import org.ratecue.remote.core.CoverWatch
import org.ratecue.remote.core.DeviceMatch
import org.ratecue.remote.core.DeviceWatch
import org.ratecue.remote.core.DeviceWays
import org.ratecue.remote.core.Entry
import org.ratecue.remote.core.EntryKind
import org.ratecue.remote.core.Errors
import org.ratecue.remote.core.Finding
import org.ratecue.remote.core.HomeKind
import org.ratecue.remote.core.HomeLine
import org.ratecue.remote.core.HomeListing
import org.ratecue.remote.core.HomeWatch
import org.ratecue.remote.core.Incoming
import org.ratecue.remote.core.ItemReference
import org.ratecue.remote.core.KeptPicture
import org.ratecue.remote.core.KeptPlaylists
import org.ratecue.remote.core.Letter
import org.ratecue.remote.core.LibraryList
import org.ratecue.remote.core.Link
import org.ratecue.remote.core.ListPage
import org.ratecue.remote.core.ListWatch
import org.ratecue.remote.core.LouderNext
import org.ratecue.remote.core.LyricsWatch
import org.ratecue.remote.core.MusicRepeat
import org.ratecue.remote.core.Notices
import org.ratecue.remote.core.OpenWatch
import org.ratecue.remote.core.Outcome
import org.ratecue.remote.core.PasscodeWatch
import org.ratecue.remote.core.PictureWatch
import org.ratecue.remote.core.PlayEvent
import org.ratecue.remote.core.PlayWatch
import org.ratecue.remote.core.Player
import org.ratecue.remote.core.PlaylistListing
import org.ratecue.remote.core.PresentationWatch
import org.ratecue.remote.core.Releases
import org.ratecue.remote.core.RemoteState
import org.ratecue.remote.core.Request
import org.ratecue.remote.core.Says
import org.ratecue.remote.core.SearchKind
import org.ratecue.remote.core.SearchScope
import org.ratecue.remote.core.SearchWatch
import org.ratecue.remote.core.SecondTap
import org.ratecue.remote.core.SeekWatch
import org.ratecue.remote.core.Session
import org.ratecue.remote.core.Sighting
import org.ratecue.remote.core.StarWatch
import org.ratecue.remote.core.StartAsking
import org.ratecue.remote.core.StateWatch
import org.ratecue.remote.core.Timer
import org.ratecue.remote.core.TransportAction
import org.ratecue.remote.core.UpNextLine
import org.ratecue.remote.core.UpNextListing
import org.ratecue.remote.core.UpNextPart
import org.ratecue.remote.core.UpNextWatch
import org.ratecue.remote.core.WayOut
import org.ratecue.remote.core.Whereabouts
import org.ratecue.remote.core.Wire
import org.ratecue.remote.core.positionAt
import org.ratecue.remote.link.Endpoint
import org.ratecue.remote.link.HelperLine
import java.io.File
import java.util.concurrent.Executors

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

    /** A screen that can show what plays alone, for Presentation Mode. */
    interface Stage {
        /** False while something lies over the screen, or a finger on it. */
        val isFree: Boolean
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
     *
     * The albums of an artist of Apple Music's catalog are shown by the same screen. They come in
     * one answer, and each opens as an album of Apple Music does.
     */
    class Part internal constructor(
        /** The line this was opened from: an artist, an album, a genre, a composer or a playlist. Null for a list of the whole library. */
        val of: Entry?,
        /** The lists the screen offers, in the order it offers them. A playlist has its tracks, and no lists. */
        val lists: List<LibraryList>,
        list: LibraryList,
        /** True for an artist of Apple Music's catalog, found by a search there, and not one of the library. */
        val catalog: Boolean = false,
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

        /** True when the list's last line has come. */
        val complete: Boolean get() = watch.complete

        /** True when the list's first line is among those that have come. It is not once a letter far down was gone to. */
        val topped: Boolean get() = watch.topped

        /** Where each letter begins in the list, as the helper said with its first page. Empty for a list that has none. */
        val letters: List<Letter> get() = watch.letters

        /** Which of those letters the line at `position` among [lines] is under, by its place among them. */
        fun letterAt(position: Int): Int = watch.letterAt(position)

        /** Another number when the lines are others than before, and are to be shown from their first. */
        val run: Int get() = watch.run

        /** How many lines were put before the first since then. The screen moves its place down by as many. */
        val before: Int get() = watch.before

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
    private val finder = Finder.of(context, timer, ::helpersChanged)
    private val connectivity = context.getSystemService(Context.CONNECTIVITY_SERVICE) as? ConnectivityManager
    private val wayOut = WayOut(timer)

    /** The helper this handset is paired with. Null when it is paired with none. */
    var pairing: Vault.Pairing? = vault.read()
        private set

    /** True when a pairing was kept and the phone's key store no longer opens its token. */
    val pairingUnreadable: Boolean get() = vault.unreadable

    private var whereabouts: Whereabouts? = pairing?.let { Whereabouts(it.certificate, it.host, it.port) }
    private val line = HelperLine(::endpoint, timer::post, timer::tick, ::unreachable)
    /** The covers of a list's lines, which the helper names and gives by name. The screens that show lists put them in. */
    val covers = Covers(context, timer, { link is Link.Connected }, ::askForCover).also { it.of(pairing?.certificate?.hex) }

    private val session = Session(line, timer, "${BuildConfig.VERSION_NAME} (${BuildConfig.VERSION_CODE})", this)

    var link: Link = Link.Idle
        private set

    /** What the helper last sent. Null whenever there is no connection: an old state is never shown as the present one. [StateWatch] has one look at Music that failed not shown at once. */
    var state: RemoteState? = null
        private set

    /** The picture of the track in [state]. Null while there is none, and while it is being fetched. */
    var artwork: Bitmap? = null
        private set

    /** What the helper last would not do, in its own words, for a few seconds. Or what it did, where [saidDone] is true. */
    var said: String? = null
        private set

    /** True when what is said is that a thing was done, and not that it was refused. It is then not written as a warning is. */
    var saidDone = false
        private set

    /** Where the helper was last looked for. */
    var address: String? = null
        private set

    /** The helpers Bonjour shows on this network now. */
    val helpers: Collection<Sighting> get() = finder.seen

    private val watchers = ArrayList<Watcher>()
    private var onShow = 0
    private var running = false
    private var leaving: Timer.Pending? = null
    private var unsaying: Timer.Pending? = null
    private val pictures = PictureWatch(timer, ::askForPicture)

    /** The one of those screens that is in front. Null while none is. */
    var stage: Stage? = null

    /** Presentation Mode: whether the screen is kept on, and whether what plays is shown alone. */
    val presentation = PresentationWatch(timer, mayBegin = { stage?.isFree == true }) { presents() }

    /** Which tap is the second half of the one before. It is the same for all of the app's windows. */
    val secondTap = SecondTap(near = SecondTap.NEAR * context.resources.displayMetrics.density)

    /** Whether the listener has Presentation Mode on. It counts at once. */
    var presentationOn: Boolean
        get() = options.presentation
        set(value) {
            options.presentation = value
            presentation.isOn = value
        }

    /** The words of the track that plays, for as long as their page is open. */
    private val lyricsWatch = LyricsWatch(timer, ::askForLyrics, ::tell).apply { asks = servicesFor(options.lyricsFromLRCLIB) }

    /** What there is to show of them. */
    val lyrics: LyricsWatch.Shown get() = lyricsWatch.shown

    /**
     * Whether the listener has said on this device that the helper may ask LRCLIB, a service on the
     * web, for the words of what plays. The app asks nobody but the helper. It counts at once.
     */
    var lyricsFromLRCLIB: Boolean
        get() = options.lyricsFromLRCLIB
        set(value) {
            options.lyricsFromLRCLIB = value
            lyricsWatch.asks = servicesFor(value)
        }

    private fun servicesFor(allowed: Boolean): List<String> = if (allowed) listOf(LyricsWatch.LRCLIB) else emptyList()

    /** The page with the words has come on show, or has gone. It is read along with the music, and the screen stays on for it. */
    fun lyricsShown(on: Boolean) {
        lyricsWatch.isOpen = on
        presentation.follows = on
    }

    private fun presents() {
        note { "presentation: the screen is ${if (presentation.keepsOn) "kept on" else "left to the device"}, and what plays is ${if (presentation.isAlone) "shown alone" else "shown with the rest"}" }
        tell()
    }

    /**
     * Where [chosen] is kept on the phone, with the helper it is of in the first line. It is in the
     * app's cache, which Android may empty: a track is then asked about by its own name.
     */
    private val chosenFile = File(context.cacheDir, "chosen")

    /** Writes [chosenFile] and [playingFile], off the screen's thread and one writing at a time. */
    private val keeper = Executors.newSingleThreadExecutor { work -> Thread(work, "chosen").apply { isDaemon = true } }

    /** The covers of the songs chosen from Apple Music's lines, by which their pictures are asked for when they play. */
    private val chosen = ChosenCovers().also { kept ->
        try {
            val helper = pairing?.certificate?.hex?.take(HELPER_MARK)
            val text = chosenFile.takeIf { it.isFile && it.length() < MOST_CHOSEN_KEPT }?.readText()
            if (helper != null && text != null && text.substringBefore('\n') == helper) kept.read(text.substringAfter('\n', ""))
        } catch (_: Exception) {
            // What cannot be read is done without.
        }
    }

    /** The track whose picture was last asked about, and the track's own name for it, which the log gives. */
    private var pictured: Pair<PictureWatch.Of, String?>? = null

    /**
     * The picture last shown. [PictureWatch] says when its track is back, or another track of its
     * album has come, and it is shown again without a wait.
     */
    private var lastPicture: Bitmap? = null

    /** The size that picture was asked for in, by its longer side in pixels. */
    private var lastSize = 0

    /** That picture as it came from the helper, and its mark. It is what is kept on the phone once the picture is settled. */
    private var lastBytes: ByteArray? = null
    private var lastMark: Int? = null

    /**
     * Where the playing track's picture is kept on the phone once it is settled, with the helper it
     * came from. A track that is still current when the app is started again then has its picture
     * with nothing asked of the helper, and so nothing asked of Music: on the morning of Dec 25,
     * 2026 such a question, a second after the app's hello, left Music answering nobody for a
     * minute. The file has the picture, the helper's name for it and two numbers, and no title. It
     * is in the app's cache, which Android may empty: the track is then asked about as any other.
     */
    private val playingFile = File(context.cacheDir, "playing")

    /** What [playingFile] holds, or is being written with. */
    private var playingKept: KeptPicture? = null

    init {
        try {
            val helper = pairing?.certificate?.hex?.take(HELPER_MARK)
            val kept = playingFile.takeIf { helper != null && it.isFile && it.length() <= KeptPicture.MOST }
                ?.let { KeptPicture.read(it.readBytes(), helper.orEmpty()) }
            val picture = kept?.let { BitmapFactory.decodeByteArray(it.picture, 0, it.picture.size) }
            if (kept != null && picture != null) {
                lastPicture = picture
                lastSize = maxOf(picture.width, picture.height)
                lastBytes = kept.picture
                lastMark = kept.mark
                playingKept = kept
                pictures.keep(kept.ref, kept.words, kept.mark)
            }
        } catch (_: Exception) {
            // What cannot be read is done without.
        }
        presentation.isOn = options.presentation
    }

    // What the listener is choosing from. It is kept here and not in a screen, so that it is still
    // there when the phone has been turned, has slept, or has been to Now Playing and back.

    /** Which list the library screen has in front. */
    var place = Place.AppleMusic
        private set

    /** The words in the search field. */
    var sought = ""
        private set

    /** What Apple Music is searched for: songs, albums or artists. The library is searched for all three at once. */
    var kind = SearchKind.Songs
        private set

    /**
     * What the search of the list in front found. Null when nothing is searched for, and until an
     * answer has come. Of the library these are the songs.
     */
    val found: List<Entry>? get() = finding.lines

    /**
     * The albums and the artists a search of the library found. Null for a search of Apple Music,
     * and where the helper gave none: one built before Dec 24, 2026 searches the library for songs.
     */
    val foundAlbums: List<Entry>? get() = finding.albums
    val foundArtists: List<Entry>? get() = finding.artists

    /** What was searched for when that was found. */
    val foundFor: SearchWatch.Query? get() = finding.query

    /** Why the search has nothing to show, when it has nothing. */
    val searchSaid: String? get() = finding.said

    /** True when [searchSaid] tells of something that went wrong, and not of a search that found nothing. */
    val searchFailed: Boolean get() = finding.failed

    /** True while a search is on its way, or waits to be sent. */
    val searching: Boolean get() = finding.searching

    /**
     * True while the app makes its first try for a connection, as it does for a moment after its
     * start. What could not be asked for meanwhile has not failed yet: [resume] asks for it again
     * as soon as there is one.
     */
    val connecting: Boolean get() = (link as? Link.Looking)?.failures == 0

    /** Where the library screen's lists were left. One that is come back to is where it was, also after a look at Now Playing. */
    val spots = Spots()

    /** The listener's own playlists. Null until the helper has listed them. */
    var playlists: List<Entry>? = null
        private set

    var playlistsAsking = false
        private set

    var playlistsSaid: String? = null
        private set

    var playlistsFailed = false
        private set

    /** When [playlists] came, by the phone's clock, which a list kept from before the app was started goes by too. */
    private var playlistsCame: Long? = null

    /**
     * Where the playlists are kept on the phone, with the helper they came from, so that the start
     * page has them when the app is started and Music is asked nothing. [StartAsking] says why.
     * It is in the app's cache, which Android may empty: the helper is then asked.
     */
    private val playlistsFile = File(context.cacheDir, "playlists")

    /** The start page's asking for the playlists, where it waits its moment. */
    private var startAsking: Timer.Pending? = null

    /** When the connection was made, and when the listener last had the helper do something, by the timer's clock. */
    private var connectedAt: Long? = null
    private var commandAt: Long? = null

    init {
        try {
            val helper = pairing?.certificate?.hex?.take(HELPER_MARK)
            val kept = playlistsFile.takeIf { helper != null && it.isFile && it.length() <= KeptPlaylists.MOST }
                ?.let { KeptPlaylists.read(it.readText(), helper.orEmpty()) }
            if (kept != null) {
                playlists = kept.lines
                playlistsCame = kept.cameAt
            }
        } catch (_: Exception) {
            // What cannot be read is done without.
        }
    }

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

    /** Why there is no Home to show, where that is no fault, without the words for searching. The start page says it at its end. */
    val homeWhy: String? get() = homes.why

    /**
     * True while the Apple Music list has nothing searched for. It shows the start page then: Home,
     * where the helper has it, and the listener's own playlists under it.
     */
    val atHome: Boolean get() = place == Place.AppleMusic && sought.isBlank()

    /** The album whose screen is open. Null while none is. */
    var album: Opened? = null
        private set

    /**
     * True while the lists and the album that are open are shown in a tablet's window. The screens
     * a phone had them in, which go when the phone is opened out into a tablet, then leave them open.
     */
    var sided = false

    /**
     * What the helper says of the listener's last choice, while it happens and for a moment after.
     * What it says of a track asked to play next comes first: it is one answer and soon put away,
     * and a play sequence still under way is in sight again after it. A choice made after that
     * answer puts it away at once, so that the choice's own stages are what is seen.
     */
    val progress: PlayWatch.Progress? get() = nexts.progress ?: plays.progress

    /** What comes after the playing track. Null until the helper has said, and where it has none to give. */
    val upNext: UpNextListing? get() = queue.listing

    /** Why there is no Up Next to show, in words for the list's place. */
    val upNextSaid: String? get() = queue.said

    /** True once this helper has answered for Up Next. One built before it never does, and nothing is said of it then. */
    val upNextKnown: Boolean get() = queue.known

    /**
     * How it stands with the passcode that has Music say what plays next. Null unless Music does not
     * know the helper. The answer for the list says so, and so do digits that the helper waits for:
     * after a connection was lost those are known again at once, and that answer comes seconds later.
     */
    val passcode: PasscodeWatch.Shown? get() = passcodes.shown.takeIf { queue.notPaired || passcodes.underWay }

    /** True while the helper waits for somebody to type digits in Music that this handset shows. */
    val passcodeUnderWay: Boolean get() = passcodes.underWay

    /** Apple Music and the library are each searched by themselves. What was found in the one, or is on its way, is still there after a look at the other. */
    private val ofAppleMusic = Finding(timer, ::search)
    private val ofTheLibrary = Finding(timer, ::search)
    private val states = StateWatch(timer, ::show)

    /** True while the state the helper last sent has Music open, allowed to it, and answering. */
    private var musicAnswers = false
    private val homes = HomeWatch(timer, ::askForHome)
    private val plays = PlayWatch(timer, ::spoke)

    /** A track asked to play next has a watch of its own. It replaces nothing that plays, and so does not take a sequence under way out of sight. */
    private val nexts = PlayWatch(timer, ::spoke)

    /** What Music has queued. It is not asked for while a play sequence is under way. */
    private val queue = UpNextWatch(timer, { plays.progress?.underWay == true }, ::askForUpNext, ::tell)

    /** The digits by which Music comes to know the helper. Once it does, the list is asked for. */
    private val passcodes = PasscodeWatch(timer, ::askForPasscode, ::tell) { queue.mended() }

    /** True while a play sequence was under way when something was last said of one. */
    private var sequenceUnderWay = false

    /** What the phone's log last had of each of the two, in a build made for trying the app out. */
    private var notedPlay: PlayWatch.Progress? = null
    private var notedNext: PlayWatch.Progress? = null

    /**
     * True once the helper refused a search for artists as one it does not make. It is then a
     * helper built before Dec 24, 2026, until another connection, which may be to a newer one.
     */
    private var artistsUnknown = false

    /** True while the search in the field is one that "More by this artist" made, and no other has been asked for since. */
    private var byName = false
    private var albumAgain: Timer.Pending? = null

    /** The screens of the library's lists that are open: the first opened from the library screen, and each after it from a line of the one before. */
    private val parts = ArrayList<Part>()

    /** The one of [parts] that is on show, when one is. */
    private var inFront: Part? = null

    /** How many of the screens that choose what to play are on show. */
    private var choosing = 0

    /** How many of those are the library itself: one, and two for the moment in which one screen of it takes the place of another. Nothing is searched for behind an album or Now Playing. */
    private var libraries = 0

    /** True once the library has been on show since the app's process began. What is in front there is the listener's from then on. */
    private var begun = false

    /**
     * True in a build made for trying the app out. Such a build says in the phone's own log what it
     * did about pictures, what it asked and said of a choice, and how the helper says Music's shuffle
     * stands. It leaves out the name of what was chosen, and keeps the helper's own words as they came.
     */
    private val chatty = context.applicationInfo.flags and ApplicationInfo.FLAG_DEBUGGABLE != 0

    /** What the phone's log last had of whether Music is open and answers, in such a build. */
    private var notedMusic: String? = null

    /** What the phone's log last had of Music's shuffle, in such a build. Null for a helper that does not say it, and before any state. */
    private var notedShuffle: Boolean? = null

    /** The same of Music's repeat. It begins as what no state says, so that the first state is noted whatever it has. */
    private var notedRepeat: String? = "not noted yet"

    /** The same of the device beside the track. Null where RateCue does not say, and before any state. */
    private var notedMatch: DeviceMatch? = null

    /** The same of the star: the track's picture name with how its mark stood. */
    private var notedStar: String? = null

    private val network = object : ConnectivityManager.NetworkCallback() {
        override fun onAvailable(network: Network) {
            // The Wi-Fi is back: look for the helper now, and not when the next try comes due.
            timer.post {
                wayOut.anew()
                finder.networkCame()
                session.tryNow()
            }
        }
    }

    /** True while the screen that lists the helpers is on show. */
    private var listing = false

    /** That screen has come on show, or has gone. While it is there helpers are looked for with a connection too. */
    fun helpersListed(on: Boolean) {
        listing = on
        mindTheFinder()
    }

    private fun mindTheFinder() {
        if (running) finder.wanted(listing || link !is Link.Connected)
    }

    /** True while a VPN on this device takes what is meant for the home network. */
    val vpnIsInTheWay: Boolean get() = connectivity?.vpnTakesTheHome() == true

    /** What to say of a connection that failed where the reason is this device's own network. */
    private fun unreachable(stayed: Boolean): String? =
        wayOut.words(stayed, onNetwork = connectivity?.homeNetworks()?.isNotEmpty() ?: true, vpn = vpnIsInTheWay)

    fun watch(watcher: Watcher) {
        watchers.add(watcher)
    }

    fun unwatch(watcher: Watcher) {
        watchers.remove(watcher)
    }

    /** A screen of the app has come on show. Where none was, the app has come in front, or its screen is made again for a turned device. */
    fun shown() {
        if (onShow == 0) secondTap.arrives()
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
            deviceWatch.left()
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
        covers.of(made.certificate.hex)
        forgetTheChosen()
        forgetThePicture()
        forgetThePlaylists()
        forgetTheReleases()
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
        covers.of(null)
        forgetTheChosen()
        forgetThePicture()
        forgetThePlaylists()
        forgetTheReleases()
        whereabouts = null
        address = null
        putAwayTheLibrary()
        tell()
    }

    fun transport(action: TransportAction) {
        if ((action == TransportAction.Play || action == TransportAction.Pause) && !secondTap.turns(SecondTap.Mark.Player)) return
        ask(Request.Transport(action))
    }

    /** What has turned into its opposite by this state shows it from here on, whoever has turned it. */
    private fun turned(before: RemoteState?, now: RemoteState?) {
        // With no state there was no mark to tap, and whoever waits for the first one may be at it as soon as it is there.
        if (before == null || now == null) return
        val plays = now.music.player == Player.Playing
        if (plays != (before.music.player == Player.Playing)) secondTap.turned(SecondTap.Mark.Player, toPause = plays)
        if (now.track?.favorite != before.track?.favorite) secondTap.turned(SecondTap.Mark.Star)
        if (now.music.shuffle != before.music.shuffle) secondTap.turned(SecondTap.Mark.Shuffle)
    }

    /** The position from the finger that let it go until the state has it. */
    private val seeks = SeekWatch()
    private var seekWaiting: Timer.Pending? = null

    /** A place that is no number, which is what a track with no length would give, is not asked for. */
    fun seek(position: Double) {
        if (!position.isFinite() || position < 0) return
        val turn = seeks.letGo(position, state?.track?.artwork, timer.tick(), state?.track?.positionAtMillis)
        seekWaiting?.cancel()
        ask(Request.Seek(position)) { taken ->
            seeks.answered(turn, taken, timer.tick())
            // The state has the bar drawn anew. For one that never comes this does, also with nothing playing.
            if (taken) seekWaiting = timer.after(SeekWatch.WAITS) { tell() } else tell()
        }
    }

    /** Sets Music's own volume to 100%, the one volume the app sets. */
    fun fullVolume() = ask(Request.MusicVolume(100))

    /**
     * True from a tap on the mark for shuffle until the helper has answered it, and the same for
     * repeat. A second tap meanwhile would ask for the same again. Where Music lets the setting
     * go by, as with a station on, the helper asks it for a second before it says so, and a
     * pause sent after three such taps would wait for three.
     */
    private var shuffleSent = false
    private var repeatSent = false

    /**
     * Turns Music's own shuffle on or off. What is playing goes on. Nothing on the screen changes
     * until the helper's state says how the setting stands, and a refusal is said in its words.
     */
    fun shuffle(on: Boolean) {
        if (shuffleSent || !secondTap.turns(SecondTap.Mark.Shuffle)) return
        shuffleSent = true
        note { "music: asking for shuffle ${if (on) "on" else "off"}" }
        ask(Request.Shuffle(on)) { shuffleSent = false }
    }

    /** Sets Music's own repeat, in the same way. */
    fun repeat(mode: MusicRepeat) {
        if (repeatSent) return
        repeatSent = true
        note { "music: asking for repeat ${mode.wire}" }
        ask(Request.Repeat(mode)) { repeatSent = false }
    }

    /** Music from a tap on "Open Music" until it is there. */
    private val opens = OpenWatch(timer, late = {
        note { "music: no state has it open ${OpenWatch.WAITS} ms after the answer" }
        say(Says.MUSIC_NOT_OPENED_YET)
    }, changed = ::tell)

    /** What is seen of a device that does not have the playing track's format, and when. */
    private val deviceWatch = DeviceWatch(timer, ways = { options.deviceWays }, lasts = ::noticeLasts) {
        note { "device: now with " + (deviceShown?.let { if (it.notice == null) "the mark for ${it.mark.wire}" else "a notice, and the mark for ${it.mark.wire}" } ?: "nothing") }
        tell()
    }

    /** What is seen on Now Playing of a device that does not have the track's format, without a tap. Null while there is nothing. */
    val deviceShown: DeviceWatch.Shown? get() = deviceWatch.shown

    /** What the listener chose to see of such a device. What is so now is shown by a new choice at once. */
    var deviceWays: DeviceWays
        get() = options.deviceWays
        set(value) {
            if (value == options.deviceWays) return
            options.deviceWays = value
            note { "device: chosen are ${value.differs.wire} where it differs, and ${value.onPurpose.wire} where it does so on purpose" }
            deviceWatch.chosen()
            tell()
        }

    /** The screens that have Now Playing on show, each with whether the rest of what RateCue says of the format is open there. */
    private val formatsSeen = HashMap<Any, Boolean>()

    /** Now Playing is on show on this screen, with the rest of what RateCue says of the format open or not. With null it has gone from sight. */
    fun formatSeen(by: Any, open: Boolean?) {
        if (open == null) formatsSeen.remove(by) else formatsSeen[by] = open
        deviceWatch.seen(onShow = formatsSeen.isNotEmpty(), open = formatsSeen.containsValue(true))
    }

    /** The listener put the notice of such a device away. */
    fun putDeviceAway() {
        note { "device: its notice was put away" }
        deviceWatch.putAway()
        tell()
    }

    /** How long a notice that goes by itself is on show. */
    private fun noticeLasts(): Long = asLongAsAsked(DeviceWatch.LASTS)

    /** This many milliseconds, or more where the device is told to: since its version 10 Android has a setting for whoever needs longer to read what goes by itself. */
    private fun asLongAsAsked(stays: Long): Long {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.Q) return stays
        val manager = context.getSystemService(Context.ACCESSIBILITY_SERVICE) as? AccessibilityManager ?: return stays
        return manager.getRecommendedTimeoutMillis(stays.toInt(), AccessibilityManager.FLAG_CONTENT_TEXT).toLong()
    }

    /** Why there is no track to show, in words. Null where there is one, and with no state. */
    val noTrack: String? get() = state?.let { Says.noTrack(it, opens.sinceClosed) }

    /** True where Music is not open and the helper opens it when it is asked. A helper built before that says nothing of it, and there is no button. */
    val canOpenMusic: Boolean get() = state?.music?.let { !it.running && it.canOpen } ?: false

    /** True from a tap on "Open Music" until Music is open, or until it is known that nothing came of it. */
    val musicOpening: Boolean get() = opens.opening

    /**
     * Has the helper open Music on the Mac. Nothing is played by it, and no choice that was
     * refused is sent again. That Music is open is for the state to say. What the helper refuses
     * is said in its own words.
     */
    fun openMusic() {
        if (opens.opening || !canOpenMusic) return
        // That a song could not be played, and that Music did not open before, has been read, and is no longer all there is to say.
        putAway()
        unsay()
        opens.asked()
        note { "music: asking the helper to open it" }
        val began = timer.tick()
        ask(Request.OpenMusic) { taken ->
            note { "music: ${if (taken) "macOS was asked to open it" else "it was not opened"}, after ${timer.tick() - began} ms" }
            opens.answered(taken)
            tell()
        }
        tell()
    }

    /** True from a tap on the star until the helper has answered it. */
    private var starSent = false

    /** The star from the helper's answer until its state says how the mark stands. */
    private val starWatch = StarWatch()
    private var starWaiting: Timer.Pending? = null

    /**
     * True from a tap on the star until the helper's state says that the mark is as it was asked
     * for. The star is not tapped again meanwhile. The helper answers before Music has done with
     * a track of the catalog, which it first adds to the library: on Dec 24, 2026 the star stood
     * empty and open for four seconds after such an answer, and each tap in them was an edit.
     */
    val starAsked: Boolean get() = starSent || starWatch.waiting(timer.tick())

    /**
     * Marks the track that plays as a favorite in Music, or takes the mark off. It is the one
     * thing the app changes in the listener's library. The helper is told which track by the name
     * of its picture, as the state gave it, and marks nothing when Music has gone on to another.
     *
     * Nothing on the screen changes at the answer: the star is filled when the helper's state says
     * that Music's mark is, and stays closed until then. What the helper refuses is said in its
     * own words.
     */
    fun favorite(on: Boolean) {
        val ref = state?.track?.artwork ?: return
        if (starAsked || !secondTap.turns(SecondTap.Mark.Star)) return
        starSent = true
        // The log has the picture's name, as for a picture, and no name of the track.
        note { "star: asking for ${if (on) "on" else "off"}, for $ref" }
        val began = timer.tick()
        commandAt = began
        session.request(Request.Favorite(ref, on)) { outcome ->
            starSent = false
            note {
                val came = when (outcome) {
                    is Outcome.Done -> "taken"
                    is Outcome.Refused -> "refused, ${outcome.error.code}, \"${outcome.error.message}\""
                    is Outcome.Lost -> if (outcome.connected) "no answer" else "not sent, no connection"
                }
                "star: $came, after ${timer.tick() - began} ms"
            }
            when (outcome) {
                is Outcome.Done -> {
                    // Music took it. The star stays closed until the state says so, or has said so already.
                    starWatch.taken(ref, on, timer.tick())
                    starWaiting?.cancel()
                    starWaiting = null
                    if (!starWatch.state(state?.track?.artwork, state?.track?.favorite)) {
                        starWaiting = timer.after(StarWatch.WAITS) {
                            starWaiting = null
                            note { "star: the state has not said the mark ${StarWatch.WAITS} ms after the answer. The star is open again." }
                            tell()
                        }
                    }
                }
                // The star is shown only for a helper that says it, so this is a helper that was replaced by an older one.
                is Outcome.Refused -> say(if (outcome.error.unknownRequest) "The helper on the Mac does not have the star. Nothing was changed." else outcome.error.message)
                // A request that got no answer may have been taken. The state says how the mark stands.
                is Outcome.Lost -> if (outcome.connected) say("The helper did not answer. The star is as the helper last read it.")
            }
            tell()
        }
        tell()
    }

    // MARK: Adding the track that plays to a playlist

    /**
     * The playlists the track that plays can be added to: the listener's own that the helper says
     * take a track. Empty for a library with none such, and from a helper built before it said
     * which do. Null until the helper has listed its playlists.
     */
    val takers: List<Entry>? get() = playlists?.filter { it.takesTracks }

    private val adds = AddWatch()

    /** True from the choice of a playlist until the helper has answered it. No other is chosen meanwhile. */
    val addAsked: Boolean get() = adds.isAsked

    /** The accessory functions have come on show. The playlists may have changed at the Mac, so they are asked for again. */
    fun accessoriesShown() = wantPlaylists()

    /**
     * Adds the track that plays to one of the listener's playlists. It is the second thing the
     * app changes in the listener's library, after the star, and the owner asked for it on Dec 24,
     * 2026. `ref` is the name of the track's picture as the state gave it when the playlists were
     * offered: a choice made after Music has gone on to another track adds nothing, and the helper
     * says so. What it answers is said in its own words, and [AddWatch] has what is said where no
     * answer came.
     */
    fun addToPlaylist(ref: String, playlist: Entry) {
        if (!adds.asks()) return
        // The log has the picture's name and the playlist's count of tracks, and no name of either.
        note { "add: asking for $ref, to a playlist of ${playlist.trackCount?.let(Says::tracks) ?: "a count not said"}" }
        val began = timer.tick()
        commandAt = began
        session.request(Request.AddToPlaylist(ref, playlist.item)) { outcome ->
            val unanswered = adds.ended(outcome)
            note {
                val came = when (outcome) {
                    is Outcome.Done -> if (outcome.reply.addedToLibrary) "added, and to the library" else "added"
                    is Outcome.Refused -> "refused, ${outcome.error.code}, \"${outcome.error.message}\""
                    is Outcome.Lost -> if (outcome.connected) "no answer" else if (outcome.sent) "no answer, the connection went" else "not sent, no connection"
                }
                "add: $came, after ${timer.tick() - began} ms"
            }
            when (outcome) {
                is Outcome.Done -> {
                    say(Says.added(playlist, outcome.reply.addedToLibrary), done = true)
                    // The playlist has a track more, and its line says so once the helper has read it again.
                    wantPlaylists()
                }
                is Outcome.Refused -> {
                    say(Says.notAdded(outcome.error))
                    // Music was told to add, and the helper could not see what came of it. The playlists say which it was.
                    // They are asked for some seconds after this answer, as after a command: the helper has looked for the
                    // track until now, and a Music that is late with it is to have its time. After any other refusal nothing
                    // was added, and there is nothing to read.
                    if (adds.isInDoubt) {
                        commandAt = timer.tick()
                        wantPlaylistsInTime()
                    }
                }
                is Outcome.Lost -> unanswered?.let { say(it) }
            }
            tell()
        }
        tell()
    }

    // MARK: The check for updates

    /** What the helper last said of the releases. Null until it has, and from a helper that has no such check. */
    var releases: Releases? = null
        private set

    /** Why there is nothing of releases to say, in the helper's words: the check is turned off at the Mac, or the releases could not be looked at. */
    var releasesSaid: String? = null
        private set

    var releasesAsking = false
        private set

    /** True when the helper answered that it does not know the request. Settings then says nothing of releases. */
    var releasesUnknown = false
        private set

    /** True while Settings is on show, the one screen that says anything of releases. */
    private var settingsOnShow = false

    /** Settings has come on show, or has gone. The helper is asked what is released as it comes, and at no other time. */
    fun settingsShown(on: Boolean) {
        settingsOnShow = on
        if (on) wantReleases()
    }

    /**
     * Asks the helper which helper and which app are released. The owner asked for the check on
     * Dec 24, 2026. With `fresh` the helper looks now, for the person who taps the row for it.
     * The app asks nobody but the helper, and nothing is fetched or installed.
     */
    fun wantReleases(fresh: Boolean = false) {
        if (releasesAsking || link !is Link.Connected) return
        releasesAsking = true
        note { "updates: asking the helper" + if (fresh) ", to look now" else "" }
        session.request(Request.Updates(fresh)) { outcome ->
            releasesAsking = false
            when (outcome) {
                is Outcome.Done -> {
                    val read = outcome.reply.releases
                    releases = read
                    releasesSaid = if (read == null) Says.NO_RELEASES_SAID else null
                    releasesUnknown = false
                    note {
                        val app = read?.newestApp?.let { "the newest app is ${it.version}" } ?: "no app is released"
                        "updates: " + (read?.let { "a newer helper is ${if (it.helperNewer) "released" else "not released"}, and $app" } ?: "the answer had nothing of releases")
                    }
                }
                is Outcome.Refused -> {
                    releasesUnknown = outcome.error.unknownRequest
                    releasesSaid = Says.noReleases(outcome.error)
                    // What was found before stays when the releases could not be looked at again. Turned off, nothing is said of them.
                    if (outcome.error.code != Errors.UPDATES_UNAVAILABLE) releases = null
                    note { "updates: refused, ${outcome.error.code}, \"${outcome.error.message}\"" }
                }
                is Outcome.Lost -> if (outcome.connected) releasesSaid = Says.unanswered(true)
            }
            tell()
        }
        tell()
    }

    private fun forgetTheReleases() {
        releases = null
        releasesSaid = null
        releasesUnknown = false
    }

    /** Where the playing track is now, worked out from when the helper read it, or where the position was just let go. */
    fun position(): Double? {
        val now = timer.tick()
        return seeks.shown(state?.positionAt(now, session.clock), state?.track?.artwork, now)
    }

    /** The same for the words, to which a second matters. After a tap on one of them it goes on from there at once. */
    fun positionForWords(): Double? {
        val now = timer.tick()
        val track = state?.track
        val plays = state?.music?.player == Player.Playing
        return seeks.forWords(state?.positionAt(now, session.clock), track?.artwork, track?.positionAtMillis, plays, now)
    }

    // MARK: Choosing what to play

    /**
     * Has the library go on with what it had in front: which list, what Apple Music is searched
     * for, and the words. Android ends the process of an app that was left for a while, and keeps
     * what the app's screens gave it to keep. In a process that has gone on, all of that is here
     * already, and what a screen kept may be older: an album that was opened over the library may
     * have led to its artist since. Nothing is asked for yet. The screen that comes on show does that.
     */
    fun goOnWith(place: Place, kind: SearchKind, sought: String) {
        if (begun || pairing == null) return
        this.place = place
        this.kind = kind
        this.sought = sought
    }

    /** The library screen has come on show. The playlists may have changed at the Mac, so they are asked for again. */
    fun libraryShown() {
        begun = true
        choosing += 1
        libraries += 1
        if (place == Place.Playlists) wantPlaylists() else look(submitted = true)
    }

    /** The library screen has gone. What waits to be searched for does so until it is back. */
    fun libraryHidden() {
        choosing -= 1
        libraries -= 1
        if (libraries == 0) finding.left()
    }

    /** The album screen has come on show. Tracks that never came are asked for again. */
    fun albumShown() {
        choosing += 1
        listAgain()
    }

    /** The album screen has gone. */
    fun albumHidden() {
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
        byName = false
        front(to)
        if (to == Place.Playlists) wantPlaylists() else look(submitted = true)
        tell()
    }

    /** Puts another list in front. What was found in it before is shown again, where it was found for the words there are now. */
    private fun front(to: Place) {
        finding.left()
        place = to
        finding.back(sought)
    }

    /** The words in the search field changed. The search goes out when typing has paused. */
    fun typed(text: String) {
        if (text == sought) return
        // The keyboard is no part of the app's screen, which is told of no touch on it.
        presentation.touched()
        byName = false
        sought = text
        look(submitted = false)
    }

    /** The listener submitted the search field. The search goes out now. */
    fun submitted(text: String) {
        byName = false
        sought = text
        look(submitted = true)
    }

    /** The listener chose what Apple Music is searched for: songs, albums or artists. */
    fun choose(kind: SearchKind) {
        if (kind == this.kind) return
        byName = false
        this.kind = kind
        look(submitted = true)
    }

    /**
     * "More by this artist": searches Apple Music for the artist by name, and the artist found
     * opens on its albums. An album names its artist and gives no reference for one, so the name
     * is what there is to go by. A helper built before Dec 24, 2026 finds no artists. Its answer
     * says so, and Apple Music's albums are then searched for the name, as they were before that
     * day: Apple's search finds albums by whose they are.
     */
    fun albumsBy(artist: String) {
        kind = if (artistsUnknown) SearchKind.Albums else SearchKind.Artists
        byName = !artistsUnknown
        sought = artist
        front(Place.AppleMusic)
        look(submitted = true)
    }

    /**
     * Opens an artist of Apple Music that a search found, as the first of the lists' screens, and
     * gives back its depth. The screen has the artist's albums, which the helper is asked for.
     * Null for a line that is not an artist.
     */
    fun artist(entry: Entry): Int? {
        if (entry.kind != EntryKind.Artist) return null
        return shelve(0, entry, emptyList(), LibraryList.Albums, catalog = true)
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

    /** An album's screen was put away. Its tracks are not asked for again. */
    fun close(opened: Opened) {
        if (album !== opened) return
        albumAgain?.cancel()
        albumAgain = null
        album = null
    }

    /**
     * Asks again for the list in front: the playlists afresh, a search that came to nothing, and a
     * Home that did not come. A search that was answered is left as it is.
     */
    fun again() {
        secondTap.did()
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
        secondTap.did()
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
        if (!entry.playable) return
        chose(listOf(entry))
        choose(Says.named(entry), entry.item)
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
     *
     * Where the music gets louder at once for it nothing is sent, and what comes back is to be
     * asked of the listener first. `said` is what they were asked and went on after.
     */
    fun playNext(entry: Entry, said: LouderNext.Asked? = null): LouderNext.Asked? {
        if (!entry.canPlayNext) return null
        state?.let { if (said == null) LouderNext.asks(it) else LouderNext.asksAgain(said, it) }?.let { asked ->
            note { "choice: playNext, asked about first: ${asked.decibels?.let { "$it dB louder" } ?: "how much louder is not known"}" }
            return asked
        }
        // Music gives a track put next the cover of what played as it was put in. The line's own cover is kept for it.
        chose(listOf(entry))
        val choice = nexts.next(Says.named(entry))
        commandAt = timer.tick()
        val id = session.request(Request.PlayNext(entry.item)) {
            note { "choice: playNext, ${answer(it)}" }
            nexts.answered(choice, it)
            if (it is Outcome.Done) lookFor(entry, choice)
        }
        if (id != null) note { "choice: playNext sent as request $id" }
        nexts.sent(choice, id)
        return null
    }

    /**
     * Looks in Up Next for the track the helper has just taken to play next, and has what the look
     * finds said with the choice. So the listener reads that the track is next, and need not wait
     * to hear it. A helper without Up Next is not asked, and its own answer stays what is said.
     */
    private fun lookFor(entry: Entry, choice: PlayWatch.Choice) {
        nexts.looking(choice)
        val looks = queue.putNext(entry.title, entry.artist) { found ->
            note {
                "up next: the track put next " + when (found) {
                    is UpNextWatch.Found.At -> "is number ${found.place}"
                    UpNextWatch.Found.Missing -> "is not there by its names"
                    UpNextWatch.Found.NotRead -> "was not looked for in Music's list"
                }
            }
            nexts.looked(choice, found)
        }
        if (!looks) nexts.looked(choice, UpNextWatch.Found.NotRead)
    }

    // MARK: Up Next

    /** Now Playing has come on show, on this screen. What comes after the track is asked for while it is. */
    fun upNextShown(by: Any) {
        queue.shown(by)
        passcodes.seen(by)
    }

    /** Now Playing on this screen has gone from sight. */
    fun upNextHidden(by: Any) {
        queue.hidden(by)
        passcodes.unseen(by)
    }

    /** The listener opened the list of what comes. */
    fun upNextOpened() = queue.opened()

    /** The listener put it away. Digits that were on it can be typed in Music all the same. */
    fun upNextPutAway() = passcodes.putAway()

    /** The listener asked for the digits. */
    fun showPasscode() = passcodes.begin()

    /** Asks after the passcode for Music. The digits are written nowhere but on the screen. */
    private fun askForPasscode(asking: PasscodeWatch.Asking) {
        val id = session.request(Request.MusicPairing(asking.open)) { outcome ->
            note {
                "passcode for Music: " + when (outcome) {
                    is Outcome.Done -> outcome.reply.passcode?.let { if (it.open) "waited for" else if (it.added) "Music has the helper" else "none is waited for" } ?: "an answer that says nothing of it"
                    is Outcome.Refused -> "refused, ${outcome.error.code}"
                    is Outcome.Lost -> if (outcome.connected) "no answer" else "not asked, no connection"
                }
            }
            passcodes.answered(asking, outcome)
        }
        if (id != null && asking.open == true) note { "passcode for Music: asked for, as request $id" }
    }

    /**
     * The helper's name for a line's cover. Where the helper gives none, the cover of the line of
     * Apple Music that the track was chosen from on this handset, if it was.
     */
    fun coverOf(line: UpNextLine): String? = line.artwork ?: line.album?.let { chosen.of(line.title, line.artist, it) }

    /** Asks the helper what comes after the track. [UpNextWatch] says when to, and whether the answer still counts. */
    private fun askForUpNext(asking: UpNextWatch.Asking) {
        val began = timer.tick()
        val id = session.request(Request.UpNext) { outcome ->
            queue.answered(asking, outcome)
            // How much came, and no title.
            note {
                val came = when (outcome) {
                    is Outcome.Done -> outcome.reply.upNext?.let { list ->
                        val put = list.lines.count { it.part == UpNextPart.PutNext }
                        val picked = list.lines.count { it.part == UpNextPart.Autoplay }
                        "${list.lines.size} lines${if (list.more) " and more" else ""}, $put put next, $picked of Autoplay's, ${if (list.fromMusic) "from Music" else "the helper's own account"}"
                    } ?: "an answer with no list in it"
                    is Outcome.Refused ->
                        if (outcome.error.unknownRequest) "the helper does not have it" else "refused, ${outcome.error.code}, \"${outcome.error.message}\""
                    is Outcome.Lost -> if (outcome.connected) "no answer" else "not asked, no connection"
                }
                "up next: $came, after ${timer.tick() - began} ms"
            }
        }
        if (id != null) note { "up next: asked for, as request $id" }
    }

    /** Asks the helper for the words of the track. [LyricsWatch] says when to, and whether the answer still counts. */
    private fun askForLyrics(asking: LyricsWatch.Asking) {
        val began = timer.tick()
        val id = session.request(Request.Lyrics(asking.ref, asking.ask)) { outcome ->
            lyricsWatch.answered(asking, outcome)
            // How much came and from whom, and not a word of it.
            note {
                val came = when (outcome) {
                    is Outcome.Done -> outcome.reply.lyrics?.let {
                        val how = if (it.nothingSung) "nothing is sung" else "${it.lines.size} lines, ${it.lines.count { line -> line.at != null }} with a time"
                        "$how, from ${it.from ?: "nobody named"}"
                    } ?: "an answer with no lines in it"
                    is Outcome.Refused ->
                        if (outcome.error.unknownRequest) "the helper does not have it" else "refused, ${outcome.error.code}, \"${outcome.error.message}\""
                    is Outcome.Lost -> if (outcome.connected) "no answer" else "not asked, no connection"
                }
                "lyrics: $came, after ${timer.tick() - began} ms"
            }
        }
        if (id != null) note { "lyrics: asked for, as request $id, ${if (asking.ask.isEmpty()) "with no service named" else "naming ${asking.ask.joinToString(", ")}"}" }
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

    private fun shelve(depth: Int, of: Entry?, lists: List<LibraryList>, list: LibraryList, catalog: Boolean = false): Int {
        close(depth.coerceAtLeast(0))
        val part = Part(of, lists, list, catalog)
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

    /** The listener has the line at `position` in sight. Near the first of what has come, the page before it is asked for. */
    fun nearTop(part: Part, position: Int) = part.watch.nearTop(position)

    /**
     * The listener has a finger on a letter at a list's edge. Gives where the letter's first line
     * is among the lines on show. Null when it is not among them: with `ask`, which is when the
     * finger was lifted, the page at the letter is then asked for, and its lines take the place of
     * those on show when they have come.
     */
    fun to(part: Part, letter: Letter, ask: Boolean): Int? {
        part.watch.indexOf(letter.offset)?.let { return it }
        if (ask && part in parts) {
            part.says(null)
            // Asking tells the screens.
            part.watch.to(letter.offset)
        }
        return null
    }

    /** Asks again for what did not come of a list: the listener tapped what says so. */
    fun again(part: Part) {
        secondTap.did()
        again(part, unasked = false)
    }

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
        val request = when {
            // An artist of Apple Music has its albums in one answer, which is the whole of the list.
            of != null && part.catalog -> Request.Artist(of.item)
            of != null && part.playlist -> Request.Playlist(of.item, asking.offset, asking.limit, asking.fresh)
            else -> Request.Library(part.list, of?.item, asking.offset, asking.limit, asking.fresh)
        }
        session.request(request) { outcome ->
            when (outcome) {
                is Outcome.Done -> {
                    val listing = outcome.reply.playlist
                    val page = when {
                        part.catalog -> outcome.reply.artist?.albums?.let { ListPage(it, it.size, it.size, 0) }
                        part.playlist -> listing?.page
                        else -> outcome.reply.library?.page
                    }
                    when (if (page == null) null else part.watch.answered(asking, page)) {
                        ListWatch.Then.SHOWN -> {
                            if (part.playlist) part.listing = listing
                            part.says(if (part.total == 0) nothing(part) else null)
                        }
                        ListWatch.Then.UNFIT -> part.says(Says.LIST_CHANGED, failed = true)
                        ListWatch.Then.DROPPED, ListWatch.Then.BEGUN_AGAIN -> Unit
                        null -> if (part.watch.failed(asking)) part.says(Says.NO_LIST, failed = true)
                    }
                }
                // A helper built before the lists does not know the request, and the app says that in its own words.
                is Outcome.Refused -> if (part.watch.failed(asking)) {
                    if (part.catalog) {
                        part.says(Says.unlistedArtist(outcome.error), failed = true)
                        // The helper has an artist's albums from Apple's search service, and is held to the service's limit. Told to wait, the app asks again by itself.
                        val wait = outcome.error.retryAfter
                        if (outcome.error.code == Errors.SEARCH_LIMITED && wait != null && wait > 0) {
                            timer.after(wait.coerceAtMost(SearchWatch.LONGEST_WAIT) * 1_000L) { if (part in parts && part.failed) again(part, unasked = true) }
                        }
                    } else {
                        part.says(Says.unlisted(outcome.error), failed = true)
                    }
                }
                is Outcome.Lost -> if (part.watch.failed(asking)) part.says(Says.unanswered(outcome.connected), failed = true)
            }
            if (part in parts) tell()
        }
        if (part in parts) tell()
    }

    /** What a list with no lines says. */
    private fun nothing(part: Part): String = when {
        part.catalog -> Says.NO_ALBUMS_BY
        part.playlist -> Says.EMPTY_PLAYLIST
        else -> Says.nothingListed(part.list, narrowed = part.of != null)
    }

    /** Plays an album from its first track. */
    fun play(album: AlbumListing) {
        chose(album.tracks)
        choose(album.title, album.item)
    }

    /**
     * These lines were chosen to play or to go next. The covers the songs among them name are
     * kept, in memory and on the phone, for when the songs play.
     */
    private fun chose(lines: List<Entry>) {
        if (!chosen.chose(lines)) return
        val helper = pairing?.certificate?.hex?.take(HELPER_MARK) ?: return
        val text = helper + "\n" + chosen.written()
        val file = chosenFile
        keeper.execute {
            // Whole or not at all: a file cut short would be read as far as it goes.
            try {
                val part = File(file.path + ".part")
                part.writeText(text)
                if (!part.renameTo(file)) part.delete()
            } catch (_: Exception) {
                // It is still in memory, and is written again with the next choice.
            }
        }
    }

    /** The pairing is another, or there is none: what was chosen at the last helper is not kept. */
    private fun forgetTheChosen() {
        chosen.forget()
        val file = chosenFile
        keeper.execute { file.delete() }
    }

    /** Puts away what is said of the last choice, and of the last track asked to play next, once each has ended. */
    fun putAway() {
        nexts.dismiss()
        plays.dismiss()
    }

    /** Asks the helper to play what was chosen. Either request is accepted at once and followed in the same events. */
    private fun choose(title: String, item: ItemReference, shuffled: Boolean = false) {
        // Two taps on a song ask for it once. Asked for twice, Music would begin it, and then begin it again.
        secondTap.did()
        // What was said of a track asked to play next lies over a choice's stages. Once it has
        // ended, a new choice puts it away: the listener has gone on, and is to see this one.
        nexts.dismiss()
        val choice = plays.choose(title, shuffled)
        val request = if (shuffled) Request.PlayShuffled(item) else Request.Play(item)
        val kind = if (shuffled) "playShuffled" else "play"
        commandAt = timer.tick()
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
        val underWay = plays.progress?.underWay == true
        // What Music has queued is another once a sequence has ended, also where the track is the same.
        if (sequenceUnderWay && !underWay) queue.choiceEnded()
        sequenceUnderWay = underWay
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

    /** Where the list in front is searched. The playlists are not. */
    private val scope: SearchScope get() = if (place == Place.Library) SearchScope.Library else SearchScope.Catalog

    private fun finding(scope: SearchScope): Finding = if (scope == SearchScope.Library) ofTheLibrary else ofAppleMusic

    /** The search of the list in front. */
    private val finding: Finding get() = finding(scope)

    private fun query() = SearchWatch.Query(text = sought, scope = scope, kind = if (scope == SearchScope.Library) SearchKind.Songs else kind)

    /** Has the search field's words searched for, where the list in front is one that is searched. */
    private fun look(submitted: Boolean) {
        if (place == Place.Playlists) return
        finding.look(query(), submitted)
        // With nothing searched for, the Apple Music list is the start page: Home, and the playlists under it.
        if (atHome && choosing > 0) {
            homes.wanted()
            wantPlaylistsInTime()
        }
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

    /**
     * Sends a search. [Finding] says when to, and whether the answer still counts.
     *
     * One request gives one kind. Apple Music is searched for the kind the listener chose, and
     * each search counts against the search service's twenty a minute. The library is searched
     * for songs, for albums and for artists, by three requests, and what the three found is shown
     * together when the last has been answered. The helper answers the last two from the index
     * its lists are made from.
     */
    private fun search(asking: SearchWatch.Asking) {
        val query = asking.query
        finding(query.scope).sent(asking)
        if (asking.byItself) note { "search: sent once more, for what its answer lacked" }
        if (query.scope == SearchScope.Library) {
            val answers = arrayOfNulls<Outcome>(LIBRARY_KINDS.size)
            LIBRARY_KINDS.forEachIndexed { at, kind ->
                session.request(Request.Search(query.text, query.scope, kind, MOST_RESULTS)) { outcome ->
                    answers[at] = outcome
                    val songs = answers[0]
                    if (songs != null && answers.all { it != null }) searched(asking, songs, answers[1], answers[2])
                }
            }
        } else {
            session.request(Request.Search(query.text, query.scope, query.kind, MOST_RESULTS)) { searched(asking, it) }
        }
        tell()
    }

    /**
     * A search has been answered. For the library `albums` and `artists` are the answers to the
     * two further requests. A helper built before Dec 24, 2026 refuses both, and any refusal of
     * either is no more than a group that is not there: it is never said as a fault.
     */
    private fun searched(asking: SearchWatch.Asking, outcome: Outcome, albums: Outcome? = null, artists: Outcome? = null) {
        val query = asking.query
        val finding = finding(query.scope)
        if (!finding.counts(asking)) return
        val foundAlbums = (albums as? Outcome.Done)?.reply?.results
        val foundArtists = (artists as? Outcome.Done)?.reply?.results
        if (query.scope == SearchScope.Library) {
            note { "search: the library, ${found(outcome)} songs, ${found(albums)} albums, ${found(artists)} artists" }
        }
        when (outcome) {
            is Outcome.Done -> {
                val results = outcome.reply.results
                if (results == null) {
                    finding.failed(asking, Says.NO_LIST, foundAlbums, foundArtists)
                } else {
                    val nothing = results.isEmpty() && foundAlbums.isNullOrEmpty() && foundArtists.isNullOrEmpty()
                    val everyKind = foundAlbums != null && foundArtists != null
                    val words = if (nothing) Says.nothingFound(query.text, query.scope, query.kind, everyKind, outcome.reply.originals) else null
                    finding.found(asking, results, foundAlbums, foundArtists, words)
                    // A helper that did not come to look for the explicit ones says when the same search may have them.
                    val wait = outcome.reply.retryAfter
                    if (wait != null && !outcome.reply.originals) {
                        note { "search: ${results.size} found without the explicit ones, which it may have in $wait seconds" }
                        finding.lacks(asking, wait)
                    } else if (asking.byItself) {
                        note { "search: ${results.size} found with the explicit ones" }
                    }
                }
            }
            is Outcome.Refused -> {
                if (query.scope == SearchScope.Catalog && query.kind == SearchKind.Artists && outcome.error.badRequest) {
                    // A helper built before it found artists. That is no fault, and is said in plain words where the search is typed.
                    note { "search: the helper does not find artists" }
                    artistsUnknown = true
                    // It is not asked the same again for as long as it is this helper: the search stays the one last sent.
                    finding.found(asking, emptyList(), words = Says.ARTISTS_OLDER_HELPER)
                    if (byName) {
                        // "More by this artist" then searches the albums for the name, as it did before.
                        byName = false
                        kind = SearchKind.Albums
                        look(submitted = true)
                        return
                    }
                } else if (outcome.error.code == Errors.SEARCH_LIMITED) {
                    // Told to wait, the search is sent again when the wait is over.
                    finding.limited(asking, outcome.error.retryAfter, Says.refused(outcome.error))
                } else {
                    finding.failed(asking, Says.refused(outcome.error), foundAlbums, foundArtists)
                }
            }
            is Outcome.Lost -> finding.failed(asking, Says.unanswered(outcome.connected), foundAlbums, foundArtists)
        }
        tell()
    }

    /** How many lines an answer to a search had, for the phone's log, which has no name from the library in it. */
    private fun found(outcome: Outcome?): String = when (outcome) {
        is Outcome.Done -> outcome.reply.results?.size?.toString() ?: "no list of"
        is Outcome.Refused -> "refused (${outcome.error.code})"
        is Outcome.Lost -> "no answer for"
        null -> "unasked"
    }

    /**
     * The start page lists the playlists under Home. [StartAsking] says when they are asked for:
     * when there are none to show or those there are came ten minutes ago, and then not at the
     * hello, not just after a command of the listener's and not while a choice is under way. The
     * list of playlists itself asks each time it comes in front.
     *
     * After an add to a playlist that may have been done and was not seen to be, they are asked for
     * in the same way, whichever screen is in front: one of them has a track more by now, or has not.
     */
    private fun wantPlaylistsInTime() {
        startAsking?.cancel()
        startAsking = null
        if (playlistsAsking) return
        val now = timer.tick()
        val wait = StartAsking.wait(
            have = playlists != null && !adds.isInDoubt,
            age = playlistsCame?.let { System.currentTimeMillis() - it },
            sinceHello = connectedAt?.let { now - it },
            sinceCommand = commandAt?.let { now - it },
            busy = progress?.underWay == true,
        ) ?: return
        if (wait == 0L) {
            note {
                val why = if (adds.isInDoubt) "after an add that is in doubt" else "by the start page, which had ${if (playlists == null) "none" else "some that were old"}"
                "playlists: asked for $why"
            }
            wantPlaylists()
            return
        }
        // After the wait the page looks again: a tap may have come meanwhile, or the page may have gone.
        startAsking = timer.after(wait) {
            startAsking = null
            if (adds.isInDoubt || atHome && choosing > 0) wantPlaylistsInTime()
        }
    }

    /** Keeps the playlists that came on the phone, for the start page of the app's next start. */
    private fun keepThePlaylists(reply: Incoming.Reply, cameAt: Long) {
        val helper = pairing?.certificate?.hex?.take(HELPER_MARK) ?: return
        val text = KeptPlaylists.of(helper, cameAt, reply)?.written() ?: return
        val file = playlistsFile
        keeper.execute {
            // Whole or not at all: a file cut short is not read.
            try {
                val part = File(file.path + ".part")
                part.writeText(text)
                if (!part.renameTo(file)) part.delete()
            } catch (_: Exception) {
                // The helper is then asked when the app is started again, as it was before.
            }
        }
    }

    /** The pairing is another, or there is none: the playlists kept at the last helper are not kept. */
    private fun forgetThePlaylists() {
        startAsking?.cancel()
        startAsking = null
        val file = playlistsFile
        keeper.execute { file.delete() }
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
                    if (listed != null) {
                        adds.looked()
                        val came = System.currentTimeMillis()
                        playlistsCame = came
                        keepThePlaylists(outcome.reply, came)
                    } else {
                        playlistsCame = null
                    }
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
            place == Place.Playlists -> if (playlists == null || playlistsFailed) wantPlaylists()
            found == null && !searching -> look(submitted = true)
        }
        album?.let { if (it.listing == null) list(it) }
        inFront?.let { if (it.total == null || it.failed) again(it, unasked = true) }
    }

    /**
     * Music was not there to ask, and now is. The library and the playlists are Music's to give, so
     * one of them that was refused is asked for again, and what was said of the refusal goes with
     * the answer. Apple Music is searched without Music, and the playlists on its start page are
     * Music's like any.
     */
    private fun musicIsBack() {
        if (choosing <= 0) return
        when (place) {
            Place.Playlists -> if (playlistsFailed) wantPlaylists()
            Place.Library -> if (searchFailed) look(submitted = true)
            Place.AppleMusic -> if (atHome && playlistsFailed) wantPlaylistsInTime()
        }
        // The library's lists and a playlist's tracks are Music's to give too.
        inFront?.let { if (it.failed) again(it, unasked = true) }
    }

    /** True when the helper's state has Music open, allowed to it, and answering. */
    private fun hasMusic(state: RemoteState?): Boolean =
        state != null && state.music.running && state.music.allowed && !state.says(Notices.MUSIC_NOT_ANSWERING)

    private fun putAwayTheLibrary() {
        ofAppleMusic.forget()
        ofTheLibrary.forget()
        spots.forget()
        sought = ""
        byName = false
        playlists = null
        playlistsCame = null
        playlistsSaid = null
        playlistsFailed = false
        homes.forget()
        queue.forget()
        lyricsWatch.forget()
        passcodes.forget()
        opens.forget()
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
    fun pairingLine(to: Endpoint): HelperLine = HelperLine({ to }, timer::post, timer::tick, ::unreachable)

    private fun ask(request: Request, answered: (taken: Boolean) -> Unit = {}) {
        commandAt = timer.tick()
        session.request(request) { outcome ->
            answered(outcome is Outcome.Done)
            when (outcome) {
                is Outcome.Done -> Unit
                is Outcome.Refused -> say(outcome.error.message)
                // With no connection, the line at the top of the screen already says so.
                is Outcome.Lost -> if (outcome.connected) say("The helper did not answer.")
            }
        }
    }

    /** Says these words at the top of the screen, for as long as they take to read. */
    private fun say(words: String, done: Boolean = false) {
        said = words
        saidDone = done
        unsaying?.cancel()
        unsaying = timer.after(asLongAsAsked(Says.staysFor(words))) {
            said = null
            tell()
        }
        tell()
    }

    /** Takes away what is said before its time: it is no longer so. */
    private fun unsay() {
        unsaying?.cancel()
        said = null
    }

    private fun endpoint(): Endpoint? {
        val paired = pairing ?: return null
        val place = whereabouts?.next(finder.seen)
        if (whereabouts?.worthLookingAnew == true) {
            // In its turn, and not from within the try: what is found has the session try at once.
            timer.post {
                note { "link: nobody was reached, so helpers are looked for anew" }
                finder.again()
            }
        }
        address = place?.let { "${it.host}:${it.port}" }
        return place?.let { Endpoint(it.host, it.port, paired.certificate) }
    }

    private fun helpersChanged() {
        // A helper has appeared or gone, or has another address. If the session is waiting to try again, it need not wait.
        session.tryNow()
        tell()
    }

    override fun linkChanged(link: Link) {
        this.link = link
        note { "link: ${link::class.simpleName}" }
        mindTheFinder()
        for (finding in listOf(ofAppleMusic, ofTheLibrary)) finding.connected(link is Link.Connected)
        if (link is Link.Connected) {
            wayOut.anew()
            note {
                val from = BuildConfig.COMMIT.ifEmpty { "a commit not known" } + if (BuildConfig.COMMIT_CHANGED) ", with changes since" else ""
                "link: this app is ${BuildConfig.VERSION_NAME} (${BuildConfig.VERSION_CODE}), built from $from"
            }
            note { "link: the helper's version is ${link.helperVersion.ifBlank { "not said" }}, its commit ${link.helperCommit ?: "not said"}" }
            connectedAt = timer.tick()
            pictures.anew()
            covers.anew()
            // The address that answered as the helper is the one to start from next time.
            val reached = whereabouts?.reached()
            val paired = pairing
            if (reached != null && paired != null && (reached.host != paired.host || reached.port != paired.port)) {
                vault.moved(reached.host, reached.port)
                pairing = paired.copy(host = reached.host, port = reached.port)
            }
            // The helper behind a new connection may be another build, which has what the last had not.
            // What says that the helper finds no artists is put away, and the search is sent again.
            if (artistsUnknown && ofAppleMusic.query?.kind == SearchKind.Artists) ofAppleMusic.forget()
            artistsUnknown = false
            // And may have the check for updates, which the last had not.
            releasesUnknown = false
            if (settingsOnShow) wantReleases()
            homes.connected()
            queue.connected()
            lyricsWatch.connected()
            passcodes.connected()
            resume()
            // An add went out on the connection before this one, and had no answer. The playlists say what came of it.
            if (adds.isInDoubt) wantPlaylistsInTime()
        } else {
            connectedAt = null
            // A play sequence under way is never heard of again on another connection, nor is a track asked to play next.
            plays.lost()
            nexts.lost()
            // What is queued may change unseen meanwhile.
            queue.lost()
            passcodes.lost()
            // Nor is the state that was to follow a star.
            starWatch.forget()
            starWaiting?.cancel()
            starWaiting = null
        }
        tell()
    }

    override fun stateChanged(state: RemoteState?) {
        val had = musicAnswers
        musicAnswers = hasMusic(state)
        states.came(state)
        if (chatty && state != null && this.state !== state) Log.d(TAG, "music: one look at it came to nothing, and what was on show stays for now")
        if (!had && musicAnswers) musicIsBack()
    }

    /** Has a state shown, or that there is none. [StateWatch] says which, and when. */
    private fun show(state: RemoteState?) {
        turned(before = this.state, now = state)
        this.state = state
        opens.state(state)
        deviceWatch.state(state)
        // A Music that took longer than that is there now, and may have a track to show beside those words.
        if (said == Says.MUSIC_NOT_OPENED_YET && state?.music?.running == true) unsay()
        val there = state?.let {
            when {
                !it.music.running -> if (it.music.canOpen) "it is not open, and the helper opens it when it is asked" else "it is not open"
                it.says(Notices.MUSIC_NOT_ANSWERING) -> if (opens.sinceClosed != null) "it is open and does not answer yet" else "it is open and does not answer"
                else -> "it is open and answers"
            }
        }
        if (chatty && there != notedMusic) {
            notedMusic = there
            if (there != null) Log.d(TAG, "music: $there")
        }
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
        // RateCue's word on the device beside the track, each time it is another.
        val matched = state?.device?.match
        if (chatty && state != null && matched != notedMatch) {
            notedMatch = matched
            Log.d(TAG, "device: " + (matched?.let { "beside the track RateCue says ${it.wire}" } ?: "RateCue does not say whether it has the track's format"))
        }
        // At One a track that ends begins again, which was heard on Dec 22 and could not be read from the phone.
        if (chatty && state != null && state.music.repeat?.wire != notedRepeat) {
            notedRepeat = state.music.repeat?.wire
            // Music was not read, or the helper was built before its state said it.
            Log.d(TAG, "music: " + (state.music.repeat?.let { "the helper says Music's repeat is ${it.wire}" } ?: "the helper does not say how Music's repeat stands"))
        }
        // The star, for each track and each time its mark changes. The track is named by its picture.
        val starred = state?.track?.let { "${it.artwork}: " + (it.favorite?.let { on -> if (on) "the helper says the track is a favorite" else "the helper says the track is not a favorite" } ?: "the helper does not say whether the track is a favorite") }
        if (chatty && starred != notedStar) {
            notedStar = starred
            if (starred != null) Log.d(TAG, "star: $starred")
        }
        // The state that was waited for after a star, or one that ends the wait otherwise.
        if (starWatch.state(state?.track?.artwork, state?.track?.favorite)) {
            starWaiting?.cancel()
            starWaiting = null
        }
        picture()
        words()
        state?.let(queue::state)
        tell()
    }

    /** Has the words follow to the track that plays now. The helper knows it by its own picture's name, whichever cover stands here. */
    private fun words() {
        val of = state?.track?.let { track -> track.artwork?.let { PictureWatch.Of(it, track.title, track.artist, track.album) } }
        lyricsWatch.track(of, plays = state?.music?.player == Player.Playing)
    }

    /** Has the playing track's picture asked for when the track has changed. The old one is not shown for the new track. */
    private fun picture() {
        val track = state?.track
        // A track chosen from a line of Apple Music is asked about by that line's cover. Under
        // its own name the helper may give Music's picture, which for a track put next is another's.
        val cover = track?.let { chosen.of(it.title, it.artist, it.album) }
        val of = track?.let { playing -> (cover ?: playing.artwork)?.let { PictureWatch.Of(it, playing.title, playing.artist, playing.album) } }
        pictured = of?.let { it to track.artwork }
        val then = pictures.track(of)
        when (then) {
            PictureWatch.Then.STAYS -> return
            PictureWatch.Then.GOES -> artwork = null
            PictureWatch.Then.RETURNS -> artwork = lastPicture
        }
        note {
            val now = state
            // Music gives a wrong picture for some tracks that are not the library's, so the log
            // says which kind a track is. It is the state's word, and no name is written.
            val from = if (track?.fromCatalog == true) "from the catalog" else "not from the catalog"
            when {
                of != null && then == PictureWatch.Then.RETURNS ->
                    "picture: the track is ${named(of)}, $from, words ${of.copy(ref = "").hashCode()}, and the picture last shown is its own or its album's"
                of != null -> "picture: the track is now ${named(of)}, $from, words ${of.copy(ref = "").hashCode()}"
                now == null -> "picture: no state, and so no track"
                now.track != null -> "picture: the track has no name for its picture"
                else -> "picture: the state has no track. Music running ${now.music.running}, allowed ${now.music.allowed}, ${now.music.player}"
            }
        }
    }

    /**
     * How the log names what a picture is asked for: by the track's own name, and with the cover
     * of the line it was chosen from when the picture is asked for by that.
     */
    private fun named(of: PictureWatch.Of): String {
        val own = pictured?.takeIf { it.first == of }?.second
        return if (own == null || own == of.ref) of.ref else "$own, by its line's ${of.ref}"
    }

    /** The longer side of the largest room a track's picture has had on the screen, in pixels. None until Now Playing has shown a track. */
    private var pictureRoom = 0

    /** Now Playing was laid out with a track, and with room for a picture this large. */
    fun pictureHasRoom(side: Int) {
        // A picture that has given way to a notice for a while is not asked for in a smaller size.
        if (side > pictureRoom) pictureRoom = side
    }

    /**
     * What plays is shown alone, with room for a picture this large. One that came for less room is
     * asked for once more, since it would be blurred there for as long as its track plays. The next
     * track's is asked for in this size from the start.
     */
    fun pictureStandsAlone(side: Int) {
        pictureHasRoom(side)
        if (artwork != null && Wire.artworkSize(pictureRoom) > lastSize) pictures.larger()
    }

    /** Asks the helper for a picture, as large as the screen draws it. [PictureWatch] says when to, and whether what comes is shown. */
    private fun askForPicture(asking: PictureWatch.Asking) {
        val of = asking.of
        val screen = context.resources.displayMetrics
        val size = Wire.artworkSize(if (pictureRoom > 0) pictureRoom else minOf(screen.widthPixels, screen.heightPixels))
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
                "picture: ${named(of)}, asking ${asking.attempt + 1} at $size: $came. ${if (show) "Shown." else "Not shown."}"
            }
            // The same picture given again is known in this size too.
            if (show || mark != null && mark == lastMark) lastSize = size
            if (show) {
                artwork = picture
                lastPicture = picture
                lastBytes = bytes
                lastMark = mark
                tell()
            }
            keepThePicture(of)
        }
    }

    /**
     * Keeps the playing track's picture on the phone once [PictureWatch] says it is settled: once
     * for each track and picture. The log says how much was kept and for which name, and no title.
     */
    private fun keepThePicture(of: PictureWatch.Of) {
        val mark = pictures.settled(of) ?: return
        val bytes = lastBytes?.takeIf { lastMark == mark } ?: return
        val helper = pairing?.certificate?.hex?.take(HELPER_MARK) ?: return
        val words = PictureWatch.words(of)
        if (playingKept?.isOf(helper, of.ref, words, mark) == true) return
        val kept = KeptPicture(helper, of.ref, words, mark, bytes)
        playingKept = kept
        note { "picture: ${named(of)} is settled. Its ${bytes.size} bytes are kept on the phone, and a new connection asks nothing about it." }
        val file = playingFile
        keeper.execute {
            // Whole or not at all: a file cut short is not read.
            try {
                val part = File(file.path + ".part")
                part.writeBytes(kept.written())
                if (!part.renameTo(file)) part.delete()
            } catch (_: Exception) {
                // The track is then asked about when the app is started again, as it was before.
            }
        }
    }

    /** The pairing is another, or there is none: the picture kept at the last helper is not kept. */
    private fun forgetThePicture() {
        playingKept = null
        pictures.forgetKept()
        val file = playingFile
        keeper.execute { file.delete() }
    }

    /**
     * Asks the helper for the cover of a list's line, by the name the line gave. [CoverWatch] says
     * when to. The log has how many bytes came and how long it took, and the name, which is the
     * helper's and not a title.
     *
     * A helper that would have to look for it at Apple's search service, and has made too many
     * searches a moment ago, says how long to wait. That is no word that there is no picture.
     */
    private fun askForCover(of: CoverWatch.Of, answered: (ByteArray?, CoverWatch.Came, Int?) -> Unit) {
        val began = timer.tick()
        session.request(Request.Artwork(of.name, of.size)) { outcome ->
            val bytes = try {
                (outcome as? Outcome.Done)?.reply?.artworkData?.let { Base64.decode(it, Base64.DEFAULT) }
            } catch (_: Exception) {
                null
            }
            note {
                val came = when (outcome) {
                    is Outcome.Done -> if (bytes == null) "nothing that is a picture" else "${bytes.size} bytes"
                    is Outcome.Refused -> "refused, \"${outcome.error.message}\""
                    is Outcome.Lost -> if (outcome.connected) "no answer" else "not sent, no connection"
                }
                "cover: ${of.name} at ${of.size}: $came, after ${timer.tick() - began} ms"
            }
            answered(bytes, CoverWatch.came(outcome, bytes != null), (outcome as? Outcome.Refused)?.error?.retryAfter)
        }
    }

    /** Words for the phone's own log, from a build made for trying the app out, and from no other. */
    private inline fun note(words: () -> String) {
        if (chatty) Log.d(TAG, words())
    }

    private fun tell() {
        // What plays is not shown alone while the digits for Music are to be typed at the Mac, nor while Music does not
        // play the track it came to: a tap gets it past that. The Apple TV's app has it so too.
        presentation.isHeld = passcodeUnderWay || state?.standstill?.over == false
        presentation.music(plays = state?.music?.player == Player.Playing, hasTrack = state?.track != null)
        for (watcher in watchers.toList()) watcher.changed()
    }

    private companion object {
        /** The name its lines have in the phone's log. */
        const val TAG = "RateCueRemote"

        /** Long enough for one screen to give way to another, or for the phone to be turned. */
        const val LEAVE_AFTER = 1_500L

        /** How many results a search is asked for: the most the helper gives. */
        const val MOST_RESULTS = 50

        /** How much of the helper's certificate says whose the chosen covers are, as it does for the covers of the lists. */
        const val HELPER_MARK = 16

        /** A file of chosen covers larger than this is not one the app wrote: two hundred songs are some 20 KB. */
        const val MOST_CHOSEN_KEPT = 256 * 1024L

        /** What the library is searched for, each by a request of its own. The songs are the first, and their answer is the search's. */
        private val LIBRARY_KINDS = listOf(SearchKind.Songs, SearchKind.Albums, SearchKind.Artists)
    }
}
