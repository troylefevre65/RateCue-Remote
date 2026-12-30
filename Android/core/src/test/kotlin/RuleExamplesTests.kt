// SPDX-License-Identifier: GPL-3.0-only
package org.ratecue.remote.core

import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonElement
import kotlinx.serialization.json.JsonNull
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.buildJsonObject
import kotlinx.serialization.json.put
import java.io.File
import java.util.TimeZone
import kotlin.math.roundToLong
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertNotNull
import kotlin.test.assertTrue

/**
 * The rules held against their examples in `Protocol/rules`, which the tests of the apps for
 * Apple's devices read too: what goes into a rule, and what has to come out. So a rule that is
 * changed in one of the two apps and not in the other fails a test.
 *
 * With `-PwriteRules` each example is given what the rule gives now, and the file is written
 * anew. What comes out is then to be read before it is committed: the examples say what is right,
 * and not merely what is.
 */
class RuleExamplesTests {
    private val folder = File(System.getProperty("ratecue.rules") ?: error("ratecue.rules is not set"))
    private val writes = System.getProperty("ratecue.rules.write") == "true"

    /** Holds each example of a file against the rule it is of. Every rule has an example, and every example a rule. */
    private fun holds(name: String, more: Map<String, JsonElement> = emptyMap(), vararg rules: Pair<String, (JsonObject) -> JsonElement>) {
        val file = File(folder, "$name.json")
        val told = Json.parseToJsonElement(file.readText(Charsets.UTF_8)) as JsonObject
        val known = rules.toMap()
        val examples = assertNotNull(told.list("cases"), name).map { it as JsonObject }
        assertEquals(known.keys, examples.mapNotNull { it.text("of") }.toSet(), "$name: the rules, and what there are examples of")
        val now = examples.map { one -> one to known.getValue(one.text("of")!!)(one.part("given")!!) }
        if (writes) return write(file, told, now, more)
        for ((one, gives) in now) {
            assertTrue(Fixtures.same(one["gives"], gives), "$name: ${one["of"]} of ${one["given"]} is to give ${one["gives"]}, and gives $gives. ${one.text("why").orEmpty()}")
        }
        for ((key, value) in more) assertEquals(told[key], value, "$name: $key")
    }

    private fun write(file: File, told: JsonObject, now: List<Pair<JsonObject, JsonElement>>, more: Map<String, JsonElement>) {
        val lines = now.map { (one, gives) ->
            line(JsonObject(linkedMapOf("of" to one.getValue("of"), "given" to one.getValue("given"), "gives" to gives).also { all -> one["why"]?.let { all["why"] = it } }))
        }
        val parts = ArrayList<String>()
        for (key in listOf("rule", "about")) parts.add("  \"$key\": ${line(told.getValue(key))}")
        parts.add(lines.joinToString(",\n    ", "  \"cases\": [\n    ", "\n  ]"))
        for ((key, value) in more) {
            parts.add((value as JsonObject).entries.joinToString(",\n    ", "  \"$key\": {\n    ", "\n  }") { "${JsonPrimitive(it.key)}: ${line(it.value)}" })
        }
        file.writeText(parts.joinToString(",\n", "{\n", "\n}\n"), Charsets.UTF_8)
    }

    /** One value on one line, with a space where a reader wants one. */
    private fun line(value: JsonElement): String = when (value) {
        is JsonObject -> value.entries.joinToString(", ", "{", "}") { "${JsonPrimitive(it.key)}: ${line(it.value)}" }
        is JsonArray -> value.joinToString(", ", "[", "]", transform = ::line)
        // An accent that is a character of its own is written by its number, and so are a space and a hyphen that no line
        // is broken at. As they are, they could not be told from an accent that is not, and from any other space and hyphen.
        else -> value.toString().map { if (it.category == CharCategory.NON_SPACING_MARK || it in "\u00A0\u2011") "\\u%04x".format(it.code) else "$it" }.joinToString("")
    }

    private fun words(text: String?): JsonElement = text?.let(::JsonPrimitive) ?: JsonNull

    private fun JsonObject.state(): RemoteState = RemoteState.read(part("state")!!)!!

