@file:SuppressLint("ExifInterface")

package io.github.lutin11.launchermodular

import android.annotation.SuppressLint
import android.content.Context
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Matrix
import android.media.ExifInterface
import android.net.Uri
import kotlin.math.max

enum class BackgroundMode { NONE, IMAGE, COLOR }

/**
 * Home background: a photo, a plain colour, or the default theme. The overlay
 * dims a photo so the widgets stay readable, and the blur softens it.
 */
data class BackgroundSettings(
    val mode: BackgroundMode = BackgroundMode.NONE,
    val color: Int = DEFAULT_COLOR,
    val overlay: Float = DEFAULT_OVERLAY,
    val blur: Float = DEFAULT_BLUR,
    val imageUri: String? = null
) {
    companion object {
        val DEFAULT_COLOR: Int = 0xFF111111.toInt()
        const val DEFAULT_OVERLAY: Float = 0.55f
        const val DEFAULT_BLUR: Float = 0f
        const val MAX_OVERLAY: Float = 0.9f
        const val MAX_BLUR: Float = 25f
        val DEFAULT = BackgroundSettings()
    }
}

class WallpaperStore(context: Context) {

    private val preferences =
        context.applicationContext.getSharedPreferences("launcher_wallpaper", Context.MODE_PRIVATE)

    fun load(): BackgroundSettings {
        val legacyUri = preferences.getString("uri", null)
        val storedMode = preferences.getString("mode", null)
        val mode = when {
            storedMode != null ->
                runCatching { BackgroundMode.valueOf(storedMode) }
                    .getOrDefault(BackgroundMode.NONE)
            legacyUri != null -> BackgroundMode.IMAGE
            else -> BackgroundMode.NONE
        }
        return BackgroundSettings(
            mode = mode,
            color = preferences.getInt("color", BackgroundSettings.DEFAULT_COLOR),
            overlay = preferences.getFloat("overlay", BackgroundSettings.DEFAULT_OVERLAY)
                .coerceIn(0f, BackgroundSettings.MAX_OVERLAY),
            blur = preferences.getFloat("blur", BackgroundSettings.DEFAULT_BLUR)
                .coerceIn(0f, BackgroundSettings.MAX_BLUR),
            imageUri = preferences.getString("image_uri", legacyUri)
        )
    }

    fun save(settings: BackgroundSettings) {
        preferences.edit()
            .putString("mode", settings.mode.name)
            .putInt("color", settings.color)
            .putFloat("overlay", settings.overlay)
            .putFloat("blur", settings.blur)
            .putString("image_uri", settings.imageUri)
            .apply()
    }

    fun reset() {
        preferences.edit().clear().apply()
    }
}

/**
 * Decodes the selected image, downsampled to about the screen size so a
 * multi-megapixel photo does not allocate a full-size bitmap, and rotated to
 * match its EXIF orientation: BitmapFactory ignores that tag, so a photo
 * taken with the phone in portrait would otherwise be decoded sideways and
 * cropped as if it were landscape.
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
    val decoded = runCatching {
        resolver.openInputStream(uri)?.use { BitmapFactory.decodeStream(it, null, options) }
    }.getOrNull() ?: return null
    return applyExifOrientation(context, uri, decoded)
}

/**
 * Applies the EXIF orientation tag to the decoded bitmap. A missing or
 * unreadable tag (PNG and most downloads) leaves the bitmap untouched. The
 * platform ExifInterface is used on purpose: the androidx variant would be a
 * new dependency for a single JPEG read, and images that BitmapFactory
 * cannot decode here (for instance HEIF on old API levels) would not render
 * either way.
 */
private fun applyExifOrientation(context: Context, uri: Uri, source: Bitmap): Bitmap {
    val orientation = runCatching {
        context.contentResolver.openInputStream(uri)?.use { stream ->
            ExifInterface(stream).getAttributeInt(
                ExifInterface.TAG_ORIENTATION,
                ExifInterface.ORIENTATION_NORMAL
            )
        }
    }.getOrDefault(ExifInterface.ORIENTATION_NORMAL)
    val matrix = Matrix()
    when (orientation) {
        ExifInterface.ORIENTATION_FLIP_HORIZONTAL -> matrix.setScale(-1f, 1f)
        ExifInterface.ORIENTATION_ROTATE_180 -> matrix.setRotate(180f)
        ExifInterface.ORIENTATION_FLIP_VERTICAL -> {
            matrix.setRotate(180f)
            matrix.postScale(-1f, 1f)
        }
        ExifInterface.ORIENTATION_TRANSPOSE -> {
            matrix.setRotate(90f)
            matrix.postScale(-1f, 1f)
        }
        ExifInterface.ORIENTATION_ROTATE_90 -> matrix.setRotate(90f)
        ExifInterface.ORIENTATION_TRANSVERSE -> {
            matrix.setRotate(-90f)
            matrix.postScale(-1f, 1f)
        }
        ExifInterface.ORIENTATION_ROTATE_270 -> matrix.setRotate(-90f)
        else -> return source
    }
    return runCatching {
        val oriented = Bitmap.createBitmap(source, 0, 0, source.width, source.height, matrix, true)
        if (oriented !== source)
            source.recycle()
        oriented
    }.getOrDefault(source)
}

/**
 * Cheap blur that works on every supported API: the bitmap is downscaled and
 * scaled back up with filtering. It is not a Gaussian blur, but it is fast and
 * gives a soft background without pulling in RenderScript.
 */
internal fun blurWallpaper(source: Bitmap, radius: Float): Bitmap {
    if (radius <= 0.5f)
        return source
    val scale = 1f + radius / 5f
    val width = max(1, (source.width / scale).toInt())
    val height = max(1, (source.height / scale).toInt())
    val small = Bitmap.createScaledBitmap(source, width, height, true)
    val result = Bitmap.createScaledBitmap(small, source.width, source.height, true)
    if (small !== source && small !== result)
        small.recycle()
    return result
}
