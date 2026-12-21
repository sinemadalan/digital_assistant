package com.example.accessibility_service.networking

import java.io.IOException
import java.net.HttpURLConnection
import java.net.SocketTimeoutException
import java.net.URL
import kotlinx.coroutines.CoroutineDispatcher
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext

internal enum class DevicePostEndpoint(val path: String) {
    SCREEN_TIME("/v1/screen-time"),
    DEVICE_APPS("/v1/device-apps"),
}

internal sealed class DevicePostResult(val statusCode: Int? = null) {
    class Success(status: Int) : DevicePostResult(status)
    object Unauthorized : DevicePostResult(401)
    class Dropped(status: Int) : DevicePostResult(status)
    class Retryable(status: Int) : DevicePostResult(status)
    object NetworkError : DevicePostResult()
    object Timeout : DevicePostResult()
}

internal fun interface DevicePostTransport {
    fun post(token: String, body: String): Int
}

internal class DevicePostApiClient(
    private val transport: DevicePostTransport,
    private val ioDispatcher: CoroutineDispatcher = Dispatchers.IO,
) {
    constructor(endpoint: DevicePostEndpoint) : this(UrlConnectionDevicePostTransport(endpoint))

    suspend fun send(token: String, body: String): DevicePostResult = withContext(ioDispatcher) {
        try {
            when (val status = transport.post(token, body)) {
                in 200..299 -> DevicePostResult.Success(status)
                401 -> DevicePostResult.Unauthorized
                in 400..499 -> DevicePostResult.Dropped(status)
                else -> DevicePostResult.Retryable(status)
            }
        } catch (_: SocketTimeoutException) {
            DevicePostResult.Timeout
        } catch (_: IOException) {
            DevicePostResult.NetworkError
        }
    }
}

private class UrlConnectionDevicePostTransport(endpoint: DevicePostEndpoint) : DevicePostTransport {
    private val url = URL(CapturesApiClient.BASE_URL + endpoint.path).also {
        require(it.protocol == "https") { "Device data endpoint must use HTTPS" }
    }

    override fun post(token: String, body: String): Int {
        val connection = url.openConnection() as HttpURLConnection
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
