// SPDX-License-Identifier: GPL-3.0-only
package org.ratecue.remote.core

import kotlin.test.Test
import kotlin.test.assertContentEquals
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertNotNull
import kotlin.test.assertNull
import kotlin.test.assertTrue

/** The playing track's picture as it is kept on the phone. The bytes here are no picture: the file does not look into them. */
class KeptPictureTests {
    private val helper = "0123456789abcdef"
    private val picture = ByteArray(2_000) { (it * 7).toByte() }
    private val kept = KeptPicture(helper, "track-1", 1234, picture.contentHashCode(), picture)

    @Test
    fun aFileOfAnotherFormOrLargerThanAnyCoverIsNotRead() {
        val later = kept.written()
        later[3] = (later[3] + 1).toByte()
        assertNull(KeptPicture.read(later, helper))
        val large = ByteArray(KeptPicture.MOST)
        assertNull(KeptPicture.read(KeptPicture(helper, "track-1", 1234, large.contentHashCode(), large).written(), helper))
    }

    @Test
    fun whatWasWrittenIsReadBackAsItWas() {
        val read = assertNotNull(KeptPicture.read(kept.written(), helper))
        assertEquals("track-1", read.ref)
        assertEquals(1234, read.words)
        assertEquals(picture.contentHashCode(), read.mark)
        assertContentEquals(picture, read.picture)
        assertTrue(read.isOf(helper, "track-1", 1234, picture.contentHashCode()))
        assertFalse(read.isOf(helper, "track-2", 1234, picture.contentHashCode()))
        assertFalse(read.isOf(helper, "track-1", 1235, picture.contentHashCode()))
        assertFalse(read.isOf(helper, "track-1", 1234, picture.contentHashCode() + 1))
        assertFalse(read.isOf("fedcba9876543210", "track-1", 1234, picture.contentHashCode()))
    }

    @Test
    fun aFileOfAnotherHelperIsNotRead() {
        assertNull(KeptPicture.read(kept.written(), "fedcba9876543210"))
    }

    @Test
    fun aFileThatIsCutShortOrHasMoreInItIsNotRead() {
        val written = kept.written()
        assertNull(KeptPicture.read(written.copyOf(written.size - 1), helper))
        assertNull(KeptPicture.read(written.copyOf(40), helper))
        assertNull(KeptPicture.read(written + 0.toByte(), helper))
        assertNull(KeptPicture.read(ByteArray(0), helper))
        assertNull(KeptPicture.read("not one of these".toByteArray(), helper))
    }

    @Test
    fun aPictureThatIsNotTheOneItsMarkTellsOfIsNotRead() {
        val written = kept.written()
        written[written.size - 5] = (written[written.size - 5] + 1).toByte()
        assertNull(KeptPicture.read(written, helper))
        // Nor one with no picture in it.
        assertNull(KeptPicture.read(KeptPicture(helper, "track-1", 1234, ByteArray(0).contentHashCode(), ByteArray(0)).written(), helper))
    }
}
