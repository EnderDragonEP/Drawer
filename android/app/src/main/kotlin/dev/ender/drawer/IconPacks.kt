package dev.ender.drawer

import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.res.Resources
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Canvas
import android.graphics.Paint
import android.graphics.PorterDuff
import android.graphics.PorterDuffXfermode
import android.graphics.Rect
import android.graphics.drawable.Drawable
import android.net.Uri
import org.json.JSONObject
import org.xmlpull.v1.XmlPullParser
import org.xmlpull.v1.XmlPullParserFactory
import kotlin.math.abs

/**
 * Icon packs, of the two kinds there are:
 *
 *  - Most packs are ADW-style: an `appfilter.xml` (in res/xml or assets) maps
 *    `ComponentInfo{package/activity}` to a drawable in the pack. Apps it does not list are
 *    drawn on its `iconback`, shrunk by its `scale`, cut by its `iconmask` and covered by its
 *    `iconupon`, when it has those.
 *  - Generator packs (Icon Pack Studio) have a content provider, `<package>.iconprovider`:
 *    the app's own icon is written to `icon?input=<name>` as a PNG, then a query on
 *    `icon?output=<n>` with a JSON config returns a `fileuri` to read the styled icon from.
 */
class IconPacks(private val context: Context) {
    private val pm = context.packageManager
    private val filters = HashMap<String, Filter?>()
    private val generators = HashMap<String, Boolean>()

    /** Installed icon packs: package, label, and whether it is a generator. */
    fun list(): List<Map<String, Any?>> {
        val packs = LinkedHashMap<String, Map<String, Any?>>()
        for (action in ACTIONS) {
            for (ri in pm.queryIntentActivities(Intent(action), 0)) {
                val pkg = ri.activityInfo.packageName
                if (pkg in packs) continue
                packs[pkg] = mapOf(
                    "package" to pkg,
                    "label" to ri.activityInfo.applicationInfo.loadLabel(pm).toString(),
                    "generator" to isGenerator(pkg),
                )
            }
        }
        return packs.values.sortedBy { (it["label"] as String).lowercase() }
    }

    /**
     * The pack's icon for [component], [size] pixels square, or null to keep the app's own.
     * [original] is the app's own icon at that size.
     */
    fun icon(pack: String, component: ComponentName, userId: Int, original: Bitmap, size: Int): Bitmap? =
        try {
            if (isGenerator(pack)) generated(pack, component, userId, original, size)
            else themed(pack, component, original, size)
        } catch (e: Exception) {
            null
        }

    private fun isGenerator(pack: String) =
        generators.getOrPut(pack) { pm.resolveContentProvider("$pack.iconprovider", 0) != null }

    // ---- Generator packs (Icon Pack Studio) --------------------------------------------------

    private fun generated(pack: String, component: ComponentName, userId: Int, original: Bitmap, size: Int): Bitmap? {
        val resolver = context.contentResolver
        val icon = Uri.parse("content://$pack.iconprovider").buildUpon().appendPath("icon")
        val key = abs("${component.flattenToString()}$userId$size".hashCode())
        val input = "drawer$key"
        val sent = resolver.openOutputStream(icon.appendQueryParameter("input", input).build())?.use {
            original.compress(Bitmap.CompressFormat.PNG, 0, it)
        } ?: return null
        if (!sent) return null
        val config = JSONObject()
            .put("version", "1.0")
            .put("modelName", "AppConfig")
            .put(
                "config",
                JSONObject()
                    .put("size", size)
                    .put("placement", "drawer")
                    .put("isBubble", false)
                    .put("layout2", -1)
                    .put("layout", 0)
                    .put("inputFileName", input)
                    .put("action", -1)
                    .put("packageName", component.packageName)
                    .put("activityName", component.className)
                    .put("userid", userId),
            )
        val output = Uri.parse("content://$pack.iconprovider").buildUpon().appendPath("icon")
            .appendQueryParameter("output", key.toString()).build()
        val file = resolver.query(output, null, null, arrayOf(config.toString()), null)?.use { c ->
            val column = c.getColumnIndex("fileuri")
            if (column >= 0 && c.moveToNext()) c.getString(column) else null
        } ?: return null
        val styled = resolver.openInputStream(Uri.parse(file))?.use { BitmapFactory.decodeStream(it) } ?: return null
        return Bitmap.createScaledBitmap(styled, size, size, true)
    }

    // ---- ADW-style packs (appfilter.xml) ----------------------------------------------------

