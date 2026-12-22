// SPDX-License-Identifier: GPL-3.0-only
package org.ratecue.remote

import com.google.zxing.BarcodeFormat
import com.google.zxing.BinaryBitmap
import com.google.zxing.DecodeHintType
import com.google.zxing.EncodeHintType
import com.google.zxing.PlanarYUVLuminanceSource
import com.google.zxing.ReaderException
import com.google.zxing.common.HybridBinarizer
import com.google.zxing.common.PerspectiveTransform
import com.google.zxing.qrcode.QRCodeReader
import com.google.zxing.qrcode.QRCodeWriter
import com.google.zxing.qrcode.decoder.ErrorCorrectionLevel
import org.ratecue.remote.core.PairingLink
import java.util.Random
import kotlin.math.floor
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertNotNull
import kotlin.test.assertNull

/** The reading of a pairing's QR code out of a camera frame, with no camera: the frame is drawn here. */
class QRFramesTests {
    private val link = "ratecue-remote://pair?host=192.168.1.20&port=47826" +
        "&cert=4d06376a866577789163c644516fd9f0b6acc265c3a00783f93b04bc6773e303&secret=e39b3a121e18cc48b59cfca56b3ce617"

    /** A camera frame of a screen showing the code: brightness first, a byte a pixel, then the color the reader passes over. */
    private fun frame(text: String, width: Int, height: Int, scale: Int, dark: Int, light: Int): ByteArray {
        val code = QRCodeWriter().encode(text, BarcodeFormat.QR_CODE, 0, 0)
        val left = (width - code.width * scale) / 2
        val top = (height - code.height * scale) / 2
        val frame = ByteArray(width * height * 3 / 2) { 0x80.toByte() }
        for (y in 0 until height) {
            for (x in 0 until width) {
                val column = (x - left) / scale
                val row = (y - top) / scale
                val inside = x >= left && y >= top && column < code.width && row < code.height
                frame[y * width + x] = (if (inside && code.get(column, row)) dark else light).toByte()
            }
        }
        return frame
    }

    @Test
    fun aPairingCodeIsReadOutOfAFrame() {
        val read = QRFrames.read(frame(link, 1280, 720, scale = 6, dark = 20, light = 230), 1280, 720)
        assertEquals(link, read)
        assertNotNull(PairingLink.parse(assertNotNull(read)), "What the camera reads is a link the app pairs by.")
    }

    @Test
    fun aCodeDrawnLightOnDarkIsReadWhenAskedThatWay() {
        val reversed = frame(link, 1280, 720, scale = 6, dark = 230, light = 20)
        assertEquals(link, QRFrames.read(reversed, 1280, 720, inverted = true))
    }

    /**
     * A camera frame of the code in a light window on a dark screen, seen at a slant. `corners`
     * are where the middles of the code's corner marks are in the frame, across then down: the
     * top left, the top right, the bottom right, where a code has no mark, and the bottom left.
     * The code is drawn as the helper draws it, and `blurred` as a camera out of focus sees it.
     */
    private fun slanted(text: String, width: Int, height: Int, corners: FloatArray, blurred: Boolean = false): ByteArray {
        val code = QRCodeWriter().encode(text, BarcodeFormat.QR_CODE, 0, 0, mapOf(EncodeHintType.ERROR_CORRECTION to ErrorCorrectionLevel.M))
        // The writer leaves a light edge four squares wide around the code.
        val near = 4 + 3.5f
        val far = code.width - 4 - 3.5f
        val toCode = PerspectiveTransform.quadrilateralToQuadrilateral(
            corners[0], corners[1], corners[2], corners[3], corners[4], corners[5], corners[6], corners[7],
            near, near, far, near, far, far, near, far,
        )
        var frame = ByteArray(width * height * 3 / 2) { 0x80.toByte() }
        val row = FloatArray(width * 2)
        for (y in 0 until height) {
            for (x in 0 until width) {
                row[x * 2] = x + 0.5f
                row[x * 2 + 1] = y + 0.5f
            }
            toCode.transformPoints(row)
            for (x in 0 until width) {
                val column = floor(row[x * 2]).toInt()
                val line = floor(row[x * 2 + 1]).toInt()
                val inside = column >= 0 && line >= 0 && column < code.width && line < code.height
                frame[y * width + x] = (if (!inside) 40 else if (code.get(column, line)) 20 else 230).toByte()
            }
        }
        if (blurred) {
            // Each pixel twice becomes the mean of itself and the eight around it.
            repeat(2) {
                val next = frame.copyOf()
                for (y in 1 until height - 1) {
                    for (x in 1 until width - 1) {
                        var sum = 0
                        for (down in -1..1) for (across in -1..1) sum += frame[(y + down) * width + x + across].toInt() and 0xFF
                        next[y * width + x] = (sum / 9).toByte()
                    }
                }
                frame = next
            }
        }
        return frame
    }

