// SPDX-License-Identifier: GPL-3.0-only
package org.ratecue.remote.standin

import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.buildJsonArray
import kotlinx.serialization.json.buildJsonObject
import kotlinx.serialization.json.doubleOrNull
import kotlinx.serialization.json.longOrNull
import kotlinx.serialization.json.put
import okhttp3.tls.HeldCertificate
import org.ratecue.remote.core.Wire
import java.io.File
import java.io.IOException
import java.io.RandomAccessFile
import java.nio.file.Files
import java.nio.file.attribute.PosixFilePermissions
import java.util.concurrent.CountDownLatch
import java.util.concurrent.TimeUnit
import kotlin.concurrent.thread

private const val USAGE = """ratecue-remote-standin: a stand-in for the RateCue Remote helper.

It speaks the helper's protocol to the app, over TLS, and pairs as the helper pairs. Behind it is a
made-up Mac: it plays nothing and controls nothing, and the formats it reports are invented. Its
catalog is five albums and three singles of one name, and its library and its playlists are made
up. It lists that library as the helper lists the real one. It asks nothing of Apple's search
service. It is for building and testing the app where there is no Mac.

Options:
  --port N          the port to listen on. Default 47826, the helper's own.
  --network         listen on every interface, so that a phone on the same Wi-Fi can connect.
                    Without it only this computer can, and a phone on USB after
                    "adb reverse tcp:47826 tcp:47826".
  --announce        as --network, and tell the network of it by Bonjour, as the helper does of
                    itself, so that an app lists it among the helpers found. The system's own
                    dns-sd does the telling: a Mac has it, and so has Windows with Apple's Bonjour.
  --home DIR        where the certificate and the list of handsets are kept. Default build/standin-home.
  --name NAME       the name the app is told at pairing. Default "Stand-in Mac".
  --commands FILE   also follow this file, and do each line added to it as a command.
  --no-window       do not open the pairing's QR code in the system's picture viewer.

Commands, one a line:
  pair [HOST]       open a pairing: shows the QR code, the six-digit code and the check number
  handsets          list the paired handsets
  forget ID         remove one. It is told so and disconnected.
  play, pause, next, back, previous, seek SECONDS
  volume N          set Music's own volume, as a person at the Mac would
  shuffle on|off    set Music's own shuffle, as a person at the Mac would
  repeat off|one|all  set Music's own repeat, as a person at the Mac would
  star on|off       mark the track that plays as a favorite, or take the mark off, as a person
                    at the Mac would
  star unsaid|said  whether Music says if a track is a favorite
  star slow|quick   whether Music takes four and a half seconds to make a mark a handset asked
                    for, after the helper has answered, as it did for a track of the catalog
  adding refused|taken  whether Music will add a track to a playlist when a handset asks
  adding late       Music takes fourteen seconds to have a track from outside the library in
                    it, which is longer than the helper waits, until adding taken
  music quit|open|refuse|allow|silent|answer|stuck
  music keeps|takes whether Music goes on with the album it had when a play sequence hands it another
  pictures on|off   whether Music has a picture for the track
  pictures carried|own  whether a track put next has the picture of what played as it was put in
  search down|up    whether Apple's search service answers
  search limit N    tell every search of the catalog to wait, for N seconds from now
  pace MILLISECONDS how long each step of a play sequence takes
  library large|small  720 made-up tracks more in the library, for lists longer than a page, or as it began
  library large N   a library of N tracks in all, 100 to 100000, as that of a listener of many years
  library add       add one made-up track to the library, as a listener does in Music
  helper older|lists|shuffles|next|home|newer|artists|covers|star|adds|updates|stations|onalready|upnext  answer as a helper built before
                    the library's lists, as one built with them and with neither Shuffle nor Play
                    next, as one with Shuffle and without Play next, as one with both and without
                    Home, as one with Home that does not look at Music's repeat, as one that looks
                    at it and finds no artists, as one that finds artists and names no covers, as one
                    that names them and has no star, as one with the star and without Add to
                    playlist, as one with that and without the check for updates, as one with the
                    check and without stations, as one with stations that ends a tap on the one that
                    is on already as it ends a failure, as one that says that ending by its own
                    reason and is without Up Next, or as one with everything. The last nine say
                    which commit they were built from
  upnext music|account|refused|unpaired  where Up Next is taken from: Music's own list, the helper's
                    account of what it had Music line up, or nowhere, since Music does not say, or
                    since Music does not know the helper as one of its remotes
  passcode DIGITS   type the passcode a handset shows in the made-up Music, which then knows the helper
  upnext late|prompt  whether Music's list is without a track for some 600 ms after it was put next
  autoplay on|off   whether Music goes on by itself after the last track, with an album it picked
  updates none|helper|app|both|off|down|limited  what the check for updates finds: no newer
                    helper and no app, a newer helper, a released app, or both. Or why it finds
                    nothing: turned off at the Mac, the place not answering, or asked too often
  commit WORD|none  the commit the helper says it was built from when a handset says hello, or
                    none, for a helper whose build does not say. A handset that is connected
                    keeps what it was told
  home given|all|off|refused|unregistered|down|empty  how Apple Music's Home is answered
                    by a helper that has it: the lines it plays, those and the ones it does not
                    play, Home not turned on at the Mac, macOS not letting the helper use Apple
                    Music, Apple not knowing the helper, Apple Music not answering, or nothing in it
  stations kept|none  whether a station is kept at the Mac for the remotes. One that is kept
                    comes first in Home, in a section of the helper's own, and is given alone,
                    with a note of why, where Apple Music's part is missing
  ratecue quit|open
  report verified|confirmed|reported|estimated
  loghelper on|off  RateCue's log helper
  switcher on|off   another program that switches the device's rate
  switching on|off  whether RateCue itself switches the device
  slider on|off     whether a volume other than 100 may be asked for
  lag MILLISECONDS  how long after a command the changed state is sent
  state             say what the made-up Mac is doing
  quit              tell the handsets the helper is stopping, and stop
"""

