package com.example.accessibility_service.screentime

import androidx.datastore.core.okio.OkioStorage
import androidx.datastore.preferences.core.PreferenceDataStoreFactory
import androidx.datastore.preferences.core.PreferencesSerializer
import java.io.File
import java.time.LocalDate
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.cancelAndJoin
import kotlinx.coroutines.test.StandardTestDispatcher
import kotlinx.coroutines.test.runTest
import okio.FileSystem
import okio.Path.Companion.toPath
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Rule
import org.junit.Test
import org.junit.rules.TemporaryFolder

class ScreenTimeCheckpointTest {
    @get:Rule val temporaryFolder = TemporaryFolder()

    @Test fun restoresMissingUsageAfterReopenAndCountsEachNewMinuteOnce() = runTest {
        val file = File(temporaryFolder.root, "screen_time_checkpoints.preferences_pb")
        val writerJob = SupervisorJob()
        val writer = openStore(file, CoroutineScope(writerJob + StandardTestDispatcher(testScheduler)))
        val beforeRestart = DailyAppUsage(dayStart, at(20), mapOf(INSTAGRAM to minutes(9), PANEL to minutes(5)))
        writer.save(ScreenTimeCheckpoint(bootCount = 1, latest = beforeRestart, beforeBoot = null))
        writerJob.cancelAndJoin()

        val reopened = openStore(file, backgroundScope)
        val saved = requireNotNull(reopened.load(dayStart))
        assertNull(saved.recoveryFor(1))
        val recovery = saved.recoveryFor(2)
        val remainingEvents = listOf(
            event(1, UsageEventType.RESUMED, INSTAGRAM),
            event(8, UsageEventType.PAUSED, INSTAGRAM),
            event(10, UsageEventType.RESUMED, PANEL),
            event(12, UsageEventType.PAUSED, PANEL),
            event(25, UsageEventType.STARTUP),
            event(26, UsageEventType.RESUMED, INSTAGRAM),
            event(27, UsageEventType.PAUSED, INSTAGRAM),
            event(28, UsageEventType.RESUMED, INSTAGRAM),
            event(29, UsageEventType.PAUSED, INSTAGRAM),
        )
        assertEquals(beforeRestart.foregroundMillisByPackage, measure(remainingEvents, 26, recovery))

        val afterOneMinute = measure(remainingEvents, 28, recovery)
        assertEquals(mapOf(INSTAGRAM to minutes(10), PANEL to minutes(5)), afterOneMinute)
        reopened.save(ScreenTimeCheckpoint(2, DailyAppUsage(dayStart, at(28), afterOneMinute), recovery))

        val sameBoot = requireNotNull(reopened.load(dayStart)).recoveryFor(2)
        assertEquals(mapOf(INSTAGRAM to minutes(11), PANEL to minutes(5)), measure(remainingEvents, 30, sameBoot))
        val anotherBoot = requireNotNull(reopened.load(dayStart)).recoveryFor(3)
        assertEquals(mapOf(INSTAGRAM to minutes(11), PANEL to minutes(5)), measure(remainingEvents, 30, anotherBoot))
        assertNull(reopened.load(day.plusDays(1).atStartOfDay(ISTANBUL_ZONE).toInstant().toEpochMilli()))
    }

    @Test fun retainedAndroidHistoryDoesNotAddTheSavedUsageTwice() {
        val checkpoint = DailyAppUsage(dayStart, at(10), mapOf(INSTAGRAM to minutes(9)))
        val events = listOf(
            event(1, UsageEventType.RESUMED, INSTAGRAM),
            event(11, UsageEventType.PAUSED, INSTAGRAM),
            event(15, UsageEventType.STARTUP),
            event(16, UsageEventType.RESUMED, INSTAGRAM),
            event(17, UsageEventType.PAUSED, INSTAGRAM),
        )

        // The recorded session crosses the saved measurement time, so its last minute is new usage.
        assertEquals(mapOf(INSTAGRAM to minutes(11)), measure(events, 18, checkpoint))
    }

    private fun openStore(file: File, scope: CoroutineScope): ScreenTimeCheckpointStore {
        // Okio can replace an existing DataStore file on Windows as well as on Android.
        val storage = OkioStorage(FileSystem.SYSTEM, PreferencesSerializer, producePath = { file.absolutePath.toPath() })
        return ScreenTimeCheckpointStore(PreferenceDataStoreFactory.create(storage, scope = scope))
    }

    private fun measure(events: List<ForegroundUsageEvent>, minute: Long, checkpoint: DailyAppUsage?) =
        calculateForegroundUsage(events.asSequence(), dayStart, at(minute), screenAvailableAtEnd = true, checkpoint = checkpoint)

    private fun event(minute: Long, type: UsageEventType, pkg: String? = null) =
        ForegroundUsageEvent(at(minute), type, pkg?.let { ForegroundActivity(it, "Main") })

    private val day = LocalDate.of(2026, 12, 7)
    private val dayStart = day.atStartOfDay(ISTANBUL_ZONE).toInstant().toEpochMilli()
    private fun at(minute: Long) = dayStart + minutes(minute)
    private fun minutes(value: Long) = value * 60_000L

    private companion object {
        const val INSTAGRAM = "com.instagram.android"
        const val PANEL = "com.example.accessibility_service"
    }
}
