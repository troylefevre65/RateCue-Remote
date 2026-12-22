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
import com.google.zxing.common.HybridBinarizer
import com.google.zxing.qrcode.QRCodeReader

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
        val reader = QRCodeReader()
        return try {
            reader.decode(BinaryBitmap(HybridBinarizer(if (inverted) source.invert() else source)), hints).text
        } catch (_: ReaderException) {
            null
        } catch (_: RuntimeException) {
            // A frame that is not a picture of a code at all is no reason to stop looking.
            null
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
    /** How the screen is turned, in quarter turns: `Display.getRotation()`. */
    private val rotation: Int,
    private val read: (String) -> Boolean,
    private val failed: () -> Unit,
) : TextureView.SurfaceTextureListener, Camera.PreviewCallback {
    private val main = Handler(Looper.getMainLooper())
    private val thread = HandlerThread("qr-scanner")
    private lateinit var worker: Handler
    private var camera: Camera? = null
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

    override fun onSurfaceTextureUpdated(surface: SurfaceTexture) = Unit

    override fun onSurfaceTextureDestroyed(surface: SurfaceTexture): Boolean {
        if (!stopped) worker.post { release() }
        return true
    }

    private fun open(surface: SurfaceTexture) {
        worker.post {
            if (stopped || camera != null) return@post
            try {
                val info = Camera.CameraInfo()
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
                val degrees = rotation * 90
                val turn = if (info.facing == Camera.CameraInfo.CAMERA_FACING_FRONT) {
                    (360 - (info.orientation + degrees) % 360) % 360
                } else {
                    (info.orientation - degrees + 360) % 360
                }
                opened.setDisplayOrientation(turn)
                opened.setPreviewTexture(surface)
                opened.startPreview()
                opened.setOneShotPreviewCallback(this)
                main.post { fit(turn) }
            } catch (_: Exception) {
                release()
                main.post { if (!stopped) failed() }
            }
        }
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
