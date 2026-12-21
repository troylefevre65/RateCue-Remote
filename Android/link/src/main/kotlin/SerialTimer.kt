// SPDX-License-Identifier: GPL-3.0-only
package org.ratecue.remote.link

import org.ratecue.remote.core.Timer
import java.util.concurrent.Executors
import java.util.concurrent.ScheduledExecutorService
import java.util.concurrent.TimeUnit

/**
 * One thread that a session lives on, where there is no main thread to use: in the tests and in
 * command-line tools. The Android app uses its main thread instead.
 */
class SerialTimer : Timer {
    private val thread: ScheduledExecutorService = Executors.newSingleThreadScheduledExecutor { work ->
        Thread(work, "ratecue-remote-session").apply { isDaemon = true }
    }

    override fun tick(): Long = System.nanoTime() / 1_000_000

    override fun after(millis: Long, action: () -> Unit): Timer.Pending {
        val future = thread.schedule(action, millis, TimeUnit.MILLISECONDS)
        return Timer.Pending { future.cancel(false) }
    }

    /** Runs `action` on the session's thread. */
    fun run(action: () -> Unit) {
        thread.execute(action)
    }

    /** Runs `action` on the session's thread and waits for what it gives. */
    fun <T> ask(action: () -> T): T = thread.submit(action).get(10, TimeUnit.SECONDS)

    fun shutDown() {
        thread.shutdownNow()
    }
}
