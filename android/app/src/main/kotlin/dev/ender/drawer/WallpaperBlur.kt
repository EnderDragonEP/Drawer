package dev.ender.drawer

import android.content.Context
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.net.Uri
import java.io.File

/**
 * The blurred wallpaper behind the App page, done as Smart Launcher does it: from a picture
 * of the wallpaper (apps may not read the wallpaper itself), saved on disk and blurred once.
 * The picture is a screenshot of the home screen, or the wallpaper image, picked by the user.
 *
 * The picture is kept small ([WIDTH] pixels wide): a blur hides the detail anyway, it blurs
 * fast, and Flutter scales the blurred copy up to the screen.
 */
object WallpaperBlur {
    private const val WIDTH = 360
    private const val SOURCE = "blur_source.png"

    /** Keeps a small copy of the picture at [uri] and returns the blurred one's path. */
    fun importPicture(context: Context, uri: Uri, amount: Int): String? {
        val resolver = context.contentResolver
        val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
        resolver.openInputStream(uri)?.use { BitmapFactory.decodeStream(it, null, bounds) }
        if (bounds.outWidth <= 0) return null
        var sample = 1
        while (bounds.outWidth / (sample * 2) >= WIDTH) sample *= 2
        val decoded = resolver.openInputStream(uri)?.use {
            BitmapFactory.decodeStream(it, null, BitmapFactory.Options().apply { inSampleSize = sample })
        } ?: return null
        val height = (decoded.height * WIDTH.toFloat() / decoded.width).toInt().coerceAtLeast(1)
        val small = Bitmap.createScaledBitmap(decoded, WIDTH, height, true)
        File(context.filesDir, SOURCE).outputStream().use { small.compress(Bitmap.CompressFormat.PNG, 100, it) }
        return blur(context, amount)
    }

    /** Blurs the kept picture by [amount] (0 to 100) and returns the new file's path. */
    fun blur(context: Context, amount: Int): String? {
        val source = File(context.filesDir, SOURCE)
        if (!source.exists()) return null
        val bitmap = BitmapFactory.decodeFile(source.path) ?: return null
        val w = bitmap.width
        val h = bitmap.height
        val pixels = IntArray(w * h)
        bitmap.getPixels(pixels, 0, w, 0, 0, w, h)
        val radius = 1 + amount.coerceIn(0, 100) * 24 / 100
        // Three box blurs come close to a Gaussian blur.
        val tmp = IntArray(pixels.size)
        repeat(3) {
            pass(pixels, tmp, w, h, radius, horizontal = true)
            pass(tmp, pixels, w, h, radius, horizontal = false)
        }
        val out = Bitmap.createBitmap(pixels, w, h, Bitmap.Config.ARGB_8888)
        // A new name each time, so Flutter does not show a copy it already loaded.
        context.filesDir.listFiles { f -> f.name.startsWith("blur_") && f.name != SOURCE }?.forEach { it.delete() }
        val file = File(context.filesDir, "blur_${System.currentTimeMillis()}.png")
        file.outputStream().use { out.compress(Bitmap.CompressFormat.PNG, 100, it) }
        return file.path
    }

    /** One box blur along rows or columns, with running sums. */
    private fun pass(input: IntArray, output: IntArray, w: Int, h: Int, r: Int, horizontal: Boolean) {
        val lines = if (horizontal) h else w
        val length = if (horizontal) w else h
        val div = 2 * r + 1
        for (line in 0 until lines) {
            fun at(i: Int): Int {
                val c = i.coerceIn(0, length - 1)
                return if (horizontal) input[line * w + c] else input[c * w + line]
            }
            var a = 0
            var red = 0
            var green = 0
            var blue = 0
            for (i in -r..r) {
                val p = at(i)
                a += p ushr 24
                red += (p shr 16) and 255
                green += (p shr 8) and 255
                blue += p and 255
            }
            for (i in 0 until length) {
                val index = if (horizontal) line * w + i else i * w + line
                output[index] = ((a / div) shl 24) or ((red / div) shl 16) or ((green / div) shl 8) or (blue / div)
                val gone = at(i - r)
                val next = at(i + r + 1)
                a += (next ushr 24) - (gone ushr 24)
                red += ((next shr 16) and 255) - ((gone shr 16) and 255)
                green += ((next shr 8) and 255) - ((gone shr 8) and 255)
                blue += (next and 255) - (gone and 255)
            }
        }
    }
}