    private class Filter(
        val res: Resources,
        val pack: String,
        val icons: Map<String, String>,
        val backs: List<String>,
        val mask: String?,
        val upon: String?,
        val scale: Float,
    )

    private fun themed(pack: String, component: ComponentName, original: Bitmap, size: Int): Bitmap? {
        val f = filters.getOrPut(pack) { loadFilter(pack) } ?: return null
        f.icons["${component.packageName}/${component.className}"]?.let { name ->
            drawable(f, name)?.let { return draw(it, size) }
        }
        if (f.backs.isEmpty()) return null
        // Not in the pack: the app's icon on the pack's background, masked and covered.
        val out = Bitmap.createBitmap(size, size, Bitmap.Config.ARGB_8888)
        val canvas = Canvas(out)
        drawable(f, f.backs[abs(component.hashCode()) % f.backs.size])?.let { back ->
            back.setBounds(0, 0, size, size)
            back.draw(canvas)
        }
        val layer = Bitmap.createBitmap(size, size, Bitmap.Config.ARGB_8888)
        val inner = (size * f.scale).toInt()
        val at = (size - inner) / 2
        Canvas(layer).apply {
            drawBitmap(original, null, Rect(at, at, at + inner, at + inner), Paint(Paint.FILTER_BITMAP_FLAG))
            f.mask?.let { drawable(f, it) }?.let { mask ->
                val masked = draw(mask, size)
                drawBitmap(masked, 0f, 0f, Paint().apply { xfermode = PorterDuffXfermode(PorterDuff.Mode.DST_OUT) })
            }
        }
        canvas.drawBitmap(layer, 0f, 0f, null)
        f.upon?.let { drawable(f, it) }?.let { upon ->
            upon.setBounds(0, 0, size, size)
            upon.draw(canvas)
        }
        return out
    }

    private fun drawable(f: Filter, name: String): Drawable? {
        val id = f.res.getIdentifier(name, "drawable", f.pack)
        if (id == 0) return null
        return f.res.getDrawableForDensity(id, context.resources.displayMetrics.densityDpi, null)
    }

    private fun draw(d: Drawable, size: Int): Bitmap {
        val b = Bitmap.createBitmap(size, size, Bitmap.Config.ARGB_8888)
        d.setBounds(0, 0, size, size)
        d.draw(Canvas(b))
        return b
    }

    private fun loadFilter(pack: String): Filter? {
        val res = pm.getResourcesForApplication(pack)
        val parser: XmlPullParser = res.getIdentifier("appfilter", "xml", pack).takeIf { it != 0 }
            ?.let { res.getXml(it) }
            ?: try {
                XmlPullParserFactory.newInstance().newPullParser().apply {
                    setInput(res.assets.open("appfilter.xml"), "utf-8")
                }
            } catch (e: Exception) {
                return null
            }
        val icons = HashMap<String, String>()
        val backs = ArrayList<String>()
        var mask: String? = null
        var upon: String? = null
        var scale = 1f
        fun images() = (0 until parser.attributeCount)
            .filter { parser.getAttributeName(it).startsWith("img") }
            .map { parser.getAttributeValue(it) }
        while (parser.next() != XmlPullParser.END_DOCUMENT) {
            if (parser.eventType != XmlPullParser.START_TAG) continue
            when (parser.name) {
                "item" -> {
                    val c = parser.getAttributeValue(null, "component") ?: continue
                    val d = parser.getAttributeValue(null, "drawable") ?: continue
                    val inner = c.removePrefix("ComponentInfo{").removeSuffix("}")
                    val slash = inner.indexOf('/')
                    if (slash <= 0) continue
                    val pkg = inner.substring(0, slash)
                    var cls = inner.substring(slash + 1)
                    if (cls.startsWith(".")) cls = pkg + cls
                    icons.putIfAbsent("$pkg/$cls", d)
                }
                "iconback" -> backs += images()
                "iconmask" -> mask = images().firstOrNull()
                "iconupon" -> upon = images().firstOrNull()
                "scale" -> scale = parser.getAttributeValue(null, "factor")?.toFloatOrNull() ?: 1f
            }
        }
        return Filter(res, pack, icons, backs, mask, upon, scale)
    }

    companion object {
        /** What icon packs answer to: the theme actions of the launchers they are made for. */
        val ACTIONS = listOf(
            "org.adw.launcher.THEMES",
            "com.novalauncher.THEME",
            "com.gau.go.launcherex.theme",
            "com.anddoes.launcher.THEME",
            "com.teslacoilsw.launcher.THEME",
            "ginlemon.smartlauncher.THEMES",
        )
    }
}
