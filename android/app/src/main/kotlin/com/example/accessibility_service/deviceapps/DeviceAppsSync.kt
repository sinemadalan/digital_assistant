package com.example.accessibility_service.deviceapps

import com.example.accessibility_service.networking.DevicePostResult
import java.io.IOException
import org.json.JSONArray
import org.json.JSONObject

internal data class DeviceApp(
    val packageName: String,
    val appLabel: String?,
    val isSystem: Boolean,
)

internal enum class DeviceAppsSyncOutcome { COMPLETE, RETRY }

internal class DeviceAppsSync(
    private val currentToken: suspend () -> String?,
    private val readApps: () -> List<DeviceApp>,
    private val send: suspend (String, String) -> DevicePostResult,
    private val revoke: suspend (String) -> Unit,
    private val log: (String) -> Unit,
) {
    suspend fun run(): DeviceAppsSyncOutcome = try {
        sync()
    } catch (_: IOException) {
        log("Inventory or token storage is temporarily unavailable")
        DeviceAppsSyncOutcome.RETRY
    } catch (_: SecurityException) {
        log("Android did not allow the package query")
        DeviceAppsSyncOutcome.RETRY
    }

    private suspend fun sync(): DeviceAppsSyncOutcome {
        val token = currentToken() ?: return DeviceAppsSyncOutcome.COMPLETE
        // A successful empty query is meaningful. Never use an empty array as a fallback.
        val apps = readApps().distinctBy(DeviceApp::packageName).sortedBy(DeviceApp::packageName)
        if (currentToken() != token) return DeviceAppsSyncOutcome.COMPLETE

        val body = JSONArray()
        for (app in apps) {
            val label = app.appLabel?.let {
                val end = it.offsetByCodePoints(0, minOf(255, it.codePointCount(0, it.length)))
                it.substring(0, end)
            }
            body.put(JSONObject()
                .put("packageName", app.packageName)
                .put("appLabel", label ?: JSONObject.NULL)
                .put("isSystem", app.isSystem))
        }

        val result = send(token, body.toString())
        log("apps=${apps.size} status=${result.statusCode ?: result.javaClass.simpleName}")
        return when (result) {
            is DevicePostResult.Success, is DevicePostResult.Dropped -> DeviceAppsSyncOutcome.COMPLETE
            DevicePostResult.Unauthorized -> {
                revoke(token)
                DeviceAppsSyncOutcome.COMPLETE
            }
            is DevicePostResult.Retryable, DevicePostResult.NetworkError,
            DevicePostResult.Timeout -> DeviceAppsSyncOutcome.RETRY
        }
    }
}
