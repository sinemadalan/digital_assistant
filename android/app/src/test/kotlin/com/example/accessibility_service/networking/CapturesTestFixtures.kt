package com.example.accessibility_service.networking

import com.example.accessibility_service.Util.BoundsInScreen
import com.example.accessibility_service.persistence.QueuedCapture
import com.example.accessibility_service.persistence.QueuedCaptureNode

internal fun sampleCapture(
    index: Int = 0,
    screenText: List<String> = listOf("Uninstall", "Cancel", "Instagram"),
    nodes: List<QueuedCaptureNode> = listOf(
        QueuedCaptureNode(
            visibleToUser = true,
            boundsInScreen = BoundsInScreen(0, 100, 1080, 1700),
            parentIndex = null,
            text = "Uninstall",
            contentDescription = null,
            className = "android.widget.Button",
            viewIdResourceName = "com.example:id/action",
            isClickable = true,
            isEditable = false,
        ),
    ),
): QueuedCapture = QueuedCapture(
    packageName = "com.example.app$index",
    appName = "Example $index",
    eventType = "TYPE_WINDOW_CONTENT_CHANGED",
    capturedAtDevice = "2026-09-01T12:00:00+03:00",
    screenText = screenText,
    nodes = nodes,
    isTargetApp = true,
    isSupportedEventType = true,
    eventId = "00000000-0000-4000-8000-${index.toString().padStart(12, '0')}",
)

internal fun validResponse(
    accepted: Int = 1,
    skipped: Int = 0,
    commands: String = "[]",
    duplicates: Int = 0,
): String = """
    {
      "accepted": $accepted,
      "skipped": $skipped,
      "duplicates": $duplicates,
      "skippedEvents": [],
      "config": {"batch_size": 30, "flush_seconds": 20},
      "commands": $commands
    }
""".trimIndent()
