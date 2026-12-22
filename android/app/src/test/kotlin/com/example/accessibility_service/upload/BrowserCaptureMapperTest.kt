package com.example.accessibility_service.upload

import com.example.accessibility_service.Util.BoundsInScreen
import java.util.UUID
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertTrue
import org.junit.Test

class BrowserCaptureMapperTest {
    @Test
    fun cleanUrlIsFirstNodeAndRawTextsAreTrimmedFilteredAndKeptInOrder() {
        val capture = BrowserCaptureMapper.map(
            packageName = "com.android.chrome",
            appName = "Chrome (Web)",
            eventType = "WEB_NAVIGATION",
            capturedAtDevice = "2026-12-21T10:00:00.000+03:00",
            cleanUrl = "https://example.com/",
            rawNodeTexts = listOf(
                " https://example.com/ ",
                " First text ",
                "",
                "First text",
                "Second text",
            ),
            screenText = listOf("First text", "Second text"),
        )

        assertEquals("web", capture.sourceType)
        assertNotNull(capture.eventId)
        assertEquals(capture.eventId, UUID.fromString(capture.eventId).toString())
        assertEquals("com.android.chrome", capture.packageName)
        assertEquals("Chrome (Web)", capture.appName)
        assertEquals("WEB_NAVIGATION", capture.eventType)
        assertEquals("2026-12-21T10:00:00.000+03:00", capture.capturedAtDevice)
        assertTrue(capture.isTargetApp)
        assertTrue(capture.isSupportedEventType)
        assertEquals(listOf("First text", "Second text"), capture.screenText)
        assertEquals(
            listOf("https://example.com/", "First text", "First text", "Second text"),
            capture.nodes.map { it.text },
        )
        for (node in capture.nodes) {
            assertTrue(node.visibleToUser)
            assertEquals(BoundsInScreen(0, 0, 0, 0), node.boundsInScreen)
            assertEquals(null, node.parentIndex)
        }
    }

    @Test
    fun emptyUrlStillProducesPageTextNodes() {
        val capture = BrowserCaptureMapper.map(
            packageName = "org.mozilla.firefox",
            appName = "Firefox",
            eventType = "WEB_PAGE_VISIBLE",
            capturedAtDevice = "2026-12-21T10:00:00.000+03:00",
            cleanUrl = "",
            rawNodeTexts = listOf("Page text"),
            screenText = listOf("Page text"),
        )

        assertEquals(listOf("Page text"), capture.nodes.map { it.text })
    }

    @Test
    fun fallsBackToScreenTextOnlyWhenNoRawNodesWereExtracted() {
        val capture = BrowserCaptureMapper.map(
            packageName = "com.android.chrome",
            appName = "Chrome (Web)",
            eventType = "WEB_PAGE_VISIBLE",
            capturedAtDevice = "2026-12-21T10:00:00.000+03:00",
            cleanUrl = "https://example.com/",
            rawNodeTexts = emptyList(),
            screenText = listOf(" https://example.com/ ", " Screen fallback ", ""),
        )

        assertEquals(
            listOf("https://example.com/", "Screen fallback"),
            capture.nodes.map { it.text },
        )
    }
}
