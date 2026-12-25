// SPDX-License-Identifier: GPL-3.0-only
package org.ratecue.remote.core

import java.io.ByteArrayInputStream
import java.io.ByteArrayOutputStream
import java.io.DataInputStream
import java.io.DataOutputStream

/**
 * The playing track's picture as the app keeps it on the phone, once [PictureWatch] says it is
 * settled. A track that is still current when the app is started again then has its picture with
 * nothing asked of the helper, and so nothing asked of Music.
 *
 * What is kept is the helper it came from, by the start of its certificate's mark; the helper's
 * name for the picture; the track's words as one number; the picture's mark; and the picture as it
 * came. No title is written.
 */
class KeptPicture(val helper: String, val ref: String, val words: Int, val mark: Int, val picture: ByteArray) {
    /** True when this is what would be kept for that track and that picture at that helper. */
    fun isOf(helper: String, ref: String, words: Int, mark: Int): Boolean =
        helper == this.helper && ref == this.ref && words == this.words && mark == this.mark

    /** What the file holds. */
    fun written(): ByteArray {
        val bytes = ByteArrayOutputStream(picture.size + 128)
        DataOutputStream(bytes).use { to ->
            to.writeInt(FORMAT)
            to.writeUTF(helper)
            to.writeUTF(ref)
            to.writeInt(words)
            to.writeInt(mark)
            to.writeInt(picture.size)
            to.write(picture)
        }
        return bytes.toByteArray()
    }

    companion object {
        /** The largest file that is read. The heaviest cover met at the largest size the helper gives was a fifth of this. */
        const val MOST = 4 * 1024 * 1024

        private const val FORMAT = 1

        /**
         * Reads what [written] wrote. Null for a file of another helper, for one that is cut short
         * or has more in it than was written, and for one whose picture is not the one its mark
         * tells of.
         */
        fun read(bytes: ByteArray, helper: String): KeptPicture? {
            if (bytes.size > MOST) return null
            return try {
                DataInputStream(ByteArrayInputStream(bytes)).use { from ->
                    if (from.readInt() != FORMAT) return null
                    if (from.readUTF() != helper) return null
                    val ref = from.readUTF()
                    val words = from.readInt()
                    val mark = from.readInt()
                    val size = from.readInt()
                    if (size <= 0 || size != from.available()) return null
                    val picture = ByteArray(size)
                    from.readFully(picture)
                    if (picture.contentHashCode() != mark) return null
                    KeptPicture(helper, ref, words, mark, picture)
                }
            } catch (_: Exception) {
                // A file that is not one of these is done without.
                null
            }
        }
    }
}
