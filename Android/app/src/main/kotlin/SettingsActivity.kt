// SPDX-License-Identifier: GPL-3.0-only
package org.ratecue.remote

import android.app.AlertDialog
import android.content.Intent
import android.os.Bundle
import android.text.format.DateUtils
import android.view.View
import android.view.ViewTreeObserver
import android.widget.Button
import android.widget.LinearLayout
import android.widget.RadioGroup
import android.widget.ScrollView
import android.widget.Switch
import android.widget.TextView
import org.ratecue.remote.core.DeviceMatch
import org.ratecue.remote.core.DeviceWay
import org.ratecue.remote.core.FormatWords
import org.ratecue.remote.core.Link
import org.ratecue.remote.core.LyricsWatch
import org.ratecue.remote.core.Says
import org.ratecue.remote.core.Wire
import java.text.ParseException
import java.text.SimpleDateFormat
import java.util.Locale
import java.util.TimeZone

/**
 * Settings: the helper this remote is paired with, the state of each piece, and the few things
 * there are to choose.
 *
 * The state of a piece is what the helper last said of it while connected. Not connected, the
 * screen says that it does not know, and shows nothing from before.
 */
class SettingsActivity : PresentingActivity() {
    private lateinit var link: TextView
    private lateinit var rows: LinearLayout
    private lateinit var pair: Button
    private lateinit var forget: Button
    private lateinit var updatePage: Button
    private lateinit var updatesNow: Button
    private lateinit var scroll: ScrollView
    private var shown: List<Pair<String?, String>>? = null

    /** How far down the reader left the list, from when its lines are made anew until a finger moves it. */
    private var place: Int? = null

    /** From when the lines are made anew until they are laid out, and the list is at that place again. */
    private var settling = false

    /** The page of a newer app, while one is released. */
    private var newerApp: String? = null

    /** That page's address, once a tap has found nothing on this device that opens it. */
    private var notOpened: String? = null
    private val question = Question(this)

    override fun onCreate(savedInstanceState: Bundle?) {
        dress()
        super.onCreate(savedInstanceState)
        setContentView(R.layout.settings)
        findViewById<View>(R.id.leave).setOnClickListener { finish() }
        link = findViewById(R.id.link)
        scroll = findViewById(R.id.scroll)
        place = savedInstanceState?.getInt(PLACE)
        scroll.setOnScrollChangeListener { _, _, _, _, _ -> if (!settling) place = null }
        rows = findViewById(R.id.rows)
        pair = findViewById(R.id.pair)
        forget = findViewById(R.id.forget)
        updatePage = findViewById(R.id.update_page)
        updatePage.setOnClickListener { newerApp?.let(::open) }
        updatesNow = findViewById(R.id.updates_now)
        // The helper looks at the releases again, where it has not just done so. Nothing is fetched or installed.
        updatesNow.setOnClickListener { controller.wantReleases(fresh = true) }

        val options = controller.options
        val keepOn = findViewById<Switch>(R.id.keep_screen_on)
        keepOn.isChecked = options.keepScreenOn
        keepOn.setOnCheckedChangeListener { _, on ->
            options.keepScreenOn = on
            changed()
        }
        val presentation = findViewById<Switch>(R.id.presentation)
        presentation.isChecked = controller.presentationOn
        presentation.setOnCheckedChangeListener { _, on ->
            controller.presentationOn = on
            changed()
        }
        lyrics()
        val look = findViewById<RadioGroup>(R.id.look)
        look.check(if (options.light) R.id.look_light else R.id.look_dark)
        look.setOnCheckedChangeListener { _, id ->
            val light = id == R.id.look_light
            if (light != options.light) {
                options.light = light
                recreate()
            }
        }
        // What a tap on a row lights up is cut off by the card's round corners.
        findViewById<View>(R.id.ways).clipToOutline = true
        for ((row, device) in listOf(R.id.way_differs to DeviceMatch.Differs, R.id.way_on_purpose to DeviceMatch.OnPurpose)) way(findViewById(row), device)
        pair.setOnClickListener { startActivity(Intent(this, PairActivity::class.java)) }
        forget.setOnClickListener { offerToForget() }
    }

    /** Whether the Mac may ask LRCLIB for the words of what plays, for this device. A tablet alone has a page with them, and a phone has no such switch. */
    private fun lyrics() {
        val option = findViewById<Switch>(R.id.lyrics_option)
        val note = findViewById<TextView>(R.id.lyrics_note)
        for (view in listOf<View>(findViewById(R.id.lyrics_card), note)) view.visibility = if (onTablet) View.VISIBLE else View.GONE
        note.text = LyricsWatch.OF_THE_SWITCH
        option.isChecked = controller.lyricsFromLRCLIB
        option.setOnCheckedChangeListener { _, on -> controller.lyricsFromLRCLIB = on }
    }

