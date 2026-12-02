package dev.ender.drawer

import android.app.Activity
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.Service
import android.app.WallpaperManager
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.graphics.Bitmap
import android.graphics.PixelFormat
import android.hardware.display.DisplayManager
import android.hardware.display.VirtualDisplay
import android.media.Image
import android.media.ImageReader
import android.media.projection.MediaProjection
import android.media.projection.MediaProjectionConfig
import android.media.projection.MediaProjectionManager
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.HandlerThread
import android.os.IBinder
import android.os.Looper
import android.os.SystemClock
import android.view.WindowInsets
import android.view.WindowInsetsController
import java.nio.ByteBuffer

/**
 * Takes a picture of the wallpaper: a screen with nothing on it but the wallpaper, without
 * even the status and navigation bars, then one frame of the screen, with Android's screen
 * capture permission. Apps may not read the wallpaper itself, so this is how the glass gets to
 * see it.
 *
 * The result has the paths of the picture and its blurred copy ("wallpaper", "blurred", see
 * [WallpaperPicture.save]) and Android's id of the wallpaper ("id"), to notice when it changes.
 */
class WallpaperCaptureActivity : Activity() {
    private var asked = false
    private var amount = 50

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        amount = intent.getIntExtra(EXTRA_AMOUNT, 50)
        asked = savedInstanceState?.getBoolean("asked") ?: false
        hideSystemBars()
    }

    override fun onSaveInstanceState(outState: Bundle) {
        super.onSaveInstanceState(outState)
        outState.putBoolean("asked", asked)
    }

    override fun onWindowFocusChanged(hasFocus: Boolean) {
        super.onWindowFocusChanged(hasFocus)
        if (!hasFocus) return
        // The bars can come back when Android's permission dialog closes.
        hideSystemBars()
        if (!asked) {
            // Asked once the screen is up, so the dialog closes onto the bare wallpaper.
            asked = true
            askToCapture()
        }
    }

    private fun hideSystemBars() {
        // The window's top view has to exist first: in onCreate it doesn't yet, and asking for
        // the bars' controller without it throws (Android 17).
        val decor = window.decorView
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            try {
                window.setDecorFitsSystemWindows(false)
                decor.windowInsetsController?.let {
                    it.hide(WindowInsets.Type.systemBars())
                    it.systemBarsBehavior = WindowInsetsController.BEHAVIOR_SHOW_TRANSIENT_BARS_BY_SWIPE
                }
            } catch (_: Exception) {
                // Bars left showing are better than no capture at all.
            }
        } else {
            @Suppress("DEPRECATION")
            decor.systemUiVisibility = (android.view.View.SYSTEM_UI_FLAG_FULLSCREEN
                or android.view.View.SYSTEM_UI_FLAG_HIDE_NAVIGATION
                or android.view.View.SYSTEM_UI_FLAG_IMMERSIVE_STICKY
                or android.view.View.SYSTEM_UI_FLAG_LAYOUT_STABLE
                or android.view.View.SYSTEM_UI_FLAG_LAYOUT_FULLSCREEN
                or android.view.View.SYSTEM_UI_FLAG_LAYOUT_HIDE_NAVIGATION)
        }
    }

    private fun askToCapture() {
        val projections = getSystemService(MediaProjectionManager::class.java)
        // The whole screen: a single app's window would not have the wallpaper.
        val ask = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE) {
            projections.createScreenCaptureIntent(MediaProjectionConfig.createConfigForDefaultDisplay())
        } else {
            projections.createScreenCaptureIntent()
        }
        try {
            startActivityForResult(ask, ASK)
        } catch (e: Exception) {
            finishWith(null, getString(R.string.capture_unsupported))
        }
    }

    @Deprecated("Activity results, as FlutterActivity has them")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        if (requestCode != ASK) {
            super.onActivityResult(requestCode, resultCode, data)
            return
        }
        if (resultCode != RESULT_OK || data == null) {
            finishWith(null, null) // the user said no
            return
        }
        try {
            WallpaperCaptureService.start(this, resultCode, data, amount, captureSize()) { picture, error ->
                runOnUiThread { finishWith(picture, error) }
            }
        } catch (e: Exception) {
            finishWith(null, WallpaperCaptureService.failed(this, e))
        }
    }

    /** The screen's size, made smaller so its shorter side is at most 1080. */
    private fun captureSize(): IntArray {
        val (w, h) = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            windowManager.maximumWindowMetrics.bounds.let { it.width() to it.height() }
        } else {
            val metrics = android.util.DisplayMetrics()
            @Suppress("DEPRECATION")
            windowManager.defaultDisplay.getRealMetrics(metrics)
            metrics.widthPixels to metrics.heightPixels
        }
        val dpi = resources.configuration.densityDpi
        val shorter = minOf(w, h)
        if (shorter <= MAX_SIDE) return intArrayOf(w, h, dpi)
        val scale = MAX_SIDE.toFloat() / shorter
        return intArrayOf(Math.round(w * scale), Math.round(h * scale), Math.round(dpi * scale))
    }

    private fun finishWith(picture: Map<String, Any?>?, error: String?) {
        if (isFinishing) return
        val result = Intent()
        picture?.forEach { (k, v) ->
            when (v) {
                is String -> result.putExtra(k, v)
                is Int -> result.putExtra(k, v)
            }
        }
        if (error != null) result.putExtra(EXTRA_ERROR, error)
        setResult(if (picture != null) RESULT_OK else RESULT_CANCELED, result)
        finish()
        @Suppress("DEPRECATION")
        overridePendingTransition(0, android.R.anim.fade_out)
    }

    companion object {
        const val EXTRA_AMOUNT = "amount"
        const val EXTRA_ERROR = "error"
        private const val ASK = 1
        private const val MAX_SIDE = 1080
    }
}

