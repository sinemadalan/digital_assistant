package com.example.accessibility_service.screenshot

import java.io.File
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class ScreenshotQueueTest {
    @Test
    fun derivesPackageNameFromNewAndLegacyFilenamesIncludingUnderscores() {
        assertEquals(
            "com.example.my_app",
            parsePackageNameFromScreenshotFilename(
                "com.example.my_app_1797926400000_11111111-1111-4111-8111-111111111111.jpg",
            ),
        )
        assertEquals(
            "com.example.my_app",
            parsePackageNameFromScreenshotFilename(
                "com.example.my_app_11111111-1111-4111-8111-111111111111.jpg",
            ),
        )
        assertEquals(
            "com.example.my_app",
            parsePackageNameFromScreenshotFilename(
                "com.example.my_app_1797926400000.jpg",
            ),
        )
        assertEquals("unknown", parsePackageNameFromScreenshotFilename("pkg.jpg"))
        assertEquals("unknown", parsePackageNameFromScreenshotFilename("plain.jpg"))
    }

    @Test
    fun derivesStableEventIdAndTimestampFromConventionalFilenames() {
        val name = "com.example.app_1797926400000_11111111-1111-4111-8111-111111111111.jpg"
        assertEquals("11111111-1111-4111-8111-111111111111", deriveScreenshotEventId(name))
        assertEquals(1797926400000L, deriveScreenshotTimestampMillis(name))

        val legacyBrowserName = "img_1700000000000_11111111-1111-4111-8111-111111111111.jpg"
        assertEquals("11111111-1111-4111-8111-111111111111", deriveScreenshotEventId(legacyBrowserName))
        assertEquals(1700000000000L, deriveScreenshotTimestampMillis(legacyBrowserName))

        val suffixFree = "com.example.my_app_1797926400000.jpg"
        assertEquals(1797926400000L, deriveScreenshotTimestampMillis(suffixFree))
        assertTrue(
            deriveScreenshotEventId(suffixFree).matches(
                Regex("^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$"),
            ),
        )

        val legacyNoUuid = "img_1700000000000_0.jpg"
        assertTrue(
            deriveScreenshotEventId(legacyNoUuid).matches(
                Regex("^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$"),
            ),
        )
        assertEquals(deriveScreenshotEventId(legacyNoUuid), deriveScreenshotEventId(legacyNoUuid))
        assertNull(deriveScreenshotTimestampMillis(legacyNoUuid))
    }

    @Test
    fun uploadFileNameAlwaysUsesContractConvention() {
        val queued = QueuedScreenshot(
            id = "legacy",
            file = File("legacy.jpg"),
            packageName = "com.android.chrome",
            eventId = "11111111-1111-4111-8111-111111111111",
            capturedAtMillis = 42L,
        )
        assertEquals(
            "com.android.chrome_42_11111111-1111-4111-8111-111111111111.jpg",
            queued.uploadFileName,
        )
    }
}
