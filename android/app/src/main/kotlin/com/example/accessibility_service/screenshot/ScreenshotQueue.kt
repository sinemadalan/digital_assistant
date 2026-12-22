package com.example.accessibility_service.screenshot

import android.content.Context
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.util.Log
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import java.io.ByteArrayOutputStream
import java.io.File
import java.nio.charset.StandardCharsets
import java.util.UUID

interface ScreenshotQueue {
    suspend fun enqueue(bitmap: Bitmap, packageName: String): EnqueueResult
    suspend fun peekScreenshot(): QueuedScreenshot?
    suspend fun acknowledge(screenshotId: String)
}

data class QueuedScreenshot(
    val id: String,
    val file: File,
    val packageName: String,
    /** Stable UUID for this screenshot; survives retries and is sent as the multipart eventId. */
    val eventId: String = deriveScreenshotEventId(file.name),
    val capturedAtMillis: Long = deriveScreenshotTimestampMillis(file.name) ?: file.lastModified(),
) {
    /**
     * Multipart filename sent to the backend. Always uses the contract convention
     * `{packageName}_{epochMillis}_{eventId}.jpg`, including for legacy queued files whose
     * on-disk name predates that convention.
     */
    val uploadFileName: String
        get() = "${packageName}_${capturedAtMillis}_${eventId}.jpg"
}

/**
 * Uses the UUID already present in the conventional `{packageName}_{epochMillis}_{uuid}.jpg`
 * filename. Legacy queue filenames without a UUID get a deterministic UUID derived from the
 * filename so the same queued file keeps the same eventId across retries and restarts.
 */
internal fun deriveScreenshotEventId(fileName: String): String {
    val stem = fileName.substringBeforeLast('.', fileName)
    val candidate = stem.substringAfterLast('_')
    return try {
        UUID.fromString(candidate).toString()
    } catch (_: Exception) {
        UUID.nameUUIDFromBytes(fileName.toByteArray(StandardCharsets.UTF_8)).toString()
    }
}

private val NEW_SCREENSHOT_SUFFIX = Regex(
    "_(\\d+)_[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$",
)
private val LEGACY_SCREENSHOT_SUFFIX = Regex(
    "_[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$",
)
private val SUFFIX_FREE_SCREENSHOT_SUFFIX = Regex("_(\\d{10,})$")

/** Extracts the epoch-millis segment from the contract filename conventions, if present. */
internal fun deriveScreenshotTimestampMillis(fileName: String): Long? {
    val stem = fileName.substringBeforeLast('.', fileName)
    val match = NEW_SCREENSHOT_SUFFIX.find(stem)
        ?: SUFFIX_FREE_SCREENSHOT_SUFFIX.find(stem)
        ?: return null
    return match.groupValues[1].toLongOrNull()
}

/**
 * Extracts packageName from `{packageName}_{epochMillis}_{uuid}.jpg`, suffix-free
 * `{packageName}_{epochMillis}.jpg`, and the legacy `{packageName}_{uuid}.jpg`, supporting
 * package names that themselves contain underscores.
 */
internal fun parsePackageNameFromScreenshotFilename(fileName: String): String {
    val stem = fileName.substringBeforeLast('.', fileName)
    for (suffix in listOf(NEW_SCREENSHOT_SUFFIX, LEGACY_SCREENSHOT_SUFFIX, SUFFIX_FREE_SCREENSHOT_SUFFIX)) {
        val match = suffix.find(stem)
        if (match != null) {
            val prefix = stem.substring(0, match.range.first)
            if (prefix.isNotEmpty()) return prefix
        }
    }
    return if (stem.contains('_')) stem.substringBefore('_') else "unknown"
}

internal const val MAX_SCREENSHOT_BYTES = 2 * 1024 * 1024

/**
 * The screenshot endpoint accepts files up to 2,097,152 bytes inclusive. Recompress an
 * oversized JPEG with progressively lower quality and scale until it fits.
 */
