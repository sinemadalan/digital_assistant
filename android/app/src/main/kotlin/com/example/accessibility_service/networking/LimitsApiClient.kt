package com.example.accessibility_service.networking

import com.example.accessibility_service.limits.LimitsSnapshot
import com.example.accessibility_service.limits.parseLimits
import java.io.IOException
import java.net.HttpURLConnection
import java.net.URL
import kotlinx.coroutines.CoroutineDispatcher
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import org.json.JSONException

internal sealed class LimitsApiResult(val statusCode: Int?) {
    class Updated(val snapshot: LimitsSnapshot) : LimitsApiResult(200)
    data object NotModified : LimitsApiResult(304)
    data object Unauthorized : LimitsApiResult(401)
    class Failed(status: Int? = null) : LimitsApiResult(status)
}

internal data class LimitsHttpResponse(val status: Int, val etag: String? = null, val body: String? = null)

internal fun interface LimitsHttpTransport {
    fun get(token: String, etag: String?): LimitsHttpResponse
}

internal class LimitsApiClient(
    private val transport: LimitsHttpTransport = UrlConnectionLimitsTransport(),
    private val ioDispatcher: CoroutineDispatcher = Dispatchers.IO,
) {
    suspend fun fetch(token: String, etag: String?): LimitsApiResult = withContext(ioDispatcher) {
        try {
            val response = transport.get(token, etag)
            when (response.status) {
                200 -> parseResponse(response)
                304 -> LimitsApiResult.NotModified
                401 -> LimitsApiResult.Unauthorized
                else -> LimitsApiResult.Failed(response.status)
            }
        } catch (_: IOException) {
            LimitsApiResult.Failed()
        }
    }

    private fun parseResponse(response: LimitsHttpResponse): LimitsApiResult = try {
        LimitsApiResult.Updated(parseLimits(response.body.orEmpty(), response.etag))
    } catch (_: JSONException) {
        LimitsApiResult.Failed(200)
    } catch (_: IllegalArgumentException) {
        LimitsApiResult.Failed(200)
    }
}

internal class UrlConnectionLimitsTransport(
    private val openConnection: (URL) -> HttpURLConnection = { it.openConnection() as HttpURLConnection },
) : LimitsHttpTransport {
    private val endpoint = URL(CapturesApiClient.BASE_URL + "/v1/limits").also {
        require(it.protocol == "https") { "Limits endpoint must use HTTPS" }
    }

    override fun get(token: String, etag: String?): LimitsHttpResponse {
        val connection = openConnection(endpoint)
        try {
            connection.requestMethod = "GET"
            connection.connectTimeout = CapturesApiClient.CONNECT_TIMEOUT_MS
            connection.readTimeout = CapturesApiClient.READ_TIMEOUT_MS
            connection.instanceFollowRedirects = false
            connection.setRequestProperty("Authorization", "Bearer $token")
            if (etag != null) connection.setRequestProperty("If-None-Match", etag)
            val status = connection.responseCode
            if (status != 200) return LimitsHttpResponse(status)
            val body = connection.inputStream.bufferedReader(Charsets.UTF_8).use { it.readText() }
            return LimitsHttpResponse(status, connection.getHeaderField("ETag"), body)
        } finally {
            connection.disconnect()
        }
    }
}
