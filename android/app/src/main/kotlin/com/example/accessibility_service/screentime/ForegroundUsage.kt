package com.example.accessibility_service.screentime

internal enum class UsageEventType {
    RESUMED, PAUSED, STOPPED, SCREEN_ON, SCREEN_OFF, LOCKED, UNLOCKED, SHUTDOWN, STARTUP,
}

internal data class ForegroundActivity(val packageName: String, val className: String?)

internal data class ForegroundUsageEvent(
    val timestampMs: Long,
    val type: UsageEventType,
    val activity: ForegroundActivity? = null,
)

internal fun calculateForegroundUsage(
    events: Sequence<ForegroundUsageEvent>,
    dayStartMs: Long,
    endMs: Long,
    screenAvailableAtEnd: Boolean,
    checkpoint: DailyAppUsage? = null,
): Map<String, Long> {
    val totals = mutableMapOf<String, Long>()
    val checkpointTime = checkpoint?.measuredAtMs ?: dayStartMs
    val missingBeforeCheckpoint = checkpoint?.foregroundMillisByPackage?.toMutableMap()
    val resumedActivities = linkedSetOf<ForegroundActivity>()
    val awaitingStop = mutableSetOf<ForegroundActivity>()
    var screenInteractive: Boolean? = null
    var locked = false
    var segmentStartMs = dayStartMs

    fun countUntil(timestampMs: Long) {
        if (screenInteractive == false || locked || timestampMs <= segmentStartMs) return
        val packageName = resumedActivities.lastOrNull()?.packageName ?: return
        totals[packageName] = (totals[packageName] ?: 0L) + (timestampMs - segmentStartMs)

        if (segmentStartMs < checkpointTime && missingBeforeCheckpoint != null) {
            val remaining = missingBeforeCheckpoint[packageName] ?: return
            val covered = minOf(timestampMs, checkpointTime) - segmentStartMs
            if (covered >= remaining) missingBeforeCheckpoint.remove(packageName)
            else missingBeforeCheckpoint[packageName] = remaining - covered
        }
    }

    for (event in events) {
        if (event.timestampMs >= endMs) break
        // A new screen-on without a screen-off can follow an emulator snapshot restore.
        val missedScreenOff = event.type == UsageEventType.SCREEN_ON && screenInteractive == true
        // Without the preceding screen-off or shutdown, the end of the open interval is unknown.
        if (!missedScreenOff && event.type != UsageEventType.STARTUP) countUntil(event.timestampMs)
        segmentStartMs = maxOf(dayStartMs, segmentStartMs, event.timestampMs)
        when (event.type) {
            UsageEventType.RESUMED -> event.activity?.let {
                // The most recently resumed activity gets the time in multi-window mode.
                resumedActivities.remove(it)
                resumedActivities.add(it)
            }
            UsageEventType.PAUSED -> event.activity?.let {
                resumedActivities.remove(it)
                awaitingStop.add(it)
            }
            UsageEventType.STOPPED -> event.activity?.let {
                // Android exposes the class, so a late stop can belong to a previously paused instance.
                if (!awaitingStop.remove(it)) resumedActivities.remove(it)
            }
            UsageEventType.SCREEN_ON -> {
                if (missedScreenOff) {
                    resumedActivities.clear()
                    awaitingStop.clear()
                }
                screenInteractive = true
            }
            UsageEventType.SCREEN_OFF -> screenInteractive = false
            UsageEventType.LOCKED -> locked = true
            UsageEventType.UNLOCKED -> locked = false
            UsageEventType.SHUTDOWN, UsageEventType.STARTUP -> {
                resumedActivities.clear()
                awaitingStop.clear()
            }
        }
    }

    if (screenAvailableAtEnd) countUntil(endMs)
    // Keep observed usage after the checkpoint intact and restore only the missing earlier usage.
    missingBeforeCheckpoint?.forEach { (packageName, missing) ->
        totals[packageName] = (totals[packageName] ?: 0L) + missing
    }
    return totals
}