    /** One of the two kinds of a device that does not have the track's format, and what was chosen to be seen of it. */
    private fun way(row: View, device: DeviceMatch) {
        val name = getString(named(device))
        val chosen = getString(named(controller.deviceWays.of(device)))
        row.findViewById<TextView>(R.id.way_name).text = name
        row.findViewById<TextView>(R.id.way_chosen).text = chosen
        row.contentDescription = getString(R.string.row_spoken, name, chosen)
        row.accessibilityDelegate = Taps(R.string.way_choose)
        row.setOnClickListener { offerWays(device) }
    }

    private fun named(device: DeviceMatch): Int = if (device == DeviceMatch.OnPurpose) R.string.way_on_purpose else R.string.way_differs

    private fun named(way: DeviceWay): Int = when (way) {
        DeviceWay.Stays -> R.string.way_stays
        DeviceWay.Passes -> R.string.way_passes
        DeviceWay.Mark -> R.string.way_mark
        DeviceWay.Nothing -> R.string.way_nothing
    }

    /** Lists what can be seen of such a device. The one that is chosen counts at once, and closes the list. */
    private fun offerWays(device: DeviceMatch) {
        val ways = DeviceWay.entries
        val dialog = AlertDialog.Builder(this)
            .setTitle(named(device))
            .setSingleChoiceItems(ways.map { getString(named(it)) }.toTypedArray(), ways.indexOf(controller.deviceWays.of(device))) { _, at ->
                controller.deviceWays = controller.deviceWays.with(device, ways[at])
                way(findViewById(if (device == DeviceMatch.OnPurpose) R.id.way_on_purpose else R.id.way_differs), device)
                question.close()
            }
            .setNegativeButton(R.string.cancel, null)
            .create()
        question.ask(Question.Of.Way(device), dialog)
    }

    /** Opens the page of the newer app. An old device kept as a remote may have no browser left: the address is said then, to be opened elsewhere. */
    private fun open(page: String) {
        if (browse(page)) return
        notOpened = page
        changed()
    }

    private fun offerToForget() {
        val paired = controller.pairing ?: return
        val dialog = AlertDialog.Builder(this)
            .setTitle(R.string.forget_title)
            .setMessage(getString(R.string.forget_text, paired.helper.ifBlank { getString(R.string.settings_helper) }))
            .setNegativeButton(R.string.cancel, null)
            .setPositiveButton(R.string.forget_do) { _, _ -> controller.forget() }
            .create()
        question.ask(Question.Of.Forgetting, dialog, carefully = true)
    }

    /**
     * Keeps the reader's place while the lines are made anew. With the connection lost for a
     * moment, as after a page in the browser, the list is a short one until the helper's state is
     * there again, and is then further up than it was left.
     */
    private fun keepPlace() {
        if (settling) return
        settling = true
        if (place == null) place = scroll.scrollY
        scroll.viewTreeObserver.addOnPreDrawListener(object : ViewTreeObserver.OnPreDrawListener {
            override fun onPreDraw(): Boolean {
                scroll.viewTreeObserver.removeOnPreDrawListener(this)
                place?.let { scroll.scrollTo(0, it) }
                settling = false
                return true
            }
        })
    }

    override fun onSaveInstanceState(outState: Bundle) {
        super.onSaveInstanceState(outState)
        outState.putInt(PLACE, place ?: scroll.scrollY)
    }

    override fun onRetainNonConfigurationInstance(): Any? = question.turned

    override fun onStart() {
        super.onStart()
        controller.watch(this)
        controller.shown()
        // What is released is asked for as this screen comes, and is said on no other.
        controller.settingsShown(true)
        changed()
        // It was open as the device was turned. Android keeps this until the screen is in front, and no longer.
        when (val again = lastNonConfigurationInstance) {
            Question.Of.Forgetting -> offerToForget()
            is Question.Of.Way -> offerWays(again.device)
        }
    }

    override fun onStop() {
        super.onStop()
        question.hidden()
        controller.settingsShown(false)
        controller.unwatch(this)
        controller.hidden()
    }

    override val reads: Boolean get() = true

