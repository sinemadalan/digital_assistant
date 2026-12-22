package com.example.accessibility_service.screenshot

import android.content.Context
import android.graphics.Bitmap
import android.util.Log
import java.io.File
import java.util.UUID
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import kotlinx.coroutines.withContext

/**
 * Durable queue for cropped browser-page images. Files live under
 * filesDir/browser_images/<browser-package>/ and are deleted only after upload or discard.
 */
class PersistentBrowserImageQueue internal constructor(
    private val directory: File,
    private val maxFiles: Int = DEFAULT_MAX_FILES,
    private val jpegQuality: Int = DEFAULT_JPEG_QUALITY,
    private val logger: (String) -> Unit = { Log.i(TAG, it) },
) : ScreenshotQueue {

    constructor(context: Context) : this(
        directory = File(context.applicationContext.filesDir, DIRECTORY_NAME).apply { mkdirs() },
    )

    private val mutex = Mutex()
    private val queuedFiles = mutableListOf<QueuedScreenshot>()

    init {
        loadExisting()
    }

    private fun loadExisting() {
        directory.mkdirs()
        val files = directory.listFiles()
            ?.filter { it.isDirectory }
            ?.flatMap { packageDir ->
                packageDir.listFiles()
                    ?.filter { it.isFile && it.name.endsWith(".jpg", ignoreCase = true) }
                    ?.map { file ->
                        QueuedScreenshot(
                            id = "${packageDir.name}/${file.name}",
                            file = file,
                            packageName = packageDir.name,
                        )
                    }
                    .orEmpty()
            }
            .orEmpty()
            .sortedBy { it.file.lastModified() }

        if (files.size > maxFiles) {
            files.take(files.size - maxFiles).forEach { stale ->
                if (stale.file.exists()) stale.file.delete()
                logger("Evicted stale browser image on startup: ${stale.id}")
            }
        }
        queuedFiles.addAll(files.takeLast(maxFiles))
    }

    override suspend fun enqueue(bitmap: Bitmap, packageName: String): EnqueueResult =
        withContext(Dispatchers.IO) {
            mutex.withLock {
                try {
                    val packageDir = packageDirectory(packageName)
                    val dropped = evictOldestIfFull()
                    val eventId = UUID.randomUUID().toString()
                    val timestamp = System.currentTimeMillis()
                    val fileName = "${packageName}_${timestamp}_${eventId}.jpg"
                    val target = File(packageDir, fileName)
                    val written = target.outputStream().use { output ->
                        bitmap.compress(Bitmap.CompressFormat.JPEG, jpegQuality, output)
                    }
                    if (!written || !ensureJpegFileWithinLimit(target)) {
                        target.delete()
                        return@withLock EnqueueResult.Error(
                            IllegalStateException("JPEG compression or size limit failed"),
                        )
                    }
                    queuedFiles.add(
                        QueuedScreenshot(
                            id = "${packageDir.name}/$fileName",
                            file = target,
                            packageName = packageName,
                            eventId = eventId,
                            capturedAtMillis = timestamp,
                        ),
                    )
                    if (dropped) EnqueueResult.DroppedOldest else EnqueueResult.Enqueued
                } catch (error: CancellationException) {
                    throw error
                } catch (error: Exception) {
                    logger("Failed to enqueue browser image: ${error.message}")
                    EnqueueResult.Error(error)
                }
            }
        }

    /**
     * Moves a crop produced by the accessibility service into durable queue storage.
     * Returns null when the source is missing or cannot be moved.
     */
    suspend fun enqueueFile(sourceFile: File, packageName: String): QueuedScreenshot? =
        withContext(Dispatchers.IO) {
            mutex.withLock {
                if (!sourceFile.isFile) return@withLock null
                try {
                    val packageDir = packageDirectory(packageName)
                    evictOldestIfFull()
                    val eventId = UUID.randomUUID().toString()
                    val timestamp = System.currentTimeMillis()
                    val fileName = "${packageName}_${timestamp}_${eventId}.jpg"
                    val target = File(packageDir, fileName)
                    val moved = sourceFile.renameTo(target) || run {
                        sourceFile.copyTo(target, overwrite = true)
                        sourceFile.delete()
                        true
                    }
                    if (!moved) {
                        logger("Failed to move browser image into queue storage")
                        return@withLock null
                    }
                    if (!ensureJpegFileWithinLimit(target)) {
                        target.delete()
                        logger("Browser image exceeds 2 MiB after recompression; discarding crop")
                        return@withLock null
                    }
                    QueuedScreenshot(
                        id = "${packageDir.name}/$fileName",
                        file = target,
                        packageName = packageName,
                        eventId = eventId,
                        capturedAtMillis = timestamp,
                    ).also(queuedFiles::add)
                } catch (error: CancellationException) {
                    throw error
                } catch (error: Exception) {
                    logger("Failed to enqueue browser image file: ${error.message}")
                    null
                }
            }
        }

    override suspend fun peekScreenshot(): QueuedScreenshot? = withContext(Dispatchers.IO) {
        mutex.withLock { queuedFiles.firstOrNull() }
    }

    override suspend fun acknowledge(screenshotId: String) = withContext(Dispatchers.IO) {
        mutex.withLock {
            val iterator = queuedFiles.iterator()
            while (iterator.hasNext()) {
                val item = iterator.next()
                if (item.id == screenshotId) {
                    if (item.file.exists()) item.file.delete()
                    iterator.remove()
                    logger("Acknowledged and deleted browser image: $screenshotId")
                    break
                }
            }
        }
    }

    private fun packageDirectory(packageName: String): File {
        require(
            packageName.isNotBlank() &&
                !packageName.contains('/') &&
                !packageName.contains('\\') &&
                packageName != "." &&
                packageName != "..",
        ) { "Invalid browser package name for image storage." }
        return File(directory, packageName).apply { mkdirs() }
    }

    private fun evictOldestIfFull(): Boolean {
        if (queuedFiles.size < maxFiles) return false
        val oldest = queuedFiles.removeAt(0)
        if (oldest.file.exists()) oldest.file.delete()
        logger("Dropped oldest browser image to respect maxFiles limit: ${oldest.id}")
        return true
    }

    companion object {
        const val DEFAULT_MAX_FILES = 50
        const val DEFAULT_JPEG_QUALITY = 85
        private const val DIRECTORY_NAME = "browser_images"
        private const val TAG = "BrowserImageQueue"
    }
}
