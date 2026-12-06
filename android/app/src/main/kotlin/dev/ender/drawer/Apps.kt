package dev.ender.drawer

import android.app.Activity
import android.app.ActivityOptions
import android.content.BroadcastReceiver
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.content.pm.ApplicationInfo
import android.content.pm.LauncherActivityInfo
import android.content.pm.LauncherApps
import android.content.pm.PackageManager
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Rect
import android.graphics.drawable.BitmapDrawable
import android.graphics.drawable.Drawable
import android.net.Uri
import android.os.Build
import android.os.Handler
import android.os.Process
import android.os.UserHandle
import android.os.UserManager
import java.io.ByteArrayOutputStream
import java.io.File
import java.nio.ByteBuffer
import java.util.stream.Collectors

/**
 * Launchable apps in every profile Drawer can see: the one it runs in, and others of the same
 * user such as a work profile (Island makes one). All through LauncherApps, which any app may
 * use for the profiles of its own user.
 *
 * Each app has a key: "package/activity" in Drawer's own profile, with "@<user id>" added in
 * another one, e.g. "com.tencent.mm/com.tencent.mm.ui.LauncherUI@10". An imported backup
 * uses the same user ids.
 */
class Apps(private val activity: Activity) {
    private val launcher = activity.getSystemService(LauncherApps::class.java)
    private val users = activity.getSystemService(UserManager::class.java)
    private val me = Process.myUserHandle()

    fun list(): List<Map<String, Any?>> {
        // In the language Drawer is in, which may be its own (Android 13's app languages).
        val index = IndexLetters(activity.resources.configuration.locales[0])
        val players = players()
        val sites = sites()
        return launcher.profiles.flatMap { user ->
            val mine = user == me
            listIn(user, index, if (mine) players else emptySet(), if (mine) sites else emptyMap())
        }
    }

    /**
     * Packages that offer what they play to Android: a media browser service, which the media
     * controls and Android Auto connect to, or Media3's media session. Auto sorting puts such an
     * app in Media when nothing else says where it goes (a podcast app called AntennaPod). One
     * question for all apps. PackageManager answers for Drawer's own profile only.
     */
    private fun players(): Set<String> = PLAYER_SERVICES.flatMapTo(HashSet()) { action ->
        try {
            activity.packageManager.queryIntentServices(Intent(action), 0).map { it.serviceInfo.packageName }
        } catch (e: Exception) {
            emptyList()
        }
    }

    /**
     * The address each web app a browser installed as an app (a WebAPK) opens, by its main
     * activity. Every one built from Chromium's shell says it in its manifest's application
     * meta-data, which comes with each activity found, as its own does. One question for all
     * apps: one for each app cost as much again as reading their names. PackageManager answers
     * for Drawer's own profile only.
     */
    private fun sites(): Map<ComponentName, String> = try {
        activity.packageManager.queryIntentActivities(
            Intent(Intent.ACTION_MAIN).addCategory(Intent.CATEGORY_LAUNCHER),
            PackageManager.GET_META_DATA,
        ).mapNotNull { found ->
            val a = found.activityInfo
            val site = a.applicationInfo?.metaData?.getString(START_URL) ?: a.metaData?.getString(START_URL)
            site?.let { ComponentName(a.packageName, a.name) to it }
        }.toMap()
    } catch (e: Exception) {
        emptyMap()
    }

    private fun listIn(
        user: UserHandle,
        index: IndexLetters,
        players: Set<String>,
        sites: Map<ComponentName, String>,
    ): List<Map<String, Any?>> {
        // A paused work profile still lists its apps; opening one asks to turn work apps on.
        val paused = user != me && users.isQuietModeEnabled(user)
        val activities = try {
            launcher.getActivityList(null, user)
        } catch (e: SecurityException) {
            emptyList()
        }
        // In parallel: loading each app's label from its resources is the slow part.
        return activities.parallelStream()
            .filter { user != me || it.componentName.packageName != activity.packageName }
            .map { info ->
                val app = info.applicationInfo
                val label = info.label.toString().trim()
                val site = sites[info.componentName]
                mapOf(
                    "component" to keyOf(info),
                    "package" to info.componentName.packageName,
                    "label" to label,
                    // Where the index strip files it, when its name isn't in the Latin alphabet.
                    "index" to index.of(label),
                    "category" to app.category,
                    "system" to ((app.flags and ApplicationInfo.FLAG_SYSTEM) != 0),
                    "installed" to info.firstInstallTime,
                    "profile" to if (user == me) null else userIdOf(info),
                    "paused" to paused,
                    // Its code removed by Android to save room, its data and icon kept
                    // (Android 15): only the launcher may restore it from here.
                    "archived" to (Build.VERSION.SDK_INT >= 35 && app.isArchived),
                    // A web app a browser installed as an app (a WebAPK), and the address it
                    // opens: Chrome's are named org.chromium.webapk.*, and every one built from
                    // Chromium's shell says its address in its manifest ([sites]).
                    "web" to (site != null || info.componentName.packageName.startsWith("org.chromium.webapk.")),
                    "site" to site,
                    "plays" to players.contains(info.componentName.packageName),
                )
            }
            .collect(Collectors.toList())
    }