fun main(arguments: Array<String>) {
    var port = StandInHelper.DEFAULT_PORT
    var everyInterface = false
    var announced = false
    var home = File("build/standin-home")
    var name = "Stand-in Mac"
    var commands: File? = null
    var window = true
    var at = 0
    fun value(): String = arguments.getOrNull(++at) ?: fail("${arguments[at - 1]} needs a value.")
    while (at < arguments.size) {
        when (arguments[at]) {
            "--port" -> port = value().toIntOrNull()?.takeIf { it in 1..65_535 } ?: fail("--port needs a number from 1 to 65535.")
            "--network" -> everyInterface = true
            "--announce" -> {
                everyInterface = true
                announced = true
            }
            "--home" -> home = File(value())
            "--name" -> name = value()
            "--commands" -> commands = File(value())
            "--no-window" -> window = false
            "--help", "-h" -> {
                print(USAGE)
                return
            }
            else -> fail("There is no option ${arguments[at]}. --help lists them.")
        }
        at += 1
    }

    // Written to a file or a pipe, the output is UTF-8: a format has characters such as ≈ in it.
    if (System.console() == null) System.setOut(java.io.PrintStream(java.io.FileOutputStream(java.io.FileDescriptor.out), true, "UTF-8"))

    home.mkdirs()
    val helper = StandInHelper(identity(home), name, handsets = readHandsets(home))
    helper.log = { line -> println("  $line") }
    helper.handsetsChanged = { list -> writeHandsets(home, list) }
    helper.start(port, everyInterface)

    println("RateCue Remote stand-in helper ${StandInHelper.VERSION}. It plays nothing: it is a made-up Mac for the app to talk to.")
    if (everyInterface) {
        val addresses = StandInHelper.homeAddresses()
        println("Listening on every interface, port ${helper.port}. This computer's home addresses: ${addresses.joinToString().ifEmpty { "none found" }}.")
    } else {
        println("Listening on 127.0.0.1, port ${helper.port}: this computer only. A phone on USB reaches it after: adb reverse tcp:${helper.port} tcp:${helper.port}")
    }
    println("Certificate: ${helper.fingerprint.hex}")
    val announcement = if (announced) announce(helper, name) else null
    println("Type help for the commands.")

    val console = Console(helper, home, everyInterface, window)
    val done = CountDownLatch(1)
    commands?.let { file ->
        thread(isDaemon = true, name = "commands-file") { follow(file) { line -> if (!console.run(line)) done.countDown() } }
    }
    thread(isDaemon = true, name = "commands-typed") {
        while (true) {
            // With nothing to read from, the stand-in runs on until it is stopped from outside.
            val line = readlnOrNull() ?: break
            if (!console.run(line)) {
                done.countDown()
                break
            }
        }
    }
    done.await()
    announcement?.destroy()
    helper.stop()
    println("Stopped.")
}

