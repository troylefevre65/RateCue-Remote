// SPDX-License-Identifier: GPL-3.0-only
package org.ratecue.remote.core

import kotlinx.serialization.json.JsonObject
import java.util.Calendar
import java.util.GregorianCalendar
import java.util.TimeZone

/**
 * What the helper says of the releases, in the reply to `updates`: which helper answers, which
 * released helper is the newest and whether it is a later one, and which released app is the
 * newest. The owner asked for the check on Dec 24, 2026.
 *
 * The helper looks, where the project is published, and compares its own version for itself. It
 * does not know which app a handset runs, so the app holds its own version against the newest
 * one. Neither fetches or installs anything: the check tells, and no more. Where a newer app is,
 * the app has the address of its page for the device's own browser.
 */
data class Releases(
    /** When the helper last looked at the releases, as it wrote it: a time in UTC. */
    val lookedAt: String? = null,
    /** The helper that answers. */
    val helper: Release? = null,
    /** The newest released helper. Null when none is released. */
    val newestHelper: Release? = null,
    /** True when the newest released helper has a later version than the one that answers. That is the helper's own comparing. */
    val helperNewer: Boolean = false,
    /** The newest released app. Null while none is released. */
    val newestApp: Release? = null,
) {
    /** One build of the helper or of the app: its version, and its build's number, its commit and the time it was published where each is said. */
    data class Release(val version: String, val build: Int? = null, val commit: String? = null, val published: String? = null) {
        companion object {
            /** Null for what names no version. */
            fun read(fields: JsonObject): Release? {
                val version = fields.text("version")?.trim()?.takeIf { it.isNotEmpty() && it.length <= LONGEST && it.none(Char::isISOControl) } ?: return null
                return Release(version, fields.whole("build")?.takeIf { it > 0 }, word(fields.text("commit")), word(fields.text("published")))
            }
        }
    }

    /** How this app stands against the newest released one. */
    enum class Standing {
        /** No app is released. */
        NoneReleased,

        /** The newest released app has a later version than this one. */
        Newer,

        /** It has this app's version, and no other commit is known of it. */
        Same,

        /** It has this app's version and was built from another commit. Two commits have no order the app can read, so neither is called the newer. */
        OtherCommit,

        /** This app has a later version than any that is released, as a build under way has. */
        Earlier,

        /** One of the two versions is not written as numbers with dots between, and so they are not compared. */
        NotCompared,
    }

    /**
     * Holds this app's version and commit against the newest released app. `commit` is empty for
     * a build that does not know its commit, or whose files had been changed since.
     */
    fun app(version: String, commit: String): Standing {
        val newest = newestApp ?: return Standing.NoneReleased
        val order = order(newest.version, version) ?: return Standing.NotCompared
        return when {
            order > 0 -> Standing.Newer
            order < 0 -> Standing.Earlier
            newest.commit != null && commit.isNotEmpty() && newest.commit != commit -> Standing.OtherCommit
            else -> Standing.Same
        }
    }

    /** The page of the newest released app where that is a newer one than this, for the device's own browser. Null where it is not. */
    fun newerAppPage(version: String, commit: String): String? =
        newestApp?.takeIf { app(version, commit) == Standing.Newer }?.let(::page)

    companion object {
        private const val LONGEST = 40

        /** Where this project is published. */
        private const val PROJECT = "https://github.com/troylefevre65/RateCue-Remote"

        /** How a released app's version and commit are written. */
        private val VERSION = Regex("[0-9]{1,9}(\\.[0-9]{1,9}){0,3}")
        private val COMMIT = Regex("[0-9a-f]{7,40}")

        /**
         * The page of a released app. `make-release.sh` tags it `app-<version>-<commit>`.
         *
         * The address is made here. What the helper said goes into it only where it is written as a
         * version and as a commit, so nothing that comes over the network can lead the browser
         * anywhere else. For what is written otherwise it is the list of the app's releases.
         */
        fun page(app: Release): String =
            if (VERSION.matches(app.version) && app.commit != null && COMMIT.matches(app.commit)) {
                "$PROJECT/releases/tag/app-${app.version}-${app.commit}"
            } else {
                "$PROJECT/releases?q=apk"
            }

        /** One word of forty characters at most, as a commit and a time are. */
        private fun word(text: String?): String? = text?.takeIf { it.length in 1..LONGEST && it.none { c -> c.isWhitespace() || c.isISOControl() } }

        /** Reads the `updates` of a reply. What is not said is left out, and nothing is made up for it. */
        fun read(fields: JsonObject): Releases {
            val helper = fields.part("helper")
            return Releases(
                lookedAt = word(fields.text("lookedAt")),
                helper = helper?.let(Release::read),
                newestHelper = helper?.part("newest")?.let(Release::read),
                helperNewer = helper?.flag("newer") == true,
                newestApp = fields.part("app")?.part("newest")?.let(Release::read),
            )
        }

        /**
         * Which of two versions is the later: above 0 when the first is, below when the second
         * is, and 0 when they are the same. A version is numbers with dots between, and one with
         * fewer numbers counts as having 0 for the rest. Null when either is written otherwise.
         */
        fun order(one: String, other: String): Int? {
            fun numbers(version: String): List<Int>? =
                version.trim().split('.').map { part -> part.takeIf { it.length in 1..9 && it.all(Char::isDigit) }?.toInt() ?: return null }
            val first = numbers(one) ?: return null
            val second = numbers(other) ?: return null
            for (at in 0 until maxOf(first.size, second.size)) {
                val by = (first.getOrNull(at) ?: 0).compareTo(second.getOrNull(at) ?: 0)
                if (by != 0) return by
            }
            return 0
        }

        private val MONTHS = listOf("Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec")

        /**
         * The day of a time the helper wrote, in words: `Dec 25, 2026` from
         * `2026-12-26T01:46:08.000Z`, read in New York. The helper writes its times in UTC, by which
         * what was released in America on one evening is of the next day. What is written as a day
         * alone is said as it is. Null for what does not begin with a day.
         */
        fun day(time: String?, zone: TimeZone = TimeZone.getDefault()): String? {
            Stamp.millis(time)?.let { at ->
                val there = GregorianCalendar(zone).apply { timeInMillis = at }
                return "${MONTHS[there.get(Calendar.MONTH)]} ${there.get(Calendar.DAY_OF_MONTH)}, ${there.get(Calendar.YEAR)}"
            }
            val parts = time?.take(10)?.split('-')?.takeIf { time.length == 10 || time.getOrNull(10) == 'T' } ?: return null
            if (parts.size != 3 || parts[0].length != 4 || parts[1].length != 2 || parts[2].length != 2 || parts.any { part -> !part.all(Char::isDigit) }) return null
            val month = MONTHS.getOrNull(parts[1].toInt() - 1) ?: return null
            val day = parts[2].toInt().takeIf { it in 1..31 } ?: return null
            return "$month $day, ${parts[0]}"
        }
    }
}
