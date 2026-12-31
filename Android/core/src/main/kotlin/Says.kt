// SPDX-License-Identifier: GPL-3.0-only
package org.ratecue.remote.core

import java.util.Locale
import java.util.TimeZone

/**
 * What the app says in words about the state it is in. The specification asks that it always say:
 * looking for the helper, connected, the helper cannot be reached, Music is not running, RateCue
 * is not running.
 *
 * A warning that is RateCue's is given in RateCue's words as far as the protocol carries them.
 * Nothing here says anything about a format: that is [RemoteState.Format.text], which is RateCue's
 * and is shown as it comes.
 */
object Says {
    /** The connection, in a line. `helper` is the helper's name from pairing. */
    fun link(link: Link, helper: String?): String = when (link) {
        Link.Idle -> "Not connected."
        is Link.Looking ->
            if (link.failures == 0) "Looking for the helper…" else "${link.why ?: "The helper cannot be reached."} Looking for it…"
        is Link.Connected -> if (helper.isNullOrBlank()) "Connected." else "Connected to $helper."
        Link.Removed -> "This remote was removed at the Mac. To use it again, pair it again."
        is Link.Unsupported -> {
            val theirs = if (link.helperSpeaks.isEmpty()) "another version of the protocol" else "protocol ${link.helperSpeaks.joinToString(", ")}"
            "The helper speaks $theirs and this app speaks ${Wire.VERSION}. One of the two has to be updated."
        }
    }

    /**
     * Why there is no track to show, when there is none: Music is not open, may not be controlled,
     * does not answer, or simply plays nothing. Null when there is a track. A Music that does not
     * answer and was closed a moment ago, `sinceClosed` milliseconds, is starting: [OpenWatch] has
     * how long that is said.
     */
    fun noTrack(state: RemoteState, sinceClosed: Long? = null): String? = when {
        !state.music.running -> "Music is not open on the Mac."
        !state.music.allowed ->
            "macOS has not let the helper control Music. On the Mac, allow it in System Settings, under Privacy & Security, Automation."
        state.track != null -> null
        state.says(Notices.MUSIC_NOT_ANSWERING) -> if (OpenWatch.isStarting(sinceClosed)) MUSIC_STARTING else "Music is not answering the helper."
        state.says(Notices.MUSIC_NOT_RESPONDING) -> "Music is paused with nothing loaded."
        else -> "Nothing is playing."
    }

    /** Said of a Music that runs and does not answer yet. It promises no time: one took more than a minute. */
    const val MUSIC_STARTING = "Music is starting on the Mac. That can take a minute or more."

    /** Said where the helper had Music opened and no state has it open by [OpenWatch.WAITS]. */
    const val MUSIC_NOT_OPENED_YET = "Music has not opened on the Mac yet."

    /** Why the place of the format is empty, when RateCue's status gave none. Null when it gave one. */
    fun noFormat(state: RemoteState): String? = when {
        !state.format.available -> "RateCue is not running on the Mac, or its status is more than five seconds old. Without it there is no format to show."
        else -> null
    }

    /**
     * What to say where RateCue runs and its status has no format because Music is not playing.
     * Null while Music plays: a format RateCue could not find then is said in RateCue's own words.
     */
    fun idleFormat(state: RemoteState): String? = when {
        !state.format.available || state.format.text != null -> null
        state.music.player == Player.Playing -> null
        else -> "RateCue gives a format while a track plays."
    }

    /**
     * What Music does to the level of the playing track by itself, which its volume does not show.
     * Null while it does nothing. It is no fault and no notice: with a station it is so for nearly
     * every track, no setting of Music's is known that stops it, and the way around it is to play
     * the album or a playlist. So the words name stations, and the app offers nothing to set.
     *
     * How the track was mastered comes before that where it is known, for no player brings back what
     * a loud master took, and it is said of a track that Music leaves alone too. What the level costs
     * of the track's bits comes last, and is said to be worked out: nobody has measured what reaches
     * a device. [Loudness] has the rule of both.
     */
    fun level(state: RemoteState): String? {
        val master = master(state)
        val to = state.turnedTo ?: return master
        val turned = "${if (to < 100) "down" else "up"} to $to%"
        val does = if (master == null) "Music turns this track $turned to even out its loudness" else "$master Music turns it $turned"
        val cost = Loudness.kept(state)?.let { ", so by arithmetic ${it.text} of its ${it.of} bits reach the device" }.orEmpty()
        return "$does$cost. With Sound Check off, Music does this with stations only."
    }

