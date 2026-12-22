package com.example.accessibility_service.screenshot

import java.io.File
import kotlinx.coroutines.test.runTest
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.rules.TemporaryFolder

class PersistentBrowserImageQueueTest {
    @get:Rule val temporaryFolder = TemporaryFolder()

    @Test
    fun enqueueFilePersistsAndAcknowledgeDeletesIt() = runTest {
        val directory = temporaryFolder.newFolder("browser_images")
        val queue = PersistentBrowserImageQueue(directory, maxFiles = 5, logger = {})
        val source = temporaryFolder.newFile("crop.jpg").apply { writeBytes("jpeg".toByteArray()) }

        val queued = queue.enqueueFile(source, "com.android.chrome")

        assertNotNull(queued)
        assertFalse(source.exists())
        assertTrue(queued!!.file.exists())
        assertEquals("com.android.chrome", queued.packageName)
        assertEquals(queued.id, queue.peekScreenshot()?.id)
        assertTrue(queued.eventId.matches(UUID_REGEX))
        // Filename convention consumed by the backend: {packageName}_{epochMillis}_{eventId}.jpg
        val stemParts = queued.file.nameWithoutExtension.split("_")
        assertEquals(3, stemParts.size)
        assertEquals("com.android.chrome", stemParts[0])
        assertTrue(stemParts[1].all(Char::isDigit))
        assertEquals(queued.eventId, stemParts[2])
        assertTrue(queued.file.name.endsWith("_${queued.eventId}.jpg"))

        val reopened = PersistentBrowserImageQueue(directory, maxFiles = 5, logger = {})
        assertEquals(queued.id, reopened.peekScreenshot()?.id)
        assertEquals(queued.eventId, reopened.peekScreenshot()?.eventId)

        reopened.acknowledge(queued.id)
        assertFalse(queued.file.exists())
        assertNull(reopened.peekScreenshot())
    }

    @Test
    fun legacyFilenameWithoutUuidGetsStableDerivedEventId() = runTest {
        val directory = temporaryFolder.newFolder("browser_images")
        val packageDir = File(directory, "com.android.chrome").apply { mkdirs() }
        val legacy = File(packageDir, "img_1700000000000_0.jpg").apply { writeBytes("jpeg".toByteArray()) }

        val first = PersistentBrowserImageQueue(directory, maxFiles = 5, logger = {})
        val firstId = first.peekScreenshot()?.eventId
        assertNotNull(firstId)
        assertTrue(firstId!!.matches(UUID_REGEX))

        val reopened = PersistentBrowserImageQueue(directory, maxFiles = 5, logger = {})
        assertEquals(firstId, reopened.peekScreenshot()?.eventId)
        assertTrue(legacy.exists())
    }

    @Test
    fun fullQueueDropsOldestImage() = runTest {
        val directory = temporaryFolder.newFolder("browser_images")
        val queue = PersistentBrowserImageQueue(directory, maxFiles = 2, logger = {})
        val first = queue.enqueueFile(temporaryFolder.newFile("1.jpg").apply { writeBytes("1".toByteArray()) }, "pkg")!!
        val second = queue.enqueueFile(temporaryFolder.newFile("2.jpg").apply { writeBytes("2".toByteArray()) }, "pkg")!!
        val third = queue.enqueueFile(temporaryFolder.newFile("3.jpg").apply { writeBytes("3".toByteArray()) }, "pkg")!!

        assertFalse(first.file.exists())
        assertTrue(second.file.exists())
        assertTrue(third.file.exists())
        assertEquals(second.id, queue.peekScreenshot()?.id)
        assertEquals(2, directory.walkTopDown().filter { it.isFile && it.extension == "jpg" }.count())
    }

    @Test
    fun invalidPackageNameIsRejectedAndSourceIsLeftIntact() = runTest {
        val directory = temporaryFolder.newFolder("browser_images")
        val queue = PersistentBrowserImageQueue(directory, maxFiles = 5, logger = {})
        val source = temporaryFolder.newFile("crop.jpg").apply { writeBytes("jpeg".toByteArray()) }

        val queued = queue.enqueueFile(source, "../escape")

        assertNull(queued)
        assertTrue(source.exists())
    }

    private companion object {
        val UUID_REGEX = Regex(
            "^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$",
        )
    }
}
