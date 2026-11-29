package io.github.lutin11.launchermodular

import android.content.Context
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.net.Uri
import kotlin.math.max

class WallpaperStore(context: Context) {

    private val preferences =
        context.getSharedPreferences("launcher_wallpaper", Context.MODE_PRIVATE)

    fun load(): String? = preferences.getString("uri", null)

    fun save(uri: String) {
        preferences.edit().putString("uri", uri).apply()
    }

    fun clear() {
        preferences.edit().remove("uri").apply()
    }
}

/**
 * Decodes the selected image, downsampled to about the screen size so a
 * multi-megapixel photo does not allocate a full-size bitmap.
 */
internal fun decodeWallpaper(context: Context, uri: Uri): Bitmap? {
    val resolver = context.contentResolver
    val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
    runCatching {
        resolver.openInputStream(uri)?.use { BitmapFactory.decodeStream(it, null, bounds) }
    }
    if (bounds.outWidth <= 0 || bounds.outHeight <= 0)
        return null

    val metrics = context.resources.displayMetrics
    val target = max(metrics.widthPixels, metrics.heightPixels)
    var sample = 1
    while (bounds.outWidth / sample > target || bounds.outHeight / sample > target)
        sample *= 2

    val options = BitmapFactory.Options().apply { inSampleSize = sample }
    return runCatching {
        resolver.openInputStream(uri)?.use { BitmapFactory.decodeStream(it, null, options) }
    }.getOrNull()
}