    /**
     * How the playing track was mastered. Where RateCue does not say, only one of the loudest is
     * known, and that by what Music turns it down to. The peaks of so loud a master go to full scale
     * and little further. How far its quiet passages lie below its average is another matter, and
     * nothing is said of that.
     */
    private fun master(state: RemoteState): String? {
        val war = Loudness.war(state)
        val master = state.mastered ?: return war?.let { "Loudness war: mastered at about −$it LUFS, with its peaks only about $it dB above its average." }
        val named = if (war != null) "Loudness war: mastered" else if (Loudness.praises(state)) "Dynamic master: mastered" else "Mastered"
        val peaks = Loudness.peaks(state)?.let {
            val loudest = it.aboveLoudest?.takeIf { above -> above > 0 }?.let { above -> " and ${Loudness.written(above)} dB above its loudest passage" }.orEmpty()
            ", with its peaks ${if (war != null) "only " else ""}${Loudness.written(it.above)} dB above its average$loudest"
        }.orEmpty()
        return "$named at ${Loudness.written(Loudness.tenths(master.loudness))} LUFS$peaks."
    }

    /** True for a notice that is about Music's own volume, which the app offers to set to 100%. */
    fun isAboutVolume(notice: String): Boolean = notice == Notices.MUSIC_VOLUME_BELOW_FULL || notice == Notices.MUSIC_VOLUME_ZERO

    /**
     * A notice in words. Null for one that is said in another place: RateCue not running is said
     * where the format would be, and Music not answering where the track would be.
     */
    fun notice(notice: String, state: RemoteState): String? = when (notice) {
        Notices.RATECUE_NOT_RUNNING -> null
        Notices.MUSIC_NOT_ANSWERING -> if (state.track == null) null else "Music is not answering the helper."
        Notices.MUSIC_VOLUME_BELOW_FULL -> {
            val percent = state.music.volume
            // RateCue's own warning: below 100% Music makes every sample smaller before it reaches the device.
            if (percent == null) "Music's digital volume is below 100%." else "Music's digital volume is at $percent%."
        }
        Notices.MUSIC_VOLUME_ZERO -> "Music's digital volume is at 0%. Music will not start playing until it is raised."
        // The helper's own words for it, as it refuses a choice with them, without the half that is about one request.
        Notices.MUSIC_SHOWS_ALERT -> "Music is showing a message on the Mac's screen, and plays nothing until it is answered there."
        Notices.MUSIC_NOT_RESPONDING ->
            "Music is paused with nothing loaded and does not act on play. In the trials, playing a track of the library in Music itself, at the Mac, brought it back."
        Notices.OTHER_RATE_SWITCHER -> "Another program that switches the sample rate is running on the Mac, beside RateCue."
        Notices.LOG_HELPER_NOT_RUNNING -> "RateCue's log helper is not running. No records arrive, so formats stay estimates."
        else -> "The helper gives a notice this version of the app does not know: ${notice.take(40)}."
    }

    /** Music's state in a word or two, for the list of what each piece is doing. */
    fun player(state: RemoteState): String = when {
        !state.music.running -> "Not open"
        !state.music.allowed -> "Not allowed to be controlled"
        state.says(Notices.MUSIC_NOT_ANSWERING) -> "Not answering the helper"
        else -> when (state.music.player) {
            Player.Playing -> "Playing"
            Player.Paused -> "Paused"
            Player.Stopped -> "Stopped"
            Player.Other -> "Doing something this app does not know"
        }
    }

    /** What is asked before Music's volume is set to 100%. */
    const val BEFORE_FULL_VOLUME =
        "Music's volume will be set to 100%. Below that, Music makes the sound smaller before it reaches the device. The system may then play louder, so turn the amplifier down first."

    // MARK: Choosing what to play

    /**
     * A stage of a play sequence, said while it happens, in the specification's own words: opening
     * the album, starting, skipping to track 3 of 7, playing. The 7 is the chosen track's place on
     * the album, and the 3 the track the skip goes to. A failure is said in the helper's own words,
     * which name what Music was left playing when it is something else. `shuffled` is true for a
     * playlist that was asked for shuffled, and its last stage then says so.
     */
    fun stage(event: PlayEvent, shuffled: Boolean = false): String = when (event.stage) {
        PlayStage.Opening -> "Opening the album…"
        PlayStage.Starting -> "Starting…"
        PlayStage.Skipping -> {
            val to = event.of
            val at = event.track
            when {
                to != null && at != null -> "Skipping to track $at of $to…"
                to != null -> "Skipping to track $to…"
                else -> "Skipping to the track…"
            }
        }
        PlayStage.Playing -> if (shuffled) SHUFFLED else "Playing."
        PlayStage.Failed -> event.message?.takeIf { it.isNotBlank() } ?: "Music did not play what was chosen."
    }

