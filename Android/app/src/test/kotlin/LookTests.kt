// SPDX-License-Identifier: GPL-3.0-only
package org.ratecue.remote

import org.ratecue.remote.core.Backdrop
import java.io.File
import kotlin.test.Test
import kotlin.test.assertTrue

/**
 * What is read in the app stands out from what is behind it as 4.5 to 1 or more, in both looks.
 * On the color a picture gives the ground, `BackdropTests` holds the dim words to the same.
 */
class LookTests {
    private val colors: Map<String, Int> = Regex("""<color name="([a-z_]+)">#([0-9A-Fa-f]{6})</color>""")
        .findAll(File("src/main/res/values/colors.xml").readText())
        .associate { it.groupValues[1] to it.groupValues[2].toInt(16) }

    private fun color(look: String, name: String): Int = checkNotNull(colors["${look}_$name"]) { "${look}_$name is not among the colors." }

    private fun standsOut(words: Int, ground: Int, what: String) {
        val (light, deep) = listOf(Backdrop.lightness(words), Backdrop.lightness(ground)).sortedDescending()
        val contrast = (light + 0.05) / (deep + 0.05)
        assertTrue(contrast >= 4.5, "$what stands out as $contrast to 1.")
    }

    @Test
    fun wordsOfEveryColorAreReadInBothLooks() {
        for (look in listOf("dark", "light")) {
            for (words in listOf("text", "text_dim", "accent", "confirmed", "estimate", "warning", "mark", "level")) {
                for (ground in listOf("background", "surface")) standsOut(color(look, words), color(look, ground), "$look: $words on the $ground")
            }
            standsOut(color(look, "on_accent"), color(look, "accent"), "$look: the words on a filled button")
        }
    }

    @Test
    fun aTitleThatStandsBackIsStillRead() {
        for (look in listOf("dark", "light")) {
            val ground = color(look, "background")
            standsOut(Backdrop.between(ground, color(look, "text"), STANDS_BACK.toDouble()), ground, "$look: a title that stands back")
        }
    }
}