    /** A refusal, written as the helper's reply has it. */
    private fun JsonObject.error(): RemoteError =
        (Messages.read(JsonObject(part("error")!! + ("ok" to JsonPrimitive(false))).toString()) as Incoming.Reply).error!!

    private fun JsonObject.entry(key: String = "entry"): Entry = Entry.read(part(key)!!)!!

    private fun JsonObject.repeat(): MusicRepeat? = MusicRepeat.read(text("repeat"))

    private fun JsonObject.upNext(): UpNextListing? = part("upNext")?.let(UpNextListing::read)

    /** Where the device of an example is. An example with no day in it does not say. */
    private fun JsonObject.zone(): TimeZone = TimeZone.getTimeZone(text("zone") ?: "UTC")

    private fun JsonObject.list(): LibraryList = LibraryList.of(text("list"))!!

    private fun JsonObject.scope(): SearchScope = SearchScope.entries.first { it.wire == text("scope") }

    @Test
    fun aFormatAndATimeInWords() = holds(
        "format-words", emptyMap(),
        "rate" to { given -> words(FormatWords.rate(given.whole("hertz")!!)) },
        "format" to { given -> words(FormatWords.format(given.whole("rateHz")!!, given.whole("bitDepth"))) },
        "upNext" to { given -> words(FormatWords.upNext(given.state().next!!)) },
        "device" to { given -> words(FormatWords.device(given.state().device!!)) },
        "unbroken" to { given -> words(FormatWords.unbroken(given.text("words")!!)) },
        "parted" to { given -> words(FormatWords.parted(given.text("words")!!)) },
        "level" to { given -> words(FormatWords.level(given.state())) },
        "spoken" to { given -> words(FormatWords.spoken(given.state().format)) },
        "time" to { given -> words(FormatWords.time(given.number("seconds")!!)) },
        "timeSaid" to { given -> words(FormatWords.timeSaid(given.number("seconds")!!)) },
    )

    @Test
    fun howATrackWasMasteredAndWhatIsLeftOfItsBits() = holds(
        "loudness", emptyMap(),
        "callOut" to { given -> words(Loudness.callOut(given.state())) },
        "praises" to { given -> JsonPrimitive(Loudness.praises(given.state())) },
    )

    /** What is asked before a song is put next, as its examples have it. */
    private fun asked(asked: LouderNext.Asked?): JsonElement = asked?.let {
        buildJsonObject {
            put("title", it.title)
            put("words", it.words)
        }
    } ?: JsonNull

    @Test
    fun whatIsAskedBeforeASongIsPutNext() = holds(
        "louder-next", emptyMap(),
        "asks" to { given -> asked(LouderNext.asks(given.state())) },
        "asksAgain" to { given -> asked(LouderNext.asksAgain(LouderNext.asks(RemoteState.read(given.part("said")!!)!!)!!, given.state())) },
        "answers" to { _ -> JsonArray(listOf(LouderNext.CANCEL, LouderNext.GO_ON).map(::JsonPrimitive)) },
    )

    private fun link(link: JsonObject): Link = when (link.text("is")) {
        "idle" -> Link.Idle
        "looking" -> Link.Looking(link.whole("failures")!!, link.text("why"))
        "connected" -> Link.Connected("0.3.10")
        "removed" -> Link.Removed
        else -> Link.Unsupported(link.list("helperSpeaks")!!.mapNotNull { it.asWhole })
    }

    private fun event(event: JsonObject): PlayEvent =
        (Messages.read(JsonObject(event + ("type" to JsonPrimitive("play")) + ("request" to JsonPrimitive(7))).toString()) as Incoming.Play).event

    /** The words that never change, each under the name it has in the apps for Apple's devices: `PLAY_ASKED` is `playAsked`. */
    private fun sentences(): JsonObject = buildJsonObject {
        for (one in Says::class.java.fields.filter { it.type == String::class.java }.sortedBy { it.name }) {
            put(one.name.split('_').mapIndexed { at, part -> if (at == 0) part.lowercase() else part[0] + part.drop(1).lowercase() }.joinToString(""), one.get(null) as String)
        }
    }

