// SPDX-License-Identifier: GPL-3.0-only
package org.ratecue.remote

import android.app.Activity
import android.content.ActivityNotFoundException
import android.content.Intent
import android.net.Uri

// What is left to other apps on the device. This one goes on reaching nothing but the helper.

/** Opens a page in the device's own browser. False where it has none. */
fun Activity.browse(page: String): Boolean = try {
    // In a task of the browser's own. Some browsers would else come to stand on this app's screens, and the app's
    // mark on the launcher would then bring the page and not the remote.
    startActivity(Intent(Intent.ACTION_VIEW, Uri.parse(page)).addCategory(Intent.CATEGORY_BROWSABLE).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
    true
} catch (_: ActivityNotFoundException) {
    false
}

/** Hands words on to whatever the listener picks for them in the device's own list, such as a mail or a message. `title` is over that list where Android shows one. */
fun Activity.send(words: String, subject: String, title: String) {
    val note = Intent(Intent.ACTION_SEND).setType("text/plain").putExtra(Intent.EXTRA_TEXT, words).putExtra(Intent.EXTRA_SUBJECT, subject)
    startActivity(Intent.createChooser(note, title))
}
