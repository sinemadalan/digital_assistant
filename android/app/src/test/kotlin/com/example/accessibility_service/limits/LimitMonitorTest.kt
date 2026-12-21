package com.example.accessibility_service.limits

import com.example.accessibility_service.notification.AppNotification
import com.example.accessibility_service.notification.AppNotificationManager
import com.example.accessibility_service.notification.AppNotificationSender
import com.example.accessibility_service.notification.NotificationType
import com.example.accessibility_service.screentime.DailyAppUsage
import com.example.accessibility_service.screentime.ISTANBUL_ZONE
import java.time.Clock
import java.time.Instant
import java.time.LocalDate
import java.time.ZoneId
import java.time.ZoneOffset
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.async
import kotlinx.coroutines.awaitAll
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.launch
import kotlinx.coroutines.test.advanceTimeBy
import kotlinx.coroutines.test.runCurrent
import kotlinx.coroutines.test.runTest
import org.junit.Assert.*
import org.junit.Test

@OptIn(ExperimentalCoroutinesApi::class)
class LimitMonitorTest {
    @Test fun missingAndDisabledLimitsSkipUsageReadAndPosting() = runTest {
        val fixture = Fixture()
        fixture.setLimits(limit(VIDEO, enabled = false))
        fixture.usage = mapOf(VIDEO to 999_000L, MUSIC to 999_000L)
        fixture.monitor.check(VIDEO)
        fixture.monitor.check(MUSIC)
        fixture.monitor.check()
        assertEquals(0, fixture.reads)
        assertTrue(fixture.sender.posted.isEmpty())
    }

    @Test fun belowLimitDoesNotPostAndExactThresholdPostsExpectedTurkishText() = runTest {
        val fixture = Fixture()
        fixture.setLimits(limit(VIDEO, minutes = 180))
        fixture.usage = mapOf(VIDEO to 10_799_999L)
        fixture.monitor.check(VIDEO)
        assertTrue(fixture.sender.posted.isEmpty())
        fixture.elapsed += 6_000L
        fixture.usage = mapOf(VIDEO to 10_800_000L)
        fixture.monitor.check(VIDEO)
        val notification = fixture.sender.posted.single()
        assertEquals("Günlük süre doldu", notification.title)
        assertEquals("Video Oynatıcı için günlük limitiniz olan 3 saati doldurdunuz.", notification.message)
        assertEquals(NotificationType.APP_LIMIT, notification.type)
    }

    @Test fun overLimitAtStartupUsesDynamicNamesDurationsAndIndependentPackageState() = runTest {
        val fixture = Fixture()
        val unknown = "com.example.unlisted"
        fixture.setLimits(limit(VIDEO, 120), limit(MUSIC, 30, "Müzik"), limit(unknown, 90))
        fixture.usage = mapOf(VIDEO to 7_200_001L, MUSIC to 1_800_001L, unknown to 5_400_001L)
        fixture.monitor.check()
        assertEquals(listOf(
            "Video Oynatıcı için günlük limitiniz olan 2 saati doldurdunuz.",
            "Müzik için günlük limitiniz olan 30 dakikayı doldurdunuz.",
            "$unknown için günlük limitiniz olan 1 saat 30 dakikayı doldurdunuz.",
        ), fixture.sender.posted.map { it.message })
        assertEquals(3, fixture.sender.posted.map { it.tag }.distinct().size)
        fixture.monitor.check(MUSIC)
        assertEquals(3, fixture.sender.posted.size)
        assertEquals(1, fixture.reads)
    }

    @Test fun updatedRemovedAndDisabledRowsAreAppliedWithoutResettingUsageOrDedup() = runTest {
        val fixture = Fixture()
        fixture.usage = mapOf(VIDEO to 75_000L, MUSIC to 80_000L)
        fixture.setLimits(limit(VIDEO, 2), limit(MUSIC, 2))
        fixture.monitor.check()
        assertTrue(fixture.sender.posted.isEmpty())
        fixture.setLimits(limit(VIDEO), limit(MUSIC, enabled = false))
        fixture.monitor.check()
        assertEquals(1, fixture.sender.posted.size)
        fixture.setLimits()
        fixture.monitor.check(VIDEO)
        fixture.setLimits(limit(VIDEO), limit(MUSIC))
        fixture.monitor.check()
        assertEquals(2, fixture.sender.posted.size)
        assertEquals(1, fixture.reads)
    }

