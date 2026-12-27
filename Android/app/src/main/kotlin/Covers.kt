// SPDX-License-Identifier: GPL-3.0-only
package org.ratecue.remote

import android.content.Context
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.drawable.BitmapDrawable
import android.os.Handler
import android.os.Looper
import android.util.LruCache
import android.view.View
import android.widget.ImageView
import org.ratecue.remote.core.CoverWatch
import org.ratecue.remote.core.Timer
import java.io.File
import java.lang.ref.WeakReference
import java.security.MessageDigest
import java.util.concurrent.Executors

/**
 * The covers of a list's lines, each under the name the helper gave it.
 *
 * A line's picture is looked for in three places, in this order: in memory, on the phone, and at
 * the helper. One that came from the helper is kept on the phone, so that the same list shown
 * again asks the helper for nothing. That matters after the helper was started again: it then has
 * to look an album up to give its cover, and those lookups count among its searches.
 *
 * The covers on the phone are those of the helper it is paired with. They are in the app's own
 * cache, which Android may empty, and are put away when the pairing is another.
 *
 * [CoverWatch] says when the helper is asked. A view that waits for a cover has it put in when it
 * comes, if the view still shows that line. Its place is plain until then. Where there is none to
 * come it has the mark Now Playing has for that, so that nobody waits for it.
 */
