package com.example.accessibility_service.networking

data class CapturesResponse(
    val accepted: Int,
    val skipped: Int,
    val config: CapturesConfig,
    /**
     * Null means the response omitted `commands` (or supplied a non-array value), so the
     * existing local block policy must be preserved. An empty list means clear all blocks.
     */
    val commands: List<RawCaptureCommand>? = null,
    val alert: ServerAlertResponse? = null,
    /** Subset of accepted events that were already stored under the same eventId. */
    val duplicates: Int = 0,
)

data class ServerAlertResponse(
    val title: String,
    val message: String,
    val alertType: String? = null,
    val metadata: Map<String, String> = emptyMap(),
)

data class CapturesConfig(
    val batchSize: Int,
    val flushSeconds: Int,
)

/** A server command preserved as raw JSON until [CaptureCommandInterpreter] interprets it. */
data class RawCaptureCommand(val json: String)

sealed interface CapturesApiResult {
    data class Success(val response: CapturesResponse) : CapturesApiResult

    data object Unauthorized : CapturesApiResult

    data object Unprocessable : CapturesApiResult

    data object ServiceUnavailable : CapturesApiResult

    data class RetryableServerError(val statusCode: Int) : CapturesApiResult

    data class OtherHttpError(val statusCode: Int) : CapturesApiResult

    data object Timeout : CapturesApiResult

    data class NetworkError(val cause: Throwable) : CapturesApiResult

    data class InvalidRequest(val reason: InvalidRequestReason) : CapturesApiResult

    data class InvalidResponse(val reason: String) : CapturesApiResult
}

enum class InvalidRequestReason {
    BLANK_TOKEN,
    EMPTY_EVENTS,
    TOO_MANY_EVENTS,
}
