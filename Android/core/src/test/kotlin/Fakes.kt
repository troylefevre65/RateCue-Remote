// SPDX-License-Identifier: GPL-3.0-only
package org.ratecue.remote.core

import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonElement
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.doubleOrNull
import java.io.File

/** A clock the test moves by hand. What was asked for later runs when the clock reaches it. */
class FakeTimer : Timer {
    private class Job(val at: Long, val action: () -> Unit, var cancelled: Boolean = false)

    var now = 1_000_000L
    private val jobs = ArrayList<Job>()

    /** How many things are still to be done later. */
    val waiting: Int get() = jobs.count { !it.cancelled }

    override fun tick(): Long = now

    override fun after(millis: Long, action: () -> Unit): Timer.Pending {
        val job = Job(now + millis, action)
        jobs.add(job)
        return Timer.Pending { job.cancelled = true }
    }

    fun pass(millis: Long) {
        val until = now + millis
        while (true) {
            val next = jobs.filter { !it.cancelled && it.at <= until }.minByOrNull { it.at } ?: break
            jobs.remove(next)
            now = next.at
            next.action()
        }
        now = until
    }
}

/** A connection that goes nowhere. The test plays the helper's part by calling `events`. */
class FakeLine : Line {
    var events: Line.Events? = null
    val sent = ArrayList<String>()
    var opens = 0
    var closes = 0
    var broken = false

    override fun open(events: Line.Events) {
        this.events = events
        opens += 1
    }

    override fun send(text: String): Boolean {
        if (broken) return false
        sent.add(text)
        return true
    }

    override fun close() {
        closes += 1
    }

    /** The last message sent, as its fields. */
    fun last(): JsonObject = Json.parseToJsonElement(sent.last()) as JsonObject
}

/** The example messages in `Protocol/fixtures`, which the helper's tests read too. */
object Fixtures {
    private val folder = File(System.getProperty("ratecue.fixtures") ?: error("ratecue.fixtures is not set"))

    fun read(name: String): Map<String, JsonObject> =
        (Json.parseToJsonElement(File(folder, name).readText(Charsets.UTF_8)) as JsonObject)
            .mapValues { it.value as JsonObject }

    /** True when two messages say the same thing. `61` and `61.0` are the same number. */
    fun same(a: JsonElement?, b: JsonElement?): Boolean = when {
        a is JsonObject && b is JsonObject -> a.keys == b.keys && a.keys.all { same(a[it], b[it]) }
        a is JsonArray && b is JsonArray -> a.size == b.size && a.indices.all { same(a[it], b[it]) }
        a is JsonPrimitive && b is JsonPrimitive ->
            if (a.isString || b.isString) a.isString == b.isString && a.content == b.content
            else a.doubleOrNull?.let { it == b.doubleOrNull } ?: (a.content == b.content)
        else -> false
    }
}
