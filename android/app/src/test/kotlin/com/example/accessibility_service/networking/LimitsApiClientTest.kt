package com.example.accessibility_service.networking

import java.io.ByteArrayInputStream
import java.io.IOException
import java.net.HttpURLConnection
import java.net.URL
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.test.StandardTestDispatcher
import kotlinx.coroutines.test.runTest
import org.junit.Assert.*
import org.junit.Test

@OptIn(ExperimentalCoroutinesApi::class)
class LimitsApiClientTest {
    @Test fun readsTheContractAndRetainsTheExactEtag() = runTest {
        val etag = "W/\"42\""
        val body = limitsJson(42, """
            {"package_name":"com.example.video","app_label":"Video","daily_limit_ms":10800000,"enabled":true},
            {"package_name":"com.example.music","app_label":null,"daily_limit_ms":60000,"enabled":false}
        """.trimIndent())
        val client = LimitsApiClient({ _, _ -> LimitsHttpResponse(200, etag, body) }, StandardTestDispatcher(testScheduler))
        val snapshot = (client.fetch("token", null) as LimitsApiResult.Updated).snapshot
        assertEquals(42L, snapshot.version)
        assertEquals(etag, snapshot.etag)
        assertEquals("Europe/Istanbul", snapshot.timezone)
        val video = snapshot.limits.getValue("com.example.video")
        assertEquals("Video", video.appLabel)
        assertEquals(10_800_000L, video.dailyLimitMs)
        assertTrue(video.enabled)
        val music = snapshot.limits.getValue("com.example.music")
        assertNull(music.appLabel)
        assertFalse(music.enabled)
    }

    @Test fun urlConnectionUsesExistingBaseAndConditionalGet() {
        val connections = mutableListOf<LimitsConnection>()
        val transport = UrlConnectionLimitsTransport { url ->
            assertEquals(CapturesApiClient.BASE_URL + "/v1/limits", url.toString())
            LimitsConnection(url).also(connections::add)
        }
        assertEquals("\"42\"", transport.get("token", null).etag)
        transport.get("token", "W/\"42\"")
        assertNull(connections[0].getRequestProperty("If-None-Match"))
        assertEquals("W/\"42\"", connections[1].getRequestProperty("If-None-Match"))
        connections.forEach {
            assertEquals("GET", it.requestMethod)
            assertEquals("Bearer token", it.getRequestProperty("Authorization"))
            assertFalse(it.instanceFollowRedirects)
            assertTrue(it.disconnected)
        }
    }

    @Test fun mapsHttpStatusesNetworkErrorsAndMalformedSuccess() = runTest {
        var response = LimitsHttpResponse(304)
        val client = LimitsApiClient({ _, _ -> response }, StandardTestDispatcher(testScheduler))
        assertEquals(LimitsApiResult.NotModified, client.fetch("token", null))
        response = LimitsHttpResponse(401)
        assertEquals(LimitsApiResult.Unauthorized, client.fetch("token", null))
        for (status in listOf(429, 500, 503)) {
            response = LimitsHttpResponse(status)
            val result = client.fetch("token", null)
            assertTrue(result is LimitsApiResult.Failed)
            assertEquals(status, result.statusCode)
        }
        for (invalidBody in listOf(null, "malformed", limitsJson(1, """
            {"package_name":"com.example.app","daily_limit_ms":999,"enabled":true}
        """.trimIndent()), limitsJson(1).replace("Europe/Istanbul", "UTC"))) {
            response = LimitsHttpResponse(200, "\"2\"", invalidBody)
            val result = client.fetch("token", null)
            assertTrue(result is LimitsApiResult.Failed)
            assertEquals(200, result.statusCode)
        }
        val offline = LimitsApiClient({ _, _ -> throw IOException() }, StandardTestDispatcher(testScheduler))
        val failure = offline.fetch("token", null)
        assertTrue(failure is LimitsApiResult.Failed)
        assertNull(failure.statusCode)
    }

    private class LimitsConnection(url: URL) : HttpURLConnection(url) {
        var disconnected = false
        override fun connect() = Unit
        override fun disconnect() { disconnected = true }
        override fun usingProxy() = false
        override fun getResponseCode() = 200
        override fun getHeaderField(name: String) = if (name == "ETag") "\"42\"" else null
        override fun getInputStream() = ByteArrayInputStream(limitsJson(42).toByteArray())
    }
}

internal fun limitsJson(version: Long, rows: String = "") =
    """{"version":$version,"timezone":"Europe/Istanbul","limits":[$rows]}"""
