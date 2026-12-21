package com.example.accessibility_service.limits

import androidx.datastore.core.okio.OkioStorage
import androidx.datastore.preferences.core.PreferenceDataStoreFactory
import androidx.datastore.preferences.core.PreferencesSerializer
import com.example.accessibility_service.networking.LimitsApiClient
import com.example.accessibility_service.networking.LimitsHttpResponse
import com.example.accessibility_service.networking.limitsJson
import com.example.accessibility_service.screentime.DailyAppUsage
import com.example.accessibility_service.screentime.ISTANBUL_ZONE
import java.io.File
import java.io.IOException
import java.time.Clock
import java.time.Instant
import java.time.LocalDate
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.cancelAndJoin
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.test.StandardTestDispatcher
import kotlinx.coroutines.test.TestScope
import kotlinx.coroutines.test.runTest
import okio.FileSystem
import okio.Path.Companion.toPath
import org.junit.Assert.*
import org.junit.Rule
import org.junit.Test
import org.junit.rules.TemporaryFolder

@OptIn(ExperimentalCoroutinesApi::class)
class LimitsRefresherTest {
    @get:Rule val temporaryFolder = TemporaryFolder()

    @Test fun preservesCacheOn304FailureAndMalformedPayloadThenReplacesWithEmptyLowerVersion() = runTest {
        val fixture = Fixture(this)
        fixture.response = LimitsHttpResponse(200, "W/\"42\"", limitsJson(42, fixture.row))
        assertNull(fixture.refresher.refresh())
        assertEquals(listOf<String?>(null), fixture.etags)
        val original = fixture.store.cached.first()
        assertNotNull(original)
        fixture.response = LimitsHttpResponse(304)
        assertNull(fixture.refresher.refresh())
        assertEquals("W/\"42\"", fixture.etags.last())
        assertEquals(original, fixture.store.cached.first())

        fixture.offline = true
        assertEquals(15_000L, fixture.refresher.refresh())
        val afterFailure = fixture.etags.size
        assertEquals(15_000L, fixture.refresher.refresh())
        assertEquals(afterFailure, fixture.etags.size)
        assertEquals(original, fixture.store.cached.first())

        fixture.now += 15_000L
        fixture.offline = false
        fixture.response = LimitsHttpResponse(503)
        assertEquals(30_000L, fixture.refresher.refresh())
        fixture.now += 30_000L
        fixture.response = LimitsHttpResponse(200, "new", "malformed")
        assertEquals(60_000L, fixture.refresher.refresh())
        assertEquals(original, fixture.store.cached.first())

        fixture.now += 60_000L
        fixture.response = LimitsHttpResponse(200, "\"0\"", limitsJson(0))
        assertNull(fixture.refresher.refresh())
        val empty = fixture.store.cached.first()!!.second
        assertEquals(0, empty.version.toInt())
        assertTrue(empty.limits.isEmpty())
        assertEquals("\"0\"", empty.etag)
    }

    @Test fun uncached304RetriesUnconditionallyAnd401InvalidatesMatchingToken() = runTest {
        val fixture = Fixture(this)
        fixture.response = LimitsHttpResponse(304)
        assertEquals(15_000L, fixture.refresher.refresh())
        assertNull(fixture.store.cached.first())
        fixture.now += 15_000L
        fixture.response = LimitsHttpResponse(401)
        assertNull(fixture.refresher.refresh())
        assertEquals(listOf<String?>(null, null), fixture.etags)
        assertEquals(listOf("enrollment"), fixture.revoked)
    }

    @Test fun newEnrollmentUsesNoPreviousEtagAndIgnoresLateResponses() = runTest {
        val fixture = Fixture(this)
        fixture.response = LimitsHttpResponse(200, "\"42\"", limitsJson(42, fixture.row))
        fixture.refresher.refresh()
        val first = fixture.store.cached.first()
        fixture.response = LimitsHttpResponse(401)
        fixture.onRequest = { fixture.token = "replacement" }
        fixture.refresher.refresh()
        assertTrue(fixture.revoked.isEmpty())
        assertEquals(first, fixture.store.cached.first())

        fixture.onRequest = {}
        fixture.response = LimitsHttpResponse(200, "\"0\"", limitsJson(0))
        fixture.refresher.refresh()
        assertNull(fixture.etags.last())
        assertEquals(limitsCacheOwner("replacement"), fixture.store.cached.first()!!.first)
    }

