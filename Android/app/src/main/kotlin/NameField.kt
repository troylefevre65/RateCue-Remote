// SPDX-License-Identifier: GPL-3.0-only
package org.ratecue.remote

import android.content.Context
import android.util.AttributeSet
import android.widget.EditText

/**
 * A field for names: of songs, albums and artists, and of this remote. Many of them are in no
 * dictionary. In a field of text Android underlines a word that it does not know in red, and a
 * tap on that word brings others to put in its place. Here it does neither.
 *
 * The keyboard is not told, and goes on offering words above its keys. With "textNoSuggestions"
 * for the field's kind of input it would offer none.
 */
class NameField(context: Context, attributes: AttributeSet?) : EditText(context, attributes) {
    override fun isSuggestionsEnabled(): Boolean = false
}
