package com.example.accessibility_service.deviceapps

import com.example.accessibility_service.networking.DevicePostResult
import java.io.IOException
import kotlinx.coroutines.test.runTest
import org.json.JSONArray
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

class DeviceAppsSyncTest {
    private class Fixture {
        var token: String? = "device-token"
        var inventory = emptyList<DeviceApp>()
        var read: () -> List<DeviceApp> = { inventory }
        var result: DevicePostResult = DevicePostResult.Success(200)
        var queries = 0
        val sent = mutableListOf<Pair<String, JSONArray>>()
        val revoked = mutableListOf<String>()

        val sync = DeviceAppsSync(
            currentToken = { token },
            readApps = { queries++; read() },
            send = { bearer, body ->
                sent += bearer to JSONArray(body)
                result
            },
            revoke = { revoked += it },
            log = {},
        )
    }

    @Test fun sendsOneRecordPerLauncherPackageIncludingUnusedAndSystemApps() = runTest {
        val fixture = Fixture()
        val maxLabel = "a".repeat(254) + "🎵"
        fixture.inventory = listOf(
            DeviceApp("com.example.unused", maxLabel + "z", isSystem = false),
            DeviceApp("com.android.settings", null, isSystem = true),
            DeviceApp("com.example.unused", "Second launcher activity", isSystem = false),
        )

        assertEquals(DeviceAppsSyncOutcome.COMPLETE, fixture.sync.run())

        val (token, body) = fixture.sent.single()
        assertEquals("device-token", token)
        assertEquals(2, body.length())
        val settings = body.getJSONObject(0)
        assertEquals(setOf("packageName", "appLabel", "isSystem"), settings.keys().asSequence().toSet())
        assertEquals("com.android.settings", settings.getString("packageName"))
        assertTrue(settings.isNull("appLabel"))
        assertTrue(settings.getBoolean("isSystem"))
        val unused = body.getJSONObject(1)
        assertEquals("com.example.unused", unused.getString("packageName"))
        assertEquals(maxLabel, unused.getString("appLabel"))
        assertEquals(false, unused.getBoolean("isSystem"))
    }

    @Test fun retriesFailedQueriesWithoutSubmittingAnEmptyInventory() = runTest {
        val fixture = Fixture()
        fixture.read = { throw IOException("Package query failed") }

        assertEquals(DeviceAppsSyncOutcome.RETRY, fixture.sync.run())
        assertTrue(fixture.sent.isEmpty())

        fixture.read = { fixture.inventory }
        assertEquals(DeviceAppsSyncOutcome.COMPLETE, fixture.sync.run())
        assertEquals(0, fixture.sent.single().second.length())
    }

    @Test fun collectsTheCurrentInventoryOnEveryRetry() = runTest {
        val fixture = Fixture()
        fixture.inventory = listOf(DeviceApp("com.example.removed", null, false))
        fixture.result = DevicePostResult.Retryable(503)
        assertEquals(DeviceAppsSyncOutcome.RETRY, fixture.sync.run())

        fixture.inventory = listOf(DeviceApp("com.example.installed", null, false))
        fixture.result = DevicePostResult.Success(200)
        assertEquals(DeviceAppsSyncOutcome.COMPLETE, fixture.sync.run())
        assertEquals(2, fixture.queries)
        assertEquals("com.example.installed", fixture.sent.last().second.getJSONObject(0).getString("packageName"))
    }

    @Test fun skipsUnauthenticatedOrReplacedSessionsAndInvalidatesOnlyTheRejectedToken() = runTest {
        val fixture = Fixture()
        fixture.token = null
        assertEquals(DeviceAppsSyncOutcome.COMPLETE, fixture.sync.run())
        assertEquals(0, fixture.queries)

        fixture.token = "old-token"
        fixture.read = { fixture.token = "new-token"; fixture.inventory }
        assertEquals(DeviceAppsSyncOutcome.COMPLETE, fixture.sync.run())
        assertTrue(fixture.sent.isEmpty())

        fixture.result = DevicePostResult.Unauthorized
        assertEquals(DeviceAppsSyncOutcome.COMPLETE, fixture.sync.run())
        assertEquals(listOf("new-token"), fixture.revoked)
    }

    @Test fun stopsRetryingRejectedBodiesButRetriesNetworkFailures() = runTest {
        val fixture = Fixture()
        fixture.result = DevicePostResult.Dropped(422)
        assertEquals(DeviceAppsSyncOutcome.COMPLETE, fixture.sync.run())
        assertTrue(fixture.revoked.isEmpty())

        fixture.result = DevicePostResult.NetworkError
        assertEquals(DeviceAppsSyncOutcome.RETRY, fixture.sync.run())
    }
}
