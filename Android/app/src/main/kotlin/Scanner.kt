// SPDX-License-Identifier: GPL-3.0-only
@file:Suppress("DEPRECATION", "OVERRIDE_DEPRECATION")

package org.ratecue.remote

import android.graphics.Matrix
import android.graphics.SurfaceTexture
import android.hardware.Camera
import android.os.Handler
import android.os.HandlerThread
import android.os.Looper
import android.view.TextureView
import com.google.zxing.BinaryBitmap
import com.google.zxing.DecodeHintType
import com.google.zxing.PlanarYUVLuminanceSource
import com.google.zxing.ReaderException
import com.google.zxing.ResultPoint
import com.google.zxing.ResultPointCallback
import com.google.zxing.common.BitMatrix
import com.google.zxing.common.DetectorResult
import com.google.zxing.common.GridSampler
import com.google.zxing.common.HybridBinarizer
import com.google.zxing.common.PerspectiveTransform
import com.google.zxing.multi.qrcode.detector.MultiDetector
import com.google.zxing.qrcode.decoder.Decoder
import com.google.zxing.qrcode.decoder.Version
import com.google.zxing.qrcode.detector.Detector
import com.google.zxing.qrcode.detector.FinderPattern
import kotlin.math.abs
import kotlin.math.max
import kotlin.math.min
import kotlin.math.roundToInt

/** Reads a QR code out of one frame of the camera. */
object QRFrames {
    private val hints = mapOf(DecodeHintType.TRY_HARDER to true, DecodeHintType.CHARACTER_SET to "UTF-8")

    /**
     * The text of the QR code in a frame, or null when none can be read. `frame` begins with the
     * frame's brightness, a byte a pixel, row by row: the form a camera's preview comes in.
     * `inverted` reads a code drawn light on dark.
     */
    fun read(frame: ByteArray, width: Int, height: Int, inverted: Boolean = false): String? {
        if (width <= 0 || height <= 0 || frame.size < width * height) return null
        val source = PlanarYUVLuminanceSource(frame, width, height, 0, 0, width, height, false)
        return try {
            val picture = BinaryBitmap(HybridBinarizer(if (inverted) source.invert() else source)).blackMatrix
            // As ZXing reads it, which is enough for a code seen square on.
            val found = try {
                Detector(picture).detect(hints)
            } catch (_: ReaderException) {
                null
            }
            val text = try {
                found?.let { Decoder().decode(it.bits, hints).text }
            } catch (_: ReaderException) {
                null
            }
            text ?: Slant.read(picture, found, hints)
        } catch (_: ReaderException) {
            null
        } catch (_: RuntimeException) {
            // A frame that is not a picture of a code at all is no reason to stop looking.
            null
        }
    }
}

/**
 * Reads a code that ZXing does not, because the camera saw it at a slant.
 *
 * ZXing places a code by its three corner marks and one small mark near the fourth corner. A
 * slant upsets each step of that:
 *
 * - **The small mark.** ZXing looks for it where it would be with the code seen square on, and
 *   takes the first group of squares there that looks like one. On the owner's phone, held to a
 *   screen so that one edge of the code was 9% longer than the other, the mark was three and a
 *   half squares from that place, a group of the code's own squares was taken for it, and a third
 *   of the code was read wrong, in every frame.
 * - **The corner marks.** ZXing stops looking once it has three things that look like them, and
 *   expects the three to be of one size. A slant makes them differ, and a group of the code's own
 *   squares is then taken for one.
 * - **The count of squares.** ZXing works it out from the corner marks' size, and gives up when
 *   the answer is not a size a code can have.
 *
 * Here every likely three of the corner marks in the picture is tried, with the sizes of code
 * near the one counted. For each, the fourth corner is put where the code's alignment marks fit
 * best: their places and their squares are fixed by the code's size, so how well a corner fits
 * is counted before any of the code is read. What is then read still has to pass the code's own
 * check.
 */
private object Slant {
    /** The smallest code with an alignment mark, and the largest that is fitted: 25 and 77 squares a side. */
    private const val SMALLEST = 25
    private const val LARGEST = 77

    /** No more of the picture's corner marks than this are put into threes, and no more threes than this are fitted. */
    private const val MOST_MARKS = 16
    private const val MOST_THREES = 8

    fun read(picture: BitMatrix, found: DetectorResult?, hints: Map<DecodeHintType, *>): String? {
        // The corner marks ZXing chose, when it chose any, with the size it counted.
        if (found != null && found.points.size >= 3) {
            fitted(picture, found.points[0], found.points[1], found.points[2], found.bits.width, hints)?.let { return it }
        }
        for (three in threes(picture, hints)) {
            fitted(picture, three.bottomLeft, three.topLeft, three.topRight, three.side, hints)?.let { return it }
        }
        return null
    }

