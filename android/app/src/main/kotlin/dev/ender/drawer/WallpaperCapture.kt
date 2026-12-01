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
import android.view.WindowManager

/**
 * Takes a picture of the wallpaper as Smart Launcher does (its WallpaperScreenshotActivity and
 * WallpaperFrameCaptureService): a screen with nothing on it but the wallpaper, without even
 * the status and navigation bars, then one frame of the screen, with Android's screen capture
 * permission. Apps may not read the wallpaper itself, so this is how the glass gets to see it.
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
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            window.setDecorFitsSystemWindows(false)
            window.insetsController?.let {
                it.hide(WindowInsets.Type.systemBars())
                it.systemBarsBehavior = WindowInsetsController.BEHAVIOR_SHOW_TRANSIENT_BARS_BY_SWIPE
            }
        } else {
            @Suppress("DEPRECATION")
            window.decorView.systemUiVisibility = (android.view.View.SYSTEM_UI_FLAG_FULLSCREEN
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
            finishWith(null, "This phone cannot capture its screen.")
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
        WallpaperCaptureService.start(this, resultCode, data, amount) { picture, error ->
            runOnUiThread { finishWith(picture, error) }
        }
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
    }
}

/**
 * Captures one frame of the screen: since Android 14, screen capture runs in a foreground
 * service of the media projection type. It waits for Android's permission dialog to fade
 * out, keeps the last frame, and saves it with [WallpaperPicture.save].
 */
class WallpaperCaptureService : Service() {
    private var thread: HandlerThread? = null

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        val done = pending
        pending = null
        val code = intent?.getIntExtra(EXTRA_CODE, 0) ?: 0
        val data: Intent? = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            intent?.getParcelableExtra(EXTRA_DATA, Intent::class.java)
        } else {
            @Suppress("DEPRECATION")
            intent?.getParcelableExtra(EXTRA_DATA)
        }
        val amount = intent?.getIntExtra(WallpaperCaptureActivity.EXTRA_AMOUNT, 50) ?: 50
        if (done == null || data == null) {
            stopSelf()
            return START_NOT_STICKY
        }
        goForeground()
        val worker = HandlerThread("wallpaper capture").also { it.start() }
        thread = worker
        val handler = Handler(worker.looper)
        handler.post {
            capture(code, data, amount, handler) { picture, error ->
                done(picture, error)
                Handler(Looper.getMainLooper()).post { stopSelf() }
            }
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
            NotificationChannel(CHANNEL, "Wallpaper capture", NotificationManager.IMPORTANCE_MIN)
        )
        val notification = Notification.Builder(this, CHANNEL)
            .setSmallIcon(applicationInfo.icon)
            .setContentTitle("Capturing the wallpaper")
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
        handler: Handler,
        done: (Map<String, Any?>?, String?) -> Unit,
    ) {
        var projection: MediaProjection? = null
        var display: VirtualDisplay? = null
        var reader: ImageReader? = null
        var answered = false
        fun finish(picture: Map<String, Any?>?, error: String?) {
            if (answered) return
            answered = true
            reader?.setOnImageAvailableListener(null, null)
            display?.release()
            reader?.close()
            projection?.stop()
            done(picture, error)
        }
        try {
            projection = getSystemService(MediaProjectionManager::class.java).getMediaProjection(code, data)
            if (projection == null) return finish(null, FAILED)
            // Android 14 asks for a callback before the capture starts.
            projection.registerCallback(object : MediaProjection.Callback() {
                override fun onStop() {
                    handler.post { finish(null, FAILED) }
                }
            }, handler)

            val (width, height) = captureSize()
            val dpi = resources.configuration.densityDpi
            val frames = ImageReader.newInstance(width, height, PixelFormat.RGBA_8888, 2)
            reader = frames
            // The last frame, copied out of the reader (the screen may not change again).
            var last: Bitmap? = null
            val started = SystemClock.uptimeMillis()
            frames.setOnImageAvailableListener({ r ->
                val image = r.acquireLatestImage() ?: return@setOnImageAvailableListener
                try {
                    val plane = image.planes[0]
                    val rowWidth = plane.rowStride / plane.pixelStride
                    val copy = last?.takeIf { it.width == rowWidth && it.height == image.height }
                        ?: Bitmap.createBitmap(rowWidth, image.height, Bitmap.Config.ARGB_8888)
                    plane.buffer.rewind()
                    copy.copyPixelsFromBuffer(plane.buffer)
                    last = copy
                } finally {
                    image.close()
                }
            }, handler)
            display = projection.createVirtualDisplay(
                "Drawer wallpaper", width, height, dpi,
                DisplayManager.VIRTUAL_DISPLAY_FLAG_AUTO_MIRROR, frames.surface, null, handler,
            )

            // Once the permission dialog has faded out: the frame then is the bare wallpaper.
            fun take() {
                val frame = last
                if (frame == null) {
                    if (SystemClock.uptimeMillis() - started < TIMEOUT) handler.postDelayed(::take, 100)
                    else finish(null, FAILED)
                    return
                }
                val picture = Bitmap.createBitmap(frame, 0, 0, width, height)
                val saved = WallpaperPicture.save(this, picture, amount).toMutableMap<String, Any?>()
                wallpaperId(this)?.let { saved["id"] = it }
                finish(saved, null)
            }
            handler.postDelayed(::take, SETTLE)
        } catch (e: Exception) {
            finish(null, FAILED)
        }
    }

    /** The screen's size, made smaller so its shorter side is at most 1080, as Smart Launcher does. */
    private fun captureSize(): Pair<Int, Int> {
        val (w, h) = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            getSystemService(WindowManager::class.java).maximumWindowMetrics.bounds.let { it.width() to it.height() }
        } else {
            resources.displayMetrics.let { it.widthPixels to it.heightPixels }
        }
        val shorter = minOf(w, h)
        if (shorter <= MAX_SIDE) return w to h
        val scale = MAX_SIDE.toFloat() / shorter
        return Math.round(w * scale) to Math.round(h * scale)
    }

    companion object {
        private const val CHANNEL = "wallpaper_capture"
        private const val NOTIFICATION = 3987
        private const val EXTRA_CODE = "code"
        private const val EXTRA_DATA = "data"
        private const val MAX_SIDE = 1080
        private const val SETTLE = 700L
        private const val TIMEOUT = 4000L
        const val FAILED = "Couldn’t capture the wallpaper. Try again."

        private var pending: ((Map<String, Any?>?, String?) -> Unit)? = null

        fun start(
            context: Context,
            code: Int,
            data: Intent,
            amount: Int,
            done: (Map<String, Any?>?, String?) -> Unit,
        ) {
            pending = done
            val start = Intent(context, WallpaperCaptureService::class.java)
                .putExtra(EXTRA_CODE, code)
                .putExtra(EXTRA_DATA, data)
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
