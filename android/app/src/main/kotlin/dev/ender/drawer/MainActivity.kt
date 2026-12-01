package dev.ender.drawer

import android.content.Intent
import android.graphics.drawable.ColorDrawable
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.android.FlutterActivityLaunchConfigs.BackgroundMode
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel
import java.util.concurrent.Executors
import kotlin.math.ceil

/**
 * The bridge to Dart. Apps (Apps.kt) lists, draws and launches apps in every profile;
 * SmartLauncherBackup.kt reads backups. Everything else (sorting, categories, folders) is in
 * Dart.
 */
class MainActivity : FlutterActivity() {
    private val io = Executors.newFixedThreadPool(4)
    private val main = Handler(Looper.getMainLooper())
    private val apps by lazy { Apps(this) }
    private var stopWatching: (() -> Unit)? = null
    private var pendingBackup: MethodChannel.Result? = null

    // Draw over the wallpaper, like a launcher's app page.
    override fun getBackgroundMode() = BackgroundMode.transparent

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        // Transparent mode clears the window's background; put the dim back (the theme's, or
        // the one chosen in Drawer's Theme settings), so the wallpaper is dimmed from the
        // moment the drawer opens, before Flutter draws.
        val look = getSharedPreferences("look", MODE_PRIVATE)
        applyLook(look.getInt("background", getColor(R.color.scrim)), look.getBoolean("blur", false))
    }

    private fun applyLook(background: Int, blur: Boolean) {
        window.setBackgroundDrawable(ColorDrawable(background))
        // Blurs what is behind the window, the wallpaper (Android 12+, where supported).
        if (Build.VERSION.SDK_INT >= 31) {
            window.setBackgroundBlurRadius(if (blur) (40 * resources.displayMetrics.density).toInt() else 0)
        }
    }

    // Back on the App page (and swiping it closed) leaves the drawer running in the
    // background rather than closing it, so it opens again at once.
    override fun popSystemNavigator(): Boolean {
        moveTaskToBack(true)
        return true
    }

    override fun configureFlutterEngine(engine: FlutterEngine) {
        super.configureFlutterEngine(engine)
        val messenger = engine.dartExecutor.binaryMessenger

        MethodChannel(messenger, "drawer/apps").setMethodCallHandler { call, result ->
            when (call.method) {
                "dataDir" -> result.success(filesDir.absolutePath)
                "getApps" -> background(result) { apps.list() }
                "getIcon" -> {
                    val component = call.argument<String>("component")!!
                    // In pixels at this screen's density, so icons are drawn 1:1.
                    val dp = call.argument<Double>("dp") ?: 52.0
                    val size = ceil(dp * resources.displayMetrics.density).toInt()
                    val pack = call.argument<String>("pack")
                    background(result) { apps.icon(component, size, pack) }
                }
                "launch" -> result.success(apps.launch(call.argument("component")!!, call.argument("bounds")))
                "appInfo" -> result.success(apps.openInfo(call.argument("component")!!))
                "appVersion" -> {
                    val component = call.argument<String>("component")!!
                    background(result) { apps.version(component) }
                }
                "uninstall" -> result.success(apps.uninstall(call.argument("component")!!))
                "pickSmartLauncherBackup" -> pickBackup(result)
                "iconPacks" -> background(result) { apps.iconPacks() }
                "setWindowLook" -> {
                    val background = (call.argument<Number>("background") ?: 0).toInt()
                    val blur = call.argument<Boolean>("blur") ?: false
                    applyLook(background, blur)
                    getSharedPreferences("look", MODE_PRIVATE).edit()
                        .putInt("background", background).putBoolean("blur", blur).apply()
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }

        EventChannel(messenger, "drawer/changes").setStreamHandler(object : EventChannel.StreamHandler {
            override fun onListen(arguments: Any?, sink: EventChannel.EventSink) {
                stopWatching?.invoke()
                stopWatching = apps.watch(main) { sink.success(it) }
            }

            override fun onCancel(arguments: Any?) {
                stopWatching?.invoke()
                stopWatching = null
            }
        })
    }

    override fun onDestroy() {
        stopWatching?.invoke()
        stopWatching = null
        io.shutdown()
        super.onDestroy()
    }

    /** Lets the user pick a Smart Launcher backup file; answers with its contents, or null. */
    private fun pickBackup(result: MethodChannel.Result) {
        pendingBackup?.success(null)
        pendingBackup = result
        val pick = Intent(Intent.ACTION_OPEN_DOCUMENT).addCategory(Intent.CATEGORY_OPENABLE).setType("*/*")
        try {
            startActivityForResult(pick, PICK_BACKUP)
        } catch (e: Exception) {
            pendingBackup = null
            result.error("failed", "There is no file picker on this phone.", null)
        }
    }

    // FlutterActivity is a plain Activity, so results come here rather than to an
    // ActivityResultLauncher.
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        if (requestCode != PICK_BACKUP) {
            super.onActivityResult(requestCode, resultCode, data)
            return
        }
        val result = pendingBackup ?: return
        pendingBackup = null
        val uri = data?.data
        if (resultCode != RESULT_OK || uri == null) {
            result.success(null)
        } else {
            background(result) { SmartLauncherBackup.read(this, uri) }
        }
    }

    private fun background(result: MethodChannel.Result, work: () -> Any?) {
        io.execute {
            try {
                val value = work()
                main.post { result.success(value) }
            } catch (e: Exception) {
                main.post { result.error("failed", e.message, null) }
            }
        }
    }

    companion object {
        private const val PICK_BACKUP = 41
    }
}