    @Test fun removalDuringUsageReadPreventsStaleAlert() = runTest {
        val fixture = Fixture()
        fixture.setLimits(limit(VIDEO))
        fixture.usage = mapOf(VIDEO to 80_000L)
        val reading = CompletableDeferred<Unit>()
        fixture.onRead = { reading.await() }
        val check = launch { fixture.monitor.check(VIDEO) }
        runCurrent()
        fixture.setLimits()
        reading.complete(Unit)
        check.join()
        assertTrue(fixture.sender.posted.isEmpty())
    }

    @Test fun repeatConcurrentChecksAndMonitorRestartPostOnlyOnce() = runTest {
        val fixture = Fixture()
        fixture.setLimits(limit(VIDEO))
        fixture.usage = mapOf(VIDEO to 100_000L)
        val reading = CompletableDeferred<Unit>()
        fixture.onRead = { reading.await() }
        val checks = List(10) { index ->
            async { fixture.monitor.check(if (index % 2 == 0) VIDEO else null) }
        }
        runCurrent()
        reading.complete(Unit)
        checks.awaitAll()
        fixture.elapsed += 60_000L
        fixture.monitor.check(VIDEO)
        fixture.createMonitor().check(VIDEO)
        assertEquals(1, fixture.sender.posted.size)
    }

    @Test fun newIstanbulDayInvalidatesUsageCacheAndAllowsNewNotification() = runTest {
        val fixture = Fixture()
        fixture.instant = Instant.parse("2026-12-07T20:59:59Z")
        fixture.setLimits(limit(VIDEO))
        fixture.usage = mapOf(VIDEO to 120_000L)
        fixture.monitor.check()
        fixture.instant = Instant.parse("2026-12-07T21:00:00Z")
        fixture.elapsed += 1_000L
        fixture.usage = emptyMap()
        fixture.monitor.check()
        assertEquals(1, fixture.sender.posted.size)
        assertEquals(2, fixture.reads)
        fixture.instant = Instant.parse("2026-12-07T21:01:00Z")
        fixture.elapsed += 60_000L
        fixture.usage = mapOf(VIDEO to 60_000L)
        fixture.monitor.check()
        assertEquals(listOf("app-limit:2026-12-07:$VIDEO", "app-limit:2026-12-08:$VIDEO"),
            fixture.sender.posted.map { it.tag })
    }

    @Test fun failedPostAndPermissionDenialLeaveLimitEligibleForRetry() = runTest {
        val fixture = Fixture()
        fixture.setLimits(limit(VIDEO))
        fixture.usage = mapOf(VIDEO to 60_000L)
        fixture.sender.permission = false
        fixture.monitor.check(VIDEO)
        assertTrue(fixture.state.dates.isEmpty())
        fixture.sender.permission = true
        fixture.sender.fails = true
        fixture.monitor.check(VIDEO)
        assertTrue(fixture.state.dates.isEmpty())
        fixture.sender.fails = false
        fixture.monitor.check(VIDEO)
        assertEquals(1, fixture.sender.posted.size)
        assertEquals(setOf(VIDEO), fixture.state.dates.keys)
    }

    @Test fun foregroundChecksRepeatEveryMinuteOnlyForEnabledLimitAndRecheckOnUpdate() = runTest {
        val foreground = LimitForegroundState().apply { update(VIDEO) }
        val limits = MutableStateFlow(snapshot(limit(VIDEO, enabled = false)))
        val checked = mutableListOf<String>()
        val exited = mutableListOf<String>()
        backgroundScope.launch {
            monitorForeground(foreground, limits, check = { checked.add(it) }, checkExited = { exited.addAll(it) })
        }
        runCurrent()
        advanceTimeBy(60_000L)
        runCurrent()
        assertEquals(listOf(VIDEO), checked)
        limits.value = snapshot(limit(VIDEO))
        runCurrent()
        advanceTimeBy(60_000L)
        runCurrent()
        assertEquals(listOf(VIDEO, VIDEO, VIDEO), checked)
        foreground.update(MUSIC)
        runCurrent()
        advanceTimeBy(60_000L)
        runCurrent()
        assertEquals(listOf(VIDEO, VIDEO, VIDEO, MUSIC), checked)
        assertEquals(listOf(VIDEO), exited)
    }

