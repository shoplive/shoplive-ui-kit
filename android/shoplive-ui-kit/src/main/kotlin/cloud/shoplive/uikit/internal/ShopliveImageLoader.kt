package cloud.shoplive.uikit.internal

import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.os.Handler
import android.os.Looper
import android.util.LruCache
import java.net.URL
import java.util.concurrent.Executors
import java.util.concurrent.Future

/** Small image loader with a memory cache. Replace it with your own image library if you like. */
internal object ShopliveImageLoader {
    private val cache = object : LruCache<String, Bitmap>((Runtime.getRuntime().maxMemory() / 16).toInt()) {
        override fun sizeOf(key: String, value: Bitmap) = value.byteCount
    }
    private val executor = Executors.newFixedThreadPool(3)
    private val main = Handler(Looper.getMainLooper())

    /** Loads an image. Cancel the returned handle when the view is reused. */
    fun load(url: String?, onResult: (Bitmap?) -> Unit): Future<*>? {
        if (url.isNullOrEmpty()) {
            onResult(null)
            return null
        }
        cache.get(url)?.let {
            onResult(it)
            return null
        }
        return executor.submit {
            val bitmap = runCatching {
                URL(url).openStream().use { BitmapFactory.decodeStream(it) }
            }.getOrNull()
            if (bitmap != null) cache.put(url, bitmap)
            if (!Thread.currentThread().isInterrupted) main.post { onResult(bitmap) }
        }
    }
}