    /** How much came of each kind is written by the kind's name. A search of Apple Music has the one it is for. */
    private fun searchFound(given: JsonObject): String {
        val kind = given.text("kind")
        val query = SearchWatch.Query("words", given.scope(), SearchKind.entries.firstOrNull { it.wire == kind } ?: SearchKind.Songs)
        return Says.searchFound(query, given.whole(kind ?: "songs")!!, given.whole("artists") ?: 0, given.whole("albums") ?: 0)
    }

    @Test
    fun whatTheAppSays() = holds(
        "says", mapOf("sentences" to sentences()),
        "link" to { given -> words(Says.link(link(given.part("link")!!), given.text("helper"))) },
        "noTrack" to { given -> words(Says.noTrack(given.state(), given.whole("sinceClosed")?.toLong())) },
        "noFormat" to { given -> words(Says.noFormat(given.state())) },
        "idleFormat" to { given -> words(Says.idleFormat(given.state())) },
        "level" to { given -> words(Says.level(given.state())) },
        "isAboutVolume" to { given -> JsonPrimitive(Says.isAboutVolume(given.text("notice")!!)) },
        "notice" to { given -> words(Says.notice(given.text("notice")!!, given.state())) },
        "player" to { given -> words(Says.player(given.state())) },
        "stage" to { given -> words(Says.stage(event(given.part("event")!!), given.flag("shuffled")!!)) },
        "found" to { given ->
            val at = given.part("found")?.whole("at")
            words(Says.found(if (at != null) UpNextWatch.Found.At(at) else if (given.text("found") == "missing") UpNextWatch.Found.Missing else UpNextWatch.Found.NotRead))
        },
        "comes" to { given -> words(Says.comes(given.upNext(), given.text("said"), given.repeat(), given.flag("notPaired")!!)) },
        "namedNext" to { given -> words(Says.named(UpNextLine.read(given.part("line")!!))) },
        "underNext" to { given -> words(Says.under(UpNextLine.read(given.part("line")!!))) },
        "typeIt" to { given -> words(Says.typeIt(given.text("name"))) },
        "onceTyped" to { given -> words(Says.onceTyped(given.whole("minutes"))) },
        "refused" to { given -> words(Says.refused(given.error(), if (given.text("again") == "askingAgain") Says.ASKING_AGAIN else Says.SEARCHING_AGAIN)) },
        "notNext" to { given -> words(Says.notNext(given.error())) },
        "notShuffled" to { given -> words(Says.notShuffled(given.error())) },
        "unlisted" to { given -> words(Says.unlisted(given.error())) },
        "unlistedArtist" to { given -> words(Says.unlistedArtist(given.error())) },
        "notAdded" to { given -> words(Says.notAdded(given.error())) },
        "noReleases" to { given -> words(Says.noReleases(given.error())) },
        "unanswered" to { given -> words(Says.unanswered(given.flag("connected")!!)) },
        "staysFor" to { given -> JsonPrimitive(Says.staysFor(given.text("words")!!)) },
        "toSearch" to { given -> words(Says.toSearch(given.scope())) },
        "nothingFound" to { given ->
            val kind = SearchKind.entries.first { it.wire == given.text("kind") }
            words(Says.nothingFound(given.text("text")!!, given.scope(), kind, given.flag("everyKind")!!, given.flag("originals") == true))
        },
        "whose" to { given -> words(Says.whose(given.text("artist").orEmpty(), Edition.of(given.text("edition"))).ifEmpty { null }) },
        "named" to { given -> words(Says.named(given.entry())) },
        "under" to { given -> words(Says.under(given.entry())) },
        "beside" to { given -> words(Says.beside(given.entry())) },
        "unplayable" to { given -> words(Says.unplayable(given.entry())) },
        "goesPast" to { given -> words(Says.goesPast(given.entry())) },
        "listed" to { given -> words(Says.listed(given.list(), given.whole("count")!!)) },
        "searchFound" to { given -> words(searchFound(given).ifEmpty { null }) },
        "position" to { given -> words(Says.position(given.number("at"), given.number("duration")).ifEmpty { null }) },
        "nothingListed" to { given -> words(Says.nothingListed(given.list(), given.flag("narrowed")!!)) },
        "cameShort" to { given -> words(Says.cameShort(given.whole("came")!!, given.whole("counted"))) },
        "added" to { given -> words(Says.added(given.entry("playlist"), given.flag("toLibrary")!!)) },
        "underHome" to { given -> words(Says.under(HomeLine.read(given.part("line")!!)!!)) },
        "released" to { given -> words(Says.released(Releases.Release.read(given.part("release")!!)!!, given.zone())) },
        "helperRelease" to { given -> words(Says.helperRelease(Releases.read(given.part("updates")!!), given.zone())) },
    )