/**
 * Tells the network of the stand-in by Bonjour, as the helper tells of itself: by its name, its
 * port, the highest version of the protocol it speaks, and the start of its certificate's mark.
 * The system's own `dns-sd` does it for as long as it runs, so it is ended with the stand-in.
 * Null, with why, when that could not be done. The stand-in runs all the same.
 */
private fun announce(helper: StandInHelper, name: String): Process? {
    val command = listOf(
        "dns-sd", "-R", name, Wire.SERVICE_TYPE, "local", helper.port.toString(),
        "v=${Wire.VERSION}", "id=${helper.fingerprint.id}",
    )
    val telling = try {
        ProcessBuilder(command).redirectErrorStream(true).redirectOutput(ProcessBuilder.Redirect.DISCARD).start()
    } catch (_: IOException) {
        println("Not announced: this computer has no dns-sd. A Mac has it, and Windows with Apple's Bonjour.")
        return null
    }
    // Ended from outside, the stand-in does not leave a helper on the network that is not there.
    Runtime.getRuntime().addShutdownHook(Thread { telling.destroy() })
    // With no Bonjour behind it, dns-sd ends at once.
    if (telling.waitFor(1, TimeUnit.SECONDS)) {
        println("Not announced: dns-sd ended at once, with ${telling.exitValue()}. Is Bonjour running?")
        return null
    }
    println("Announced by Bonjour as \"$name\", with the id ${helper.fingerprint.id}.")
    return telling
}

private fun fail(why: String): Nothing {
    System.err.println(why)
    kotlin.system.exitProcess(2)
}

