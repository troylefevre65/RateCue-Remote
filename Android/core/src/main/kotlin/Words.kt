// SPDX-License-Identifier: GPL-3.0-only
package org.ratecue.remote.core

import java.text.Normalizer
import java.util.Locale

/** The first `most` places of a text, and one fewer where the last of them would be half a character. */
internal fun String.cutTo(most: Int): String =
    if (length <= most) this else substring(0, if (this[most - 1].isHighSurrogate()) most - 1 else most)

/**
 * A title or a name as it is held against another. Two that say the same are then the same,
 * whichever way each came: from Music's state, from a line of Apple Music, or from Up Next.
 *
 * Capitals do not count. Spaces of any kind and number are one plain space, and there are none at
 * the ends. A letter with its accent is one letter, whether it came as one character or as two.
 */
internal fun plainWords(text: String): String {
    val plain = StringBuilder(text.length)
    for (letter in Normalizer.normalize(text, Normalizer.Form.NFC)) {
        if (!letter.isWhitespace()) {
            plain.append(letter)
        } else if (plain.isNotEmpty() && plain.last() != ' ') {
            plain.append(' ')
        }
    }
    return plain.trimEnd().toString().lowercase(Locale.ROOT)
}