    override fun update() {
        val controller = controller
        val paired = controller.pairing
        val state = controller.state
        val connection = controller.link
        val unknown = getString(R.string.value_unknown)
        val dash = getString(R.string.value_dash)

        // Read out when it changes, and not as the screen comes with it.
        link.say(if (paired == null) getString(R.string.not_paired_title) else Says.link(connection, paired.helper), news = shown != null)
        pair.setText(if (paired == null) R.string.pair else R.string.pair_other)
        forget.visibility = if (paired == null) View.GONE else View.VISIBLE

        // A heading has no label. Every other line is a label and what is so.
        val lines = ArrayList<Pair<String?, String>>()
        fun heading(words: Int) = lines.add(null to getString(words))
        fun line(label: Int, value: String) = lines.add(getString(label) to value)

        // Which app this is comes first: it is what is asked for first when something is amiss, and what tells an
        // update that was installed from one that was not.
        heading(R.string.settings_app)
        line(R.string.row_version, "${BuildConfig.VERSION_NAME} (${BuildConfig.VERSION_CODE})")
        // The commit the build was made from, as the helper says its own: it tells two builds of one version apart, and it
        // is what a check for a newer app would go by.
        line(
            R.string.row_commit,
            when {
                BuildConfig.COMMIT.isEmpty() -> getString(R.string.value_commit_unknown)
                BuildConfig.COMMIT_CHANGED -> getString(R.string.value_commit_changed, BuildConfig.COMMIT)
                else -> BuildConfig.COMMIT
            },
        )
        line(R.string.row_protocol, Wire.VERSION.toString())

        heading(R.string.settings_helper)
        if (paired == null) {
            line(R.string.row_paired_with, getString(R.string.value_not_paired))
        } else {
            line(R.string.row_paired_with, paired.helper.ifBlank { dash })
            line(R.string.row_helper_version, (connection as? Link.Connected)?.helperVersion?.ifBlank { dash } ?: unknown)
            // Each released helper has a version of its own since Dec 24, 2026. Every one released before says 0.2.0, and the
            // commit tells those apart. It is shown when the helper's build wrote it down.
            line(R.string.row_helper_commit, (connection as? Link.Connected)?.let { it.helperCommit ?: getString(R.string.value_not_said) } ?: unknown)
            line(R.string.row_address, controller.address ?: "${paired.host}:${paired.port}")
            // The digits the helper advertises itself by: the first sixteen of its certificate's SHA-256.
            line(R.string.row_certificate, paired.certificate.id.chunked(4).joinToString(" "))
            line(R.string.row_name, "${paired.handsetName.ifBlank { dash }} (${paired.handsetId.ifBlank { dash }})")
        }

        heading(R.string.settings_music)
        if (state == null) {
            line(R.string.row_music, unknown)
        } else {
            line(R.string.row_music, Says.player(state))
            line(R.string.row_volume, state.music.volume?.let { "$it%" } ?: dash)
            // At 100 too, where Now Playing has nothing of it. With a RateCue or a helper that does not say there is no such line.
            state.music.soundCheckLevel?.let { line(R.string.row_level, "$it%") }
            line(R.string.row_track, state.track?.let { listOf(it.title, it.artist).filter(String::isNotBlank).joinToString(" — ") } ?: getString(R.string.value_none))
        }

        heading(R.string.settings_ratecue)
        when {
            state == null -> line(R.string.row_ratecue, unknown)
            !state.format.available -> line(R.string.row_ratecue, getString(R.string.value_not_reporting))
            else -> {
                line(R.string.row_ratecue, getString(R.string.value_reporting))
                // RateCue's own words, as they came.
                line(R.string.row_format, state.format.text ?: dash)
                line(R.string.row_certainty, state.format.certainty ?: dash)
                line(R.string.row_next, state.next?.let(FormatWords::upNext) ?: getString(R.string.value_none))
                line(R.string.row_device, state.device?.let(FormatWords::device) ?: getString(R.string.value_none))
                // Whether that is the track's, in RateCue's words. With a RateCue or a helper that does not say there is no such line.
                state.device?.matchText?.let { line(R.string.row_match, it) }
                state.device?.let { line(R.string.row_switching, getString(if (it.switching) R.string.value_yes else R.string.value_no)) }
            }
        }

        // What is said above, of Music and of RateCue, is not said again here. That Music went on after a track it did not play is nothing amiss.
        val stands = state?.standstill?.takeIf { !it.over }?.text
        val noted = if (state == null) emptyList() else listOfNotNull(stands) + state.notices.mapNotNull { Says.notice(it, state) }
        if (noted.isNotEmpty()) {
            heading(R.string.settings_notices)
            for (words in noted) lines.add("" to words)
        }

        // What is released, as the helper found it. A release that is out is no fault, and each line here is a plain one.
        // A helper built before the check has no such lines, and no row that looks now.
        val asksReleases = paired != null && connection is Link.Connected && !controller.releasesUnknown
        // A build whose files were changed since its commit is not that commit's build, and is held against none.
        val builtFrom = if (BuildConfig.COMMIT_CHANGED) "" else BuildConfig.COMMIT
        newerApp = if (asksReleases) controller.releases?.newerAppPage(BuildConfig.VERSION_NAME, builtFrom) else null
        if (asksReleases) {
            val releases = controller.releases
            val told = ArrayList<Pair<String?, String>>()
            if (releases != null) {
                told.add(getString(R.string.row_update_helper) to Says.helperRelease(releases))
                told.add(getString(R.string.row_update_app) to Says.appRelease(releases, BuildConfig.VERSION_NAME, builtFrom))
                newerApp?.takeIf { it == notOpened }?.let { told.add(getString(R.string.row_update_page) to getString(R.string.update_page_not_opened, it)) }
                lookedAt(releases.lookedAt)?.let { told.add(getString(R.string.row_update_looked) to it) }
            }
            // Why there is nothing to say, in the helper's words, or that the helper is being asked.
            (controller.releasesSaid ?: Says.ASKING.takeIf { controller.releasesAsking && releases == null })?.let {
                told.add(getString(R.string.row_update_check) to it)
            }
            if (told.isNotEmpty()) {
                heading(R.string.settings_updates)
                lines.addAll(told)
            }
        }
        val opens = if (newerApp != null) View.VISIBLE else View.GONE
        val looks = if (asksReleases) View.VISIBLE else View.GONE
        if (lines != shown || updatePage.visibility != opens || updatesNow.visibility != looks) keepPlace()
        updatePage.visibility = opens
        updatesNow.visibility = looks
        updatesNow.isEnabled = !controller.releasesAsking
        updatesNow.alpha = if (controller.releasesAsking) 0.5f else 1f

        if (lines == shown) return
        shown = lines
        rows.removeAllViews()
        val density = resources.displayMetrics.density
        val side = (16 * density).toInt()
        // Each heading is over a card, and the lines under it are the card's rows.
        var card: LinearLayout = rows
        for ((label, value) in lines) {
            if (label == null) {
                val heading = TextView(this, null, 0, R.style.Remote_Heading)
                heading.text = value
                heading.setPadding(side, heading.paddingTop, side, heading.paddingBottom)
                rows.addView(heading)
                card = LinearLayout(this)
                card.orientation = LinearLayout.VERTICAL
                card.setBackgroundResource(R.drawable.bg_card)
                rows.addView(card)
                continue
            }
            if (card.childCount > 0) {
                // A hair's line between two rows, from where their words begin.
                val line = View(this)
                line.setBackgroundColor(color(R.attr.remoteTextDim) and 0x00FFFFFF or 0x30000000)
                val place = LinearLayout.LayoutParams(LinearLayout.LayoutParams.MATCH_PARENT, 1)
                place.marginStart = side
                card.addView(line, place)
            }
            // Read out as one thing: the label, then what is so.
            val row = LinearLayout(this)
            row.orientation = LinearLayout.VERTICAL
            row.isFocusable = true
            row.setPadding(side, (9 * density).toInt(), side, (10 * density).toInt())
            row.contentDescription = if (label.isEmpty()) value else getString(R.string.row_spoken, label, value)
            if (label.isNotEmpty()) {
                val name = TextView(this)
                name.text = label
                name.textSize = 14f
                name.setTextColor(color(R.attr.remoteTextDim))
                row.addView(name)
            }
            val what = FormatLine(this)
            what.words = value
            what.textSize = 17f
            what.setTextColor(color(if (label.isEmpty()) R.attr.remoteWarning else R.attr.remoteText))
            row.addView(what)
            card.addView(row)
        }
    }

    /** When the helper last looked at the releases, in this phone's own time and words. Null for a time that cannot be read. */
    private fun lookedAt(time: String?): String? {
        val written = time ?: return null
        // The helper writes the time in UTC, with or without parts of a second.
        for (pattern in listOf("yyyy-MM-dd'T'HH:mm:ss.SSS'Z'", "yyyy-MM-dd'T'HH:mm:ss'Z'")) {
            val reader = SimpleDateFormat(pattern, Locale.US)
            reader.timeZone = TimeZone.getTimeZone("UTC")
            reader.isLenient = false
            val at = try {
                reader.parse(written)
            } catch (_: ParseException) {
                null
            } ?: continue
            return DateUtils.formatDateTime(this, at.time, DateUtils.FORMAT_SHOW_DATE or DateUtils.FORMAT_SHOW_TIME or DateUtils.FORMAT_ABBREV_MONTH)
        }
        return null
    }

    private companion object {
        const val PLACE = "place"
    }
}