    const val PLAY_ASKED = "Asking the helper…"
    const val PLAY_NOT_CONNECTED = "Not connected to the helper, so nothing was asked."
    const val PLAY_NO_ANSWER = "The helper did not answer."
    const val PLAY_NO_END = "The helper has not said how it ended. Now Playing shows what Music is doing."
    const val PLAY_LOST = "The connection was lost before the helper said how it ended."

    // MARK: Having a track play next

    /** Said of helpers that gave no answer, by their names. The one that is meant may be one of them. */
    fun away(names: List<String>): String {
        val sorted = names.sorted()
        val listed = if (sorted.size < 2) sorted.joinToString() else "${sorted.dropLast(1).joinToString()} and ${sorted.last()}"
        return "$listed cannot be reached."
    }

    /** Said when the helper has taken a track to play after the one that plays. */
    const val NEXT_TAKEN = "Plays next."

    /** Said where a helper built before Play next is asked for it. Such a helper sends Music nothing for a request it does not know. */
    const val NEXT_OLDER_HELPER = "The helper on the Mac does not have Play next yet. Nothing was changed."

    /** Said where no answer came. The helper may have taken the track all the same. */
    const val NEXT_NO_ANSWER = "The helper did not answer. The track may play next, or may not."
    const val NEXT_LOST = "The connection was lost before the helper answered. The track may play next, or may not."

    /** Why a track was not taken to play next, in the helper's words, or in the app's for a helper that has no such request. */
    fun notNext(error: RemoteError): String = if (error.unknownRequest) NEXT_OLDER_HELPER else error.message

    /**
     * What is said of a track that was put next once Music's list was looked at: where it stands
     * there, or that no line has its names. The names may be written otherwise in Music, so the
     * second is said as what was seen and not as a failure. Where Music's list was not read,
     * what the helper's answer told is all there is to say.
     */
    fun found(found: UpNextWatch.Found): String = when (found) {
        is UpNextWatch.Found.At -> if (found.place == 1) NEXT_TAKEN + " It is first in Up Next." else "It is number ${found.place} in Up Next."
        UpNextWatch.Found.Missing -> "The helper put it next, and Up Next has no track by that name."
        UpNextWatch.Found.NotRead -> NEXT_TAKEN
    }

    // MARK: Up Next

    /** What the list is called, on the line of Now Playing that opens it and over the list. */
    const val UP_NEXT = "Up Next"

    /** What a line of Up Next is called. */
    fun named(line: UpNextLine): String = line.title.trim().ifEmpty { NO_TITLE }

    /** The line under such a title: whose it is, and its album. */
    fun under(line: UpNextLine): String = listOfNotNull(line.artist.takeIf { it.isNotBlank() }, line.album).joinToString(" — ")

    /** What stands under the title of the track that plays: who it is by, and the album it is on. */
    fun under(track: RemoteState.Track): String = listOf(track.artist, track.album).filter(String::isNotBlank).joinToString(" — ")

    /**
     * What Now Playing says after the words Up Next: the title of the track that comes, that none
     * does, or that it is not known, for which the opened list has the reason. Dots stand there
     * until the helper has answered. While Music repeats the one track, that track comes again
     * whatever is queued, and so it is said. `notPaired` is true while Music does not know the
     * helper, which the opened list has the passcode for.
     */
    fun comes(listing: UpNextListing?, said: String?, repeat: MusicRepeat? = null, notPaired: Boolean = false): String = when {
        repeat == MusicRepeat.One -> "this track again"
        listing != null -> listing.lines.firstOrNull()?.let(::named) ?: "nothing"
        notPaired -> "not set up yet"
        said != null -> "not known"
        else -> "…"
    }

    /** In the list's place while Music does not know the helper. A button under it asks for the digits. */
    const val MUSIC_DOES_NOT_KNOW = "Music on the Mac says what plays next to the remotes it knows, and this one it does not know yet. That takes a passcode, typed in Music once."
    const val SHOW_PASSCODE = "Show the passcode"
    const val SHOW_ANOTHER_PASSCODE = "Show another passcode"

    /** Over the digits: where at the Mac they are typed. */
    fun typeIt(name: String?): String =
        "In Music on the Mac, select ${name ?: "the remote"} below Devices in the sidebar, and type this passcode:"

    /**
     * Under the digits: what not to do once they are typed, and for how long they count. Music
     * ends the pairing with a page of its own that has an OK. Music 1.7.3 crashes when that OK is
     * pressed with a key, and does not when it is clicked. Whoever types a code presses Return
     * after it by habit, or Enter on a keypad, so this comes first, where it is in sight also
     * with large text.
     */
    fun onceTyped(minutes: Int?): String = when (minutes) {
        null -> NO_RETURN
        1 -> "$NO_RETURN The passcode counts for a minute more."
        else -> "$NO_RETURN The passcode counts for $minutes minutes more."
    }

