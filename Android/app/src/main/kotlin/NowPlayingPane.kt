// SPDX-License-Identifier: GPL-3.0-only
package org.ratecue.remote

import android.app.Activity
import android.animation.ValueAnimator
import android.app.AlertDialog
import android.content.Intent
import android.content.res.ColorStateList
import android.graphics.Bitmap
import android.graphics.drawable.Drawable
import android.graphics.drawable.GradientDrawable
import android.os.Bundle
import android.text.SpannableStringBuilder
import android.text.Spanned
import android.text.style.ForegroundColorSpan
import android.transition.ChangeBounds
import android.transition.TransitionManager
import android.view.Gravity
import android.view.LayoutInflater
import android.view.View
import android.view.ViewGroup
import android.widget.ArrayAdapter
import android.widget.Button
import android.widget.ImageButton
import android.widget.ImageView
import android.widget.LinearLayout
import android.widget.SeekBar
import android.widget.TextView
import org.ratecue.remote.core.Backdrop
import org.ratecue.remote.core.DeviceMatch
import org.ratecue.remote.core.DeviceWatch
import org.ratecue.remote.core.Entry
import org.ratecue.remote.core.FormatWords
import org.ratecue.remote.core.Link
import org.ratecue.remote.core.MusicRepeat
import org.ratecue.remote.core.Player
import org.ratecue.remote.core.RemoteState
import org.ratecue.remote.core.Says
import org.ratecue.remote.core.Timer
import org.ratecue.remote.core.TransportAction
import kotlin.math.roundToInt

/**
 * Now Playing: what Music plays, the transport controls, and the format as RateCue reports it.
 *
 * Whatever is on this screen came from the helper while it was connected. When the connection is
 * lost the track, the controls and the format go, and the line at the top says what is happening.
 * The app works no format out and remembers none.
 *
 * Beside the format are Music's shuffle and its repeat, each as the helper last read it. A tap on
 * one asks the helper to change it, and the mark changes when the helper says that Music's
 * setting has. The picture swept to the left goes on to the next track, and swept to the right
 * goes to the one before. The ground behind it all takes its color from the picture.
 *
 * A tap on the picture takes the transport away and puts the accessory functions in its place,
 * and another tap brings the transport back. The owner asked for that on Dec 24, 2026, so that
 * the star takes no room from the controls. The star is the first of those functions: whether
 * the track is a favorite in Music, as the helper last read it. A tap on it asks the helper to
 * mark the track or to take the mark off, which is the one thing the app changes in the
 * listener's library. The star is filled when the helper's state says that Music's mark is.
 *
 * Beside the star is Add to playlist, which the owner asked for the same day. A tap on it lists
 * the listener's playlists that take a track, as the helper names them, and a tap on one asks the
 * helper to add the track that plays to it. That is the second thing the app changes in the
 * listener's library. The list is of the track it was opened for, and goes when that track does.
 *
 * What comes after the playing track is named in a line, and a tap on that line puts Up Next in
 * the picture's place: see [UpNextPanel]. Another tap, or Back, gives the picture its place again.
 *
 * With no track the picture's place says why there is none. Where that is that Music is not open
 * on the Mac, it has the button that opens it: [MusicOpener].
 *
 * A device that does not have the track's format is seen without a tap, in the way the listener
 * chose in Settings: by a notice that stays or slides away, by a mark at the format alone, or not
 * at all. The owner asked for the choice on Dec 27, 2026. [DeviceWatch] has when each is there.
 *
 * Where Music came to a track and did not play it, the helper says so in its own words, and they
 * are here for as long as it does. They say why it is silent, and what play does now.
 *
 * With `beside` it stands beside the library in a tablet's window, which has a line over the two
 * with the state of the connection and the way to Settings. What is becoming of a choice is then
 * said beside it, where the choice was made. `behind` is the view whose ground takes the
 * picture's color: the pane's own, or the whole of that window.
 */