class Covers(
    private val context: Context,
    timer: Timer,
    private val connected: () -> Boolean,
    private val asker: Asker,
) {
    /** Asks the helper for a cover, and says what came: the picture's bytes, or why there are none, and after how many seconds to ask again where the helper says so. */
    fun interface Asker {
        fun ask(of: CoverWatch.Of, answered: (ByteArray?, CoverWatch.Came, Int?) -> Unit)
    }

    private val main = Handler(Looper.getMainLooper())

    /** Reading, writing and decoding are kept off the screen's thread, and one at a time. */
    private val worker = Executors.newSingleThreadExecutor { work -> Thread(work, "covers").apply { isDaemon = true } }

    private val memory = object : LruCache<CoverWatch.Of, Bitmap>(MEMORY) {
        override fun sizeOf(key: CoverWatch.Of, value: Bitmap): Int = value.byteCount
    }

    /** The views that wait for each cover. A view is held weakly: a screen that has gone is not kept for its pictures. */
    private val waiting = HashMap<CoverWatch.Of, ArrayList<WeakReference<ImageView>>>()

    /** The covers being read from the phone, or made into pictures from what the helper sent. */
    private val busy = HashSet<CoverWatch.Of>()

    /** The covers the helper has said on this connection that it has no picture for. */
    private val without = HashSet<CoverWatch.Of>()

    private var folder: File? = null

    private val watch = CoverWatch(timer) { asking ->
        val of = asking.of
        asker.ask(of) { bytes, came, wait ->
            watch().answered(asking, came, wait)
            when {
                came == CoverWatch.Came.PICTURE && bytes != null -> {
                    busy.add(of)
                    val file = file(of)
                    worker.execute {
                        val picture = decode(bytes)
                        if (picture != null && file != null) keep(file, bytes)
                        main.post {
                            busy.remove(of)
                            if (picture != null) arrived(of, picture) else none(of)
                        }
                    }
                }
                // One that was put off is asked for again by the watch, and its place stays plain until then.
                came == CoverWatch.Came.LOST || came == CoverWatch.Came.LATER -> Unit
                else -> none(of)
            }
        }
    }

    // The watch names itself in what it is made with, which Kotlin lets a function do and a value not.
    private fun watch(): CoverWatch = watch

    /**
     * Says which helper the covers are of, by its certificate: null for none. The covers of another
     * helper are put away, on the phone and in memory, since a name is one helper's.
     */
    fun of(helper: String?) {
        val root = File(context.cacheDir, FOLDER)
        val now = helper?.let { File(root, it.take(16)) }
        if (now == folder) return
        folder = now
        memory.evictAll()
        waiting.clear()
        without.clear()
        worker.execute {
            root.listFiles()?.filter { it != now }?.forEach { it.deleteRecursively() }
        }
    }

    /**
     * Shows a cover in a view, by the helper's name for it, or the mark for a line that names
     * none. A cover that is not in memory is put in when it comes, if the view still shows the
     * line it was asked for.
     */
    fun show(view: ImageView, name: String?, size: Int = CoverWatch.LINE) {
        val of = name?.let { CoverWatch.Of(it, size) }
        val before = view.getTag(R.id.cover_of) as? CoverWatch.Of
        if (of != null && of == before && view.drawable is BitmapDrawable) return
        if (before != null && before != of) forget(view, before)
        view.setTag(R.id.cover_of, of)
        if (of == null) {
            // A list with no covers has no place for them on show.
            if (view.visibility == View.VISIBLE) mark(view) else view.setImageDrawable(null)
            return
        }
        val held = memory.get(of)
        if (held != null) {
            view.setImageBitmap(held)
            return
        }
        // The same cover in the size of a line stands in until the larger one comes.
        val lesser = if (size == CoverWatch.LINE) null else memory.get(CoverWatch.Of(of.name, CoverWatch.LINE))
        if (lesser != null) view.setImageBitmap(lesser) else if (of in without) mark(view) else view.setImageDrawable(null)
        val views = waiting.getOrPut(of) { ArrayList() }
        views.removeAll { it.get() == null }
        if (views.none { it.get() === view }) views.add(WeakReference(view))
        load(of)
    }

    /**
     * A new connection. The helper may now have what it had no picture for, and what was being
     * asked for has no answer to come: the covers that views still wait for are asked for again.
     */
    fun anew() {
        watch.anew()
        without.clear()
        for (of in waiting.keys.toList()) {
            if (wanted(of)) load(of) else waiting.remove(of)
        }
    }

    private fun load(of: CoverWatch.Of) {
        if (of in busy || of in without || watch.asks(of)) return
        val file = file(of)
        busy.add(of)
        worker.execute {
            val picture = file?.takeIf { it.isFile }?.let { kept ->
                BitmapFactory.decodeFile(kept.path)?.also { kept.setLastModified(System.currentTimeMillis()) }
            }
            main.post {
                busy.remove(of)
                when {
                    picture != null -> arrived(of, picture)
                    // Nobody waits for it any more, or there is nobody to ask. A view that waits is served by [anew].
                    !wanted(of) || !connected() -> Unit
                    !watch.want(of) -> none(of)
                }
            }
        }
    }

    private fun arrived(of: CoverWatch.Of, picture: Bitmap) {
        memory.put(of, picture)
        for (view in waiting.remove(of).orEmpty()) {
            view.get()?.takeIf { it.getTag(R.id.cover_of) == of }?.setImageBitmap(picture)
        }
    }

    /**
     * The helper has no picture for this name, and it is not asked for again on this connection.
     * The views say so, but for one that has a smaller picture. They go on waiting, since [anew]
     * asks again.
     */
    private fun none(of: CoverWatch.Of) {
        without.add(of)
        for (view in waiting[of].orEmpty()) {
            view.get()?.takeIf { it.getTag(R.id.cover_of) == of && it.drawable == null }?.let(::mark)
        }
    }

    /** Puts the mark for no picture in a view that does not have it yet. */
    private fun mark(view: ImageView) {
        if (view.drawable == null || view.drawable is BitmapDrawable) view.setImageResource(R.drawable.ic_no_picture)
    }

    private fun forget(view: ImageView, of: CoverWatch.Of) {
        val views = waiting[of] ?: return
        views.removeAll { it.get() == null || it.get() === view }
        if (views.isEmpty()) {
            waiting.remove(of)
            watch.leave(of)
        }
    }

    private fun wanted(of: CoverWatch.Of): Boolean = waiting[of]?.any { it.get()?.getTag(R.id.cover_of) == of } == true

    private fun decode(bytes: ByteArray): Bitmap? = try {
        BitmapFactory.decodeByteArray(bytes, 0, bytes.size)
    } catch (_: Exception) {
        null
    }

    /** Where a cover is kept on the phone. The helper's name is used as it is when it is a plain one, and is hashed otherwise. */
    private fun file(of: CoverWatch.Of): File? {
        val folder = folder ?: return null
        val plain = of.name.length <= 64 && of.name.all { it in 'a'..'z' || it in 'A'..'Z' || it in '0'..'9' || it == '-' || it == '_' }
        val name = if (plain) of.name else MessageDigest.getInstance("SHA-256").digest(of.name.toByteArray()).joinToString("") { "%02x".format(it) }.take(40)
        return File(folder, "$name@${of.size}")
    }

    /** Writes a cover to the phone, whole or not at all, and puts the oldest away when there are too many. */
    private fun keep(file: File, bytes: ByteArray) {
        try {
            val folder = file.parentFile ?: return
            folder.mkdirs()
            val part = File(folder, file.name + ".part")
            part.writeBytes(bytes)
            if (!part.renameTo(file)) part.delete()
            val kept = folder.listFiles() ?: return
            if (kept.size > MOST_KEPT) {
                kept.sortedBy { it.lastModified() }.take(kept.size - MOST_KEPT + MOST_KEPT / 4).forEach { it.delete() }
            }
        } catch (_: Exception) {
            // A cover that could not be kept is asked for again another time.
        }
    }

    private companion object {
        /** The folder in the app's cache, with a folder in it for the helper paired with. */
        const val FOLDER = "covers"

        /** How much memory the pictures in use may take: some thirty covers in the size of a line, or a few large ones. */
        const val MEMORY = 6 * 1024 * 1024

        /** How many covers are kept on the phone. One in the size of a line is some 15 KB. */
        const val MOST_KEPT = 400
    }
}