    private const val NO_RETURN = "Do not press Return or Enter, which can make Music quit. Click OK there instead."

    /** Said when the helper waits no more, and Music has not taken it. */
    const val PASSCODE_RAN_OUT = "The passcode was not typed in Music in time, or was wrong five times. Music still does not know this remote."

    /** Said of an answer without the digits it should have, which no helper of this protocol gives. */
    const val NO_PASSCODE = "The helper did not give a passcode."

    /** Over the list while Music repeats the one track. A track that was put next waits then, too. */
    const val ONE_REPEATS = "Repeat is on for the one track, so it begins again when it ends. What is here comes at a skip, or once repeat is off."

    /** Over the tracks that were put next, whoever did it: another remote does it too, and so does somebody at the Mac. */
    const val PUT_NEXT = "Put next"

    /** Over what goes on after those. With nothing put next there is no heading. */
    const val AFTER_THOSE = "Then"

    /** Over what Music picks by itself. The word is Music's own for it. */
    const val AUTOPLAY = "Autoplay"
    const val AUTOPLAY_WHY = "Music picks these by itself, for when the rest has played."

    /** In the list's place when nothing comes after the playing track. */
    const val NOTHING_UP_NEXT = "Nothing comes after this track."

    /** The same, while Music repeats the one track. */
    const val NOTHING_BUT_THIS = "Nothing comes after this track. Repeat is on for it, so it begins again when it ends."

    /** After the last line, when there are others the helper did not send. */
    const val MORE_UP_NEXT = "More comes after these."

    /** Over a list that is not Music's own. */
    const val HELPERS_ACCOUNT = "This is what the helper had Music line up. A change made at the Mac is not in it."

    // MARK: Having a playlist play shuffled

    /**
     * The last stage of a sequence that was asked for shuffled. The helper says only that it
     * plays. That the order is not the playlist's own is what was asked of it and what it accepted.
     */
    const val SHUFFLED = "Playing, shuffled."

    /** Said where a helper built before Shuffle is asked for it. Such a helper sends Music nothing for a request it does not know. */
    const val SHUFFLE_OLDER_HELPER = "The helper on the Mac does not have Shuffle yet. Nothing was changed."

    /** Why a playlist was not played shuffled, in the helper's words, or in the app's for a helper that has no such request. */
    fun notShuffled(error: RemoteError): String = if (error.unknownRequest) SHUFFLE_OLDER_HELPER else error.message

    /**
     * Why a search, an album or the list of playlists has nothing to show, in the helper's words.
     * With `searchLimited` the helper says how long to wait, and the app then asks again by
     * itself: `again` is what it does then, said after the helper's words.
     */
    fun refused(error: RemoteError, again: String = SEARCHING_AGAIN): String {
        val wait = error.retryAfter
        if (error.code != Errors.SEARCH_LIMITED || wait == null || wait <= 0) return error.message
        return error.message.trim().trimEnd('.') + ". $again in " + (if (wait == 1) "a second." else "$wait seconds.")
    }

    const val SEARCHING_AGAIN = "Searching again"
    const val ASKING_AGAIN = "Asking again"

    /** Said while an answer is on its way. */
    const val SEARCHING = "Searching…"
    const val ASKING = "Asking the helper…"

    /** Said of an answer that has no list in it, which no helper of this protocol gives. */
    const val NO_LIST = "The helper's answer had no list in it."

    /** What the place for results says before anything is searched for. The library has its lists there. */
    fun toSearch(scope: SearchScope): String = when (scope) {
        SearchScope.Catalog -> "Search for songs, albums or artists."
        SearchScope.Library -> "Search the library on the Mac for artists, albums or songs."
    }

    /**
     * Said, in plain words and not as a fault, where Apple Music is searched for artists and the
     * helper was built before it found them.
     */
    const val ARTISTS_OLDER_HELPER = "The helper on the Mac does not find artists yet. It finds songs and albums."

    /** Said where an artist of Apple Music is opened and the helper was built before it listed one's albums. */
    const val ARTIST_OLDER_HELPER = "The helper on the Mac does not list an artist's albums yet. With a newer helper they are here."

    /** Said of an artist Apple Music lists no albums for. */
    const val NO_ALBUMS_BY = "Apple Music lists no albums for this artist."