    private fun row(row: UpNextRow): JsonElement = buildJsonObject {
        when (row) {
            is UpNextRow.Note -> put("note", row.words)
            is UpNextRow.Title -> title(row.title, row.reason)
            is UpNextRow.Line -> put("line", row.line.title)
            is UpNextRow.Last -> put("last", row.words)
        }
    }

    private fun kotlinx.serialization.json.JsonObjectBuilder.title(title: String, reason: String?) {
        put("title", title)
        if (reason != null) put("reason", reason)
    }

    private fun shown(passcode: JsonObject): PasscodeWatch.Shown = when (passcode.text("is")) {
        "none" -> PasscodeWatch.Shown.None
        "asked" -> PasscodeWatch.Shown.Asked
        "digits" -> PasscodeWatch.Shown.Digits(passcode.text("digits")!!, passcode.text("name"), passcode.whole("minutes"))
        "ranOut" -> PasscodeWatch.Shown.RanOut
        else -> PasscodeWatch.Shown.Failed(passcode.text("words")!!)
    }

    @Test
    fun thePageOfUpNext() = holds(
        "up-next-page", emptyMap(),
        "rows" to { given -> JsonArray(UpNextPage.rows(given.upNext(), given.repeat()).map(::row)) },
        "instead" to { given ->
            UpNextPage.instead(given.upNext(), given.text("said"), given.repeat(), given.part("passcode")?.let(::shown))?.let { stands ->
                buildJsonObject {
                    put("words", stands.words)
                    stands.digits?.let { put("digits", it) }
                    stands.after?.let { put("after", it) }
                    stands.offer?.let { put("offer", it) }
                }
            } ?: JsonNull
        },
        "place" to { given -> given.upNext()!!.place(given.text("title")!!, given.text("artist")!!)?.let(::JsonPrimitive) ?: JsonNull },
    )

    private fun row(row: StartRow): JsonElement = buildJsonObject {
        when (row) {
            is StartRow.Note -> put("note", row.words)
            is StartRow.Title -> title(row.title, row.reason)
            is StartRow.Line -> put("line", row.line.title)
            is StartRow.Own -> put("own", row.playlist.title)
            is StartRow.Last -> {
                put("last", row.words)
                put("asks", row.asks)
            }
        }
    }

    @Test
    fun theStartPage() = holds(
        "start-page", emptyMap(),
        "rows" to { given ->
            JsonArray(
                StartPage.rows(
                    given.part("home")?.let(HomeListing::read),
                    Entry.list(given, "playlists")!!,
                    given.text("playlistsTitle")!!,
                    given.text("why"),
                    given.flag("asks")!!,
                ).map(::row),
            )
        },
        "wait" to { given ->
            fun time(key: String): Long? = given.whole(key)?.toLong()
            StartAsking.wait(given.flag("have")!!, time("age"), time("sinceHello"), time("sinceCommand"), given.flag("busy")!!)?.let(::JsonPrimitive) ?: JsonNull
        },
    )

    private fun room(room: Arrangement.Room): JsonObject = buildJsonObject {
        put("wide", room.wide)
        put("high", room.high)
        put("sideways", room.sideways)
    }

