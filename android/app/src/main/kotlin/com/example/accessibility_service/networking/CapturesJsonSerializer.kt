package com.example.accessibility_service.networking

import com.example.accessibility_service.Util.BoundsInScreen
import com.example.accessibility_service.persistence.QueuedCapture
import com.example.accessibility_service.persistence.QueuedCaptureNode
import com.example.accessibility_service.persistence.validateParentIndices
import org.json.JSONArray
import org.json.JSONException
import org.json.JSONObject

internal object CapturesJsonSerializer {
    fun serialize(captures: List<QueuedCapture>): String = JSONObject()
        .put("events", JSONArray(captures.map(::captureToJson)))
        .toString()

    private fun captureToJson(capture: QueuedCapture): JSONObject {
        capture.validateParentIndices()
        return if (capture.sourceType == WEB_SOURCE_TYPE) {
            webCaptureToJson(capture)
        } else {
            socialCaptureToJson(capture)
        }
    }

    private fun webCaptureToJson(capture: QueuedCapture): JSONObject = JSONObject()
        .put("eventId", capture.eventId)
        .put("packageName", capture.packageName)
        .put("appName", capture.appName)
        .put("eventType", capture.eventType)
        .put("capturedAtDevice", capture.capturedAtDevice)
        .put("sourceType", WEB_SOURCE_TYPE)
        .put("nodes", JSONArray(capture.nodes.map(::webNodeToJson)))
        .put("isTargetApp", capture.isTargetApp)
        .put("isSupportedEventType", capture.isSupportedEventType)

    private fun webNodeToJson(node: QueuedCaptureNode): JSONObject = JSONObject()
        .put("text", node.text ?: node.contentDescription ?: "")
        .put("visibleToUser", node.visibleToUser)

    private fun socialCaptureToJson(capture: QueuedCapture): JSONObject = JSONObject()
        .put("eventId", capture.eventId)
        .put("packageName", capture.packageName)
        .put("appName", capture.appName)
        .put("eventType", capture.eventType)
        .put("capturedAtDevice", capture.capturedAtDevice)
        .put("screenText", JSONArray(capture.screenText))
        .put("nodes", JSONArray(capture.nodes.map(::nodeToJson)))
        .put("isTargetApp", capture.isTargetApp)
        .put("isSupportedEventType", capture.isSupportedEventType)
        .putNullable("rootPackageName", capture.rootPackageName)
        .putNullable("windowBoundsInScreen", capture.windowBoundsInScreen?.let(::boundsToJson))

    private fun nodeToJson(node: QueuedCaptureNode): JSONObject = JSONObject()
        .putNullable("text", node.text)
        .putNullable("contentDescription", node.contentDescription)
        .putNullable("className", node.className)
        .putNullable("viewIdResourceName", node.viewIdResourceName)
        .put("isClickable", node.isClickable)
        .put("isEditable", node.isEditable)
        .put("visibleToUser", node.visibleToUser)
        .put("boundsInScreen", boundsToJson(node.boundsInScreen))
        .putNullable("parentIndex", node.parentIndex)

    private fun boundsToJson(bounds: BoundsInScreen): JSONObject = JSONObject()
        .put("left", bounds.left)
        .put("top", bounds.top)
        .put("right", bounds.right)
        .put("bottom", bounds.bottom)

    private fun JSONObject.putNullable(name: String, value: Any?): JSONObject =
        put(name, value ?: JSONObject.NULL)

    private const val WEB_SOURCE_TYPE = "web"
}