    /** Three corner marks that could be one code's, and the squares a side that code would have. */
    private class Three(val bottomLeft: ResultPoint, val topLeft: ResultPoint, val topRight: ResultPoint, val side: Int, val unlikeness: Float)

    /** The likeliest threes of all the corner marks in the picture, the likeliest first. */
    private fun threes(picture: BitMatrix, hints: Map<DecodeHintType, *>): List<Three> {
        // ZXing's search for several codes in one picture looks at all of it, and tells of each mark it comes upon.
        val marks = ArrayList<FinderPattern>()
        val telling = HashMap<DecodeHintType, Any?>(hints)
        telling[DecodeHintType.NEED_RESULT_POINT_CALLBACK] = ResultPointCallback { point ->
            val known = marks.any { abs(it.x - point.x) < it.estimatedModuleSize && abs(it.y - point.y) < it.estimatedModuleSize }
            if (point is FinderPattern && !known && marks.size < MOST_MARKS) marks.add(point)
        }
        try {
            MultiDetector(picture).detectMulti(telling)
        } catch (_: ReaderException) {
            // It found no code of its own. The marks it came upon are what is wanted.
        }
        val threes = ArrayList<Three>()
        for (first in marks.indices) {
            for (second in first + 1 until marks.size) {
                for (third in second + 1 until marks.size) {
                    val points = arrayOf<ResultPoint>(marks[first], marks[second], marks[third])
                    ResultPoint.orderBestPatterns(points)
                    val across = ResultPoint.distance(points[1], points[2])
                    val down = ResultPoint.distance(points[1], points[0])
                    val sizes = floatArrayOf(marks[first].estimatedModuleSize, marks[second].estimatedModuleSize, marks[third].estimatedModuleSize)
                    val square = sizes.average().toFloat()
                    if (across <= 0f || down <= 0f || square <= 0f) continue
                    // A code's corner marks stand at a square's corners, more or less, and are much of a size.
                    val uneven = max(across, down) / min(across, down) - 1
                    val leaning = abs(
                        ((points[2].x - points[1].x) * (points[0].x - points[1].x) + (points[2].y - points[1].y) * (points[0].y - points[1].y)) / (across * down),
                    )
                    val unlike = sizes.max() / sizes.min() - 1
                    if (uneven > 0.5f || leaning > 0.5f || unlike > 0.6f) continue
                    val counted = (across + down) / 2 / square + 7
                    val side = ((counted - 1) / 4).roundToInt() * 4 + 1
                    if (side < SMALLEST - 4 || side > LARGEST + 4) continue
                    threes.add(Three(points[0], points[1], points[2], side, uneven + leaning + unlike))
                }
            }
        }
        return threes.sortedBy { it.unlikeness }.take(MOST_THREES)
    }

    /** The code with these corner marks and about `counted` squares a side, read with its fourth corner fitted. */
    private fun fitted(picture: BitMatrix, bottomLeft: ResultPoint, topLeft: ResultPoint, topRight: ResultPoint, counted: Int, hints: Map<DecodeHintType, *>): String? {
        // A slant can also put the count of the code's squares out by one size of code.
        for (side in intArrayOf(counted, counted - 4, counted + 4)) {
            if (side < SMALLEST || side > LARGEST) continue
            val marks = Marks(side)
            val square = (ResultPoint.distance(topLeft, topRight) + ResultPoint.distance(topLeft, bottomLeft)) / 2 / (side - 7)
            // Where the fourth corner would be with the code seen square on.
            var x = topRight.x - topLeft.x + bottomLeft.x
            var y = topRight.y - topLeft.y + bottomLeft.y
            var least = Int.MAX_VALUE
            // Looked for within a fifth of the code's side, a square apart, then twice more finely.
            var reach = side / 5f
            var step = 1f
            repeat(3) {
                val steps = (reach / step).roundToInt()
                var firstX = x
                var firstY = y
                var sumX = 0f
                var sumY = 0f
                var among = 0
                least = Int.MAX_VALUE
                for (down in -steps..steps) {
                    for (across in -steps..steps) {
                        val tryX = x + across * step * square
                        val tryY = y + down * step * square
                        val off = marks.off(picture, transform(side, topLeft, topRight, bottomLeft, tryX, tryY))
                        if (off < least) {
                            least = off
                            firstX = tryX
                            firstY = tryY
                            sumX = 0f
                            sumY = 0f
                            among = 0
                        }
                        if (off == least) {
                            sumX += tryX
                            sumY += tryY
                            among += 1
                        }
                    }
                }
                // The middle of the places that fit best, when it fits as well as they do.
                val middleX = sumX / among
                val middleY = sumY / among
                if (marks.off(picture, transform(side, topLeft, topRight, bottomLeft, middleX, middleY)) <= least) {
                    x = middleX
                    y = middleY
                } else {
                    x = firstX
                    y = firstY
                }
                reach = step
                step /= 4
            }
            // A corner that fits no better than chance is not this code's.
            if (least * 4 > marks.count) continue
            try {
                val squares = GridSampler.getInstance().sampleGrid(picture, side, side, transform(side, topLeft, topRight, bottomLeft, x, y))
                return Decoder().decode(squares, hints).text
            } catch (_: ReaderException) {
                // Not a code of this size.
            }
        }
        return null
    }