    /**
     * Said after the last track of an album of Apple Music that came short: the line it was opened
     * from counts more than Apple's search service gives of an album, or nothing came at all. The
     * service says nothing of the rest.
     *
     * Null where a shorter album came with fewer tracks than its line counts. A line counts music
     * videos and booklets too: of 298 such albums that were looked up on Dec 25, 2026, 34 came so,
     * and no song was missing from any. Null also where all of them came, and where nothing says how
     * many there are.
     */
    fun cameShort(came: Int, counted: Int?): String? =
        if (counted == null || came >= counted || (came > 0 && counted <= MOST_OF_AN_ALBUM)) null
        else "Apple Music lists ${if (came == 0) "none" else "$came"} of this album's ${tracks(counted)}."

    /** The most tracks Apple's search service gives of an album. */
    private const val MOST_OF_AN_ALBUM = 200

    /** Why an artist's albums did not come, in the helper's words, or in the app's for a helper that has no such request. */
    fun unlistedArtist(error: RemoteError): String = if (error.unknownRequest) ARTIST_OLDER_HELPER else refused(error, ASKING_AGAIN)

    // MARK: The library's lists

    /**
     * What a line is called. The helper gives an empty title to the artist and to the album of
     * the tracks Music has no name for, and the protocol leaves the words for that to the handset.
     */
    fun named(entry: Entry): String = entry.title.ifBlank {
        when (entry.kind) {
            EntryKind.Artist -> NO_ARTIST
            EntryKind.Album -> NO_ALBUM
            else -> NO_TITLE
        }
    }

    const val NO_ARTIST = "No artist"
    const val NO_ALBUM = "No album"
    const val NO_TITLE = "No title"

    /**
     * So many of something, in words. A library has tens of thousands of songs, and a number of
     * that size is read by its thousands. The words are English wherever the phone is, and so is
     * the comma.
     */
    private fun counted(count: Int, one: String, more: String): String =
        if (count == 1) "1 $one" else String.format(Locale.US, "%,d %s", count, more)

    /** How many albums, in words: `1 album`, `7 albums`. */
    fun albums(count: Int): String = counted(count, "album", "albums")

    /** How many lines a list of the library has, in words: `1 artist`, `23 albums`, `30,036 songs`. */
    fun listed(list: LibraryList, count: Int): String = when (list) {
        LibraryList.Artists -> counted(count, "artist", "artists")
        LibraryList.Albums -> albums(count)
        LibraryList.Songs -> counted(count, "song", "songs")
        LibraryList.Genres -> counted(count, "genre", "genres")
        LibraryList.Composers -> counted(count, "composer", "composers")
    }

    /**
     * How much a search found, for whoever has the screen read out: `5 songs`, and of the library
     * `1 artist, 2 albums, 6 songs`, in the order of its groups on the screen. Empty when nothing
     * was found, for which the screen has words of its own.
     */
    fun searchFound(query: SearchWatch.Query, lines: Int, artists: Int, albums: Int): String {
        val counts = if (query.scope == SearchScope.Library) {
            listOf(LibraryList.Artists to artists, LibraryList.Albums to albums, LibraryList.Songs to lines)
        } else {
            val list = when (query.kind) {
                SearchKind.Songs -> LibraryList.Songs
                SearchKind.Albums -> LibraryList.Albums
                SearchKind.Artists -> LibraryList.Artists
            }
            listOf(list to lines)
        }
        return counts.filter { it.second > 0 }.joinToString(", ") { (list, count) -> listed(list, count) }
    }

    /**
     * Where a track is, for whoever has the screen read out: `1 minute 38 seconds of 5 minutes 28
     * seconds`. With no position it is how long the track is, which is what the screen shows then.
     */
    fun position(at: Double?, duration: Double?): String {
        val whole = duration?.takeIf { it > 0 }?.let(FormatWords::timeSaid)
        return when {
            at == null -> whole?.let { "$it long" }.orEmpty()
            whole == null -> FormatWords.timeSaid(at)
            else -> "${FormatWords.timeSaid(at)} of $whole"
        }
    }

    /**
     * What a list of the library says when it has no lines. `narrowed` is true for a list of a
     * part of the library: the part was listed a moment ago, so the library has changed since.
     */
    fun nothingListed(list: LibraryList, narrowed: Boolean): String = when {
        narrowed -> "The library no longer has anything here."
        list == LibraryList.Genres -> "No track in the library has a genre."
        list == LibraryList.Composers -> "No track in the library has a composer."
        else -> "The library on the Mac has no tracks."
    }

    /** Said where a helper built before the library's lists is asked for one. */
    const val OLDER_HELPER = "The helper on the Mac is older than this app and does not have this list. With a newer helper it is here."

    /**
     * Said over the tracks of an album of the library. The helper plays the chosen track directly,
     * and does not play an album of the library as one: Music's scripting has no command for it.
     *
     * Until Dec 24, 2026 this said that Music went on in its own order of the library. Music's own
     * log at the Hi-Fi Mac on Dec 23 has the one track lined up and nothing after it, as the
     * protocol now says. What is heard when such a track ends was not listened for.
     */
    const val PLAYS_ALONE = "A track plays by itself. Music lines nothing up after it."

