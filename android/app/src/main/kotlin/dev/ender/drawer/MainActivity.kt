package dev.ender.drawer

import android.app.ActivityOptions
import android.content.BroadcastReceiver
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.content.pm.ApplicationInfo
import android.content.pm.PackageManager
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Color
import android.net.Uri
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.provider.Settings
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.android.FlutterActivityLaunchConfigs.BackgroundMode
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream
import java.io.File
import java.nio.ByteBuffer
import java.util.concurrent.Executors

/**
 * The whole native side: lists launchable apps, renders their icons, launches them and
 * reports installs/removals. Everything else (sorting, categories, folders) is in Dart.
 */
class MainActivity : FlutterActivity() {
    private val io = Executors.newFixedThreadPool(2)
    private val main = Handler(Looper.getMainLooper())
    private var packageReceiver: BroadcastReceiver? = null
    private var pendingBackup: MethodChannel.Result? = null

    // Draw over the wallpaper, like a launcher's app page.
    override fun getBackgroundMode() = BackgroundMode.transparent

    override fun configureFlutterEngine(engine: FlutterEngine) {
        super.configureFlutterEngine(engine)
        val messenger = engine.dartExecutor.binaryMessenger

        MethodChannel(messenger, "drawer/apps").setMethodCallHandler { call, result ->
            when (call.method) {
                "dataDir" -> result.success(filesDir.absolutePath)
                "getApps" -> background(result) { listApps() }
                "getIcon" -> {
                    val component = call.argument<String>("component")!!
                    val size = call.argument<Int>("size") ?: 144
                    background(result) { loadIcon(component, size) }
                }
                "launch" -> result.success(launch(call.argument("component")!!, call.argument("bounds")))
                "appInfo" -> result.success(startSafely(
                    Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
                        Uri.fromParts("package", call.argument("package"), null))))
                "uninstall" -> result.success(startSafely(
                    Intent(Intent.ACTION_DELETE, Uri.fromParts("package", call.argument("package"), null))))
                "pickSmartLauncherBackup" -> pickBackup(result)
                else -> result.notImplemented()
            }
        }