    /** From the code's squares to the picture, with the code's fourth corner at `x`, `y`. */
    private fun transform(side: Int, topLeft: ResultPoint, topRight: ResultPoint, bottomLeft: ResultPoint, x: Float, y: Float): PerspectiveTransform {
        val far = side - 3.5f
        return PerspectiveTransform.quadrilateralToQuadrilateral(
            3.5f, 3.5f, far, 3.5f, far, far, 3.5f, far,
            topLeft.x, topLeft.y, topRight.x, topRight.y, x, y, bottomLeft.x, bottomLeft.y,
        )
    }

    /** The squares of the alignment marks of a code `side` squares a side: where each is, and whether it is dark. */
    private class Marks(side: Int) {
        private val at: FloatArray
        private val dark: BooleanArray
        private val seen: FloatArray
        val count: Int

        init {
            val centres = Version.getVersionForNumber((side - 17) / 4).alignmentPatternCenters
            val last = centres.size - 1
            val places = ArrayList<Float>()
            val darks = ArrayList<Boolean>()
            for (row in centres.indices) {
                for (column in centres.indices) {
                    // Three of the places are the corner marks' own.
                    if ((row == 0 && (column == 0 || column == last)) || (row == last && column == 0)) continue
                    for (down in -2..2) {
                        for (across in -2..2) {
                            places.add(centres[column] + across + 0.5f)
                            places.add(centres[row] + down + 0.5f)
                            // A dark square in a light ring in a dark ring.
                            darks.add(max(abs(across), abs(down)) != 1)
                        }
                    }
                }
            }
            at = places.toFloatArray()
            dark = darks.toBooleanArray()
            seen = FloatArray(at.size)
            count = dark.size
        }

        /** How many of the marks' squares the picture has otherwise, placed by `transform`. */
        fun off(picture: BitMatrix, transform: PerspectiveTransform): Int {
            at.copyInto(seen)
            transform.transformPoints(seen)
            var off = 0
            for (index in 0 until count) {
                val x = seen[index * 2].toInt()
                val y = seen[index * 2 + 1].toInt()
                if (x < 0 || y < 0 || x >= picture.width || y >= picture.height || picture.get(x, y) != dark[index]) off += 1
            }
            return off
        }
    }
}

/**
 * The camera, looking for a QR code, shown in `view` while it looks. It keeps no picture: each
 * frame is read for a code and dropped.
 *
 * It uses the camera interface that every Android version from the oldest this app runs on still
 * has. `read` is given each code found, on the main thread, and answers whether that was the one
 * wanted. `failed` is called there when the camera cannot be used.
 */
