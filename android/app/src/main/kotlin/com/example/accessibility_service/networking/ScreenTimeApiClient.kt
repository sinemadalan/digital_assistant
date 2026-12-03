package com.example.accessibility_service.networking

import java.io.IOException
import java.net.HttpURLConnection
import java.net.SocketTimeoutException
import java.net.URL
import kotlinx.coroutines.CoroutineDispatcher
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext

internal sealed class ScreenTimeApiResult(val statusCode: Int? = null) {
    class Success(status: Int) : ScreenTimeApiResult(status)
    object Unauthorized : ScreenTimeApiResult(401)
    class Dropped(status: Int) : ScreenTimeApiResult(status)
    class Retryable(status: Int) : ScreenTimeApiResult(status)
    object NetworkError : ScreenTimeApiResult()
    object Timeout : ScreenTimeApiResult()
}

internal fun interface ScreenTimeHttpTransport {
    fun post(token: String, body: String): Int
}

internal class ScreenTimeApiClient(
    private val transport: ScreenTimeHttpTransport = UrlConnectionScreenTimeTransport(),
    private val ioDispatcher: CoroutineDispatcher = Dispatchers.IO,
) {
    suspend fun send(token: String, body: String): ScreenTimeApiResult = withContext(ioDispatcher) {
        try {
            when (val status = transport.post(token, body)) {
                in 200..299 -> ScreenTimeApiResult.Success(status)
                401 -> ScreenTimeApiResult.Unauthorized
                in 400..499 -> ScreenTimeApiResult.Dropped(status)
                else -> ScreenTimeApiResult.Retryable(status)
            }
        } catch (_: SocketTimeoutException) {
            ScreenTimeApiResult.Timeout
        } catch (_: IOException) {
            ScreenTimeApiResult.NetworkError
        }
    }
}

private class UrlConnectionScreenTimeTransport : ScreenTimeHttpTransport {
    private val endpoint = URL(CapturesApiClient.BASE_URL + "/v1/screen-time").also {
        require(it.protocol == "https") { "Screen time endpoint must use HTTPS" }
    }

    override fun post(token: String, body: String): Int {
        val connection = endpoint.openConnection() as HttpURLConnection
        try {
            connection.requestMethod = "POST"
            connection.connectTimeout = CapturesApiClient.CONNECT_TIMEOUT_MS
            connection.readTimeout = CapturesApiClient.READ_TIMEOUT_MS
            connection.instanceFollowRedirects = false
            connection.doOutput = true
            connection.setRequestProperty("Authorization", "Bearer $token")
            connection.setRequestProperty("Content-Type", "application/json; charset=utf-8")
            connection.outputStream.use { it.write(body.toByteArray(Charsets.UTF_8)) }
            return connection.responseCode
        } finally {
            connection.disconnect()
        }
    }
}