    @Test
    fun howAWindowIsShared() = holds(
        "arrangement", emptyMap(),
        "of" to { given ->
            val shared = Arrangement.of(given.whole("wide")!!, given.whole("high")!!)
            buildJsonObject {
                put("kind", shared.kind.name.replaceFirstChar(Char::lowercase))
                put("library", room(shared.library))
                put("playing", room(shared.playing))
            }
        },
        "isTablet" to { given -> JsonPrimitive(Arrangement.isTablet(given.whole("shorterSide")!!)) },
    )

    private fun color(written: String): Int = written.removePrefix("#").toLong(16).toInt()

    private fun written(color: Int): JsonElement = JsonPrimitive("#%08X".format(color))

    @Test
    fun theColorBehindThePicture() = holds(
        "backdrop", emptyMap(),
        "tint" to { given ->
            Backdrop.tint(given.list("points")!!.map { color(it.asText!!) }.toIntArray(), given.flag("light")!!)?.let(::written) ?: JsonNull
        },
        "lightness" to { given -> JsonPrimitive((Backdrop.lightness(color(given.text("color")!!)) * 1_000_000).roundToLong() / 1_000_000.0) },
        "between" to { given -> written(Backdrop.between(color(given.text("from")!!), color(given.text("to")!!), given.number("part")!!)) },
    )

    @Test
    fun aPositionThatWasLetGo() = holds(
        "seek-watch", emptyMap(),
        "holds" to { given ->
            JsonPrimitive(SeekWatch.holds(given.number("to")!!, given.whole("since")!!.toLong(), given.whole("answered")?.toLong(), given.number("position")))
        },
    )

    @Test
    fun whatTheHelpersClockReads() = holds(
        "helper-clock", emptyMap(),
        "reads" to { given ->
            val clock = HelperClock()
            for (state in given.list("states")!!.map { it as JsonObject }) clock.saw(state.whole("made")!!.toLong(), state.whole("came")!!.toLong())
            JsonPrimitive(clock.millis(given.whole("tick")!!.toLong()))
        },
    )

    @Test
    fun whatStaysOnShow() = holds(
        "state-watch", emptyMap(),
        "stays" to { given ->
            JsonPrimitive(StateWatch.stays(given.part("shown")?.let(RemoteState::read), given.part("came")?.let(RemoteState::read), given.whole("since")!!.toLong()))
        },
    )

    @Test
    fun aDeviceThatDoesNotHaveTheTracksFormat() = holds(
        "device-watch", emptyMap(),
        "shown" to { given ->
            val since = given.whole("since")!!.toLong()
            DeviceWatch.shown(
                given.part("state")?.let(RemoteState::read),
                DeviceWays.read(given.part("ways")?.text("differs"), given.part("ways")?.text("onPurpose")),
                since,
                stood = given.whole("stood")?.toLong() ?: since,
                up = given.whole("up")?.toLong(),
                away = given.text("away"),
                open = given.flag("open") ?: false,
                lasts = given.whole("lasts")?.toLong() ?: DeviceWatch.LASTS,
            )?.let { shown ->
                buildJsonObject {
                    put("mark", shown.mark.wire)
                    shown.notice?.let { put("notice", it) }
                }
            } ?: JsonNull
        },
        "staysAway" to { given -> JsonPrimitive(DeviceWatch.staysAway(given.part("state")?.let(RemoteState::read), DeviceMatch.read(given.text("of"))!!)) },
        "behindTheTap" to { given ->
            DeviceWatch.behindTheTap(given.state(), given.flag("noticed")!!)?.let { said ->
                buildJsonObject {
                    said.format?.let { put("format", it) }
                    said.match?.let { put("match", it) }
                }
            } ?: JsonNull
        },
    )

    /** Each example is a run of things that happen, and what is so after them. */
    @Test
    fun whatPlaysShownAlone() = holds(
        "presentation-watch", emptyMap(),
        "after" to { given ->
            val timer = FakeTimer()
            var free = true
            val watch = PresentationWatch(timer, mayBegin = { free }, changed = {})
            for (step in given.list("steps")!!.map { it as JsonObject }) {
                val (what, how) = step.entries.single()
                when (what) {
                    "on" -> watch.isOn = step.flag(what)!!
                    "music" -> watch.music(plays = how.asText == "plays", hasTrack = how.asText != "none")
                    "touched" -> watch.touched()
                    "reads" -> watch.reads = step.flag(what)!!
                    "held" -> watch.isHeld = step.flag(what)!!
                    "free" -> free = step.flag(what)!!
                    "pass" -> timer.pass(step.whole(what)!!.toLong())
                    else -> error("No step is called $what.")
                }
            }
            buildJsonObject {
                put("keepsOn", watch.keepsOn)
                put("isAlone", watch.isAlone)
            }
        },
    )