/** Does the commands a person types where the helper's own commands would be run, at the Mac. */
private class Console(
    private val helper: StandInHelper,
    private val home: File,
    private val everyInterface: Boolean,
    private val window: Boolean,
) {
    /** False when the command was to stop. */
    @Synchronized
    fun run(line: String): Boolean {
        val words = line.trim().split(Regex("\\s+")).filter { it.isNotEmpty() }
        if (words.isEmpty() || words[0].startsWith("#")) return true
        val argument = words.getOrNull(1)
        try {
            when (words[0].lowercase()) {
                "help", "?" -> print(USAGE.substringAfter("Commands, one a line:\n").let { "Commands, one a line:\n$it" })
                "quit", "exit", "stop" -> return false
                "pair" -> pair(argument)
                "handsets" -> {
                    val list = helper.handsets()
                    if (list.isEmpty()) println("No handset is paired.")
                    for (one in list) println("${one.id}  ${one.name}  paired ${World.stamp(one.pairedAt)}")
                    println("${helper.connected()} connected.")
                }
                "forget" -> println(if (helper.forget(argument.orEmpty())) "Removed." else "No handset has that identifier.")
                "play", "pause", "playpause", "next", "back", "previous" -> transport(words[0].lowercase(), null)
                "seek" -> transport("seek", argument?.toDoubleOrNull() ?: return say("seek needs a number of seconds."))
                "volume" -> {
                    val percent = argument?.toIntOrNull()?.takeIf { it in 0..100 } ?: return say("volume needs a number from 0 to 100.")
                    helper.change { volume = percent }
                }
                "shuffle" -> {
                    val on = flag(argument) ?: return say("shuffle takes on or off.")
                    helper.change { shuffle = on }
                }
                "repeat" -> {
                    val mode = argument?.takeIf { it in setOf("off", "one", "all") } ?: return say("repeat takes off, one or all.")
                    helper.change { settle(); repeat = mode }
                }
                "star" -> when (argument) {
                    "on" -> helper.change { mark(true) }
                    "off" -> helper.change { mark(false) }
                    "unsaid" -> helper.change { saysFavorites = false }
                    "said" -> helper.change { saysFavorites = true }
                    "slow" -> helper.starTakes = StandInHelper.STAR_TAKES
                    "quick" -> helper.starTakes = 0L
                    else -> return say("star takes on, off, unsaid, said, slow or quick.")
                }
                "updates" -> helper.updates = when (argument) {
                    "none" -> StandInHelper.Updates.None
                    "helper" -> StandInHelper.Updates.Helper
                    "app" -> StandInHelper.Updates.App
                    "both" -> StandInHelper.Updates.Both
                    "off" -> StandInHelper.Updates.Off
                    "down" -> StandInHelper.Updates.Down
                    "limited" -> StandInHelper.Updates.Limited
                    else -> return say("updates takes none, helper, app, both, off, down or limited.")
                }
                "adding" -> when (argument) {
                    "refused" -> helper.change { addsTracks = false }
                    "taken" -> {
                        helper.libraryTakes = StandInHelper.LIBRARY_TAKES
                        helper.change { addsTracks = true }
                    }
                    "late" -> helper.libraryTakes = StandInHelper.LIBRARY_LATE
                    else -> return say("adding takes refused, late or taken.")
                }
                "music" -> when (argument) {
                    "quit" -> helper.change { quitMusic() }
                    "open" -> helper.change { musicRunning = true }
                    "refuse" -> helper.change { musicAllowed = false }
                    "allow" -> helper.change { musicAllowed = true }
                    "silent" -> helper.change { musicAnswers = false }
                    "answer" -> helper.change { musicAnswers = true }
                    "stuck" -> helper.change { stick() }
                    "keeps" -> helper.change { keepsWhatItHad = true }
                    "takes" -> helper.change { keepsWhatItHad = false }
                    else -> return say("music takes quit, open, refuse, allow, silent, answer, stuck, keeps or takes.")
                }
                "pictures" -> when (argument) {
                    "carried" -> helper.change { carriesPictures = true }
                    "own" -> helper.change { carriesPictures = false }
                    else -> {
                        val on = flag(argument) ?: return say("pictures takes on, off, carried or own.")
                        helper.change { hasPictures = on }
                    }
                }
                "search" -> when (argument) {
                    "down" -> helper.searchAnswers = false
                    "up" -> helper.searchAnswers = true
                    "limit" -> helper.limitSearches(words.getOrNull(2)?.toIntOrNull()?.takeIf { it in 1..600 } ?: return say("search limit needs a number of seconds, 600 at most."))
                    else -> return say("search takes down, up or limit and a number of seconds.")
                }
                "pace" -> helper.pace = argument?.toLongOrNull()?.takeIf { it in 0..10_000 } ?: return say("pace needs a number of milliseconds, 10000 at most.")
                "library" -> when (argument) {
                    "large" -> {
                        val inAll = words.getOrNull(2)?.let { it.toIntOrNull()?.takeIf { many -> many in 100..100_000 } ?: return say("library large takes a number of tracks, 100 to 100000.") }
                        println("The library has ${if (inAll == null) helper.largeLibrary(true) else helper.largeLibrary(true, inAll)} tracks.")
                    }
                    "small" -> println("The library has ${helper.largeLibrary(false)} tracks.")
                    "add" -> println("Added \"${helper.addToLibrary()}\".")
                    else -> return say("library takes large, small or add.")
                }
                "helper" -> when (argument) {
                    "older" -> {
                        helper.knowsTheLists = false
                        helper.knowsShuffle = false
                        helper.knowsPlayNext = false
                        helper.knowsRepeat = false
                        helper.knowsArtists = false
                        helper.knowsCovers = false
                        helper.knowsStar = false
                        helper.knowsAdding = false
                        helper.knowsUpdates = false
                        helper.knowsStations = false
                        helper.knowsUpNext = false
                        helper.home = StandInHelper.Home.Unknown
                        helper.commit = null
                    }
                    // The helper as it was on the Hi-Fi Mac until the evening of Dec 22, 2026.
                    "lists" -> {
                        helper.knowsTheLists = true
                        helper.knowsShuffle = false
                        helper.knowsPlayNext = false
                        helper.knowsRepeat = false
                        helper.knowsArtists = false
                        helper.knowsCovers = false
                        helper.knowsStar = false
                        helper.knowsAdding = false
                        helper.knowsUpdates = false
                        helper.knowsStations = false
                        helper.knowsUpNext = false
                        helper.home = StandInHelper.Home.Unknown
                        helper.commit = null
                    }
                    // Shuffle is in Music's scripting and Play next is not, so a helper may well have the one before the other.
                    "shuffles" -> {
                        helper.knowsTheLists = true
                        helper.knowsShuffle = true
                        helper.knowsPlayNext = false
                        helper.knowsRepeat = false
                        helper.knowsArtists = false
                        helper.knowsCovers = false
                        helper.knowsStar = false
                        helper.knowsAdding = false
                        helper.knowsUpdates = false
                        helper.knowsStations = false
                        helper.knowsUpNext = false
                        helper.home = StandInHelper.Home.Unknown
                        helper.commit = null
                    }
                    // The helper as it was on the Hi-Fi Mac from that evening: everything but Home.
                    "next" -> {
                        helper.knowsTheLists = true
                        helper.knowsShuffle = true
                        helper.knowsPlayNext = true
                        helper.knowsRepeat = false
                        helper.knowsArtists = false
                        helper.knowsCovers = false
                        helper.knowsStar = false
                        helper.knowsAdding = false
                        helper.knowsUpdates = false
                        helper.knowsStations = false
                        helper.knowsUpNext = false
                        helper.home = StandInHelper.Home.Unknown
                        helper.commit = null
                    }
                    // A helper with Home, made before the helper came to look at Music's repeat on Dec 23, 2026.
                    "home" -> {
                        helper.knowsTheLists = true
                        helper.knowsShuffle = true
                        helper.knowsPlayNext = true
                        helper.knowsRepeat = false
                        helper.knowsArtists = false
                        helper.knowsCovers = false
                        helper.knowsStar = false
                        helper.knowsAdding = false
                        helper.knowsUpdates = false
                        helper.knowsStations = false
                        helper.knowsUpNext = false
                        helper.home = StandInHelper.Home.Given
                        helper.commit = null
                    }
                    // The helper came to say its commit on the day it came to look at Music's repeat, a few hours later.
                    "newer" -> {
                        helper.knowsTheLists = true
                        helper.knowsShuffle = true
                        helper.knowsPlayNext = true
                        helper.knowsRepeat = true
                        helper.knowsArtists = false
                        helper.knowsCovers = false
                        helper.knowsStar = false
                        helper.knowsAdding = false
                        helper.knowsUpdates = false
                        helper.knowsStations = false
                        helper.knowsUpNext = false
                        helper.home = StandInHelper.Home.Given
                        helper.commit = StandInHelper.COMMIT
                    }
                    // The helper since Dec 24, 2026: it finds artists, searches the library for albums and artists, and says where each letter begins.
                    "artists" -> {
                        helper.knowsTheLists = true
                        helper.knowsShuffle = true
                        helper.knowsPlayNext = true
                        helper.knowsRepeat = true
                        helper.knowsArtists = true
                        helper.knowsCovers = false
                        helper.knowsStar = false
                        helper.knowsAdding = false
                        helper.knowsUpdates = false
                        helper.knowsStations = false
                        helper.knowsUpNext = false
                        helper.home = StandInHelper.Home.Given
                        helper.commit = StandInHelper.COMMIT
                    }
                    // The helper since later that day: a line of the catalog names its cover, and the cover comes by that name.
                    "covers" -> {
                        helper.knowsTheLists = true
                        helper.knowsShuffle = true
                        helper.knowsPlayNext = true
                        helper.knowsRepeat = true
                        helper.knowsArtists = true
                        helper.knowsCovers = true
                        helper.knowsStar = false
                        helper.knowsAdding = false
                        helper.knowsUpdates = false
                        helper.knowsStations = false
                        helper.knowsUpNext = false
                        helper.home = StandInHelper.Home.Given
                        helper.commit = StandInHelper.COMMIT
                    }
                    // The helper since later still that day: its state says whether the track is a favorite, and `favorite` sets the mark.
                    "star" -> {
                        helper.knowsTheLists = true
                        helper.knowsShuffle = true
                        helper.knowsPlayNext = true
                        helper.knowsRepeat = true
                        helper.knowsArtists = true
                        helper.knowsCovers = true
                        helper.knowsStar = true
                        helper.knowsAdding = false
                        helper.knowsUpdates = false
                        helper.knowsStations = false
                        helper.knowsUpNext = false
                        helper.home = StandInHelper.Home.Given
                        helper.commit = StandInHelper.COMMIT
                    }
                    // The helper since the evening of that day: its playlists say which take a track, and `addToPlaylist` adds the one that plays.
                    "adds" -> {
                        helper.knowsTheLists = true
                        helper.knowsShuffle = true
                        helper.knowsPlayNext = true
                        helper.knowsRepeat = true
                        helper.knowsArtists = true
                        helper.knowsCovers = true
                        helper.knowsStar = true
                        helper.knowsAdding = true
                        helper.knowsUpdates = false
                        helper.knowsStations = false
                        helper.knowsUpNext = false
                        helper.home = StandInHelper.Home.Given
                        helper.commit = StandInHelper.COMMIT
                    }
                    // The helper since later that evening: it says which helper and which app are released.
                    "updates" -> {
                        helper.knowsTheLists = true
                        helper.knowsShuffle = true
                        helper.knowsPlayNext = true
                        helper.knowsRepeat = true
                        helper.knowsArtists = true
                        helper.knowsCovers = true
                        helper.knowsStar = true
                        helper.knowsAdding = true
                        helper.knowsUpdates = true
                        helper.knowsStations = false
                        helper.knowsUpNext = false
                        helper.home = StandInHelper.Home.Given
                        helper.commit = StandInHelper.COMMIT
                    }
                    // Helper 0.3.5, of Dec 25, 2026: it plays a station, and gives the stations kept at the Mac before Apple Music's Home.
                    // A tap on the station that is on already it ends with the reason of every other failure.
                    "stations" -> {
                        helper.knowsTheLists = true
                        helper.knowsShuffle = true
                        helper.knowsPlayNext = true
                        helper.knowsRepeat = true
                        helper.knowsArtists = true
                        helper.knowsCovers = true
                        helper.knowsStar = true
                        helper.knowsAdding = true
                        helper.knowsUpdates = true
                        helper.knowsStations = true
                        helper.knowsUpNext = false
                        helper.saysMusicWentOn = false
                        helper.home = StandInHelper.Home.Given
                        helper.commit = StandInHelper.COMMIT
                    }
                    // Helpers 0.3.6 and 0.3.7, of later that day: a tap on the station that is on already ends with a reason of its own.
                    "onalready" -> {
                        helper.knowsTheLists = true
                        helper.knowsShuffle = true
                        helper.knowsPlayNext = true
                        helper.knowsRepeat = true
                        helper.knowsArtists = true
                        helper.knowsCovers = true
                        helper.knowsStar = true
                        helper.knowsAdding = true
                        helper.knowsUpdates = true
                        helper.knowsStations = true
                        helper.knowsUpNext = false
                        helper.saysMusicWentOn = true
                        helper.home = StandInHelper.Home.Given
                        helper.commit = StandInHelper.COMMIT
                    }
                    // A helper with Up Next, which none was when this was written.
                    "upnext" -> {
                        helper.knowsTheLists = true
                        helper.knowsShuffle = true
                        helper.knowsPlayNext = true
                        helper.knowsRepeat = true
                        helper.knowsArtists = true
                        helper.knowsCovers = true
                        helper.knowsStar = true
                        helper.knowsAdding = true
                        helper.knowsUpdates = true
                        helper.knowsStations = true
                        helper.saysMusicWentOn = true
                        helper.knowsUpNext = true
                        helper.home = StandInHelper.Home.Given
                        helper.commit = StandInHelper.COMMIT
                    }
                    else -> return say("helper takes older, lists, shuffles, next, home, newer, artists, covers, star, adds, updates, stations, onalready or upnext.")
                }
                "upnext" -> when (argument) {
                    "music" -> helper.upNext = StandInHelper.UpNext.Music
                    "account" -> helper.upNext = StandInHelper.UpNext.Account
                    "refused" -> helper.upNext = StandInHelper.UpNext.Refused
                    "unpaired" -> helper.upNext = StandInHelper.UpNext.Unpaired
                    "late" -> helper.listLags = 600
                    "prompt" -> helper.listLags = 0
                    else -> return say("upnext takes music, account, refused, unpaired, late or prompt.")
                }
                "passcode" -> helper.typePasscode(argument ?: return say("passcode needs the four digits."))
                "autoplay" -> {
                    val on = flag(argument) ?: return say("autoplay takes on or off.")
                    helper.change { autoplay = on }
                }
                "commit" -> {
                    val word = argument ?: return say("commit takes the commit to say, or none.")
                    helper.commit = word.takeUnless { it == "none" }
                    println(helper.commit?.let { "A handset that says hello is told that the helper is from the commit $it." } ?: "A handset that says hello is not told which commit the helper is from.")
                }
                "home" -> helper.home = when (argument) {
                    "given" -> StandInHelper.Home.Given
                    "all" -> StandInHelper.Home.Named
                    "off" -> StandInHelper.Home.Off
                    "refused" -> StandInHelper.Home.NotAllowed
                    "unregistered" -> StandInHelper.Home.NotKnownToApple
                    "down" -> StandInHelper.Home.NoAnswer
                    "empty" -> StandInHelper.Home.Empty
                    else -> return say("home takes given, all, off, refused, unregistered, down or empty.")
                }
                "stations" -> helper.stationsKept = when (argument) {
                    "kept" -> true
                    "none" -> false
                    else -> return say("stations takes kept or none.")
                }
                "ratecue" -> when (argument) {
                    "quit" -> helper.change { rateCueRunning = false }
                    "open" -> helper.change { rateCueRunning = true }
                    else -> return say("ratecue takes quit or open.")
                }
                "report" -> {
                    val said = when (argument) {
                        "verified" -> World.Report.Verified
                        "confirmed" -> World.Report.DecoderConfirmed
                        "reported" -> World.Report.DecoderReported
                        "estimated" -> World.Report.Estimated
                        else -> return say("report takes verified, confirmed, reported or estimated.")
                    }
                    helper.change { report = said }
                }
                "loghelper", "switcher", "switching", "slider" -> {
                    val on = flag(argument) ?: return say("${words[0].lowercase()} takes on or off.")
                    helper.change {
                        when (words[0].lowercase()) {
                            "loghelper" -> logHelperRunning = on
                            "switcher" -> otherRateSwitcher = on
                            "switching" -> switchesDevice = on
                            else -> sliderAllowed = on
                        }
                    }
                }
                "lag" -> helper.lag = argument?.toLongOrNull()?.takeIf { it in 0..10_000 } ?: return say("lag needs a number of milliseconds, 10000 at most.")
                "state" -> Unit
                else -> return say("There is no command ${words[0]}. help lists them.")
            }
            if (words[0].lowercase() !in setOf("help", "?", "pair", "handsets", "forget")) println(describe(helper.change { state() }))
        } catch (failure: Exception) {
            println("That failed: $failure")
        }
        return true
    }

    private fun say(text: String): Boolean {
        println(text)
        return true
    }

    private fun flag(word: String?): Boolean? = when (word) {
        "on" -> true
        "off" -> false
        else -> null
    }

    private fun transport(action: String, to: Double?) {
        helper.change { transport(action, to) }?.let { println("Music would not: ${it.message}") }
    }

    private fun pair(host: String?) {
        val to = host ?: if (everyInterface) StandInHelper.homeAddresses().firstOrNull() else "127.0.0.1"
        val pairing = helper.openPairing()
        println("A pairing is open for two minutes, for one handset.")
        println("  Code:          ${pairing.code}")
        println("  Check number:  ${pairing.check}")
        if (to == null) {
            println("  No home address was found, so there is no QR code. Give one: pair 192.168.1.20")
            return
        }
        val link = helper.link(to, pairing)
        val picture = File(home, "pairing.png")
        Pictures.writeQRCode(link, picture)
        println("  Link:          $link")
        println("  QR code:       ${picture.absolutePath}")
        if (window) show(picture)
    }

    /** Opens the QR code in the system's picture viewer, for the phone's camera to read off the screen. */
    private fun show(picture: File) {
        val system = System.getProperty("os.name").orEmpty().lowercase()
        val command = when {
            "win" in system -> listOf("cmd", "/c", "start", "", picture.absolutePath)
            "mac" in system -> listOf("open", picture.absolutePath)
            else -> listOf("xdg-open", picture.absolutePath)
        }
        try {
            ProcessBuilder(command).redirectErrorStream(true).redirectOutput(ProcessBuilder.Redirect.DISCARD).start()
        } catch (_: Exception) {
            println("  The picture viewer could not be opened. Open the file by hand.")
        }
    }

    /** The state in a line, for the person driving the stand-in. */
    private fun describe(state: JsonObject): String {
        fun part(name: String) = state[name] as? JsonObject
        fun JsonObject.word(name: String) = (this[name] as? JsonPrimitive)?.content
        val music = part("music")
        val track = part("track")
        val format = part("format")
        val line = StringBuilder()
        line.append(
            when {
                music?.word("running") == "false" -> "Music is not open"
                music?.word("allowed") == "false" -> "Music is not allowed"
                else -> "Music is ${music?.word("player")}, volume ${music?.word("volume") ?: "unknown"}"
            },
        )
        if (music?.word("shuffle") == "true") line.append(", shuffle on")
        music?.word("repeat")?.takeIf { it != "off" }?.let { line.append(", repeat $it") }
        if (track != null) {
            val position = (track["position"] as? JsonPrimitive)?.doubleOrNull ?: 0.0
            line.append(" | \"${track.word("title")}\" at ${position.toInt() / 60}:${(position.toInt() % 60).toString().padStart(2, '0')}")
        }
        line.append(" | ")
        line.append(if (format?.word("available") == "true") "${format.word("text") ?: "no format"} (${format.word("certainty")})" else "RateCue is not running")
        part("next")?.let { line.append(" | next ${it.word("stage")}") }
        (state["notices"] as? JsonArray)?.takeIf { it.isNotEmpty() }?.let { notices -> line.append(" | notices: ${notices.joinToString { (it as JsonPrimitive).content }}") }
        return line.toString()
    }
}

