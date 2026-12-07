package com.example.accessibility_service.screentime

import com.example.accessibility_service.screentime.UsageEventType.*
import org.junit.Assert.assertEquals
import org.junit.Test

class ForegroundUsageTest {
    private val first = ForegroundActivity("app.first", "Main")
    private val second = ForegroundActivity("app.second", "Main")

    @Test
    fun `clips at midnight and groups time by package`() {
        val totals = calculateForegroundUsage(
            sequenceOf(
                ForegroundUsageEvent(90, RESUMED, first),
                ForegroundUsageEvent(120, RESUMED, second),
                ForegroundUsageEvent(121, PAUSED, first),
                ForegroundUsageEvent(150, PAUSED, second),
                ForegroundUsageEvent(160, RESUMED, first),
            ),
            dayStartMs = 100,
            endMs = 180,
            screenAvailableAtEnd = true,
        )

        assertEquals(mapOf("app.first" to 40L, "app.second" to 30L), totals)
    }

    @Test
    fun `keeps counting the new activity when a previous one pauses`() {
        val detail = first.copy(className = "Detail")
        val totals = calculateForegroundUsage(
            sequenceOf(
                ForegroundUsageEvent(100, RESUMED, first),
                ForegroundUsageEvent(110, RESUMED, detail),
                ForegroundUsageEvent(111, PAUSED, first),
                ForegroundUsageEvent(150, PAUSED, detail),
            ),
            dayStartMs = 100,
            endMs = 180,
            screenAvailableAtEnd = true,
        )

        assertEquals(mapOf("app.first" to 50L), totals)
    }

    @Test
    fun `a stopped app with a missing pause cannot reappear the next day`() {
        val launcher = ForegroundActivity("launcher", "Home")
        val totals = calculateForegroundUsage(
            sequenceOf(
                ForegroundUsageEvent(80, RESUMED, first),
                ForegroundUsageEvent(90, RESUMED, launcher),
                ForegroundUsageEvent(95, STOPPED, first),
                ForegroundUsageEvent(130, PAUSED, launcher),
                ForegroundUsageEvent(140, RESUMED, second),
            ),
            dayStartMs = 100,
            endMs = 160,
            screenAvailableAtEnd = true,
        )

        assertEquals(mapOf("launcher" to 30L, "app.second" to 20L), totals)
    }

    @Test
    fun `a late stop for a paused instance keeps the newly resumed instance of the same class`() {
        val totals = calculateForegroundUsage(
            sequenceOf(
                ForegroundUsageEvent(100, RESUMED, first),
                ForegroundUsageEvent(120, PAUSED, first),
                ForegroundUsageEvent(125, RESUMED, first),
                ForegroundUsageEvent(130, STOPPED, first),
            ),
            dayStartMs = 100,
            endMs = 155,
            screenAvailableAtEnd = true,
        )

        assertEquals(mapOf("app.first" to 50L), totals)
    }

    @Test
    fun `cold boot after two days counts only the newly opened app today`() {
        val today = 2 * 86_400_000L
        val totals = calculateForegroundUsage(
            sequenceOf(
                ForegroundUsageEvent(100, RESUMED, first),
                ForegroundUsageEvent(150, SHUTDOWN),
                ForegroundUsageEvent(today + 300_000, STARTUP),
                ForegroundUsageEvent(today + 310_000, RESUMED, second),
            ),
            dayStartMs = today,
            endMs = today + 315_000,
            screenAvailableAtEnd = true,
        )

        assertEquals(mapOf("app.second" to 5_000L), totals)
    }

    @Test
    fun `excludes screen off and lock screen intervals`() {
        val totals = calculateForegroundUsage(
            sequenceOf(
                ForegroundUsageEvent(100, RESUMED, first),
                ForegroundUsageEvent(120, SCREEN_OFF),
                ForegroundUsageEvent(125, LOCKED),
                ForegroundUsageEvent(150, SCREEN_ON),
                ForegroundUsageEvent(170, UNLOCKED),
            ),
            dayStartMs = 100,
            endMs = 180,
            screenAvailableAtEnd = true,
        )

        assertEquals(mapOf("app.first" to 30L), totals)
    }

    @Test
    fun `does not carry an open interval through a reboot`() {
        val totals = calculateForegroundUsage(
            sequenceOf(
                ForegroundUsageEvent(100, RESUMED, first),
                ForegroundUsageEvent(150, STARTUP),
                ForegroundUsageEvent(160, RESUMED, second),
            ),
            dayStartMs = 100,
            endMs = 180,
            screenAvailableAtEnd = true,
        )

        assertEquals(mapOf("app.second" to 20L), totals)
    }

    @Test
    fun `retains completed usage when the screen locks and the device reboots on the same day`() {
        val totals = calculateForegroundUsage(
            sequenceOf(
                ForegroundUsageEvent(110, RESUMED, first),
                ForegroundUsageEvent(140, SCREEN_OFF),
                ForegroundUsageEvent(141, LOCKED),
                ForegroundUsageEvent(160, SHUTDOWN),
                ForegroundUsageEvent(200, STARTUP),
                ForegroundUsageEvent(210, SCREEN_ON),
                ForegroundUsageEvent(215, UNLOCKED),
                ForegroundUsageEvent(220, RESUMED, first),
                ForegroundUsageEvent(250, PAUSED, first),
            ),
            dayStartMs = 100,
            endMs = 260,
            screenAvailableAtEnd = true,
        )

        assertEquals(mapOf("app.first" to 60L), totals)
    }

    @Test
    fun `does not count a previous day activity across an unrecorded screen interruption`() {
        val today = ForegroundActivity("app.today", "Main")
        val totals = calculateForegroundUsage(
            sequenceOf(
                ForegroundUsageEvent(60, SCREEN_ON),
                ForegroundUsageEvent(60, STARTUP),
                ForegroundUsageEvent(90, RESUMED, first),
                ForegroundUsageEvent(150, SCREEN_ON),
                ForegroundUsageEvent(160, RESUMED, today),
                ForegroundUsageEvent(170, PAUSED, today),
            ),
            dayStartMs = 100,
            endMs = 180,
            screenAvailableAtEnd = true,
        )

        assertEquals(mapOf("app.today" to 10L), totals)
    }

    @Test
    fun `keeps an activity when the first screen on event has no earlier screen state`() {
        val totals = calculateForegroundUsage(
            sequenceOf(
                ForegroundUsageEvent(90, RESUMED, first),
                ForegroundUsageEvent(120, SCREEN_ON),
                ForegroundUsageEvent(150, PAUSED, first),
            ),
            dayStartMs = 100,
            endMs = 180,
            screenAvailableAtEnd = true,
        )

        assertEquals(mapOf("app.first" to 50L), totals)
    }

    @Test
    fun `does not extend an open interval while the current screen is locked`() {
        val totals = calculateForegroundUsage(
            sequenceOf(
                ForegroundUsageEvent(100, RESUMED, first),
                ForegroundUsageEvent(120, PAUSED, first),
                ForegroundUsageEvent(125, RESUMED, second),
            ),
            dayStartMs = 100,
            endMs = 180,
            screenAvailableAtEnd = false,
        )

        assertEquals(mapOf("app.first" to 20L), totals)
    }
}
