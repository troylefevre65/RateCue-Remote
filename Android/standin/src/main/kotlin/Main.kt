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
import java.time.LocalTime
import java.time.format.DateTimeFormatter
import java.util.Locale
import java.util.concurrent.CountDownLatch
import java.util.concurrent.TimeUnit
import javax.imageio.ImageIO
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
  --home DIR        where the certificate and the list of remotes are kept. Default build/standin-home.
  --name NAME       the name the app is told at pairing. Default "Stand-in Mac".
  --commands FILE   also follow this file, and do each line added to it as a command.
  --no-window       do not open the pairing's QR code in the system's picture viewer.
  --music FILE      have the music of this file in place of the stand-in's own, made up as that is:
                    for pictures of the app. Android/pictures/music.json is such a file.
  --covers DIR      the covers that go with it, each a file NAME.png by the name the music file has
                    for it. An album without one has a cover drawn here.

Commands, one a line:
  pair [HOST]       open a pairing: shows the QR code and the twelve digits to type, and of these
                    what an older helper shows, the code, with the check number that goes with it
  handsets          list the paired remotes
  forget ID         remove one. It is told so and disconnected.
  remotes unread|read  whether the helper can read its list of them. While it cannot, it lets none in,
                    opens no pairing, and tries again each time one asks
  remotes unwritten|written  whether it can write that list. While it cannot, it pairs none
  play, pause, next, back, previous, seek SECONDS
  volume N          set Music's own volume, as a person at the Mac would
  level N|own       what Music turns every track down or up to by itself, in percent. With own, as
                    it begins, each track of a station has a level of its own, and the tracks of an
                    album or a playlist are left alone
  level said|unsaid whether RateCue says that level, which it does not up to its 0.10.2
  master LOUDNESS [PEAK [PASSAGE]]  how every track was mastered: how loud it is in LUFS, how high
                    its peaks go in decibels from full scale, and how loud its loudest passage is
  master own        each track has a master of its own, as it begins, and a station's tracks are
                    turned to a level that goes with it
  master said|unsaid  whether RateCue says how a track was mastered, which it does not up to its 0.11.3
  shuffle on|off    set Music's own shuffle, as a person at the Mac would. Music says that it
                    is off while a station or an album of Apple Music is on
  repeat off|one|all  set Music's own repeat, as a person at the Mac would
  repeat kept|taken  whether Music lets every repeat a remote sends go by
  star on|off       mark the track that plays as a favorite, or take the mark off, as a person
                    at the Mac would
  star unsaid|said  whether Music says if a track is a favorite
  star slow|quick   whether Music takes four and a half seconds to make a mark a remote asked
                    for, after the helper has answered, as it did for a track of the catalog
  adding refused|taken  whether Music will add a track to a playlist when a remote asks
  adding late       Music takes fourteen seconds to have a track from outside the library in
                    it, which is longer than the helper waits, until adding taken
  adding unseen     Music takes three seconds to have an added track in the playlist, which is longer
                    than the helper looks for it there, until adding taken
  window shut|withheld|open  whether macOS lets the helper use Music's window, where a track is put
                    next: not at all, not while a question of its own waits on the Mac's screen, or
                    as it begins. A refusal has the helper's own words, which are its longest
  music quit|open|refuse|allow|silent|answer|stuck
  music halts [twice]  Music comes to the next track by itself and does not play it, as after an
                    error at Apple's end. The helper says so, and a play or a skip from a remote
                    goes past that track. With twice, Music does not play the one after it either
  music goeson|stays  whether the helper goes past such a track by itself after four seconds, and
                    says for twenty that Music went on, much as one from 0.3.17 on does
  music slips N     one look at Music comes to nothing: the state is without its track for N
                    milliseconds, 250 unless told
  music keeps|takes whether Music goes on with the album it had when a play sequence hands it another
  music strays|arrives  whether Music goes to another track than the one it is told to go straight to
  music opens [N [M]]  a remote that asks for it has Music open after N seconds, and Music
                    answers M seconds after that: 1.5 and 0 unless told
  music shut        macOS does not open Music when a remote asks for it, until music opens
  music mixed       Music plays sixty made-up tracks of the library, each of another album, as from
                    a long playlist that is shuffled
  music radio       the same sixty as if they were Apple Music's, as from a station: their covers are
                    looked for one by one, and past the twelfth in a minute they are put off
  pictures on|off   whether Music has a picture for the track
  pictures carried|own  whether a track put next has the picture of what played as it was put in
  covers on|off     whether Apple's image host gives the covers that the lines of Apple Music name
  search down|up    whether Apple's search service answers
  search limit N    tell every search of the catalog to wait, for N seconds from now
  originals on|off  whether a search of the catalog has the explicit songs and albums, which
                    Apple's own search leaves out and the helper finds in the artists' lists
  originals late N  the artists' lists come in N seconds, 60 at most. A search before then has no
                    explicit song, and says how many seconds later it may have them
  pace MILLISECONDS how long each step of a play sequence takes
  library large|small  720 made-up tracks more in the library, for lists longer than a page, or as it began
  library large N   a library of N tracks in all, 100 to 100000, as that of a listener of many years
  library add       add one made-up track to the library, as a listener does in Music
  lyrics timed|plain|none|unsung  what the service on the web has for a track, once a remote has said
                    that it may be asked: words with a time for every line, words without times, no
                    words, or that nothing is sung in it. All the words are made up here, and nobody
                    is asked for them. What was looked up is kept, until lyrics forgotten
  lyrics down [N]   the service does not answer, and is left alone for N seconds, 10 unless told
  lyrics nobody     this helper has nobody to ask
  lyrics late N|prompt  the service takes N seconds to answer, 60 at most, or a third of one
  lyrics forgotten  forget what was looked up, as a helper that was started anew
  helper older|lists|shuffles|next|home|newer|artists|covers|star|adds|updates|stations|onalready|upnext|goesby|straight|opens|editions|everyline|levels|matches|goespast|masters|tellsofstations|lyrics  answer as a helper built before
                    the library's lists, as one built with them and with neither Shuffle nor Play
                    next, as one with Shuffle and without Play next, as one with both and without
                    Home, as one with Home that does not look at Music's repeat, as one that looks
                    at it and finds no artists, as one that finds artists and names no covers, as one
                    that names them and has no star, as one with the star and without Add to
                    playlist, as one with that and without the check for updates, as one with the
                    check and without stations, as one with stations that ends a tap on the one that
                    is on already as it ends a failure, as one that says that ending by its own
                    reason and is without Up Next, as one with Up Next that says a shuffle is done
                    when Music let it go by, as one that says that in words and skips to a track of
                    an album however far down it is, as one that goes straight to it and never opens
                    Music, as one that opens it and finds no explicit song of Apple Music, as one
                    that finds them and has covers in Up Next for the albums it has looked up alone,
                    as one with a cover for every line there that does not say what Music turns a
                    track to, as one that says that and not whether the device has the track's
                    format, as one that says that too and leaves a Music that did not play a track
                    as it is, as one that goes past that track and does not say how a track was
                    mastered, as one that says that and not that a station plays, as one that says
                    that and has no lyrics, or as one with everything. The last twenty say which
                    commit they were built from
  upnext music|account|refused|unpaired  where Up Next is taken from: Music's own list, the helper's
                    account of what it had Music line up, or nowhere, since Music does not say, or
                    since Music does not know the helper as one of its remotes. With Music's own
                    list a chosen track is gone to in one step, and a playlist goes on after it
  passcode DIGITS   type the passcode a remote shows in the made-up Music, which then knows the helper
  upnext late|prompt  whether Music's list is without a track for some 600 ms after it was put next
  autoplay on|off   whether Music goes on by itself after the last track, with an album it picked
  updates none|helper|app|both|off|down|limited  what the check for updates finds: no newer
                    helper and no app, a newer helper, a released app, or both. Or why it finds
                    nothing: turned off at the Mac, the place not answering, or asked too often
  updates app|both VERSION COMMIT  which app is released, as one whose page is there to be opened
  commit WORD|none  the commit the helper says it was built from when a remote says hello, or
                    none, for a helper whose build does not say. A remote that is connected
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
  device stays|follows  whether the device stays at the format it has, whatever RateCue sets it to,
                    as one does that does not offer a track's rate
  device bits 16|24|32  the one bit depth the device offers, whatever the track has. At the track's
                    rate RateCue then has nothing to change, and says what the device has, as from
                    its 0.11.5
  device bits unsaid  a device that does not say which bit depth it has
  device bits every  one that offers every track's depth and says it, as it begins
  room on|off       whether RateCue sets the device to 24 bits for a track whose level Music changes
  match said|unsaid whether RateCue says if the device has the track's format, which it does not up
                    to its 0.11.0
  slider on|off     whether a volume other than 100 may be asked for
  lag MILLISECONDS  how long after a command the changed state is sent
  clock back N      set the Mac's clock back by N seconds, as a time server does with one that is
                    ahead. From here on it is a clock of its own, and not this computer's
  clock loses N     that clock loses N millionths of the time, as no two clocks run alike, or gains
                    them with N below 0. At 50 a remote's own clock is ahead by 4.3 seconds after a day
  clock own         it is this computer's clock again, as it begins
  cut               close every connection and say nothing of why, as when the home network goes
                    for a moment. What a remote had asked for before that is still done
  anew [N]          put the helper on the Mac anew, as an update does it: it says goodbye, for N seconds
                    nobody listens, 1.3 unless told, and then one is there that knows the same
                    remotes and has nothing looked up. Music goes on meanwhile
  falls [N]         the same without the goodbye, as with a helper that falls over, or that macOS
                    ends in the middle of a choice: its connections are gone, and another is there
  state             say what the made-up Mac is doing, and to the thousandth where its track is and
                    when by this computer's clock, to hold against what a remote shows
  quit              tell the remotes the helper is stopping, and stop