    /** Why a list of the library or a playlist's tracks did not come, in the helper's words, or in the app's for a helper that has no such list. */
    fun unlisted(error: RemoteError): String = if (error.unknownRequest) OLDER_HELPER else error.message

    /** Said where a list was begun again and again and its pages still told of another list each time. */
    const val LIST_CHANGED = "The list changed on the Mac while it was being read."

    const val NO_PLAYLISTS = "The library has no playlists of the listener's own."

    // MARK: Adding the track that plays to a playlist

    /**
     * In the place of the mark for Add to playlist, when the helper's list has no playlist that
     * takes a track. That is a library whose playlists Music fills by rules of its own, or a
     * helper built before it said which playlists take one. The app cannot tell the two apart.
     */
    const val NO_PLAYLIST_TAKES = "The helper on the Mac names no playlist that takes a track."

    /**
     * What is said when Music has added the track. The playlist is named as its line names it. A
     * track of Apple Music that was not in the library is in it now as well, and that is said.
     */
    fun added(playlist: Entry, toLibrary: Boolean = false): String =
        "Added to \"${named(playlist)}\"" + if (toLibrary) ", and to the library." else "."

    /**
     * What is said when the helper refuses to add: its own words, which say that the playlist has
     * the track already or why Music did not add it. A helper that does not know the request is
     * one that was replaced by an older build after it had listed its playlists.
     */
    fun notAdded(error: RemoteError): String =
        if (error.unknownRequest) "The helper on the Mac does not have Add to playlist. Nothing was changed." else error.message

    /** A request to add that got no answer may have been taken. The app does not know which. */
    const val ADD_UNANSWERED = "The helper did not answer. The playlist itself says whether the track was added."

    /** The same for one whose connection went after it was sent. One that was never sent is said as a choice to play is. */
    const val ADD_LOST = "The connection was lost before the helper answered. The playlist itself says whether the track was added."

    // MARK: The check for updates

    /** A build in words: its version, then its build's number and its commit where they are said. */
    private fun build(release: Releases.Release): String =
        release.version + release.build?.let { " (build $it)" }.orEmpty() + release.commit?.let { ", built from $it" }.orEmpty()

    /** A released build in words: the same, and the day it was published where that is said. It is the day in `zone`, which is where the reader is. */
    fun released(release: Releases.Release, zone: TimeZone = TimeZone.getDefault()): String =
        build(release) + Releases.day(release.published, zone)?.let { ", of $it" }.orEmpty()

    /**
     * What Settings says of the helper's releases, by the helper's own comparing. A newer one is
     * said plainly and is no fault: nothing is wrong with the helper that runs.
     */
    fun helperRelease(releases: Releases, zone: TimeZone = TimeZone.getDefault()): String {
        val running = releases.helper?.let(::build)
        val newest = releases.newestHelper
        return when {
            newest == null -> "No helper is released." + running?.let { " The one on the Mac is $it." }.orEmpty()
            releases.helperNewer -> "A newer helper is released: ${released(newest, zone)}." + running?.let { " The one on the Mac is $it." }.orEmpty()
            else -> running?.let { "The helper on the Mac is $it. No newer one is released." } ?: "No newer helper is released."
        }
    }

    /**
     * What Settings says of the app's releases: the newest one held against this app's own
     * version and commit. `commit` is empty for a build that does not know its commit.
     */
    fun appRelease(releases: Releases, version: String, commit: String, zone: TimeZone = TimeZone.getDefault()): String {
        val newest = releases.newestApp?.let { released(it, zone) }
        return when (releases.app(version, commit)) {
            Releases.Standing.NoneReleased -> "No app is released."
            Releases.Standing.Newer -> "A newer app is released: $newest. This one is $version."
            Releases.Standing.Same -> "This app is the newest released: $newest."
            Releases.Standing.OtherCommit -> "The newest released app is $newest. This one has the same version and was built from $commit."
            Releases.Standing.Earlier -> "The newest released app is $newest. This one is $version, which is later."
            Releases.Standing.NotCompared -> "The newest released app is $newest. This one is $version."
        }
    }

    /**
     * Why Settings has nothing of releases to say, in the helper's words: the check is turned off
     * at the Mac, or the releases could not be looked at. Null for a helper that does not know
     * the request, of which Settings says nothing.
     */
    fun noReleases(error: RemoteError): String? = if (error.unknownRequest) null else error.message

    /** An answer to `updates` that had nothing of releases in it. */
    const val NO_RELEASES_SAID = "The helper's answer said nothing of releases."