    /** Whether ZXing reads the frame by itself, as the scanner first did. */
    private fun readByZXingAlone(frame: ByteArray, width: Int, height: Int, text: String): Boolean = try {
        val source = PlanarYUVLuminanceSource(frame, width, height, 0, 0, width, height, false)
        QRCodeReader().decode(BinaryBitmap(HybridBinarizer(source)), mapOf(DecodeHintType.TRY_HARDER to true)).text == text
    } catch (_: ReaderException) {
        false
    }

    private fun linkWith(secret: String) = link.substringBefore("&secret=") + "&secret=" + secret

    /**
     * The slants. The first is the code as the owner's phone saw it on a screen on Dec 22, 2026,
     * when no frame was read: the right edge 7% longer than the left. In the next four one edge
     * is 9% longer than the one across from it, and in the two after those 18%.
     */
    private val slants = mapOf(
        "as the phone saw it" to floatArrayOf(284f, 75f, 819f, 62f, 815f, 615f, 303f, 592f),
        "the right edge longer" to floatArrayOf(390f, 110f, 890f, 88f, 890f, 632f, 390f, 610f),
        "the left edge longer" to floatArrayOf(390f, 88f, 890f, 110f, 890f, 610f, 390f, 632f),
        "the bottom edge longer" to floatArrayOf(390f, 110f, 890f, 110f, 912f, 610f, 368f, 610f),
        "the top edge longer" to floatArrayOf(368f, 110f, 912f, 110f, 890f, 610f, 390f, 610f),
        "the right edge much longer" to floatArrayOf(390f, 110f, 890f, 65f, 890f, 655f, 390f, 610f),
        "the bottom edge much longer" to floatArrayOf(390f, 110f, 890f, 110f, 935f, 610f, 345f, 610f),
        "square on" to floatArrayOf(390f, 110f, 890f, 110f, 890f, 610f, 390f, 610f),
    )

    @Test
    fun everyCodeIsReadAtEverySlant() {
        // Forty pairings' codes, the same forty each time, at each slant, sharp and blurred.
        for ((name, corners) in slants) {
            val random = Random(7)
            repeat(40) {
                val text = linkWith(buildString { repeat(32) { append("0123456789abcdef"[random.nextInt(16)]) } })
                for (blurred in listOf(false, true)) {
                    val read = QRFrames.read(slanted(text, 1280, 720, corners, blurred), 1280, 720)
                    assertEquals(text, read, "With $name${if (blurred) ", blurred" else ""}.")
                }
            }
        }
    }

    @Test
    fun theSlantsAreOnesThatZXingAloneDoesNotRead() {
        // Were ZXing to read these, the test above would no longer show that the scanner's own reading works.
        val misread = listOf(
            "as the phone saw it" to "084259a72338f264c249028ebb3c2044",
            "the left edge longer" to "bab057ebb95f14db1ae1a1cb9b794969",
            "the top edge longer" to "22265cc9b2575497f183639aa854acc1",
            "the right edge much longer" to "c93b5dda1f74891e91b06cdd7c77ef1a",
            "the bottom edge much longer" to "bab057ebb95f14db1ae1a1cb9b794969",
        )
        for ((name, secret) in misread) {
            val text = linkWith(secret)
            val frame = slanted(text, 1280, 720, slants.getValue(name))
            assertFalse(readByZXingAlone(frame, 1280, 720, text), "ZXing alone now reads the code with the secret $secret, $name.")
            assertEquals(text, QRFrames.read(frame, 1280, 720), "With $name.")
        }
    }

    @Test
    fun aFrameWithNoCodeGivesNothing() {
        assertNull(QRFrames.read(ByteArray(640 * 480 * 3 / 2) { 0x60 }, 640, 480))
        assertNull(QRFrames.read(ByteArray(10), 640, 480), "A frame shorter than its size says is not read.")
        assertNull(QRFrames.read(ByteArray(0), 0, 0))
    }
}