"""

fun main(arguments: Array<String>) {
    var port = StandInHelper.DEFAULT_PORT
    var everyInterface = false
    var announced = false
    var home = File("build/standin-home")
    var name = "Stand-in Mac"
    var commands: File? = null
    var window = true
    var music: File? = null
    var covers: File? = null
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
            "--music" -> music = File(value())
            "--covers" -> covers = File(value())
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

    music?.let { file ->
        val read = try {
            MusicFile(file.readText())
        } catch (error: Exception) {
            fail("The music in ${file.name} was not read: ${error.message}")
        }
        Shelf.fill(read)
        Pictures.given = read.covers.mapNotNull { (album, cover) -> File(covers, "$cover.png").takeIf { it.isFile }?.let { album to ImageIO.read(it) } }.toMap()
        println("Music from ${file.name}: ${read.albums.size} albums, ${Pictures.given.size} of them with a cover.")
    }

    home.mkdirs()
    val clock = MadeUpClock()
    val helper = StandInHelper(identity(home), name, clock, readHandsets(home))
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

    val console = Console(helper, clock, home, everyInterface, window)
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

private val TO_THE_THOUSANDTH = DateTimeFormatter.ofPattern("HH:mm:ss.SSS", Locale.ROOT)

/** Does the commands a person types where the helper's own commands would be run, at the Mac. */
private class Console(
    private val helper: StandInHelper,
    private val clock: MadeUpClock,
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
                    if (list.isEmpty()) println("No remote is paired.")
                    for (one in list) println("${one.id}  ${one.name}  paired ${World.stamp(one.pairedAt)}")
                    println("${helper.connected()} connected.")
                }
                "forget" -> println(if (helper.forget(argument.orEmpty())) "Removed." else "No remote has that identifier.")
                "remotes" -> when (argument) {
                    "unread" -> helper.readsItsList = false
                    "read" -> helper.readsItsList = true
                    "unwritten" -> helper.writesItsList = false
                    "written" -> helper.writesItsList = true
                    else -> return say("remotes takes unread or read, unwritten or written.")
                }
                "clock" -> {
                    val number = words.getOrNull(2)?.toDoubleOrNull()
                    when (argument) {
                        "back" -> clock.setBack(number?.takeIf { it > 0 && it <= 3_600 } ?: return say("clock back needs a number of seconds, 3600 at most."))
                        "loses" -> clock.lose(number?.takeIf { it >= -1_000 && it <= 1_000 }?.toInt() ?: return say("clock loses needs a number of millionths, 1000 at most."))
                        "own" -> clock.beThisComputers()
                        else -> return say("clock takes back or loses with a number, or own.")
                    }
                }
                "cut" -> helper.cut()
                "anew", "falls" -> helper.replace(
                    if (argument == null) StandInHelper.AWAY
                    else argument.toDoubleOrNull()?.takeIf { it in 0.0..60.0 }?.let { (it * 1_000).toLong() } ?: return say("${words[0].lowercase()} needs a number of seconds, 60 at most."),
                    falls = words[0].lowercase() == "falls",
                )
                "play", "pause", "playpause", "next", "back", "previous" -> transport(words[0].lowercase(), null)
                "seek" -> transport("seek", argument?.toDoubleOrNull() ?: return say("seek needs a number of seconds."))
                "volume" -> {
                    val percent = argument?.toIntOrNull()?.takeIf { it in 0..100 } ?: return say("volume needs a number from 0 to 100.")
                    helper.change { volume = percent }
                }
                "level" -> when (argument) {
                    "own" -> helper.change { levelOfAll = null }
                    "said" -> helper.change { saysLevel = true }
                    "unsaid" -> helper.change { saysLevel = false }
                    else -> {
                        val percent = argument?.toIntOrNull()?.takeIf { it in 1..400 } ?: return say("level takes a number of percent, 1 to 400, own, said or unsaid.")
                        helper.change { levelOfAll = percent }
                    }
                }
                "master" -> when (argument) {
                    "own" -> helper.change { masterOfAll = null }
                    "said" -> helper.change { saysMaster = true }
                    "unsaid" -> helper.change { saysMaster = false }
                    else -> {
                        val numbers = words.drop(1).map { it.toDoubleOrNull() }
                        if (numbers.isEmpty() || numbers.size > 3 || null in numbers) return say("master takes one to three numbers, as -6 0.8 -2.5, or own, said or unsaid.")
                        helper.change { masterOfAll = World.Master(numbers.first()!!, numbers.getOrNull(1), numbers.getOrNull(2)) }
                    }
                }
                "shuffle" -> {
                    val on = flag(argument) ?: return say("shuffle takes on or off.")
                    helper.change { shuffle = on }
                }
                "repeat" -> when (argument) {
                    "off", "one", "all" -> helper.change { settle(); repeat = argument }
                    "kept" -> helper.change { takesRepeat = false }
                    "taken" -> helper.change { takesRepeat = true }
                    else -> return say("repeat takes off, one, all, kept or taken.")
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
                "updates" -> {
                    helper.updates = when (argument) {
                        "none" -> StandInHelper.Updates.None
                        "helper" -> StandInHelper.Updates.Helper
                        "app" -> StandInHelper.Updates.App
                        "both" -> StandInHelper.Updates.Both
                        "off" -> StandInHelper.Updates.Off
                        "down" -> StandInHelper.Updates.Down
                        "limited" -> StandInHelper.Updates.Limited
                        else -> return say("updates takes none, helper, app, both, off, down or limited.")
                    }
                    helper.releasedApp = (words.getOrNull(2) ?: StandInHelper.LATER_APP) to (words.getOrNull(3) ?: StandInHelper.LATER_APP_COMMIT)
                }
                "adding" -> when (argument) {
                    "refused" -> helper.change { addsTracks = false }
                    "taken" -> {
                        helper.libraryTakes = StandInHelper.LIBRARY_TAKES
                        helper.playlistTakes = 0L
                        helper.change { addsTracks = true }
                    }
                    "late" -> helper.libraryTakes = StandInHelper.LIBRARY_LATE
                    "unseen" -> helper.playlistTakes = StandInHelper.PLAYLIST_LATE
                    else -> return say("adding takes refused, late, unseen or taken.")
                }
                "window" -> helper.windowRefusal = when (argument) {
                    "shut" -> StandInHelper.WINDOW_SHUT
                    "withheld" -> StandInHelper.WINDOW_WITHHELD
                    "open" -> null
                    else -> return say("window takes shut, withheld or open.")
                }
                "music" -> when (argument) {
                    "quit" -> helper.change { quitMusic() }
                    "open" -> helper.change { musicRunning = true }
                    "refuse" -> helper.change { musicAllowed = false }
                    "allow" -> helper.change { musicAllowed = true }
                    "silent" -> helper.change { musicAnswers = false }
                    "answer" -> helper.change { musicAnswers = true }
                    "slips" -> {
                        val lasts = words.getOrNull(2)?.let { it.toLongOrNull()?.takeIf { long -> long in 50..60_000 } ?: return say("music slips takes a number of milliseconds, 50 to 60000.") }
                        helper.failOneLook(lasts ?: 250)
                    }
                    "stuck" -> helper.change { stick() }
                    "halts" -> {
                        val twice = words.getOrNull(2)?.let { it == "twice" || return say("music halts takes twice, or nothing.") } ?: false
                        if (!helper.haltMusic(twice)) return say("No track comes after the one Music has.")
                    }
                    "goeson" -> helper.goesOnByItself = true
                    "stays" -> helper.goesOnByItself = false
                    "keeps" -> helper.change { keepsWhatItHad = true }
                    "takes" -> helper.change { keepsWhatItHad = false }
                    "strays" -> helper.change { strays = true }
                    "arrives" -> helper.change { strays = false }
                    "opens" -> {
                        fun seconds(at: Int, unless: Long): Long? {
                            val word = words.getOrNull(at) ?: return unless
                            return word.toDoubleOrNull()?.takeIf { it in 0.0..600.0 }?.let { (it * 1_000).toLong() }
                        }
                        helper.openingTakes = seconds(2, 1_500L) ?: return say("music opens takes how many seconds until Music is there, and how many it then answers nothing, 600 at most.")
                        helper.startingTakes = seconds(3, 0L) ?: return say("music opens takes how many seconds until Music is there, and how many it then answers nothing, 600 at most.")
                        helper.macOpensMusic = true
                    }
                    "shut" -> helper.macOpensMusic = false
                    "mixed", "radio" -> helper.change {
                        handOver(World.lined(Shelf.mixed(), fromCatalog = argument == "radio"), station = argument == "radio")
                        transport("play", null)
                    }
                    else -> return say("music takes quit, open, refuse, allow, silent, answer, slips, stuck, halts, goeson, stays, keeps, takes, strays, arrives, opens, shut, mixed or radio.")
                }
                "pictures" -> when (argument) {
                    "carried" -> helper.change { carriesPictures = true }
                    "own" -> helper.change { carriesPictures = false }
                    else -> {
                        val on = flag(argument) ?: return say("pictures takes on, off, carried or own.")
                        helper.change { hasPictures = on }
                    }
                }
                "covers" -> helper.hostGivesCovers = flag(argument) ?: return say("covers takes on or off.")
                "search" -> when (argument) {
                    "down" -> helper.searchAnswers = false
                    "up" -> helper.searchAnswers = true
                    "limit" -> helper.limitSearches(words.getOrNull(2)?.toIntOrNull()?.takeIf { it in 1..600 } ?: return say("search limit needs a number of seconds, 600 at most."))
                    else -> return say("search takes down, up or limit and a number of seconds.")
                }
                "originals" -> when (argument) {
                    "late" -> helper.originalsLate(words.getOrNull(2)?.toIntOrNull()?.takeIf { it in 1..60 } ?: return say("originals late needs a number of seconds, 60 at most."))
                    "on" -> helper.originalsLate(0)
                    "off" -> helper.findsOriginals = false
                    else -> return say("originals takes on, off or late and a number of seconds.")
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
                "lyrics" -> when (argument) {
                    "timed" -> helper.words = StandInHelper.Words.Timed
                    "plain" -> helper.words = StandInHelper.Words.Plain
                    "none" -> helper.words = StandInHelper.Words.None
                    "unsung" -> helper.words = StandInHelper.Words.Unsung
                    "nobody" -> helper.words = StandInHelper.Words.Nobody
                    "down" -> {
                        helper.leftAloneFor = words.getOrNull(2)?.let { it.toIntOrNull()?.takeIf { long -> long in 1..600 } ?: return say("lyrics down takes a number of seconds, 1 to 600.") } ?: 10
                        helper.words = StandInHelper.Words.Down
                    }
                    "late" -> helper.wordsTake = words.getOrNull(2)?.toLongOrNull()?.takeIf { it in 1..60 }?.let { it * 1_000 } ?: return say("lyrics late needs a number of seconds, 60 at most.")
                    "prompt" -> helper.wordsTake = StandInHelper.WORDS_TAKE
                    "forgotten" -> helper.forgetWords()
                    else -> return say("lyrics takes timed, plain, none, unsung, down, nobody, late, prompt or forgotten.")
                }
                "helper" -> helper.answerAs(
                    StandInHelper.Built.entries.firstOrNull { it.word == argument }
                        ?: return say("helper takes ${StandInHelper.Built.entries.dropLast(1).joinToString { it.word }} or ${StandInHelper.Built.entries.last().word}."),
                )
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
                    println(helper.commit?.let { "A remote that says hello is told that the helper is from the commit $it." } ?: "A remote that says hello is not told which commit the helper is from.")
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
                "device" -> when (argument) {
                    "stays" -> helper.change { settle(); deviceStays = true }
                    "follows" -> helper.change { deviceStays = false }
                    "bits" -> when (val bits = words.getOrNull(2)?.lowercase()) {
                        "every" -> helper.change { deviceOffers = null; deviceSaysDepth = true }
                        "unsaid" -> helper.change { deviceSaysDepth = false }
                        "16", "24", "32" -> helper.change { deviceOffers = bits.toInt(); deviceSaysDepth = true }
                        else -> return say("device bits takes 16, 24, 32, every or unsaid.")
                    }
                    else -> return say("device takes stays, follows or bits.")
                }
                "match" -> when (argument) {
                    "said" -> helper.change { saysMatch = true }
                    "unsaid" -> helper.change { saysMatch = false }
                    else -> return say("match takes said or unsaid.")
                }
                "loghelper", "switcher", "switching", "room", "slider" -> {
                    val on = flag(argument) ?: return say("${words[0].lowercase()} takes on or off.")
                    helper.change {
                        when (words[0].lowercase()) {
                            "loghelper" -> logHelperRunning = on
                            "switcher" -> otherRateSwitcher = on
                            "switching" -> switchesDevice = on
                            "room" -> makesRoom = on
                            else -> sliderAllowed = on
                        }
                    }
                }
                "lag" -> helper.lag = argument?.toLongOrNull()?.takeIf { it in 0..10_000 } ?: return say("lag needs a number of milliseconds, 10000 at most.")
                "state" -> Unit
                else -> return say("There is no command ${words[0]}. help lists them.")
            }
            if (words[0].lowercase() !in setOf("help", "?", "pair", "handsets", "forget")) {
                val state = helper.change { state() }
                val now = LocalTime.now()
                val place = ((state["track"] as? JsonObject)?.get("position") as? JsonPrimitive)?.doubleOrNull
                println(describe(state) + if (words[0].lowercase() == "state" && place != null) " | %.3f s into it at %s".format(Locale.ROOT, place, now.format(TO_THE_THOUSANDTH)) else "")
            }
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
        if (!helper.readsItsList) {
            println(StandInHelper.NO_PAIRING)
            return
        }
        val to = host ?: if (everyInterface) StandInHelper.homeAddresses().firstOrNull() else "127.0.0.1"
        val pairing = helper.openPairing()
        println("A pairing is open for two minutes, for one remote.")
        println("  Digits:        ${pairing.digits.chunked(3).joinToString(" ")}")
        println("An app up to 0.3.0 takes the first six and then shows a check number.")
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
        music?.word("soundCheckLevel")?.let { line.append(", Sound Check's level $it%") }
        if (music?.word("shuffle") == "true") line.append(", shuffle on")
        music?.word("repeat")?.takeIf { it != "off" }?.let { line.append(", repeat $it") }
        if (track != null) {
            val position = (track["position"] as? JsonPrimitive)?.doubleOrNull ?: 0.0
            line.append(" | \"${track.word("title")}\" at ${position.toInt() / 60}:${(position.toInt() % 60).toString().padStart(2, '0')}")
        }
        line.append(" | ")
        line.append(if (format?.word("available") == "true") "${format.word("text") ?: "no format"} (${format.word("certainty")})" else "RateCue is not running")
        part("device")?.word("match")?.let { line.append(", the device $it") }
        part("master")?.word("loudness")?.let { line.append(", mastered at $it LUFS") }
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
        println("The kept list of remotes could not be read, so it starts empty.")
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