internal object CapturesResponseParser {
    fun parse(body: String, sentEventCount: Int): CapturesResponse {
        val root = try {
            JSONObject(body)
        } catch (error: JSONException) {
            throw InvalidCapturesResponseException("Response is not valid JSON", error)
        }

        val accepted = root.requiredInt("accepted")
        val skipped = root.requiredInt("skipped")
        if (accepted < 0 || skipped < 0) {
            throw InvalidCapturesResponseException("accepted and skipped must be non-negative")
        }
        // The backend accounts for every submitted element on HTTP 200, including partial
        // and all-skipped batches. A different total means the response cannot be trusted
        // as a complete acknowledgement, so keep the queue untouched.
        if (accepted.toLong() + skipped.toLong() != sentEventCount.toLong()) {
            throw InvalidCapturesResponseException(
                "accepted + skipped does not match the submitted event count",
            )
        }

        val config = root.requiredObject("config")
        // `commands` is an optional full snapshot. Missing/null/non-array values preserve the
        // last successful local policy instead of invalidating the capture acknowledgement.
        val commands = root.optJSONArray("commands")?.let { array ->
            List(array.length()) { index ->
                RawCaptureCommand(array.get(index).toRawJson())
            }
        }
        val duplicates = root.optIntOrNull("duplicates")?.takeIf { it >= 0 } ?: 0
        val alert = root.optJSONObject("alert")?.let(::parseAlert)
        return CapturesResponse(
            accepted = accepted,
            skipped = skipped,
            config = CapturesConfig(
                batchSize = config.requiredInt("batch_size"),
                flushSeconds = config.requiredInt("flush_seconds"),
            ),
            commands = commands,
            alert = alert,
            duplicates = duplicates,
        )
    }

    private fun parseAlert(alertObj: JSONObject): ServerAlertResponse {
        val title = alertObj.optString("title", "").ifBlank {
            alertObj.optString("type", "Detection Alert")
        }
        val message = alertObj.optString("message", "").ifBlank {
            alertObj.optString("description", "Content classification detected an alert.")
        }
        val alertType = if (alertObj.has("alert_type") && !alertObj.isNull("alert_type")) {
            alertObj.optString("alert_type")
        } else if (alertObj.has("type") && !alertObj.isNull("type")) {
            alertObj.optString("type")
        } else {
            null
        }

        val metadata = mutableMapOf<String, String>()
        val metadataObj = alertObj.optJSONObject("metadata")
        if (metadataObj != null) {
            val keys = metadataObj.keys()
            while (keys.hasNext()) {
                val key = keys.next()
                metadata[key] = metadataObj.optString(key)
            }
        }

        return ServerAlertResponse(
            title = title,
            message = message,
            alertType = alertType,
            metadata = metadata,
        )
    }

    private fun Any?.toRawJson(): String = when (this) {
        null, JSONObject.NULL -> "null"
        is JSONObject, is JSONArray -> toString()
        is String -> JSONObject.quote(this)
        is Number, is Boolean -> toString()
        else -> throw InvalidCapturesResponseException("Command contains an unsupported JSON value")
    }

    private fun JSONObject.requiredInt(name: String): Int {
        if (!has(name) || isNull(name)) {
            throw InvalidCapturesResponseException("Missing integer field: $name")
        }
        val value = get(name)
        val longValue = when (value) {
            is Byte -> value.toLong()
            is Short -> value.toLong()
            is Int -> value.toLong()
            is Long -> value
            else -> throw InvalidCapturesResponseException("Field is not an integer: $name")
        }
        if (longValue !in Int.MIN_VALUE.toLong()..Int.MAX_VALUE.toLong()) {
            throw InvalidCapturesResponseException("Integer field is out of range: $name")
        }
        return longValue.toInt()
    }

    private fun JSONObject.optIntOrNull(name: String): Int? {
        if (!has(name) || isNull(name)) return null
        val longValue = when (val value = opt(name)) {
            null -> return null
            is Byte -> value.toLong()
            is Short -> value.toLong()
            is Int -> value.toLong()
            is Long -> value
            else -> return null
        }
        if (longValue !in Int.MIN_VALUE.toLong()..Int.MAX_VALUE.toLong()) return null
        return longValue.toInt()
    }

    private fun JSONObject.requiredObject(name: String): JSONObject = try {
        getJSONObject(name)
    } catch (error: JSONException) {
        throw InvalidCapturesResponseException("Missing or invalid object field: $name", error)
    }
}

internal class InvalidCapturesResponseException(
    message: String,
    cause: Throwable? = null,
) : Exception(message, cause)
