// SPDX-License-Identifier: GPL-3.0-only
package org.ratecue.remote

import com.google.zxing.BarcodeFormat
import com.google.zxing.qrcode.QRCodeWriter
import org.ratecue.remote.core.PairingLink
import kotlin.test.Test
import kotlin.test.assertEquals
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

    @Test
    fun aFrameWithNoCodeGivesNothing() {
        assertNull(QRFrames.read(ByteArray(640 * 480 * 3 / 2) { 0x60 }, 640, 480))
        assertNull(QRFrames.read(ByteArray(10), 640, 480), "A frame shorter than its size says is not read.")
        assertNull(QRFrames.read(ByteArray(0), 0, 0))
    }
}