class Scanner(
    private val view: TextureView,
    private val read: (String) -> Boolean,
    private val failed: () -> Unit,
) : TextureView.SurfaceTextureListener, Camera.PreviewCallback {
    private val main = Handler(Looper.getMainLooper())
    private val thread = HandlerThread("qr-scanner")
    private lateinit var worker: Handler
    private var camera: Camera? = null
    private val info = Camera.CameraInfo()

    /** How the screen is turned, in quarter turns: `Display.getRotation()`. */
    @Volatile
    private var turned = 0
    private var width = 0
    private var height = 0
    private var frames = 0

    @Volatile
    private var stopped = false

    fun start() {
        thread.start()
        worker = Handler(thread.looper)
        view.surfaceTextureListener = this
        view.surfaceTexture?.let(::open)
    }

    fun stop() {
        if (stopped) return
        stopped = true
        view.surfaceTextureListener = null
        worker.post {
            release()
            thread.quitSafely()
        }
    }

    override fun onSurfaceTextureAvailable(surface: SurfaceTexture, width: Int, height: Int) = open(surface)

    override fun onSurfaceTextureSizeChanged(surface: SurfaceTexture, width: Int, height: Int) = Unit

    /**
     * A frame of the camera's has come on the screen. A device that is turned right round, from one
     * of its sides to the other, has its screen as wide and as high as before, and Android begins no
     * activity anew for it, nor tells one. So it is looked at here.
     */
    override fun onSurfaceTextureUpdated(surface: SurfaceTexture) {
        val now = view.display?.rotation ?: return
        if (now == turned || stopped) return
        turned = now
        worker.post(::upright)
    }

    override fun onSurfaceTextureDestroyed(surface: SurfaceTexture): Boolean {
        if (!stopped) worker.post { release() }
        return true
    }

    private fun open(surface: SurfaceTexture) {
        view.display?.let { turned = it.rotation }
        worker.post {
            if (stopped || camera != null) return@post
            try {
                val id = (0 until Camera.getNumberOfCameras()).firstOrNull {
                    Camera.getCameraInfo(it, info)
                    info.facing == Camera.CameraInfo.CAMERA_FACING_BACK
                } ?: 0
                Camera.getCameraInfo(id, info)
                val opened = Camera.open(id)
                camera = opened
                // A camera that stops by itself, or whose service ends, is said to have failed:
                // the person is not left looking at a still picture.
                opened.setErrorCallback { _, _ ->
                    release()
                    main.post { if (!stopped) failed() }
                }
                val settings = opened.parameters
                // About 1280 by 720: enough to read a code off a screen, and quick on an old phone.
                val size = settings.supportedPreviewSizes.minByOrNull { Math.abs(it.width * it.height - 1280 * 720) }
                if (size != null) settings.setPreviewSize(size.width, size.height)
                if (settings.supportedFocusModes.orEmpty().contains(Camera.Parameters.FOCUS_MODE_CONTINUOUS_PICTURE)) {
                    settings.focusMode = Camera.Parameters.FOCUS_MODE_CONTINUOUS_PICTURE
                }
                opened.parameters = settings
                val chosen = opened.parameters.previewSize
                width = chosen.width
                height = chosen.height
                upright()
                opened.setPreviewTexture(surface)
                opened.startPreview()
                opened.setOneShotPreviewCallback(this)
            } catch (_: Exception) {
                release()
                main.post { if (!stopped) failed() }
            }
        }
    }

    /** Has the camera's picture stand upright on a screen that is turned so. Called on the scanner's thread. */
    private fun upright() {
        val camera = camera ?: return
        val degrees = turned * 90
        val turn = if (info.facing == Camera.CameraInfo.CAMERA_FACING_FRONT) {
            (360 - (info.orientation + degrees) % 360) % 360
        } else {
            (info.orientation - degrees + 360) % 360
        }
        try {
            camera.setDisplayOrientation(turn)
        } catch (_: RuntimeException) {
            // A camera that has just gone. Its picture goes with it.
            return
        }
        main.post { fit(turn) }
    }

    /** Called on the scanner's thread with one frame. */
    override fun onPreviewFrame(frame: ByteArray?, camera: Camera?) {
        if (stopped || frame == null) return
        frames += 1
        // Every fourth frame is read as a code drawn light on dark.
        val text = QRFrames.read(frame, width, height, inverted = frames % 4 == 0)
        if (text == null) {
            again(after = 0)
        } else {
            main.post {
                if (!stopped && !read(text)) again(after = 1_500)
            }
        }
    }

    private fun again(after: Long) {
        worker.postDelayed({
            try {
                if (!stopped) camera?.setOneShotPreviewCallback(this)
            } catch (_: Exception) {
                // The camera was let go in the meantime.
            }
        }, after)
    }

    private fun release() {
        val held = camera ?: return
        camera = null
        try {
            held.setOneShotPreviewCallback(null)
            held.stopPreview()
        } catch (_: Exception) {
            // It had not started.
        }
        held.release()
    }

    /** Fills the view with the camera's picture without stretching it: what does not fit is cut off at the edges. */
    private fun fit(turn: Int) {
        val wide = view.width.toFloat()
        val high = view.height.toFloat()
        if (wide <= 0 || high <= 0 || width <= 0 || height <= 0) return
        val picture = if (turn % 180 == 90) height.toFloat() / width else width.toFloat() / height
        val frame = wide / high
        val matrix = Matrix()
        if (frame > picture) matrix.setScale(1f, frame / picture, wide / 2, high / 2) else matrix.setScale(picture / frame, 1f, wide / 2, high / 2)
        view.setTransform(matrix)
    }
}
