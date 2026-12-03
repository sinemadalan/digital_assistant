package com.example.accessibility_service.networking

import java.io.IOException
import java.net.SocketTimeoutException
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.test.runTest
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

class ScreenTimeApiClientTest {
    @Test fun mapsHttpStatusesAndTransportFailures() = runTest {
        suspend fun result(transport: () -> Int) =
            ScreenTimeApiClient(ScreenTimeHttpTransport { token, body ->
                assertEquals("device-token", token)
                assertEquals("{}", body)
                transport()
            }, Dispatchers.Unconfined).send("device-token", "{}")

        for (status in listOf(200, 201, 204, 299)) {
            assertEquals(status, (result { status } as ScreenTimeApiResult.Success).statusCode)
        }
        assertEquals(ScreenTimeApiResult.Unauthorized, result { 401 })
        for (status in listOf(400, 403, 404, 422, 429)) {
            assertEquals(status, (result { status } as ScreenTimeApiResult.Dropped).statusCode)
        }
        for (status in listOf(500, 502, 503)) {
            assertEquals(status, (result { status } as ScreenTimeApiResult.Retryable).statusCode)
        }
        assertTrue(result { throw SocketTimeoutException() } is ScreenTimeApiResult.Timeout)
        assertTrue(result { throw IOException() } is ScreenTimeApiResult.NetworkError)
    }
}