/**
 * Captures one frame of the screen: since Android 14, screen capture runs in a foreground
 * service of the media projection type. It waits for Android's permission dialog to fade
 * out, keeps the last frame, and saves it with [WallpaperPicture.save].
 *
 * Whatever goes wrong is answered as an error, never thrown: this runs in Drawer's process,
 * and an exception here would close Drawer.
 */
class WallpaperCaptureService : Service() {
    private var thread: HandlerThread? = null

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        val done = pending
        pending = null
        try {
            val code = intent?.getIntExtra(EXTRA_CODE, 0) ?: 0
            val data: Intent? = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                intent?.getParcelableExtra(EXTRA_DATA, Intent::class.java)
            } else {
                @Suppress("DEPRECATION")
                intent?.getParcelableExtra(EXTRA_DATA)
            }
            val amount = intent?.getIntExtra(WallpaperCaptureActivity.EXTRA_AMOUNT, 50) ?: 50
            val size = intent?.getIntArrayExtra(EXTRA_SIZE)
            if (done == null || data == null || size == null || size.size < 3) {
                done?.invoke(null, failed(this@WallpaperCaptureService))
                stopSelf()
                return START_NOT_STICKY
            }
            goForeground()
            val worker = HandlerThread("wallpaper capture").also { it.start() }
            thread = worker
            val handler = Handler(worker.looper)
            handler.post {
                capture(code, data, amount, size, handler) { picture, error ->
                    done(picture, error)
                    Handler(Looper.getMainLooper()).post { stopSelf() }
                }
            }
        } catch (e: Throwable) {
            done?.invoke(null, failed(this@WallpaperCaptureService, e))
            stopSelf()
        }
        return START_NOT_STICKY
    }

    override fun onDestroy() {
        stopForeground(STOP_FOREGROUND_REMOVE)
        thread?.quitSafely()
        super.onDestroy()
    }

    private fun goForeground() {
        val notifications = getSystemService(NotificationManager::class.java)
        notifications.createNotificationChannel(
            NotificationChannel(CHANNEL, getString(R.string.capture_channel), NotificationManager.IMPORTANCE_MIN)
        )
        val notification = Notification.Builder(this, CHANNEL)
            // The icon's one-colour layer: the status bar draws only the shape of its icons.
            .setSmallIcon(R.mipmap.ic_launcher_monochrome)
            .setContentTitle(getString(R.string.capture_notification))
            .setOngoing(true)
            .build()
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            startForeground(NOTIFICATION, notification, ServiceInfo.FOREGROUND_SERVICE_TYPE_MEDIA_PROJECTION)
        } else {
            startForeground(NOTIFICATION, notification)
        }
    }

    /** Runs on [handler]'s thread; answers once, with the picture or why there is none. */
    private fun capture(
        code: Int,
        data: Intent,
        amount: Int,
        size: IntArray,
        handler: Handler,
        done: (Map<String, Any?>?, String?) -> Unit,
    ) {
        var projection: MediaProjection? = null
        var display: VirtualDisplay? = null
        var reader: ImageReader? = null
        // The last frame, kept open (the screen may not change again once the dialog is gone).
        var last: Image? = null
        var answered = false
        fun finish(picture: Map<String, Any?>?, error: String?) {
            if (answered) return
            answered = true
            try {
                reader?.setOnImageAvailableListener(null, null)
                last?.close()
                display?.release()
                reader?.close()
                projection?.stop()
            } catch (_: Throwable) {
            }
            done(picture, error)
        }
        // Every step runs guarded: one that throws ends the capture with an error.
        fun guarded(step: () -> Unit) {
            try {
                step()
            } catch (e: Throwable) {
                finish(null, failed(this@WallpaperCaptureService, e))
            }
        }
        guarded {
            val (width, height, dpi) = size
            val started = SystemClock.uptimeMillis()
            val mediaProjection = getSystemService(MediaProjectionManager::class.java).getMediaProjection(code, data)
                ?: return@guarded finish(null, failed(this@WallpaperCaptureService))
            projection = mediaProjection
            // Android 14 asks for a callback before the capture starts.
            mediaProjection.registerCallback(object : MediaProjection.Callback() {
                override fun onStop() {
                    handler.post { finish(null, failed(this@WallpaperCaptureService)) }
                }
            }, handler)
            val frames = ImageReader.newInstance(width, height, PixelFormat.RGBA_8888, 3)
            reader = frames
            frames.setOnImageAvailableListener({ r ->
                guarded {
                    val image = r.acquireLatestImage()
                    if (image != null) {
                        last?.close()
                        last = image
                    }
                }
            }, handler)
            display = mediaProjection.createVirtualDisplay(
                "Drawer wallpaper", width, height, dpi,
                DisplayManager.VIRTUAL_DISPLAY_FLAG_AUTO_MIRROR, frames.surface, null, handler,
            )

            // Once the permission dialog has faded out: the frame then is the bare wallpaper.
            fun take() {
                guarded {
                    if (answered) return@guarded
                    val frame = last
                    if (frame == null) {
                        if (SystemClock.uptimeMillis() - started < TIMEOUT) handler.postDelayed(::take, 100)
                        else finish(null, failed(this@WallpaperCaptureService))
                        return@guarded
                    }
                    val picture = bitmapOf(frame)
                    val saved = WallpaperPicture.save(this, picture, amount).toMutableMap<String, Any?>()
                    wallpaperId(this)?.let { saved["id"] = it }
                    finish(saved, null)
                }
            }
            handler.postDelayed(::take, SETTLE)
        }
    }

    /**
     * The frame as a bitmap. Android may pad each row of pixels (to 1088 pixels for 1080, say),
     * and the last row is not padded: the rows are copied one by one, without the padding.
     */
    private fun bitmapOf(image: Image): Bitmap {
        val plane = image.planes[0]
        val width = image.width
        val height = image.height
        val rowBytes = width * plane.pixelStride
        val source = plane.buffer
        val pixels = if (plane.rowStride == rowBytes) {
            source
        } else {
            val tight = ByteBuffer.allocate(rowBytes * height)
            val row = ByteArray(rowBytes)
            for (y in 0 until height) {
                source.position(y * plane.rowStride)
                source.get(row)
                tight.put(row)
            }
            tight
        }
        pixels.rewind()
        val bitmap = Bitmap.createBitmap(width, height, Bitmap.Config.ARGB_8888)
        bitmap.copyPixelsFromBuffer(pixels)
        return bitmap
    }

    companion object {
        private const val CHANNEL = "wallpaper_capture"
        private const val NOTIFICATION = 3987
        private const val EXTRA_CODE = "code"
        private const val EXTRA_DATA = "data"
        private const val EXTRA_SIZE = "size"
        private const val SETTLE = 700L
        private const val TIMEOUT = 4000L
        /** What is said when the capture fails. */
        fun failed(context: Context): String = context.getString(R.string.capture_failed)

        /** That, with what went wrong, to tell when it keeps failing. */
        fun failed(context: Context, e: Throwable): String = context.getString(
            R.string.capture_failed_because, failed(context), e.javaClass.simpleName, e.message ?: ""
        )

        private var pending: ((Map<String, Any?>?, String?) -> Unit)? = null

        /** Captures with the consent Android gave ([code], [data]), at [size]: width, height, dpi. */
        fun start(
            context: Context,
            code: Int,
            data: Intent,
            amount: Int,
            size: IntArray,
            done: (Map<String, Any?>?, String?) -> Unit,
        ) {
            pending = done
            val start = Intent(context, WallpaperCaptureService::class.java)
                .putExtra(EXTRA_CODE, code)
                .putExtra(EXTRA_DATA, data)
                .putExtra(EXTRA_SIZE, size)
                .putExtra(WallpaperCaptureActivity.EXTRA_AMOUNT, amount)
            context.startForegroundService(start)
        }
    }
}