        EventChannel(messenger, "drawer/changes").setStreamHandler(object : EventChannel.StreamHandler {
            override fun onListen(arguments: Any?, sink: EventChannel.EventSink) {
                val receiver = object : BroadcastReceiver() {
                    override fun onReceive(context: Context, intent: Intent) {
                        sink.success(intent.data?.schemeSpecificPart)
                    }
                }
                val filter = IntentFilter().apply {
                    addAction(Intent.ACTION_PACKAGE_ADDED)
                    addAction(Intent.ACTION_PACKAGE_REMOVED)
                    addAction(Intent.ACTION_PACKAGE_CHANGED)
                    addAction(Intent.ACTION_PACKAGE_REPLACED)
                    addDataScheme("package")
                }
                if (Build.VERSION.SDK_INT >= 33) {
                    applicationContext.registerReceiver(receiver, filter, Context.RECEIVER_NOT_EXPORTED)
                } else {
                    applicationContext.registerReceiver(receiver, filter)
                }
                packageReceiver = receiver
            }

            override fun onCancel(arguments: Any?) {
                packageReceiver?.let { applicationContext.unregisterReceiver(it) }
                packageReceiver = null
            }
        })
    }

    override fun onDestroy() {
        packageReceiver?.let { applicationContext.unregisterReceiver(it) }
        packageReceiver = null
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

    private fun listApps(): List<Map<String, Any?>> {
        val pm = packageManager
        val intent = Intent(Intent.ACTION_MAIN).addCategory(Intent.CATEGORY_LAUNCHER)
        return pm.queryIntentActivities(intent, 0)
            .filter { it.activityInfo.packageName != packageName }
            .map { ri ->
                val ai = ri.activityInfo
                val app = ai.applicationInfo
                val pkg = try {
                    pm.getPackageInfo(ai.packageName, 0)
                } catch (e: PackageManager.NameNotFoundException) {
                    null
                }
                mapOf(
                    "component" to "${ai.packageName}/${ai.name}",
                    "package" to ai.packageName,
                    "label" to ri.loadLabel(pm).toString().trim(),
                    "category" to app.category,
                    "system" to ((app.flags and ApplicationInfo.FLAG_SYSTEM) != 0),
                    "installed" to (pkg?.firstInstallTime ?: 0L),
                    "updated" to (pkg?.lastUpdateTime ?: 0L),
                )
            }
    }

    /** Returns 4 bytes of the icon's main colour (ARGB) followed by the PNG. Cached on disk. */
    private fun loadIcon(component: String, size: Int): ByteArray? {
        val cn = ComponentName.unflattenFromString(component) ?: return null
        val updated = try {
            packageManager.getPackageInfo(cn.packageName, 0).lastUpdateTime
        } catch (e: PackageManager.NameNotFoundException) {
            return null
        }
        val dir = File(cacheDir, "icons").apply { mkdirs() }
        val name = component.replace(Regex("[^A-Za-z0-9._-]"), "_")
        val file = File(dir, "${name}_${size}_$updated")
        if (file.exists()) return file.readBytes()
        // Drop icons cached for an older version of the app.
        dir.listFiles { f -> f.name.startsWith("${name}_") }?.forEach { it.delete() }

        val drawable = try {
            packageManager.getActivityIcon(cn)
        } catch (e: PackageManager.NameNotFoundException) {
            packageManager.defaultActivityIcon
        }
        val bitmap = Bitmap.createBitmap(size, size, Bitmap.Config.ARGB_8888)
        drawable.setBounds(0, 0, size, size)
        drawable.draw(Canvas(bitmap))
        val color = mainColor(bitmap)
        val png = ByteArrayOutputStream().also { bitmap.compress(Bitmap.CompressFormat.PNG, 100, it) }
        bitmap.recycle()
        val bytes = ByteBuffer.allocate(4 + png.size()).putInt(color).put(png.toByteArray()).array()
        file.writeBytes(bytes)
        return bytes
    }

    /** The most common hue among the icon's colourful pixels, or its average grey if it has none. */
    private fun mainColor(bitmap: Bitmap): Int {
        val bins = 24
        val weight = FloatArray(bins)
        val sums = Array(bins) { FloatArray(3) }
        var greySum = 0f
        var greyCount = 0
        val hsv = FloatArray(3)
        val step = maxOf(1, bitmap.width / 32)
        for (y in 0 until bitmap.height step step) for (x in 0 until bitmap.width step step) {
            val p = bitmap.getPixel(x, y)
            if (Color.alpha(p) < 128) continue
            Color.colorToHSV(p, hsv)
            if (hsv[1] < 0.25f || hsv[2] < 0.2f) {
                greySum += hsv[2]
                greyCount++
                continue
            }
            val bin = (hsv[0] / 360f * bins).toInt().coerceIn(0, bins - 1)
            val w = hsv[1] * hsv[2]
            weight[bin] += w
            sums[bin][0] += Color.red(p) * w
            sums[bin][1] += Color.green(p) * w
            sums[bin][2] += Color.blue(p) * w
        }
        val best = weight.indices.maxByOrNull { weight[it] } ?: 0
        val colourful = weight.sum()
        if (colourful < 0.08f * (greyCount + 1)) {
            val v = ((if (greyCount > 0) greySum / greyCount else 0.5f) * 255).toInt()
            return Color.rgb(v, v, v)
        }
        val w = weight[best]
        return Color.rgb((sums[best][0] / w).toInt(), (sums[best][1] / w).toInt(), (sums[best][2] / w).toInt())
    }

    private fun launch(component: String, bounds: List<Int>?): Boolean {
        val cn = ComponentName.unflattenFromString(component) ?: return false
        val intent = Intent(Intent.ACTION_MAIN)
            .addCategory(Intent.CATEGORY_LAUNCHER)
            .setComponent(cn)
            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_RESET_TASK_IF_NEEDED)
        val options = bounds?.takeIf { it.size == 4 }?.let { (x, y, w, h) ->
            ActivityOptions.makeScaleUpAnimation(window.decorView, x, y, w, h).toBundle()
        }
        return try {
            startActivity(intent, options)
            true
        } catch (e: Exception) {
            false
        }
    }

    private fun startSafely(intent: Intent): Boolean = try {
        startActivity(intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
        true
    } catch (e: Exception) {
        false
    }

    companion object {
        private const val PICK_BACKUP = 41
    }
}