    @Test fun lockingTheScreenChecksTheThresholdWithFreshUsage() = runTest {
        val fixture = Fixture()
        val rule = limit(VIDEO)
        fixture.setLimits(rule)
        fixture.usage = mapOf(VIDEO to 58_000L)
        val foreground = LimitForegroundState().apply { update(VIDEO) }
        backgroundScope.launch {
            monitorForeground(foreground, MutableStateFlow(snapshot(rule)), fixture.monitor::check, fixture.monitor::checkExited)
        }
        runCurrent()
        assertEquals(1, fixture.reads)
        assertTrue(fixture.sender.posted.isEmpty())

        fixture.elapsed += 3_000L
        fixture.usage = mapOf(VIDEO to 61_000L)
        foreground.update(null)
        runCurrent()

        assertEquals(2, fixture.reads)
        assertEquals("app-limit:2026-12-07:$VIDEO", fixture.sender.posted.single().tag)
        fixture.monitor.check(VIDEO)
        assertEquals(2, fixture.reads)
        assertEquals(1, fixture.sender.posted.size)
    }

    @Test fun rapidTransitionsKeepTheRunningExitCheckAndBatchLaterExits() = runTest {
        val fixture = Fixture()
        val photos = "com.example.photos"
        val rules = arrayOf(limit(VIDEO), limit(MUSIC), limit(photos))
        fixture.setLimits(*rules)
        fixture.usage = rules.associate { it.packageName to 61_000L }
        val allowReadToFinish = CompletableDeferred<Unit>()
        fixture.onRead = { allowReadToFinish.await() }
        val foreground = LimitForegroundState()
        backgroundScope.launch {
            monitorForeground(foreground, MutableStateFlow(snapshot(*rules)), check = {}, checkExited = fixture.monitor::checkExited)
        }

        foreground.update(VIDEO)
        foreground.update(MUSIC)
        runCurrent()
        assertEquals(1, fixture.reads)
        foreground.update(photos)
        foreground.update(null)
        runCurrent()
        assertTrue(fixture.sender.posted.isEmpty())

        allowReadToFinish.complete(Unit)
        runCurrent()

        assertEquals(2, fixture.reads)
        assertEquals(
            listOf(VIDEO, MUSIC, photos).map { "app-limit:2026-12-07:$it" },
            fixture.sender.posted.map { it.tag },
        )
    }

    private class Fixture {
        var instant = Instant.parse("2026-12-07T12:00:00Z")
        var elapsed = 0L
        var usage = emptyMap<String, Long>()
        var onRead: suspend () -> Unit = {}
        var reads = 0
        private var limits = snapshot()
        private val clock = object : Clock() {
            override fun getZone(): ZoneId = ZoneOffset.UTC
            override fun withZone(zone: ZoneId): Clock = Clock.fixed(instant, zone)
            override fun instant(): Instant = instant
        }
        val state = TestNotificationState()
        val sender = TestSender()
        val monitor = createMonitor()

        fun setLimits(vararg rows: AppLimit) { limits = snapshot(*rows) }

        fun createMonitor() = LimitMonitor(
            clock = clock,
            elapsedMillis = { elapsed },
            loadLimits = { limits },
            readToday = {
                reads++
                onRead()
                val day = instant.atZone(ISTANBUL_ZONE).toLocalDate()
                DailyAppUsage(day.atStartOfDay(ISTANBUL_ZONE).toInstant().toEpochMilli(), instant.toEpochMilli(), usage)
            },
            appLabel = { if (it == VIDEO) "Video Oynatıcı" else it },
            post = AppNotificationManager(sender)::notify,
            state = state,
            log = {},
        )
    }

    private class TestNotificationState : LimitNotificationState {
        val dates = mutableMapOf<String, LocalDate>()
        override suspend fun wasPosted(packageName: String, day: LocalDate) = dates[packageName] == day
        override suspend fun markPosted(packageName: String, day: LocalDate) { dates[packageName] = day }
    }

    private class TestSender : AppNotificationSender {
        var permission = true
        var fails = false
        val posted = mutableListOf<AppNotification>()
        override fun canSendNotifications() = permission
        override fun show(notification: AppNotification): Boolean =
            if (canSendNotifications() && !fails) posted.add(notification) else false
        override fun cancel(id: Int) = Unit
    }

    companion object {
        private const val VIDEO = "com.example.video"
        private const val MUSIC = "com.example.music"
        private fun limit(pkg: String, minutes: Long = 1, label: String? = null, enabled: Boolean = true) =
            AppLimit(pkg, label, minutes * 60_000L, enabled)
        private fun snapshot(vararg rows: AppLimit) =
            LimitsSnapshot(1, "\"1\"", ISTANBUL_ZONE.id, rows.associateBy { it.packageName })
    }
}
