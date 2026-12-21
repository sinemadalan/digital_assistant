package com.example.accessibility_service.screentime

import java.time.Instant
import java.time.ZoneId
import org.junit.Assert.assertEquals
import org.junit.Test

class ScreenTimeSnapshotTest {
    private val zone = ZoneId.of("Europe/Istanbul")
    private val start = Instant.parse("2026-12-02T21:00:00Z").toEpochMilli()
    private val measured = Instant.parse("2026-12-03T19:20:00Z").toEpochMilli()

    @Test fun usesOnlyContractFieldsAndLocalDayAndSkipsZeroUsage() {
        val usage = DailyAppUsage(start, measured, mapOf("unused" to 0, "com.instagram.android" to 5_400_000))
        val request = ScreenTimeSnapshot.from(usage, zone) { pkg ->
            assertEquals("com.instagram.android", pkg)
            "Instagram"
        }.requests().single()
        assertEquals(setOf("day", "timezone", "measured_at", "apps"), request.keys().asSequence().toSet())
        assertEquals("2026-12-03", request.getString("day"))
        assertEquals("Europe/Istanbul", request.getString("timezone"))
        assertEquals("2026-12-03T19:20:00Z", request.getString("measured_at"))
        val apps = request.getJSONArray("apps")
        assertEquals(1, apps.length())
        val app = apps.getJSONObject(0)
        assertEquals(setOf("package_name", "app_label", "foreground_ms"), app.keys().asSequence().toSet())
        assertEquals("com.instagram.android", app.getString("package_name"))
        assertEquals("Instagram", app.getString("app_label"))
        assertEquals(5_400_000L, app.getLong("foreground_ms"))
    }

    @Test fun enforcesLimitsWithoutLosingPackagesOrSplittingAUnicodeCharacter() {
        val totals = (0..500).associate { "pkg.$it" to 90_000_000L }
        val usage = DailyAppUsage(start, measured + 123, totals)
        val name = "a".repeat(254) + "🍎"
        val requests = ScreenTimeSnapshot.from(usage, zone) { name + "!" }.requests().toList()
        assertEquals(listOf(500, 1), requests.map { it.getJSONArray("apps").length() })
        val packages = mutableSetOf<String>()
        for (request in requests) {
            assertEquals("2026-12-03T19:20:00.123Z", request.getString("measured_at"))
            val apps = request.getJSONArray("apps")
            for (i in 0 until apps.length()) {
                val app = apps.getJSONObject(i)
                packages.add(app.getString("package_name"))
                assertEquals(name, app.getString("app_label"))
                assertEquals(86_400_000L, app.getLong("foreground_ms"))
            }
        }
        assertEquals(totals.keys, packages)
    }

    @Test fun emptyDayStillSendsAnEmptyAppsArray() {
        val usage = DailyAppUsage(start, measured, emptyMap())
        assertEquals(0, ScreenTimeSnapshot.from(usage, zone) { it }.requests().single().getJSONArray("apps").length())
    }

    @Test fun includesPositiveUsageRegardlessOfLauncherVisibilityOrRiskSelection() {
        val positive = mapOf(
            "com.android.launcher3" to 30_000L,
            "com.android.systemui" to 1_000L,
            "com.example.no_launcher" to 6_000L,
            "com.example.reader" to 9_000L,
        )
        val usage = DailyAppUsage(start, measured, positive + ("com.example.unused" to 0L))
        val apps = ScreenTimeSnapshot.from(usage, zone) { it }.requests().single().getJSONArray("apps")
        val reported = (0 until apps.length()).associate { index ->
            val app = apps.getJSONObject(index)
            app.getString("package_name") to app.getLong("foreground_ms")
        }
        assertEquals(positive, reported)
    }
}