    // MARK: Apple Music's Home

    /** Said after the words for searching, where a helper built before Home is asked for it. The list is then for searching, as it was. */
    const val HOME_OLDER_HELPER = "Home is not here: the helper on the Mac does not have it yet."

    /**
     * Said, after the words for searching, of a Home that came with nothing in it. The helper gives
     * the lines it plays and leaves the others out, so a Home of playlists and stations comes so.
     */
    const val HOME_EMPTY = "Apple Music's Home has nothing that the helper plays."

    /**
     * Said at the head of a Home that has lines the listener cannot choose. The helper plays
     * albums. Apple Music's own playlists and its stations it does not play, and it gives no
     * reference for one.
     */
    const val HOME_NOT_ALL = "What is dimmed is listed only: the helper does not play it yet."

    /** Said of such a line where it is read out. */
    const val HOME_NOT_PLAYED = "Not played from the remote yet"

    /** What a line of Home is, in a word. */
    fun kind(kind: HomeKind): String = when (kind) {
        HomeKind.Album -> "Album"
        HomeKind.Playlist -> "Playlist"
        HomeKind.Station -> "Station"
    }

    /** The line under the title of a line of Home: what it is, and whose. Home has the three kinds side by side. */
    fun under(line: HomeLine): String = listOfNotNull(kind(line.kind), line.by.takeIf { it.isNotBlank() }).joinToString(" — ")

    /**
     * What the place for Home says when there is none to show: how to search, and after it why
     * there is no Home, where there is something to say of that. The list is for searching then,
     * as it was before there was a Home.
     */
    fun noHome(why: String? = null): String = listOfNotNull(toSearch(SearchScope.Catalog), why?.trim()?.takeIf { it.isNotEmpty() }).joinToString(" ")

    /** The same, of a helper built before Home, or of one that has said nothing against it. */
    fun noHome(older: Boolean): String = noHome(HOME_OLDER_HELPER.takeIf { older })

    /** A request with no answer, where the screen has no result to show for it. */
    fun unanswered(connected: Boolean): String = if (connected) "The helper did not answer." else "Not connected to the helper."

    /**
     * What is said when a tap on one of the controls had no answer: play, pause, a skip, the
     * position, shuffle, repeat, Music's volume, opening Music and the star. Null where nothing is
     * to be said: with no connection at the tap the line at the top has said so already, and where
     * the app let the connection go itself nobody waits for it.
     *
     * A Mac that falls asleep says nothing, and the app learns of it some seconds later. A tap in
     * between can be lost. It may have arrived as well, so nothing is sent again.
     */
    fun tapUnanswered(lost: Outcome.Lost, withConnection: String = unanswered(connected = true)): String? = when {
        lost.connected -> withConnection
        lost.sent && !lost.letGo -> TAP_LOST
        else -> null
    }

    const val TAP_LOST = "That may not have reached the Mac. If nothing has changed once it is connected, tap again."

    /**
     * How long words stay that the app says and takes away again by itself, in milliseconds. The
     * more of them there are, the longer: two seconds to find them and sixty milliseconds for each
     * letter, seven seconds at least and twenty at most. The pace is a choice, and nothing was
     * measured for it. An accent and a sign outside the usual ones count as the one letter they are
     * written with.
     */
    fun staysFor(words: String): Long =
        (TO_FIND_THEM + FOR_A_LETTER * words.codePointCount(0, words.length)).coerceIn(STAYS_AT_LEAST, STAYS_AT_MOST)

    private const val TO_FIND_THEM = 2_000L
    private const val FOR_A_LETTER = 60L
    private const val STAYS_AT_LEAST = 7_000L
    private const val STAYS_AT_MOST = 20_000L

    /**
     * What a search that found nothing says: what was looked for, and where. `everyKind` is true
     * for a search of the library that the helper answered for artists and albums as well as for
     * songs. A helper built before Dec 24, 2026 searches the library for songs alone.
     *
     * Apple's public search leaves out every explicit song and album, as was found on Dec 26, 2026.
     * `originals` is true where the helper looked for them by themselves. Where it did not, that is
     * said too, with the way to them: an artist's list of albums has them all.
     */
    fun nothingFound(text: String, scope: SearchScope, kind: SearchKind, everyKind: Boolean = false, originals: Boolean = false): String = when (scope) {
        SearchScope.Catalog -> "No ${kind.wire} were found in Apple Music for \"$text\"." +
            if (originals || kind == SearchKind.Artists) "" else " Explicit ${kind.wire} are left out of this search. Look for the artist to find them."
        SearchScope.Library -> if (everyKind) "Nothing was found in the library for \"$text\"." else "No songs were found in the library for \"$text\"."
    }