internal fun ensureJpegFileWithinLimit(file: File): Boolean {
    if (!file.isFile || file.length() <= MAX_SCREENSHOT_BYTES) return file.isFile
    val original = BitmapFactory.decodeFile(file.absolutePath) ?: return false
    try {
        var scale = 1.0f
        var quality = 80
        repeat(8) {
            val candidate = if (scale < 1f) {
                Bitmap.createScaledBitmap(
                    original,
                    (original.width * scale).toInt().coerceAtLeast(1),
                    (original.height * scale).toInt().coerceAtLeast(1),
                    true,
                )
            } else {
                original
            }
            val bytes = ByteArrayOutputStream()
            val compressed = candidate.compress(Bitmap.CompressFormat.JPEG, quality, bytes)
            if (candidate !== original) candidate.recycle()
            if (compressed && bytes.size() <= MAX_SCREENSHOT_BYTES) {
                file.writeBytes(bytes.toByteArray())
                return true
            }
            quality = (quality - 10).coerceAtLeast(40)
            scale *= 0.8f
        }
        return false
    } catch (_: Exception) {
        return false
    } finally {
        original.recycle()
    }
}

sealed interface EnqueueResult {
    data object Enqueued : EnqueueResult
    data object DroppedOldest : EnqueueResult
    data class Error(val exception: Exception) : EnqueueResult
}

class PersistentScreenshotQueue(
    private val context: Context,
    private val maxFiles: Int = 20,
    private val jpegQuality: Int = 60,
    private val downscaleFactor: Float = 0.5f,
    private val logger: (String) -> Unit = { Log.i(TAG, it) }
) : ScreenshotQueue {

    private val directory = File(context.filesDir, "screenshots").apply { mkdirs() }
    
    // In-memory representation of queued files
    private val queuedFiles = mutableListOf<QueuedScreenshot>()

    init {
        // Load existing files on startup
        val files = directory.listFiles()?.filter { it.isFile && it.name.endsWith(".jpg") } ?: emptyList()
        files.sortedBy { it.lastModified() }.forEach { file ->
            queuedFiles.add(
                QueuedScreenshot(
                    id = file.name,
                    file = file,
                    packageName = parsePackageNameFromScreenshotFilename(file.name),
                ),
            )
        }
    }

    override suspend fun enqueue(bitmap: Bitmap, packageName: String): EnqueueResult = withContext(Dispatchers.IO) {
        try {
            var dropped = false
            if (queuedFiles.size >= maxFiles) {
                // Delete oldest
                val oldest = queuedFiles.removeAt(0)
                if (oldest.file.exists()) {
                    oldest.file.delete()
                }
                dropped = true
                logger("Dropped oldest screenshot to respect maxFiles limit: ${oldest.file.name}")
            }

            val scaledBitmap = if (downscaleFactor < 1.0f) {
                Bitmap.createScaledBitmap(
                    bitmap, 
                    (bitmap.width * downscaleFactor).toInt(), 
                    (bitmap.height * downscaleFactor).toInt(), 
                    true
                )
            } else {
                bitmap
            }

            val eventId = UUID.randomUUID().toString()
            val timestamp = System.currentTimeMillis()
            val filename = "${packageName}_${timestamp}_${eventId}.jpg"
            val file = File(directory, filename)
            
            val written = try {
                file.outputStream().use { output ->
                    scaledBitmap.compress(Bitmap.CompressFormat.JPEG, jpegQuality, output)
                }
            } finally {
                if (scaledBitmap != bitmap) {
                    scaledBitmap.recycle()
                }
            }
            if (!written || !ensureJpegFileWithinLimit(file)) {
                file.delete()
                logger("Failed to fit screenshot within 2 MiB; discarding")
                EnqueueResult.Error(IllegalStateException("JPEG compression or size limit failed"))
            } else {
                queuedFiles.add(
                    QueuedScreenshot(filename, file, packageName, eventId, capturedAtMillis = timestamp),
                )
                if (dropped) EnqueueResult.DroppedOldest else EnqueueResult.Enqueued
            }
        } catch (e: Exception) {
            logger("Failed to enqueue screenshot: ${e.message}")
            EnqueueResult.Error(e)
        }
    }

    override suspend fun peekScreenshot(): QueuedScreenshot? = withContext(Dispatchers.IO) {
        queuedFiles.firstOrNull()
    }

    override suspend fun acknowledge(screenshotId: String) = withContext(Dispatchers.IO) {
        val iterator = queuedFiles.iterator()
        while (iterator.hasNext()) {
            val item = iterator.next()
            if (item.id == screenshotId) {
                if (item.file.exists()) {
                    item.file.delete()
                }
                iterator.remove()
                logger("Acknowledged and deleted screenshot: $screenshotId")
                break
            }
        }
    }

    companion object {
        private const val TAG = "ScreenshotQueue"
    }
}
