package com.example.accessibility_service.upload

import com.example.accessibility_service.Util.BoundsInScreen
import com.example.accessibility_service.persistence.QueuedCapture
import com.example.accessibility_service.persistence.QueuedCaptureNode

internal object BrowserCaptureMapper {
    const val WEB_SOURCE_TYPE = "web"

    /**
     * Builds the browser /v1/captures payload. The clean URL must be the first node,
     * followed by visible page texts; geometry and screenText stay local-only.
     */
    fun map(
        packageName: String,
        appName: String,
        eventType: String,
        capturedAtDevice: String,
        cleanUrl: String,
        rawNodeTexts: List<String>,
        screenText: List<String>,
    ): QueuedCapture {
        val nodes = buildList {
            if (cleanUrl.isNotEmpty()) add(browserNode(cleanUrl))
            // Match the Dart contract: fall back to screenText only when no nodes were extracted.
            val sourceTexts = if (rawNodeTexts.isNotEmpty()) rawNodeTexts else screenText
            for (rawText in sourceTexts) {
                val text = rawText.trim()
                if (text.isNotEmpty() && text != cleanUrl) add(browserNode(text))
            }
        }
        return QueuedCapture(
            packageName = packageName,
            appName = appName,
            eventType = eventType,
            capturedAtDevice = capturedAtDevice,
            screenText = screenText,
            nodes = nodes,
            isTargetApp = true,
            isSupportedEventType = true,
            sourceType = WEB_SOURCE_TYPE,
        )
    }

    private fun browserNode(text: String) = QueuedCaptureNode(
        text = text,
        visibleToUser = true,
        boundsInScreen = EMPTY_BOUNDS,
        parentIndex = null,
    )

    private val EMPTY_BOUNDS = BoundsInScreen(0, 0, 0, 0)
}
