package com.example.accessibility_service.screentime

import com.example.accessibility_service.networking.ScreenTimeApiResult
import java.time.Clock
import java.time.LocalDate
import java.time.ZoneId
import kotlinx.coroutines.test.runTest
import org.json.JSONObject
import org.junit.Assert.*
import org.junit.Test

class ScreenTimeSyncTest {
    private class Fixture(val zone: ZoneId = ZoneId.of("Europe/Berlin")) {
        var today = LocalDate.parse("2026-10-26")
        var hour = 18
        var progress = ScreenTimeProgress()
        val requests = mutableListOf<JSONObject>()
        val historicalReads = mutableListOf<Pair<Long, Long>>()
        var todayReads = 0
        var usageAvailable = true
        var revoked: String? = null
        val results = ArrayDeque<ScreenTimeApiResult>()
        val days get() = requests.map { LocalDate.parse(it.getString("day")) }
        fun midnight(day: LocalDate) = day.atStartOfDay(zone).toInstant().toEpochMilli()

        suspend fun run(token: String = "old"): SyncOutcome {
            val now = today.atTime(hour, 0).atZone(zone).toInstant()
            return ScreenTimeSync(
                clock = Clock.fixed(now, zone),
                readToday = {
                    todayReads++
                    if (usageAvailable) DailyAppUsage(midnight(today), now.toEpochMilli(), mapOf("app" to 42L))
                    else null
                },
                readDay = { start, end ->
                    historicalReads.add(start to end)
                    if (usageAvailable) DailyAppUsage(start, end, mapOf("app" to 123L)) else null
                },
                label = { "App" },
                send = { _, body ->
                    requests.add(JSONObject(body))
                    results.removeFirstOrNull() ?: ScreenTimeApiResult.Success(200)
                },
                revoke = { revoked = it },
                save = { progress = it },
                log = { _, _, _ -> },
            ).run(token, progress)
        }
    }

    @Test fun firstRunAndRepeatedRunsSendTodayAndRolloverFinalizesTheLastLiveDayFirst() = runTest {
        val f = Fixture()
        val first = f.today.minusDays(2)
        f.today = first
        f.run()
        f.run()
        f.today = first.plusDays(2)
        f.run()
        assertEquals(listOf(first, first, first, first.plusDays(1), f.today), f.days)
        assertEquals(25 * 3_600_000L, f.historicalReads.last().let { (start, end) -> end - start })
        assertEquals(f.midnight(f.today), f.historicalReads.last().second)
        assertEquals(f.today, f.progress.lastSentDay)
        assertNull(f.progress.pending)
    }

    @Test fun sendsAtMostSevenPastDaysThenToday() = runTest {
        val f = Fixture()
        f.progress = ScreenTimeProgress(lastSentDay = f.today.minusDays(30))
        assertEquals(SyncOutcome.COMPLETE, f.run())
        assertEquals((7L downTo 0).map(f.today::minusDays), f.days)
    }

    @Test fun permissionLossDoesNotAdvanceOrPostAnEmptyDay() = runTest {
        val f = Fixture()
        val before = ScreenTimeProgress(lastSentDay = f.today.minusDays(2))
        f.progress = before
        f.usageAvailable = false
        assertEquals(SyncOutcome.COMPLETE, f.run())
        assertTrue(f.days.isEmpty())
        assertEquals(before, f.progress)
    }

    @Test fun retriesExactPendingBodyAfterNetworkFailureAndUnauthorizedReenrollment() = runTest {
        val f = Fixture()
        val yesterday = f.today.minusDays(1)
        f.progress = ScreenTimeProgress(lastSentDay = yesterday)
        f.results.addAll(listOf(ScreenTimeApiResult.Timeout, ScreenTimeApiResult.NetworkError,
            ScreenTimeApiResult.Retryable(503), ScreenTimeApiResult.Unauthorized))
        repeat(3) { assertEquals(SyncOutcome.RETRY, f.run()) }
        assertEquals(SyncOutcome.COMPLETE, f.run())
        assertEquals("old", f.revoked)
        assertEquals(yesterday, f.progress.pending?.day)
        assertEquals(SyncOutcome.COMPLETE, f.run("fresh"))
        assertEquals(List(5) { yesterday } + f.today, f.days)
        assertEquals(1, f.requests.take(5).map { it.toString() }.distinct().size)
        assertEquals(1, f.historicalReads.size)
        assertNull(f.progress.pending)
    }

    @Test fun droppedHistoricalDayIsNotRetriedEvenIfNextDayNeedsARetry() = runTest {
        val f = Fixture()
        val last = f.today.minusDays(2)
        f.progress = ScreenTimeProgress(lastSentDay = last)
        f.results.addAll(listOf(ScreenTimeApiResult.Dropped(422), ScreenTimeApiResult.NetworkError))
        assertEquals(SyncOutcome.RETRY, f.run())
        assertEquals(last, f.progress.lastSentDay)
        assertEquals(last.plusDays(1), f.progress.finalizeFrom)
        f.run()
        assertEquals(listOf(last, last.plusDays(1), last.plusDays(1), f.today), f.days)
    }

    @Test fun firstFailedLiveSnapshotSurvivesMidnightAndIsFollowedByFinalTotals() = runTest {
        val f = Fixture()
        val yesterday = f.today
        f.results.add(ScreenTimeApiResult.Unauthorized)
        f.run()
        f.today = yesterday.plusDays(1)
        f.run("fresh")
        assertEquals(listOf(yesterday, yesterday, yesterday, f.today), f.days)
        assertEquals(listOf(42L, 42L, 123L, 42L), f.requests.map {
            it.getJSONArray("apps").getJSONObject(0).getLong("foreground_ms")
        })
    }

    @Test fun sameDayRecoverySendsPendingThenTheLatestMeasurement() = runTest {
        val f = Fixture()
        f.results.add(ScreenTimeApiResult.Timeout)
        assertEquals(SyncOutcome.RETRY, f.run())
        f.hour++
        assertEquals(SyncOutcome.COMPLETE, f.run())
        val times = f.requests.map { it.getString("measured_at") }
        assertEquals(3, times.size)
        assertEquals(times[0], times[1])
        assertNotEquals(times[1], times[2])
        assertEquals(f.today, f.progress.lastSentDay)
    }

    @Test fun queuedSnapshotInLegacyZoneIsRecollectedForTheContractDay() = runTest {
        val legacy = Fixture()
        legacy.results.add(ScreenTimeApiResult.NetworkError)
        legacy.run()
        val upgraded = Fixture(ISTANBUL_ZONE)
        upgraded.today = legacy.today.plusDays(1)
        upgraded.progress = legacy.progress

        assertEquals(SyncOutcome.COMPLETE, upgraded.run())
        assertEquals(listOf(legacy.today, upgraded.today), upgraded.days)
        assertEquals(listOf(ISTANBUL_ZONE.id, ISTANBUL_ZONE.id),
            upgraded.requests.map { it.getString("timezone") })
        assertEquals(upgraded.midnight(legacy.today) to upgraded.midnight(upgraded.today),
            upgraded.historicalReads.single())
    }
}