/** The stand-in's own certificate and key, made the first time and kept, so that a paired app stays paired. */
private fun identity(home: File): HeldCertificate {
    // The key guards nothing but a made-up Mac. It is kept out of the repository all the same:
    // the folder is under build/, and .gitignore refuses every .pem.
    val file = File(home, "identity.pem")
    if (file.isFile) {
        try {
            return HeldCertificate.decode(file.readText(Charsets.US_ASCII))
        } catch (_: Exception) {
            println("The kept certificate could not be read, so a new one is made. Paired apps have to pair again.")
        }
    }
    val made = StandInHelper.newIdentity()
    file.writeText(made.certificatePem() + made.privateKeyPkcs8Pem(), Charsets.US_ASCII)
    try {
        Files.setPosixFilePermissions(file.toPath(), PosixFilePermissions.fromString("rw-------"))
    } catch (_: UnsupportedOperationException) {
        // Windows: the file has the folder's permissions.
    }
    return made
}

private fun readHandsets(home: File): List<StandInHelper.Handset> {
    val file = File(home, "handsets.json")
    if (!file.isFile) return emptyList()
    return try {
        (Json.parseToJsonElement(file.readText(Charsets.UTF_8)) as JsonArray).map { one ->
            one as JsonObject
            fun word(name: String) = (one.getValue(name) as JsonPrimitive).content
            StandInHelper.Handset(word("id"), word("name"), word("tokenHash"), (one.getValue("pairedAt") as JsonPrimitive).longOrNull ?: 0L)
        }
    } catch (_: Exception) {
        println("The kept list of handsets could not be read, so it starts empty.")
        emptyList()
    }
}