    /** How many tracks, in words: `1 track`, `7 tracks`, `1,204 tracks`. */
    fun tracks(count: Int): String = counted(count, "track", "tracks")

    /**
     * The line under a result's title: whose it is, and for a song its album. An album of the
     * library has its year there too, and an artist, a genre or a composer how many albums it has.
     * An artist of Apple Music's catalog has its genre there, where the helper gave one.
     */
    fun under(entry: Entry): String = when (entry.kind) {
        EntryKind.Song -> listOfNotNull(whose(entry.artist, entry.edition).ifEmpty { null }, entry.album).joinToString(" — ")
        EntryKind.Album -> listOfNotNull(whose(entry.artist, entry.edition).ifEmpty { null }, entry.year?.toString()).joinToString(" — ")
        EntryKind.Playlist -> ""
        EntryKind.Artist, EntryKind.Genre, EntryKind.Composer -> entry.albumCount?.let(::albums) ?: entry.genre.orEmpty()
    }

    /**
     * Whose a song or an album is, and before that that it is the clean version, where it is one.
     * The original of the same name has its mark after the name, and nothing here.
     */
    fun whose(artist: String, edition: Edition?): String =
        listOfNotNull(CLEAN_VERSION.takeIf { edition == Edition.Clean }, artist.takeIf { it.isNotBlank() }).joinToString(" — ")

    /** Said of a song or an album of Apple Music's that its explicit words were taken out of. */
    const val CLEAN_VERSION = "Clean version"

    /** The mark after the name of a song or an album that has explicit words in it. Music services have this letter for it. */
    const val EXPLICIT_MARK = "E"

    /** That mark as it is read out. */
    const val EXPLICIT = "Explicit"

    /** What is at the end of a result's line: a song's length, or how many tracks anything else has. */
    fun beside(entry: Entry): String = when (entry.kind) {
        EntryKind.Song -> entry.duration?.let(FormatWords::time).orEmpty()
        else -> entry.trackCount?.let(::tracks).orEmpty()
    }

    /** Said of what Apple Music has in its catalog and does not stream. The helper does not play it. */
    const val NOT_STREAMED = "Apple Music does not stream it."

    /** Said of a playlist the helper counted no tracks in. */
    const val EMPTY_PLAYLIST = "It has no tracks to play."

    /** Said of a track Music holds as a file and has no file for. Music goes past it, and the helper sends Music nothing for it. */
    const val NO_FILE = "Music has no file for it."

    /** Said of a track whose tick is off in Music's library. Music goes past it in a list, and a tap sends it like any other. */
    const val UNTICKED = "Not ticked: a list goes past it."

    /** Why a line is not to be tapped, under its title. Null for one that is. */
    fun unplayable(entry: Entry): String? = when {
        !entry.streamable -> NOT_STREAMED
        entry.passedOver == PassedOver.NoFile -> NO_FILE
        !entry.playable -> EMPTY_PLAYLIST
        else -> null
    }

    /** What is said under a track that a list goes past and a tap still sends. Null for any other line. */
    fun goesPast(entry: Entry): String? = UNTICKED.takeIf { entry.passedOver == PassedOver.Unticked }

    /**
     * The first screen, before any pairing. Whoever has the app from a store may have nothing on
     * the Mac yet, and the app does nothing without that. So the screen says what else it takes and
     * where that is to be had, as the owner asked on Dec 27, 2026, and pairing is its second step.
     */
    const val FIRST_WHAT = "RateCue Remote controls Apple Music on a Mac. It plays nothing itself."
    const val FIRST_INSTALL = "On the Mac, install two free apps"

    /** What each of the two is for. Both sentences begin with the app's name, which a screen may show in bold. */
    const val FIRST_HELPER = "RateCue Remote Helper controls Music for this remote, which does nothing without it."
    const val FIRST_RATE_CUE =
        "RateCue reads the sample rate and bit depth of what plays, and can set the DAC to match. Without it this remote shows no format."

    /** The installer takes no other Mac, which is better known before anybody goes to one. */
    const val FIRST_WHICH_MAC = "The helper needs a Mac with Apple silicon and macOS 15 or later."

    /** Said over the project's address, and on the button that hands the address on. */
    const val FIRST_WHERE = "Both are at"
    const val FIRST_SEND = "Send the address to the Mac"
    const val FIRST_PAIR = "Pair this remote"

    /** The project's front page, as it is shown to be typed at the Mac. */
    const val PROJECT_PAGE = "github.com/troylefevre65/RateCue-Remote"

    /** What is sent to the Mac, and what a tap on the address opens: that page where it says how to get the two. The project's files come before that on it. */
    const val PROJECT_LINK = "https://$PROJECT_PAGE#getting-it"
}