class NowPlayingPane(
    activity: Activity,
    root: View,
    moves: Moves,
    private val beside: Boolean = false,
    private val behind: View = root,
    saved: Bundle? = null,
    private val stepsChanged: () -> Unit,
) : Pane(activity, root) {
    private val link: TextView = findViewById(R.id.link)
    private val library: View = findViewById(R.id.library)
    private val said: TextView = findViewById(R.id.said)
    private val choice: TextView = findViewById(R.id.choice)
    private val playing: View = findViewById(R.id.playing)
    private val unpaired: View = findViewById(R.id.unpaired)
    private val unpairedTitle: TextView = findViewById(R.id.unpaired_title)
    private val unpairedText: TextView = findViewById(R.id.unpaired_text)
    private val pair: Button = findViewById(R.id.pair)
    private val artwork: ImageView = findViewById(R.id.artwork)
    private val noTrack: View = findViewById(R.id.no_track)
    private val nothing: TextView = findViewById(R.id.nothing)
    private val opener = MusicOpener(findViewById(R.id.open_music), then = nothing, controller)
    private val title: TextView = findViewById(R.id.title)
    private val byline: TextView = findViewById(R.id.byline)
    private val position: SeekBar = findViewById(R.id.position)
    private val elapsed: TextView = findViewById(R.id.elapsed)
    private val length: TextView = findViewById(R.id.length)
    private val back: ImageButton = findViewById(R.id.back)
    private val play: ImageButton = findViewById(R.id.play)
    private val next: ImageButton = findViewById(R.id.next)
    private val shuffleMark: ImageButton = findViewById(R.id.shuffle)
    private val repeatMark: ImageButton = findViewById(R.id.repeat)
    private val transport: View = findViewById(R.id.transport)
    private val accessories: View = findViewById(R.id.accessories)
    private val star: ImageButton = findViewById(R.id.star)
    private val starWords: TextView = findViewById(R.id.star_words)
    private val add: ImageButton = findViewById(R.id.add)
    private val addWords: TextView = findViewById(R.id.add_words)
    private val format: FormatLine = findViewById(R.id.format)
    private val formatDetails: View = findViewById(R.id.format_details)
    private val formatCertainty: TextView = findViewById(R.id.format_certainty)
    private val formatLevel: TextView = findViewById(R.id.format_level)
    private val formatNext: FormatLine = findViewById(R.id.format_next)
    private val formatDevice: FormatLine = findViewById(R.id.format_device)
    private val formatMatch: FormatLine = findViewById(R.id.format_match)
    private val sight = Sight(formatDetails)
    private val deviceCard: SlidingCard = findViewById(R.id.device_notice)
    private val deviceWords: FormatLine = findViewById(R.id.device_words)
    private val standstill: View = findViewById(R.id.standstill)
    private val standstillWords: FormatLine = standstill.findViewById(R.id.notice_text)
    private val notices: LinearLayout = findViewById(R.id.notices)

    private val light = controller.options.light
    private var dragging = false

    /** While the position is being moved by steps: what asks for it when no further one comes. */
    private var stepping: Timer.Pending? = null

    /** What a screen reader is told of the position: the time, and only the moves the listener makes. */
    private val timed = TimeBar(words = ::positionInWords, moving = { dragging || stepping != null })

    /** True when the helper's state was on show before this one. What the track is called now, where it differs, has then just changed. */
    private var knew = false

    /** The track the position was taken hold of in, by the name of its picture. */
    private var movedIn: String? = null
    private var ticking: Timer.Pending? = null
    private var shownNotices: List<String>? = null

    /** What the line about a Music that did not play a track was last given, while it is there. */
    private var standstillGiven: RemoteState.Standstill? = null

    /** Closes the room of that line. */
    private val standstillCloses = Runnable {
        if (settled) (playing as? ViewGroup)?.let(TransitionManager::beginDelayedTransition)
        standstill.visibility = View.GONE
    }

    /** What the card of the device was last given, while it is there. */
    private var deviceGiven: DeviceWatch.Shown? = null

    /** What stands at the format: the mark before it, the format, and what stands after it. */
    private var badgeGiven: Triple<DeviceMatch?, String, String?>? = null
    private var artworkDrawnBack = false

    /** What the picture's view was last given: a picture, the mark for there being none, or nothing. */
    private var pictureGiven: Any? = Unit

    /** The person tapped the picture for the accessory functions, and has not tapped it again. */
    private var accessoriesAsked = false

    /** Which of the two the foot of the screen has now: the accessory functions, or the transport. */
    private var accessoriesShown = false

    /** The line that names what comes next, and the list it opens. The transport is there while the list is. */
    private val upNext = UpNextPanel(controller, root, beside, asked = saved != null && isKept(saved.getLong(UP_NEXT, NEVER)), turned = ::upNextTurned)

    /** When this went from sight, by the timer's clock. */
    private var hiddenAt: Long? = null

    /** The person tapped the format for the rest of what RateCue says of it, and has not put it away. */
    private var detailsAsked = false

    /** The ground behind the screen: the picture's color at its top, going down into the look's own. */
    private val ground = GradientDrawable().apply { orientation = GradientDrawable.Orientation.TOP_BOTTOM }

    /** The color the top of the ground has now, the one it is on its way to, and the way there. */
    private var groundShown = 0
    private var groundWanted: Int? = null
    private var grounding: ValueAnimator? = null

    override val name: Int get() = R.string.now_playing

    init {
        behind.background = ground
        paint(color(R.attr.remoteBackground))
        if (beside) findViewById<View>(R.id.top).visibility = View.GONE

        findViewById<View>(R.id.settings).setOnClickListener { activity.startActivity(Intent(activity, SettingsActivity::class.java)) }
        // The library is to the left of Now Playing: the way to it is a way back.
        library.setOnClickListener { moves.toLibrary() }
        // What is said of a choice that has ended is put away with a tap.
        choice.setOnClickListener { controller.putAway() }
        pair.setOnClickListener { activity.startActivity(Intent(activity, PairActivity::class.java)) }
        detailsAsked = saved?.getBoolean(DETAILS) == true
        // A tap on the format shows the rest of what RateCue says of it, and another puts it away.
        val showOrHide = View.OnClickListener {
            detailsAsked = !detailsAsked
            controller.formatSeen(this, detailsAsked)
            // The page goes back before what it went to is closed. With that gone from it, it would jump.
            if (!detailsAsked && sight.back(formatDetails, slowly = true)) playing.postDelayed(::details, Sight.BACK_IN) else details()
        }
        format.setOnClickListener(showOrHide)
        formatDetails.setOnClickListener(showOrHide)
        deviceCard.onAway = controller::putDeviceAway
        deviceCard.onOut = { if (sight.back(deviceCard, slowly = true)) Sight.BACK_IN else 0L }
        deviceCard.onClosing = { (playing as? ViewGroup)?.let { TransitionManager.beginDelayedTransition(it, ChangeBounds()) } }
        back.setOnClickListener { controller.transport(TransportAction.Back) }
        next.setOnClickListener { controller.transport(TransportAction.Next) }
        // Music's shuffle and its repeat are asked for as what they are not now. A mark for a
        // setting the helper has not said is not shown, and so is not tapped.
        shuffleMark.setOnClickListener { controller.state?.music?.shuffle?.let { controller.shuffle(!it) } }
        repeatMark.setOnClickListener { controller.state?.music?.repeat?.let { controller.repeat(it.next) } }
        (artwork as? ArtworkView)?.onSwept = ::swept
        // The picture is asked for as large as it is drawn. Its frame has the room for it, also before it
        // comes. With no track the words under it are gone, and the frame has more than a picture gets.
        (artwork.parent as View).addOnLayoutChangeListener { _, left, top, right, bottom, _, _, _, _ ->
            if (title.visibility == View.VISIBLE) controller.pictureHasRoom(minOf(right - left, bottom - top))
        }
        // A tap on the picture changes what the foot of the screen offers, and another changes it back.
        accessoriesAsked = saved?.getBoolean(ACCESSORIES) == true
        artwork.setOnClickListener {
            accessoriesAsked = !accessoriesAsked
            // The playlists a track can be added to are asked for as the functions come, and not at every state.
            if (accessoriesAsked) controller.accessoriesShown()
            changed()
            // The picture that was tapped is as it was. What has come in another place is said.
            if (accessoriesShown == accessoriesAsked) {
                artwork.tell(context.getString(if (accessoriesShown) R.string.accessories_opened else R.string.accessories_closed))
            }
        }
        add.setOnClickListener { offerPlaylists() }
        // The star is asked for as what it is not now. One the helper has not said is not shown, and so is not tapped.
        star.setOnClickListener { controller.state?.track?.favorite?.let { controller.favorite(!it) } }
        play.setOnClickListener {
            // Play or pause is said outright, by what the screen shows. A toggle sent twice, or
            // sent on an old state, would undo itself.
            val isPlaying = controller.state?.music?.player == Player.Playing
            controller.transport(if (isPlaying) TransportAction.Pause else TransportAction.Play)
        }
        position.max = POSITION_STEPS
        position.accessibilityDelegate = timed
        position.setOnSeekBarChangeListener(object : SeekBar.OnSeekBarChangeListener {
            override fun onProgressChanged(bar: SeekBar, progress: Int, fromUser: Boolean) {
                if (!fromUser) return
                val duration = controller.state?.track?.duration ?: return
                times(duration * progress / POSITION_STEPS, duration)
                if (!dragging) stepped()
            }

            override fun onStartTrackingTouch(bar: SeekBar) {
                stepping?.cancel()
                stepping = null
                dragging = true
                movedIn = controller.state?.track?.artwork
            }

            override fun onStopTrackingTouch(bar: SeekBar) {
                dragging = false
                letGo()
            }
        })
    }

    /**
     * A key or a screen reader moved the position by a step, a twentieth of the track, with no
     * finger to let it go. It is asked for once no further step has come for a moment, so that a
     * key held down asks once.
     */
    private fun stepped() {
        if (stepping == null) movedIn = controller.state?.track?.artwork
        stepping?.cancel()
        stepping = controller.timer.after(STEPPED) {
            stepping = null
            letGo()
        }
    }

    /** Asks for the position where the bar was left, unless Music has gone on to another track since it was taken hold of. */
    private fun letGo() {
        val track = controller.state?.track
        val duration = track?.duration
        if (duration != null && track.artwork == movedIn) controller.seek(duration * position.progress / POSITION_STEPS)
        tick()
    }

    override fun save(state: Bundle) {
        state.putBoolean(DETAILS, detailsAsked)
        state.putBoolean(ACCESSORIES, accessoriesAsked)
        // When it was left open. Android may end the app meanwhile and give this to a new one, a turn of the screen later or a day.
        if (upNext.asked) state.putLong(UP_NEXT, controller.timer.tick())
    }

    // Up Next is a step of its own to go back by.
    override val steps: Boolean get() = upNext.open

    override fun stepBack(): Boolean {
        if (!upNext.open) return false
        upNext.close()
        return true
    }

    /** The listener opened Up Next or put it away. With the picture gone there is nothing to tap for the transport, so it comes back. */
    private fun upNextTurned() {
        if (upNext.asked) accessoriesAsked = false
        changed()
    }

    /**
     * True while an Up Next that was open when this went from sight, at that time, is still to be
     * open. From the library it is come back to as it was left. A phone taken up again after a
     * while shows its picture, unless it was carried to the Mac with the digits that are typed there.
     */
    private fun isKept(leftAt: Long): Boolean = leftAt != NEVER && (controller.timer.tick() - leftAt <= UP_NEXT_KEPT || controller.passcodeUnderWay)

    override fun shown() {
        super.shown()
        // The bar over the window may have had another screen's color since.
        paint(groundShown)
        hiddenAt?.let { if (!isKept(it)) upNext.forget() }
        hiddenAt = null
        controller.upNextShown(this)
        controller.formatSeen(this, detailsAsked)
    }

    override fun hidden() {
        hiddenAt = controller.timer.tick()
        controller.upNextHidden(this)
        controller.formatSeen(this, null)
        ticking?.cancel()
        ticking = null
        // The ground is left at the color it was on its way to, and not part of the way there.
        grounding?.end()
        // The transport is what the screen has when it is come back to: after another screen, and
        // after the phone has slept. A phone that is turned keeps what it had.
        if (!activity.isChangingConfigurations) accessoriesAsked = false
        question.hidden()
    }

    override fun ask(again: Question.Of) {
        when (again) {
            // The list is of one track, and Music may have gone on to another while the device was turned.
            is Question.Of.Playlist -> if (controller.state?.track?.artwork == again.track) offerPlaylists()
            Question.Of.FullVolume -> offerFullVolume()
            else -> Unit
        }
    }

    override fun changed() {
        val controller = controller
        val paired = controller.pairing
        val link = controller.link
        val state = controller.state

        said.say(controller.said.orEmpty())
        // That a track was added is no warning, and is not written as one.
        said.setTextColor(color(if (controller.saidDone) R.attr.remoteText else R.attr.remoteWarning))
        said.visibility = if (controller.said == null) View.GONE else View.VISIBLE

        // What was chosen in the library, and what the helper says is becoming of it.
        val progress = controller.progress
        choice.say(progress?.let { context.getString(R.string.choice_line, it.title, it.words) }.orEmpty())
        choice.setTextColor(
            color(
                when {
                    progress == null || !progress.failed && !progress.underWay -> R.attr.remoteTextDim
                    progress.failed -> R.attr.remoteWarning
                    else -> R.attr.remoteText
                },
            ),
        )
        choice.visibility = if (progress == null || beside) View.GONE else View.VISIBLE
        // With no helper there is nothing to choose from.
        library.visibility = if (paired == null || link == Link.Removed) View.INVISIBLE else View.VISIBLE

        // Not paired, or no longer: say which, and offer the one thing to do.
        if (paired == null || link == Link.Removed) {
            playing.visibility = View.GONE
            unpaired.visibility = View.VISIBLE
            this.link.say("")
            when {
                link == Link.Removed -> {
                    unpairedTitle.setText(R.string.removed_title)
                    unpairedText.text = Says.link(link, paired?.helper)
                    pair.setText(R.string.pair_again)
                }
                controller.pairingUnreadable -> {
                    unpairedTitle.setText(R.string.unreadable_title)
                    unpairedText.setText(R.string.unreadable_text)
                    pair.setText(R.string.pair_again)
                }
                else -> {
                    unpairedTitle.setText(R.string.not_paired_title)
                    unpairedText.setText(R.string.not_paired_text)
                    pair.setText(R.string.pair)
                }
            }
            // With no helper there is no picture, and the ground is the look's own. The picture's
            // view is given its picture anew when there is a helper again.
            pictureGiven = Unit
            backdrop(null)
            upNext(null)
            tick()
            return
        }
        unpaired.visibility = View.GONE
        playing.visibility = View.VISIBLE
        this.link.say(Says.link(link, paired.helper), news = settled)
        this.link.setTextColor(color(if (link is Link.Connected) R.attr.remoteTextDim else R.attr.remoteWarning))

        track(state)
        // The format has RateCue's words again before their notice goes, and gives them to a screen reader that was on it.
        format(state)
        device()
        standstill(state)
        notices(state)
        tick()
    }

    /** Shows what comes after the track, and says when that has come to be a step to go back by, or no longer is one. */
    private fun upNext(state: RemoteState?) {
        val before = steps
        upNext.changed(state)
        if (steps != before) stepsChanged()
    }

    private fun track(state: RemoteState?) {
        val track = state?.track
        upNext(state)
        val canAct = state != null && state.music.running && state.music.allowed
        for (button in listOf(back, play, next)) {
            button.isEnabled = canAct
            button.alpha = if (canAct) 1f else 0.35f
        }
        val isPlaying = state?.music?.player == Player.Playing
        play.setImageResource(if (isPlaying) R.drawable.ic_pause else R.drawable.ic_play)
        play.contentDescription = context.getString(if (isPlaying) R.string.pause else R.string.play)
        modes(state, canAct)
        accessories(state, canAct)

        // Another track is read out by its names, which is how a listener who cannot see it hears that Next was done. The
        // names there are as the screen comes, or once the connection is back, are not.
        val news = settled && knew
        knew = state != null
        title.say(track?.title.orEmpty(), news)
        byline.say(track?.let { listOf(it.artist, it.album).filter(String::isNotBlank).joinToString(" — ") }.orEmpty(), news)
        // With no track their lines are given to what says why there is none, and to the notices.
        title.visibility = if (track == null) View.GONE else View.VISIBLE
        byline.visibility = if (byline.text.isNullOrEmpty()) View.GONE else View.VISIBLE

        // With no track, the place of its picture says why there is none.
        val why = if (state == null) "" else controller.noTrack
        val passed = opener.show(offered = controller.canOpenMusic)
        nothing.say(why.orEmpty(), news = news && !passed)
        noTrack.visibility = if (why == null) View.GONE else View.VISIBLE
        artwork.visibility = if (why == null && !upNext.open) View.VISIBLE else View.INVISIBLE
        // A track the helper has no picture for has a mark that says so, and not an empty place.
        val picture: Any? = if (track == null) null else controller.artwork ?: R.drawable.ic_no_picture
        if (picture != pictureGiven) {
            pictureGiven = picture
            when (picture) {
                is Bitmap -> artwork.setImageBitmap(picture)
                is Int -> artwork.setImageResource(picture)
                else -> artwork.setImageBitmap(null)
            }
            backdrop(picture)
        }
        val pictured = when (picture) {
            null -> null
            is Bitmap -> context.getString(R.string.artwork)
            else -> context.getString(R.string.artwork_none)
        }
        artwork.contentDescription = pictured?.let {
            context.getString(if (accessoriesShown) R.string.artwork_tap_for_controls else R.string.artwork_tap_for_more, it)
        }
        // The picture draws back a little while its track does not play.
        val drawnBack = track != null && !isPlaying
        if (drawnBack != artworkDrawnBack) {
            artworkDrawnBack = drawnBack
            val scale = if (drawnBack) DRAWN_BACK else 1f
            artwork.animate().scaleX(scale).scaleY(scale).setDuration(DRAW_BACK_TAKES).start()
        }

        val duration = track?.duration
        val movable = canAct && duration != null && duration > 0
        position.isEnabled = movable
        position.visibility = if (track == null) View.INVISIBLE else View.VISIBLE
        if (track == null) times(null, null)
    }

    /**
     * Music's shuffle and its repeat, each as the helper last read it. A setting that is on has
     * its mark in the accent color on a round place. One the helper does not say has no mark:
     * Music was not read, or the helper was built before its state said it.
     */
    private fun modes(state: RemoteState?, canAct: Boolean) {
        val shuffled = state?.music?.shuffle
        mode(shuffleMark, said = shuffled != null, on = shuffled == true, canAct = canAct)
        shuffleMark.contentDescription = context.getString(if (shuffled == true) R.string.shuffle_on else R.string.shuffle_off)

        val repeats = state?.music?.repeat
        mode(repeatMark, said = repeats != null, on = repeats == MusicRepeat.All || repeats == MusicRepeat.One, canAct = canAct)
        repeatMark.setImageResource(if (repeats == MusicRepeat.One) R.drawable.ic_repeat_one else R.drawable.ic_repeat)
        repeatMark.contentDescription = context.getString(
            when (repeats) {
                MusicRepeat.All -> R.string.repeat_all
                MusicRepeat.One -> R.string.repeat_one
                else -> R.string.repeat_off
            },
        )
    }

    /**
     * The foot of the screen: the transport, or the accessory functions after a tap on the
     * picture. With no track there is no picture to tap, and the transport is there.
     *
     * The star is as the helper last said Music has it, and not as it was tapped. While the
     * helper is asked it cannot be tapped again. A track the helper says nothing of has no star,
     * and words in its place: Music did not say, or the helper was built before the star.
     *
     * Add to playlist is open when the helper has named a playlist that takes a track. With none
     * it has no mark either, and words in its place: why the helper listed no playlists, or that
     * none of them takes a track.
     */
    private fun accessories(state: RemoteState?, canAct: Boolean) {
        val track = state?.track
        val shown = accessoriesAsked && track != null
        if (shown != accessoriesShown) {
            accessoriesShown = shown
            val coming = if (shown) accessories else transport
            val going = if (shown) transport else accessories
            going.animate().cancel()
            going.visibility = View.INVISIBLE
            coming.alpha = 0f
            coming.visibility = View.VISIBLE
            coming.animate().alpha(1f).setDuration(SWAP_TAKES).start()
        }

        val favorite = track?.favorite
        val asked = controller.starAsked
        star.visibility = if (favorite == null) View.GONE else View.VISIBLE
        star.setImageResource(if (favorite == true) R.drawable.ic_star else R.drawable.ic_star_outline)
        star.imageTintList = ColorStateList.valueOf(color(if (favorite == true) R.attr.remoteAccent else R.attr.remoteTextDim))
        star.contentDescription = context.getString(if (favorite == true) R.string.star_on else R.string.star_off)
        // The helper is told which track by the name of its picture, so a track with no such name cannot be marked.
        val canMark = canAct && !asked && track?.artwork != null
        star.isEnabled = canMark
        star.alpha = if (canMark) 1f else 0.35f
        starWords.setText(
            when {
                favorite == null -> R.string.star_words_none
                asked -> R.string.star_words_asked
                favorite -> R.string.star_words_on
                else -> R.string.star_words_off
            },
        )
        starWords.setTextColor(color(if (favorite == true && !asked) R.attr.remoteAccent else R.attr.remoteTextDim))
        // The star says how it stands, and these words the same again. They are read where they say something else.
        starWords.readOut(favorite == null || asked)

        val ref = track?.artwork
        val takers = controller.takers
        val addAsked = controller.addAsked
        // The mark is there while the helper is still asked for its playlists, closed, and goes when it has none that takes a track.
        val none = takers?.isEmpty() == true || takers == null && !controller.playlistsAsking && controller.playlistsSaid != null
        add.visibility = if (none) View.GONE else View.VISIBLE
        // The helper is told which track by the name of its picture, as for the star.
        val canAdd = canAct && !addAsked && ref != null && !takers.isNullOrEmpty()
        add.isEnabled = canAdd
        add.alpha = if (canAdd) 1f else 0.35f
        addWords.text = when {
            addAsked -> context.getString(R.string.add_words_asked)
            takers == null -> controller.playlistsSaid ?: context.getString(R.string.add_words)
            takers.isEmpty() -> Says.NO_PLAYLIST_TAKES
            else -> context.getString(R.string.add_words)
        }
        addWords.readOut(none || addAsked)
        // The list on offer is of one track. When Music has gone on to another, or to none, it goes.
        val offered = question.open as? Question.Of.Playlist
        if (offered != null && (offered.track != ref || !shown)) question.close()
    }

    /**
     * Offers the playlists that take a track, for the track that plays now. The helper is told
     * which track by the name its picture had when the list was opened, so a choice made after
     * Music has gone on adds nothing, should the list still be there.
     */
    private fun offerPlaylists() {
        val track = controller.state?.track ?: return
        val ref = track.artwork ?: return
        val takers = controller.takers?.takeIf { it.isNotEmpty() } ?: return
        val builder = AlertDialog.Builder(activity)
        // Each playlist by its name, and under it how many tracks it has.
        val rows = object : ArrayAdapter<Entry>(builder.context, android.R.layout.simple_list_item_2, android.R.id.text1, takers) {
            override fun getView(position: Int, convertView: View?, parent: ViewGroup): View {
                val row = super.getView(position, convertView, parent)
                val line = takers[position]
                row.findViewById<TextView>(android.R.id.text1).text = Says.named(line)
                row.findViewById<TextView>(android.R.id.text2).text = line.trackCount?.let(Says::tracks).orEmpty()
                return row
            }
        }
        val dialog = builder
            .setTitle(context.getString(R.string.add_title, track.title))
            .setAdapter(rows) { _, at -> controller.addToPlaylist(ref, takers[at]) }
            .setNegativeButton(R.string.cancel, null)
            .create()
        question.ask(Question.Of.Playlist(ref), dialog)
    }

    /** Offers to set Music's volume to 100%, the one volume the app sets, and says first what that does: the system may then play louder. */
    private fun offerFullVolume() {
        val dialog = AlertDialog.Builder(activity)
            .setTitle(R.string.full_volume_title)
            .setMessage(Says.BEFORE_FULL_VOLUME)
            .setNegativeButton(R.string.cancel, null)
            .setPositiveButton(R.string.set_to_full) { _, _ -> controller.fullVolume() }
            .create()
        question.ask(Question.Of.FullVolume, dialog)
    }

    private fun mode(mark: ImageButton, said: Boolean, on: Boolean, canAct: Boolean) {
        // It keeps its room while it is not shown, so that the format stays in the middle.
        mark.visibility = if (said) View.VISIBLE else View.INVISIBLE
        mark.isActivated = on
        mark.imageTintList = ColorStateList.valueOf(color(if (on) R.attr.remoteAccent else R.attr.remoteTextDim))
        mark.isEnabled = canAct
        mark.alpha = if (canAct) 1f else 0.35f
    }

    /** The picture was swept sideways: to the left is on to the next track, and to the right is to the one before. */
    private fun swept(toTheLeft: Boolean) {
        val state = controller.state ?: return
        if (!state.music.running || !state.music.allowed || state.track == null) return
        controller.transport(if (toTheLeft) TransportAction.Next else TransportAction.Previous)
        // The picture gives way the way it was swept and comes back. The next one is shown when the helper names it.
        val by = (if (toTheLeft) -SWEPT_BY else SWEPT_BY) * resources.displayMetrics.density
        artwork.animate().translationX(by).alpha(SWEPT_FADES_TO).setDuration(SWEEP_TAKES).withEndAction {
            artwork.animate().translationX(0f).alpha(1f).setDuration(SWEEP_TAKES).start()
        }.start()
    }

    /**
     * Gives the ground the color of this picture, or the look's own ground for no picture and for
     * the mark that says there is none. The color comes over a moment, and is not switched.
     */
    private fun backdrop(picture: Any?) {
        val plain = color(R.attr.remoteBackground)
        val wanted = (picture as? Bitmap)?.let(::tint) ?: plain
        if (wanted == groundWanted) return
        groundWanted = wanted
        grounding?.cancel()
        grounding = ValueAnimator.ofArgb(groundShown, wanted).apply {
            duration = BACKDROP_TAKES
            addUpdateListener { paint(it.animatedValue as Int) }
            start()
        }
    }

    /** The picture's color for this look, from a few points of it. Null when it cannot be had, and the ground is then plain. */
    private fun tint(picture: Bitmap): Int? = try {
        val small = Bitmap.createScaledBitmap(picture, SAMPLES, SAMPLES, true)
        val points = IntArray(SAMPLES * SAMPLES)
        small.getPixels(points, 0, SAMPLES, 0, 0, SAMPLES, SAMPLES)
        if (small !== picture) small.recycle()
        Backdrop.tint(points, light)
    } catch (_: RuntimeException) {
        null
    }

    /**
     * Draws the ground with this color at its top, going down into the look's own by the middle
     * of the screen. The bar over the screen takes the color too, where the phone still lets an
     * app color that bar: from Android 15 the app is drawn under it, and the ground is seen there.
     */
    @Suppress("DEPRECATION")
    private fun paint(top: Int) {
        groundShown = top
        val plain = color(R.attr.remoteBackground)
        ground.colors = intArrayOf(top, Backdrop.between(top, plain, 0.5), plain, plain)
        activity.window.statusBarColor = top
    }

    /**
     * The format is RateCue's. Its text and its certainty are shown as they came: the format in
     * its small place, and the rest when it is tapped. When RateCue gave none, none is shown, and
     * why is said without a tap.
     *
     * Where Music turns the track down or up by itself, how far stands after the format, and a tap
     * has it in words. It has a color of its own, which the owner asked for on Dec 26, 2026, so
     * that nobody takes it for Music's volume slider: that is a notice in the warning's color,
     * with a button that puts it back. Nor does it say how sure the format is.
     *
     * The device stands behind the tap too, with RateCue's words on whether it has the track's
     * format. Where it has not, there is a mark before the format, unless the listener chose
     * none. What the mark is for is said by those words, or by the notice while there is one.
     */
    private fun format(state: RemoteState?) {
        val mark = controller.deviceShown?.mark
        if (state == null) {
            format.visibility = View.GONE
            formatDetails.visibility = View.GONE
            return
        }
        format.visibility = View.VISIBLE
        val given = state.format
        val why = Says.noFormat(state)
        if (why != null) {
            badge(mark, context.getString(R.string.format_none), null)
            format.setTextColor(color(R.attr.remoteTextDim))
            formatCertainty.text = why
            formatCertainty.visibility = View.VISIBLE
            formatLevel.visibility = View.GONE
            formatNext.visibility = View.GONE
            formatDevice.visibility = View.GONE
            formatMatch.visibility = View.GONE
            formatDetails.visibility = View.VISIBLE
            format.contentDescription = spoken(context.getString(R.string.format_spoken, context.getString(R.string.format_none)), why)
            return
        }
        val text = given.text
        badge(mark, text ?: context.getString(R.string.format_dash), FormatWords.level(state))
        format.setTextColor(
            color(
                when {
                    text == null -> R.attr.remoteTextDim
                    given.confirmed -> R.attr.remoteConfirmed
                    else -> R.attr.remoteEstimate
                },
            ),
        )
        // While Music does not play RateCue has no format, and the line says so in place of
        // RateCue's word for a format it could not find.
        val certainty = Says.idleFormat(state) ?: given.certainty
        formatCertainty.text = certainty.orEmpty()
        formatCertainty.visibility = if (certainty.isNullOrBlank()) View.GONE else View.VISIBLE
        val levelled = Says.level(state)
        formatLevel.text = levelled
        formatLevel.visibility = if (levelled == null) View.GONE else View.VISIBLE

        // What Music has prepared, marked as that and not as what is playing.
        val next = state.next?.let(FormatWords::upNext)?.let { context.getString(R.string.format_next, it) }
        formats(formatNext, next)
        val beside = DeviceWatch.behindTheTap(state, noticed = controller.deviceShown?.notice != null)
        val device = beside?.format?.let { context.getString(R.string.format_device, it) }
        formats(formatDevice, device)
        formats(formatMatch, beside?.match)
        val more = !certainty.isNullOrBlank() || levelled != null || next != null || beside != null
        formatDetails.visibility = if (detailsAsked && more) View.VISIBLE else View.GONE

        // Spoken as RateCue speaks it: the format, then its certainty.
        val said = if (text == null) context.getString(R.string.format_none) else context.getString(R.string.format_spoken, text)
        format.contentDescription = spoken(said, certainty, levelled, next, device, beside?.match)
    }

    /** Opens the rest of what RateCue says of the format, or closes it, as was asked for. */
    private fun details() {
        (playing as? ViewGroup)?.let(TransitionManager::beginDelayedTransition)
        // A notice that would have gone by itself gives its words to what was just opened.
        device(slides = false)
        format(controller.state)
        // A screen reader has all of it from the format itself.
        if (detailsAsked && !context.isReadOut) sight.bring(formatDetails)
    }

    /**
     * Puts the format in its small place, with the mark of a device that does not have it before
     * it and what Music turns the track to after it. They are the words of one line, and in large
     * letters or beside the library they go on in as many lines as they need. The mark is one of
     * the words: beside them it took its room from every line, and the format was cut short. It
     * stands in the format's first line, or over it where that line has no room for it.
     */
    private fun badge(mark: DeviceMatch?, words: String, level: String?) {
        val given = Triple(mark, words, level)
        if (given == badgeGiven) return
        badgeGiven = given
        val drawn = mark?.let(::markOf)
        fun way(format: String, gap: String) = SpannableStringBuilder().apply {
            drawn?.let { append("\uFFFC", MarkSpan(it, MARK_HIGH), Spanned.SPAN_EXCLUSIVE_EXCLUSIVE).append(gap) }
            append(format)
            level?.let { append("  ").append(it, ForegroundColorSpan(color(R.attr.remoteLevel)), Spanned.SPAN_EXCLUSIVE_EXCLUSIVE) }
        }
        val ways = FormatWords.ways(words)
        format.put(ways.dropLast(1).map { way(it, gap = "\u00A0\u00A0") } + ways.map { way(it, gap = "  ") })
    }

    /** RateCue's mark of a warning for a device that differs, and a quiet one for a device that does so on purpose. */
    private fun markOf(device: DeviceMatch): Drawable? =
        context.getDrawable(if (device == DeviceMatch.OnPurpose) R.drawable.ic_not_equal else R.drawable.ic_warning)

    /**
     * RateCue's words on a device that does not have the track's format, in a card that the
     * listener can put away. It is there while [DeviceWatch] has a notice. When that is over the
     * card slides out, or with `slides` false gives way like what else is on the page.
     */
    private fun device(slides: Boolean = true) {
        val now = controller.deviceShown?.takeIf { it.notice != null }
        val before = deviceGiven
        if (now == before) return
        deviceGiven = now
        val words = now?.notice
        if (now == null || words == null) {
            deviceCard.givesWay(format)
            if (settled && slides) return deviceCard.go()
            deviceCard.leave()
            // With what was opened in its place the page is to stay.
            if (slides) sight.back(deviceCard, slowly = false)
            return
        }
        deviceWords.words = words
        deviceWords.setTextColor(color(if (now.mark == DeviceMatch.OnPurpose) R.attr.remoteText else R.attr.remoteWarning))
        deviceWords.setCompoundDrawablesRelativeWithIntrinsicBounds(markOf(now.mark), null, null, null)
        if (before != null) return
        // It comes by itself, while the listener may look at something else. So its place opens first, and it is read out.
        if (settled) {
            (playing as? ViewGroup)?.let(TransitionManager::beginDelayedTransition)
            deviceCard.tell(words)
        }
        deviceCard.come()
        // One that stays can be gone to at any time. And a screen reader reads it out, wherever the page stands.
        if (now.passes && !context.isReadOut) sight.bring(deviceCard)
    }

    /** A line with a format in it, or none. */
    private fun formats(line: FormatLine, words: String?) {
        line.words = words.orEmpty()
        line.visibility = if (words == null) View.GONE else View.VISIBLE
    }

    /** The parts as sentences, one after another, for a screen reader. */
    private fun spoken(vararg parts: String?): String =
        parts.filterNotNull().map { it.trim().trimEnd('.') }.filter { it.isNotEmpty() }.joinToString(". ") + "."

    /**
     * That Music came to a track and did not play it, in the helper's words, for as long as the
     * helper gives them. Once Music plays again they say that it went on, and are no warning any
     * more.
     */
    private fun standstill(state: RemoteState?) {
        val now = state?.standstill
        val before = standstillGiven
        if (now == before) return
        standstillGiven = now
        playing.removeCallbacks(standstillCloses)
        if (now == null) {
            standstillWords.givesWay(title)
            // The page goes back before what it went to is closed. With that gone from it, it would jump.
            if (settled && sight.back(standstill, slowly = true)) playing.postDelayed(standstillCloses, Sight.BACK_IN) else standstillCloses.run()
            return
        }
        // It comes by itself, as Music falls silent. So its place opens first, the page goes to it, and it is read out.
        if (settled && before == null) (playing as? ViewGroup)?.let(TransitionManager::beginDelayedTransition)
        standstillWords.words = now.text
        standstillWords.setTextColor(color(if (now.over) R.attr.remoteText else R.attr.remoteWarning))
        standstillWords.setCompoundDrawablesRelativeWithIntrinsicBounds(if (now.over) null else context.getDrawable(R.drawable.ic_warning), null, null, null)
        standstill.visibility = View.VISIBLE
        if (settled) standstill.tell(now.text)
        if (before == null && !context.isReadOut) sight.bring(standstill)
    }

    /** What the helper notes. The volume alone is something the app can put right, and has a button. */
    private fun notices(state: RemoteState?) {
        val wanted = state?.notices.orEmpty().mapNotNull { notice -> state?.let { Says.notice(notice, it) }?.let { it to Says.isAboutVolume(notice) } }
        val words = wanted.map { it.first }
        if (words == shownNotices) return
        shownNotices = words
        notices.removeAllViews()
        for ((text, isAboutVolume) in wanted) {
            val row = LayoutInflater.from(context).inflate(R.layout.notice, notices, false) as LinearLayout
            val said = row.findViewById<FormatLine>(R.id.notice_text)
            said.words = text
            if (isAboutVolume) {
                val action = row.findViewById<Button>(R.id.notice_action)
                action.visibility = View.VISIBLE
                if (context.largeLetters) {
                    // Beside a button in large letters the words had room for two or three of theirs. So the button is under them.
                    row.orientation = LinearLayout.VERTICAL
                    said.layoutParams = LinearLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.WRAP_CONTENT)
                    (action.layoutParams as LinearLayout.LayoutParams).gravity = Gravity.END
                }
                action.setOnClickListener { offerFullVolume() }
            }
            notices.addView(row)
        }
    }

    /**
     * The time gone, and the time left with a minus before it. Both are of whole seconds, so that
     * they add up to the track's length. With no position the length itself is shown.
     */
    private fun times(at: Double?, duration: Double?) {
        elapsed.say(at?.let(FormatWords::time).orEmpty())
        length.say(
            when {
                duration == null || duration <= 0 -> ""
                at == null -> FormatWords.time(duration)
                else -> "−" + FormatWords.time((Math.floor(duration) - Math.floor(at)).coerceAtLeast(0.0))
            },
        )
    }

    /**
     * Where the track is, as a screen reader says it, at the moment it asks. While the listener
     * moves the position it is the time it was moved to, and no more: a step may follow at once,
     * and is said only after what was said of the one before.
     */
    private fun positionInWords(): String {
        val duration = controller.state?.track?.duration
        if (duration != null && (dragging || stepping != null)) return FormatWords.timeSaid(duration * position.progress / POSITION_STEPS)
        return Says.position(controller.position(), duration)
    }

    /** Moves the position on while Music plays. The helper does not stream it: it is worked out from when it was read. */
    private fun tick() {
        ticking?.cancel()
        ticking = null
        val state = controller.state
        val track = state?.track ?: return
        val now = controller.position()
        val duration = track.duration
        if (!dragging && stepping == null) {
            times(now, duration)
            timed.byItself = true
            position.progress = if (now != null && duration != null && duration > 0) (now / duration * POSITION_STEPS).roundToInt().coerceIn(0, POSITION_STEPS) else 0
            timed.byItself = false
        }
        if (state.music.player == Player.Playing) ticking = controller.timer.after(TICK_EVERY) { tick() }
    }

    private companion object {
        const val DETAILS = "details"
        const val ACCESSORIES = "accessories"
        const val UP_NEXT = "upNext"

        /** How long after Now Playing went from sight Up Next is still open when it is come back to, in milliseconds. */
        const val UP_NEXT_KEPT = 60_000L

        /** Stands for the time of something that has not been. */
        const val NEVER = -1L

        /** How long the transport or the accessory functions take to come into the other's place. */
        const val SWAP_TAKES = 160L

        /** How high the mark before the format is, against the size of the format's letters. */
        const val MARK_HIGH = 1.25f
        const val POSITION_STEPS = 1_000
        const val TICK_EVERY = 500L

        /** How long after the last step of a key or a screen reader the position is asked for, in milliseconds. */
        const val STEPPED = 500L

        /** The size of the picture while its track does not play, against its size while it does. */
        const val DRAWN_BACK = 0.86f
        const val DRAW_BACK_TAKES = 220L

        /** How far a swept picture gives way, in dp, how faint it goes, and how long each way takes. */
        const val SWEPT_BY = 36
        const val SWEPT_FADES_TO = 0.4f
        const val SWEEP_TAKES = 140L

        /** How long the ground takes to come to a new picture's color, and how many points across and down the color is taken from. */
        const val BACKDROP_TAKES = 450L
        const val SAMPLES = 12
    }
}