/** Android's id of the current wallpaper: it changes whenever the wallpaper does. */
fun wallpaperId(context: Context): Int? = try {
    WallpaperManager.getInstance(context).getWallpaperId(WallpaperManager.FLAG_SYSTEM).takeIf { it >= 0 }
} catch (e: Exception) {
    null
}

/**
 * The colours Android has for Material You, as ARGB. Android 12 and later makes a palette of
 * the wallpaper (or of a colour picked in Wallpaper & style): its tint for the light
 * appearance ("light") and for the dark one ("dark"), the tones Material takes as primary.
 * Before that, Android 8.1 and later tells the wallpaper's main colour ("seed"), which needs
 * no permission; Dart makes the palette of it. Empty on Android 8.0, or when the wallpaper
 * has no colours to tell.
 */
fun systemColors(context: Context): Map<String, Int> {
    val colors = mutableMapOf<String, Int>()
    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
        colors["light"] = context.getColor(android.R.color.system_accent1_600)
        colors["dark"] = context.getColor(android.R.color.system_accent1_200)
    } else if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O_MR1) {
        try {
            WallpaperManager.getInstance(context).getWallpaperColors(WallpaperManager.FLAG_SYSTEM)
                ?.primaryColor?.toArgb()?.let { colors["seed"] = it }
        } catch (e: Exception) {
            // No colours: Dart falls back on the picture of the wallpaper, or on blue.
        }
    }
    return colors
}
