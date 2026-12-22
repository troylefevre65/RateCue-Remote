// SPDX-License-Identifier: GPL-3.0-only
package org.ratecue.remote

import android.app.Activity
import android.content.Intent
import android.os.Bundle
import android.view.View
import android.widget.Button
import android.widget.ListView
import android.widget.TextView
import org.ratecue.remote.core.Link
import org.ratecue.remote.core.Says

/**
 * An album from Apple Music's catalog: its names, its tracks in order, and the ways to play it.
 * The button plays it from its first track, and a tap on a track plays the album from that track.
 * The helper does that one skip at a time, and the bar at the foot says each stage as it happens.
 *
 * The album and its tracks are the [Controller]'s. This screen shows the one it last opened.
 */
class AlbumActivity : Activity(), Controller.Watcher {
    private lateinit var link: TextView
    private lateinit var title: TextView
    private lateinit var artist: TextView
    private lateinit var play: Button
    private lateinit var more: Button
    private lateinit var status: TextView
    private lateinit var list: ListView
    private lateinit var bar: PlayBar
    private lateinit var adapter: EntryAdapter

    private var light = false

    override fun onCreate(savedInstanceState: Bundle?) {
        dress()
        light = controller.options.light
        super.onCreate(savedInstanceState)
        setContentView(R.layout.album)

        link = findViewById(R.id.link)
        title = findViewById(R.id.album_title)
        artist = findViewById(R.id.album_artist)
        play = findViewById(R.id.play_album)
        more = findViewById(R.id.more)
        status = findViewById(R.id.status)
        list = findViewById(R.id.list)
        adapter = EntryAdapter(this)
        list.adapter = adapter
        bar = PlayBar(this, findViewById(R.id.bar)) {
            // Now Playing is under the library, which is under this. Both are put away on the way there.
            startActivity(Intent(this, NowPlayingActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_CLEAR_TOP or Intent.FLAG_ACTIVITY_SINGLE_TOP))
            slide(toTheRight = true)
        }

        findViewById<View>(R.id.back).setOnClickListener { finish() }
        play.setOnClickListener { controller.album?.listing?.let(controller::play) }
        more.setOnClickListener {
            // The protocol has no list of an artist's albums. Apple's search finds albums by whose they are.
            val by = controller.album?.let { it.listing?.artist ?: it.entry.artist }.orEmpty()
            if (by.isNotBlank()) {
                controller.albumsBy(by)
                finish()
            }
        }
        list.setOnItemClickListener { _, _, position, _ -> controller.play(adapter.getItem(position)) }
        // Where the tracks did not come, a tap on what says so asks for them again.
        status.setOnClickListener { controller.listAgain() }
    }

    override fun onStart() {
        super.onStart()
        dress()
        controller.watch(this)
        controller.shown()
        controller.albumShown()
        if (light != controller.options.light) {
            recreate()
            return
        }
        changed()
    }

    override fun onStop() {
        super.onStop()
        controller.unwatch(this)
        controller.choosingHidden()
        controller.hidden()
    }

    /** The results an album was opened from are to its left. */
    override fun finish() {
        super.finish()
        slide(toTheRight = false)
    }

    override fun changed() {
        val controller = controller
        val paired = controller.pairing
        val opened = controller.album
        if (paired == null || controller.link == Link.Removed || opened == null) {
            // No helper, or no album: the app was started afresh behind this screen. There is nothing to show.
            finish()
            return
        }
        link.text = Says.link(controller.link, paired.helper)
        link.setTextColor(color(if (controller.link is Link.Connected) R.attr.remoteTextDim else R.attr.remoteWarning))

        val listing = opened.listing
        val by = listing?.artist ?: opened.entry.artist
        title.text = listing?.title ?: opened.entry.title
        artist.text = by
        artist.visibility = if (by.isBlank()) View.GONE else View.VISIBLE
        more.visibility = if (by.isBlank()) View.GONE else View.VISIBLE
        val playable = listing != null && listing.tracks.any { it.streamable }
        play.isEnabled = playable
        play.alpha = if (playable) 1f else 0.4f

        val words = opened.said ?: if (opened.asking && listing == null) Says.ASKING else null
        status.text = words.orEmpty()
        status.setTextColor(color(if (opened.failed) R.attr.remoteWarning else R.attr.remoteTextDim))
        status.visibility = if (words == null) View.GONE else View.VISIBLE
        status.isClickable = opened.failed

        adapter.show(listing?.tracks.orEmpty(), controller.state?.track, ofAlbumBy = by, discs = listing?.discs == true)
        bar.show(controller)
    }
}