/** Keeps each handset's name and the SHA-256 of its token, and no token. */
private fun writeHandsets(home: File, list: List<StandInHelper.Handset>) {
    val text = buildJsonArray {
        for (one in list) {
            add(buildJsonObject {
                put("id", one.id)
                put("name", one.name)
                put("tokenHash", one.tokenHash)
                put("pairedAt", one.pairedAt)
            })
        }
    }.toString()
    File(home, "handsets.json").writeText(text, Charsets.UTF_8)
}

/** Reads each line added to `file` from now on, for as long as the program runs. */
private fun follow(file: File, each: (String) -> Unit) {
    var read = if (file.isFile) file.length() else 0L
    val pending = StringBuilder()
    while (true) {
        Thread.sleep(200)
        if (!file.isFile) continue
        val length = file.length()
        if (length < read) read = 0
        if (length == read) continue
        RandomAccessFile(file, "r").use { source ->
            source.seek(read)
            val bytes = ByteArray((length - read).toInt())
            source.readFully(bytes)
            read = length
            pending.append(String(bytes, Charsets.UTF_8))
        }
        while (true) {
            val end = pending.indexOf("\n")
            if (end < 0) break
            val line = pending.substring(0, end).trim().trimStart('\uFEFF')
            pending.delete(0, end + 1)
            if (line.isNotEmpty()) {
                println("> $line")
                each(line)
            }
        }
    }
}