    /** 4 bytes of the icon's main colour (ARGB), then the PNG. Cached on disk. */
    private val packs by lazy { IconPacks(activity) }

    fun iconPacks() = packs.list()

    /** [pack]: an icon pack's package, to draw the app's icon from it (see IconPacks). */
    fun icon(key: String, size: Int, pack: String? = null): ByteArray? {
        val info = resolve(key) ?: return null
        // The APK's path changes when the app is updated, and so does the cached icon.
        val apk = info.applicationInfo.sourceDir ?: ""
        val version = "${apk.hashCode()}_${File(apk).lastModified()}"
        val dir = File(activity.cacheDir, "icons").apply { mkdirs() }
        val name = key.replace(Regex("[^A-Za-z0-9._-]"), "_")
        val packTag = pack?.replace(Regex("[^A-Za-z0-9._-]"), "_") ?: "system"
        val file = File(dir, "${name}_${size}_${version}_$packTag")
        if (file.exists()) return file.readBytes()
        // Drop icons cached for an older version of the app, or another icon pack.
        dir.listFiles { f -> f.name.startsWith("${name}_") }?.forEach { it.delete() }

        var bitmap = draw(info.getIcon(0), size)
        if (pack != null) {
            packs.icon(pack, info.componentName, userIdOf(info), bitmap, size)?.let { bitmap = it }
        }
        // Apps in a work profile get the profile's badge.
        if (info.user != me) {
            bitmap = draw(activity.packageManager.getUserBadgedIcon(BitmapDrawable(activity.resources, bitmap), info.user), size)
        }
        val color = mainColor(bitmap)
        val png = ByteArrayOutputStream().also { bitmap.compress(Bitmap.CompressFormat.PNG, 100, it) }
        bitmap.recycle()
        val bytes = ByteBuffer.allocate(4 + png.size()).putInt(color).put(png.toByteArray()).array()
        file.writeBytes(bytes)
        return bytes
    }

    /** [bounds] is the icon's rectangle (x, y, width, height), for the opening animation. */
    fun launch(key: String, bounds: List<Int>?): Boolean {
        val (component, user) = target(key) ?: return false
        val rect = bounds?.takeIf { it.size == 4 }?.let { (x, y, w, h) -> Rect(x, y, x + w, y + h) }
        val options = rect?.let {
            ActivityOptions.makeScaleUpAnimation(activity.window.decorView, it.left, it.top, it.width(), it.height())
                .toBundle()
        }
        return try {
            launcher.startMainActivity(component, user, rect, options)
            true
        } catch (e: Exception) {
            false
        }
    }

    /** The app's version name and code, or null if it cannot be read. */
    fun version(key: String): Map<String, Any?>? {
        val (component, user) = target(key) ?: return null
        val pm = activity.packageManager
        val info = try {
            if (user == me) {
                pm.getPackageInfo(component.packageName, 0)
            } else {
                // PackageManager only knows this profile's packages: read the APK installed in
                // the other profile instead (APKs are readable by every app).
                val app = launcher.getApplicationInfo(component.packageName, 0, user)
                pm.getPackageArchiveInfo(app.sourceDir, 0)
            }
        } catch (e: Exception) {
            null
        } ?: return null
        val code = if (Build.VERSION.SDK_INT >= 28) {
            info.longVersionCode
        } else {
            @Suppress("DEPRECATION")
            info.versionCode.toLong()
        }
        return mapOf("name" to info.versionName, "code" to code)
    }

    fun openInfo(key: String): Boolean {
        val (component, user) = target(key) ?: return false
        return try {
            launcher.startAppDetailsActivity(component, user, null, null)
            true
        } catch (e: Exception) {
            false
        }
    }