    /** Each example is a run of things that happen, and then a finger that comes down. */
    @Test
    fun whichTapIsTheSecondHalfOfTheOneBefore() = holds(
        "second-tap", emptyMap(),
        "isSecond" to { given -> JsonPrimitive(given.taps().isSecond(given.number("x")!!.toFloat(), given.number("y")!!.toFloat(), given.whole("at")!!.toLong())) },
        "turns" to { given -> JsonPrimitive(given.taps().turns(SecondTap.Mark.Player, given.whole("at")!!.toLong())) },
    )

    /** The rule for the second tap, once it was told of these steps. */
    private fun JsonObject.taps(): SecondTap {
        val taps = SecondTap(near = SecondTap.NEAR.toFloat())
        var last = 0L
        for (step in list("steps")!!.map { it as JsonObject }) {
            when (val what = step.keys.single()) {
                "tapped" -> step.part(what)!!.let {
                    last = it.whole("at")!!.toLong()
                    taps.tapped(it.number("x")!!.toFloat(), it.number("y")!!.toFloat(), last)
                }
                "opens" -> taps.opens()
                "arrives" -> taps.arrives(step.whole(what)!!.toLong())
                "covered" -> taps.covered(step.whole(what)!!.toLong())
                "uncovered" -> step.part(what)!!.let { taps.uncovered(from = it.number("from")!!.toFloat(), at = it.whole("at")!!.toLong()) }
                "changed" -> step.part(what)!!.let { place ->
                    val (left, top, right, bottom) = listOf("left", "top", "right", "bottom").map { place.number(it)!!.toFloat() }
                    taps.changed(left, top, right, bottom, at = place.whole("at")!!.toLong())
                }
                "came" -> taps.came(step.whole(what)!!.toLong())
                "did" -> taps.did(step.whole(what)!!.toLong())
                "turns" -> taps.turns(SecondTap.Mark.Player, last)
                "turned" -> taps.turned(SecondTap.Mark.Player, step.whole(what)!!.toLong())
                "turnedToPause" -> taps.turned(SecondTap.Mark.Player, step.whole(what)!!.toLong(), toPause = true)
                "kept" -> taps.kept(step.whole(what)!!.toLong())
                else -> error("No step is called $what.")
            }
        }
        return taps
    }

    @Test
    fun whichLineIsTheOneThatPlays() = holds(
        "playing-line", emptyMap(),
        "isPlaying" to { given -> JsonPrimitive(given.entry().isPlaying(given.state().track)) },
    )

    /** The helper's tests read these examples too: it shows the digits that the app is to know it by. */
    @Test
    fun whatTheTypedDigitsSay() = holds(
        "typed-code", emptyMap(),
        "digits" to { given -> JsonPrimitive(TypedCode(given.text("code")!!, given.certificate()).digits) },
        "typed" to { given ->
            TypedCode.read(given.text("text")!!)?.let { typed ->
                buildJsonObject {
                    put("code", typed.code)
                    put("namesTheHelper", typed.namesTheHelper)
                }
            } ?: JsonNull
        },
        "fits" to { given -> JsonPrimitive(TypedCode.read(given.text("text")!!)!!.fits(given.certificate())) },
    )

    private fun JsonObject.certificate(): Fingerprint = Fingerprint.parse(text("certificate")!!)!!

    @Test
    fun whereAnAddressIs() = holds(
        "home-network", emptyMap(),
        "scope" to { given -> words(HomeNetwork.scope(given.text("address")!!)?.name?.replaceFirstChar(Char::lowercase)) },
    )
}
