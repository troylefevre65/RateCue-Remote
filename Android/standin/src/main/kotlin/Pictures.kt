// SPDX-License-Identifier: GPL-3.0-only
package org.ratecue.remote.standin

import com.google.zxing.BarcodeFormat
import com.google.zxing.EncodeHintType
import com.google.zxing.qrcode.QRCodeWriter
import com.google.zxing.qrcode.decoder.ErrorCorrectionLevel
import org.ratecue.remote.core.Wire
import java.awt.Color
import java.awt.Font
import java.awt.Image
import java.awt.RenderingHints
import java.awt.image.BufferedImage
import java.io.ByteArrayOutputStream
import java.io.File
import javax.imageio.IIOImage
import javax.imageio.ImageIO
import javax.imageio.ImageWriteParam

/** The pictures the stand-in draws: a cover for each track, and a pairing's QR code. */
object Pictures {
    init {
        // Pictures are drawn in memory. No window is opened.
        System.setProperty("java.awt.headless", "true")
    }

    private val colors = listOf(0x2E4057, 0x8D5B4C, 0x048A81, 0x54478C, 0x9A031E, 0x5F0F40, 0x386641)

    /** Covers that came with a [MusicFile], by the album's title. They are given in place of the ones drawn here. */
    var given: Map<String, BufferedImage> = emptyMap()

    /** A cover that was given, at a size: every point of it counts, so that a small one is not ragged, and little is lost to the JPEG. */
    private fun sized(cover: BufferedImage, side: Int): ByteArray {
        val image = BufferedImage(side, side, BufferedImage.TYPE_INT_RGB)
        val pen = image.createGraphics()
        pen.drawImage(cover.getScaledInstance(side, side, Image.SCALE_AREA_AVERAGING), 0, 0, null)
        pen.dispose()
        val bytes = ByteArrayOutputStream()
        val writer = ImageIO.getImageWritersByFormatName("jpg").next()
        ImageIO.createImageOutputStream(bytes).use { out ->
            writer.output = out
            val fine = writer.defaultWriteParam.apply { compressionMode = ImageWriteParam.MODE_EXPLICIT; compressionQuality = 0.95f }
            writer.write(null, IIOImage(image, null, null), fine)
        }
        writer.dispose()
        return bytes.toByteArray()
    }

    /**
     * A made-up cover: a color for the track, its number, and the words. It is not the album's
     * artwork, which the stand-in does not have.
     */
    fun cover(index: Int, title: String, album: String, size: Int): ByteArray {
        val side = size.coerceIn(16, Wire.LARGEST_ARTWORK)
        given[album]?.let { return sized(it, side) }
        val image = BufferedImage(side, side, BufferedImage.TYPE_INT_RGB)
        val pen = image.createGraphics()
        pen.setRenderingHint(RenderingHints.KEY_ANTIALIASING, RenderingHints.VALUE_ANTIALIAS_ON)
        pen.setRenderingHint(RenderingHints.KEY_TEXT_ANTIALIASING, RenderingHints.VALUE_TEXT_ANTIALIAS_ON)
        pen.color = Color(colors[index % colors.size])
        pen.fillRect(0, 0, side, side)
        pen.color = Color(255, 255, 255, 40)
        pen.fillOval(-side / 4, side / 3, side, side)
        pen.color = Color.WHITE
        pen.font = Font(Font.SANS_SERIF, Font.BOLD, side / 2)
        pen.drawString((index + 1).toString(), side / 12, side / 2)
        pen.font = Font(Font.SANS_SERIF, Font.BOLD, maxOf(8, side / 16))
        pen.drawString(title, side / 12, side * 3 / 4)
        pen.font = Font(Font.SANS_SERIF, Font.PLAIN, maxOf(8, side / 22))
        pen.drawString("$album  ·  stand-in picture", side / 12, side * 3 / 4 + side / 12)
        pen.dispose()
        val bytes = ByteArrayOutputStream()
        ImageIO.write(image, "jpg", bytes)
        return bytes.toByteArray()
    }

    /**
     * A made-up cover for an album of the catalog, as a line of a list has one: a color for the
     * album, the first letters of its title, and the words. It is not the album's artwork.
     */
    fun albumCover(albumId: Int, title: String, artist: String, size: Int): ByteArray {
        val side = size.coerceIn(16, Wire.LARGEST_ARTWORK)
        given[title]?.let { return sized(it, side) }
        val image = BufferedImage(side, side, BufferedImage.TYPE_INT_RGB)
        val pen = image.createGraphics()
        pen.setRenderingHint(RenderingHints.KEY_ANTIALIASING, RenderingHints.VALUE_ANTIALIAS_ON)
        pen.setRenderingHint(RenderingHints.KEY_TEXT_ANTIALIASING, RenderingHints.VALUE_TEXT_ANTIALIAS_ON)
        pen.color = Color(colors[Math.floorMod(albumId, colors.size)])
        pen.fillRect(0, 0, side, side)
        pen.color = Color(255, 255, 255, 40)
        pen.fillOval(side / 3, -side / 4, side, side)
        pen.color = Color.WHITE
        pen.font = Font(Font.SANS_SERIF, Font.BOLD, side * 2 / 5)
        val letters = title.split(' ', '/').filter { it.isNotEmpty() }.take(2).joinToString("") { it.take(1).uppercase() }
        pen.drawString(letters, side / 12, side * 11 / 20)
        pen.font = Font(Font.SANS_SERIF, Font.BOLD, maxOf(8, side / 14))
        pen.drawString(title, side / 12, side * 3 / 4)
        pen.font = Font(Font.SANS_SERIF, Font.PLAIN, maxOf(7, side / 20))
        pen.drawString(artist, side / 12, side * 3 / 4 + side / 10)
        pen.dispose()
        val bytes = ByteArrayOutputStream()
        ImageIO.write(image, "jpg", bytes)
        return bytes.toByteArray()
    }

    /** Writes `text` as a QR code to a PNG file, with a quiet border, black on white. */
    fun writeQRCode(text: String, to: File, scale: Int = 8) {
        val hints = mapOf(EncodeHintType.ERROR_CORRECTION to ErrorCorrectionLevel.M, EncodeHintType.MARGIN to 4)
        val matrix = QRCodeWriter().encode(text, BarcodeFormat.QR_CODE, 0, 0, hints)
        val image = BufferedImage(matrix.width * scale, matrix.height * scale, BufferedImage.TYPE_INT_RGB)
        for (y in 0 until image.height) {
            for (x in 0 until image.width) {
                image.setRGB(x, y, if (matrix.get(x / scale, y / scale)) 0x000000 else 0xFFFFFF)
            }
        }
        to.parentFile?.mkdirs()
        ImageIO.write(image, "png", to)
    }
}