    fun uninstall(key: String): Boolean {
        val (component, user) = target(key) ?: return false
        val intent = Intent(Intent.ACTION_DELETE, Uri.fromParts("package", component.packageName, null))
            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        if (user != me) intent.putExtra(Intent.EXTRA_USER, user)
        return try {
            activity.startActivity(intent)
            true
        } catch (e: Exception) {
            false
        }
    }

    /**
     * Calls [onChange] with a package name when an app is installed, removed or updated in any
     * profile, and with null when a profile is paused, resumed, added or removed. Returns the
     * function that stops watching.
     */
    fun watch(handler: Handler, onChange: (String?) -> Unit): () -> Unit {
        val callback = object : LauncherApps.Callback() {
            override fun onPackageAdded(packageName: String, user: UserHandle) = onChange(packageName)
            override fun onPackageRemoved(packageName: String, user: UserHandle) = onChange(packageName)
            override fun onPackageChanged(packageName: String, user: UserHandle) = onChange(packageName)
            override fun onPackagesAvailable(packages: Array<out String>, user: UserHandle, replacing: Boolean) =
                packages.forEach(onChange)
            override fun onPackagesUnavailable(packages: Array<out String>, user: UserHandle, replacing: Boolean) =
                packages.forEach(onChange)
        }
        launcher.registerCallback(callback, handler)

        val receiver = object : BroadcastReceiver() {
            override fun onReceive(context: Context, intent: Intent) = onChange(null)
        }
        val filter = IntentFilter().apply {
            addAction(Intent.ACTION_MANAGED_PROFILE_AVAILABLE)
            addAction(Intent.ACTION_MANAGED_PROFILE_UNAVAILABLE)
            addAction(Intent.ACTION_MANAGED_PROFILE_ADDED)
            addAction(Intent.ACTION_MANAGED_PROFILE_REMOVED)
            addAction(Intent.ACTION_MANAGED_PROFILE_UNLOCKED)
            if (Build.VERSION.SDK_INT >= 31) {
                addAction(Intent.ACTION_PROFILE_AVAILABLE)
                addAction(Intent.ACTION_PROFILE_UNAVAILABLE)
            }
        }
        val context = activity.applicationContext
        if (Build.VERSION.SDK_INT >= 33) {
            context.registerReceiver(receiver, filter, Context.RECEIVER_NOT_EXPORTED)
        } else {
            context.registerReceiver(receiver, filter)
        }
        return {
            launcher.unregisterCallback(callback)
            context.unregisterReceiver(receiver)
        }
    }

    private fun draw(drawable: Drawable, size: Int): Bitmap {
        val bitmap = Bitmap.createBitmap(size, size, Bitmap.Config.ARGB_8888)
        drawable.setBounds(0, 0, size, size)
        drawable.draw(Canvas(bitmap))
        return bitmap
    }

    private fun keyOf(info: LauncherActivityInfo): String {
        val component = info.componentName.flattenToString()
        return if (info.user == me) component else "$component@${userIdOf(info)}"
    }

    // UserHandle has no public getter for its id, but an app's uid is its user id times
    // 100000 plus the app id, on every Android version.
    private fun userIdOf(info: LauncherActivityInfo) = info.applicationInfo.uid / PER_USER_RANGE

    private fun target(key: String): Pair<ComponentName, UserHandle>? {
        val at = key.lastIndexOf('@')
        val component = ComponentName.unflattenFromString(if (at < 0) key else key.substring(0, at)) ?: return null
        val user = if (at < 0) me else {
            val id = key.substring(at + 1).toIntOrNull() ?: return null
            UserHandle.getUserHandleForUid(id * PER_USER_RANGE)
        }
        return component to user
    }

    private fun resolve(key: String): LauncherActivityInfo? {
        val (component, user) = target(key) ?: return null
        return try {
            launcher.getActivityList(component.packageName, user).firstOrNull { it.componentName == component }
        } catch (e: SecurityException) {
            null
        }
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

    private companion object {
        const val PER_USER_RANGE = 100000

        /** Where a WebAPK's manifest says the address it opens. */
        const val START_URL = "org.chromium.webapk.shell_apk.startUrl"

        val PLAYER_SERVICES = listOf(
            "android.media.browse.MediaBrowserService",
            "androidx.media3.session.MediaSessionService",
            "androidx.media3.session.MediaLibraryService",
        )
    }
}
