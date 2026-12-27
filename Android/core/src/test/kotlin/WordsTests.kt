// SPDX-License-Identifier: GPL-3.0-only
package org.ratecue.remote.core

import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertNotEquals

class WordsTests {
    @Test
    fun capitalsAndSpacesOfAnyKindDoNotCount() {
        assertEquals("take five", plainWords("Take Five"))
        assertEquals("take five", plainWords("  TAKE \t five\n"))
        // The space that no line is broken at, and the narrow one.
        assertEquals("take five", plainWords("\u00a0Take\u00a0\u202fFive\u00a0"))
        assertEquals("", plainWords(" \u00a0 "))
        assertEquals("", plainWords(""))
    }

    @Test
    fun helpersThatGaveNoAnswerAreNamed() {
        assertEquals("Hi-Fi Mac cannot be reached.", Says.away(listOf("Hi-Fi Mac")))
        assertEquals("Hi-Fi Mac and Study cannot be reached.", Says.away(listOf("Study", "Hi-Fi Mac")))
        assertEquals("Attic, Hi-Fi Mac and Study cannot be reached.", Says.away(listOf("Study", "Hi-Fi Mac", "Attic")))
    }

    @Test
    fun anAccentIsTheSameWrittenAsOneCharacterOrAsTwo() {
        assertEquals(plainWords("Caf\u00e9"), plainWords("Cafe\u0301"))
        assertEquals(plainWords("\u00c5sa"), plainWords("a\u030asa"))
        // Without its accent it is another word.
        assertNotEquals(plainWords("Caf\u00e9"), plainWords("Cafe"))
    }
}