    @Test fun persistsBothLimitsAndPostedDateAcrossDataStoreReopen() = runTest {
        val file = File(temporaryFolder.root, "app_limits.preferences_pb")
        val writerJob = SupervisorJob()
        val dispatcher = StandardTestDispatcher(testScheduler)
        val writer = openStore(file, CoroutineScope(writerJob + dispatcher))
        val snapshot = parseLimits(limitsJson(4), "\"4\"")
        val day = LocalDate.of(2026, 12, 7)
        writer.replace("owner", snapshot)
        writer.markPosted("com.example.video", day)
        writerJob.cancelAndJoin()

        val reopened = openStore(file, backgroundScope)
        assertEquals("owner" to snapshot, reopened.cached.first())
        assertTrue(reopened.wasPosted("com.example.video", day))
        assertFalse(reopened.wasPosted("com.example.video", day.plusDays(1)))
        assertFalse(reopened.wasPosted("com.example.music", day))
    }

    @Test fun cachedLimitStillPostsLocallyWhenRefreshIsOffline() = runTest {
        val fixture = Fixture(this)
        fixture.response = LimitsHttpResponse(200, "\"1\"", limitsJson(1, fixture.row))
        fixture.refresher.refresh()
        fixture.offline = true
        assertEquals(15_000L, fixture.refresher.refresh())

        val instant = Instant.parse("2026-12-07T12:00:00Z")
        val day = LocalDate.of(2026, 12, 7)
        val pkg = "com.example.video"
        var notifications = 0
        var usageMillis = 58_000L
        val monitor = LimitMonitor(
            clock = Clock.fixed(instant, ISTANBUL_ZONE),
            elapsedMillis = { fixture.now },
            loadLimits = { fixture.store.cached.first()?.second },
            readToday = {
                DailyAppUsage(day.atStartOfDay(ISTANBUL_ZONE).toInstant().toEpochMilli(),
                    instant.toEpochMilli(), mapOf(pkg to usageMillis))
            },
            appLabel = { "Video" },
            post = { notifications++; true },
            state = fixture.store,
            log = {},
        )
        monitor.check(pkg)
        assertEquals(0, notifications)
        fixture.now += 3_000L
        usageMillis = 61_000L
        monitor.checkExited(setOf(pkg))
        monitor.check(pkg)
        assertEquals(1, notifications)
        assertTrue(fixture.store.wasPosted(pkg, day))
    }

    private fun openStore(file: File, scope: CoroutineScope): LimitsStore {
        // Android's FileStorage uses File.renameTo, which cannot replace the destination on Windows.
        val storage = OkioStorage(FileSystem.SYSTEM, PreferencesSerializer, producePath = { file.absolutePath.toPath() })
        return LimitsStore(PreferenceDataStoreFactory.create(storage, scope = scope))
    }

    private inner class Fixture(scope: TestScope) {
        val row = """{"package_name":"com.example.video","app_label":null,"daily_limit_ms":60000,"enabled":true}"""
        val store = openStore(File(temporaryFolder.root, "cache.preferences_pb"), scope.backgroundScope)
        var token = "enrollment"
        var now = 0L
        var offline = false
        var response = LimitsHttpResponse(304)
        var onRequest: () -> Unit = {}
        val etags = mutableListOf<String?>()
        val revoked = mutableListOf<String>()
        private val api = LimitsApiClient({ _, etag ->
            etags.add(etag)
            onRequest()
            if (offline) throw IOException()
            response
        }, StandardTestDispatcher(scope.testScheduler))
        val refresher = LimitsRefresher(store, api, { token }, { revoked.add(it) }, { now }, {})
    }
}
