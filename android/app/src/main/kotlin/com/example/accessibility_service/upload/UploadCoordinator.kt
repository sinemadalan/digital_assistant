package com.example.accessibility_service.upload

import android.util.Log
import com.example.accessibility_service.NativeTokenStore
import com.example.accessibility_service.networking.BlockSiteCommand
import com.example.accessibility_service.networking.CapturesApiClient
import com.example.accessibility_service.networking.CapturesApiResult
import com.example.accessibility_service.networking.InvalidRequestReason
import com.example.accessibility_service.persistence.AcknowledgeResult
import com.example.accessibility_service.persistence.PersistentEventQueue
import com.example.accessibility_service.persistence.QueueBatchToken
import com.example.accessibility_service.persistence.QueuedCapture
import com.example.accessibility_service.persistence.QueuedCaptureBatch
import kotlinx.coroutines.sync.Mutex

import com.example.accessibility_service.notification.AppNotificationManager

data class UploadRuntimeConfig(
    val batchSize: Int,
    val flushSeconds: Int,
)

enum class RetryableFailureReason {
    SERVICE_UNAVAILABLE,
    SERVER_ERROR,
    TIMEOUT,
    NETWORK_ERROR,
}

enum class AcknowledgmentSource {
    SUCCESS,
    UNPROCESSABLE,
}

sealed interface UploadOutcome {
    data class Uploaded(
        val accepted: Int,
        val skipped: Int,
        val acknowledgment: AcknowledgeResult,
    ) : UploadOutcome

    data object QueueEmpty : UploadOutcome
    data object NoValidToken : UploadOutcome
    data object AlreadyRunning : UploadOutcome
    data object TokenRevoked : UploadOutcome

    data class BatchDiscardedUnprocessable(
        val acknowledgment: AcknowledgeResult,
    ) : UploadOutcome

    data class RetryableFailure(val reason: RetryableFailureReason) : UploadOutcome
    data class InvalidResponse(val reason: String) : UploadOutcome
    data class OtherHttpFailure(val statusCode: Int) : UploadOutcome
    data class InvalidRequest(val reason: InvalidRequestReason) : UploadOutcome
    data class AckConflict(val source: AcknowledgmentSource) : UploadOutcome
}

class UploadCoordinator internal constructor(
    private val tokenStore: UploadTokenStore,
    private val queue: UploadEventQueue,
    private val apiClient: UploadCapturesClient,
    private val notificationManager: AppNotificationManager? = null,
    private val onSuccessfulUpload: () -> Unit = {},
    private val pipelineLogger: (String) -> Unit = {},
    /** Receives the full parsed block_url snapshot when `commands` is present. */
    private val onBlockSnapshot: (List<BlockSiteCommand>) -> Unit = {},
) {
    constructor(
        tokenStore: NativeTokenStore,
        queue: PersistentEventQueue,
        apiClient: CapturesApiClient = CapturesApiClient(),
        notificationManager: AppNotificationManager? = null,
        onSuccessfulUpload: () -> Unit = {},
        pipelineLogger: (String) -> Unit = { message -> Log.i(PHASE5A_TAG, message) },
        onBlockSnapshot: (List<BlockSiteCommand>) -> Unit = {},
    ) : this(
        tokenStore = NativeTokenStoreAdapter(tokenStore),
        queue = PersistentEventQueueAdapter(queue),
        apiClient = CapturesApiClientAdapter(apiClient),
        notificationManager = notificationManager,
        onSuccessfulUpload = onSuccessfulUpload,
        pipelineLogger = pipelineLogger,
        onBlockSnapshot = onBlockSnapshot,
    )

    private val uploadMutex = Mutex()

    @Volatile
    private var config = UploadRuntimeConfig(
        batchSize = DEFAULT_BATCH_SIZE,
        flushSeconds = DEFAULT_FLUSH_SECONDS,
    )

    val runtimeConfig: UploadRuntimeConfig
        get() = config

    suspend fun requestUpload(): UploadOutcome {
        if (!uploadMutex.tryLock()) return UploadOutcome.AlreadyRunning

        return try {
            uploadOneBatch()
        } finally {
            uploadMutex.unlock()
        }
    }

    private suspend fun uploadOneBatch(): UploadOutcome {
        val token = tokenStore.getToken()
        if (token.isNullOrBlank()) {
            pipelineLogger("Phase5A: upload skipped, reason=NO_VALID_TOKEN")
            return UploadOutcome.NoValidToken
        }

        val batch = queue.peekBatch(config.batchSize)
        if (batch.captures.isEmpty()) return UploadOutcome.QueueEmpty
        val acknowledgmentToken = checkNotNull(batch.acknowledgmentToken) {
            "A non-empty queue batch must include an acknowledgment token."
        }
        pipelineLogger("Phase5A: upload started, batchCount=${batch.captures.size}")

        return when (val result = apiClient.sendCaptures(token, batch.captures)) {
            is CapturesApiResult.Success -> {
                pipelineLogger(
                    "Phase5A: upload accepted=${result.response.accepted}, " +
                        "skipped=${result.response.skipped}, duplicates=${result.response.duplicates}",
                )
                applyValidConfig(result.response.config.batchSize, result.response.config.flushSeconds)
                try {
                    onSuccessfulUpload()
                } catch (error: kotlinx.coroutines.CancellationException) {
                    throw error
                } catch (_: Exception) {
                    pipelineLogger("Phase5A: notification trigger failed; capture upload remains successful")
                }
                handleServerAlert(result.response.alert)
                handleServerCommands(result.response.commands)
                val sentCount = batch.captures.size
                if (result.response.accepted != sentCount || result.response.skipped != 0) {
                    // HTTP 200 always accounts for every submitted event. Accepted rows are
                    // already stored and skipped rows are deterministically invalid; replaying
                    // the batch would duplicate the accepted rows because the backend has no
                    // ingestion deduplication yet. Acknowledge and keep the skipped count in logs.
                    pipelineLogger(
                        "Phase5A: partial acknowledgement accepted=${result.response.accepted}, " +
                            "skipped=${result.response.skipped}, sent=$sentCount; acknowledging batch",
                    )
                }
                acknowledgeAcceptedBatch(
                    token = acknowledgmentToken,
                    accepted = result.response.accepted,
                    skipped = result.response.skipped,
                )
            }
            CapturesApiResult.Unauthorized -> {
                tokenStore.revokeToken(token)
                pipelineLogger(
                    "Phase5A: upload unauthorized, token revoked, reauthentication required",
                )
                UploadOutcome.TokenRevoked
            }
            CapturesApiResult.Unprocessable -> {
                pipelineLogger("Phase5A: upload rejected status=422")
                acknowledgeUnprocessableBatch(acknowledgmentToken)
            }
            CapturesApiResult.ServiceUnavailable -> {
                pipelineLogger("Phase5A: upload retryable failure: SERVICE_UNAVAILABLE")
                UploadOutcome.RetryableFailure(RetryableFailureReason.SERVICE_UNAVAILABLE)
            }
            is CapturesApiResult.RetryableServerError -> {
                pipelineLogger("Phase5A: upload retryable failure: SERVER_ERROR")
                UploadOutcome.RetryableFailure(RetryableFailureReason.SERVER_ERROR)
            }
            CapturesApiResult.Timeout -> {
                pipelineLogger("Phase5A: upload retryable failure: TIMEOUT")
                UploadOutcome.RetryableFailure(RetryableFailureReason.TIMEOUT)
            }
            is CapturesApiResult.NetworkError -> {
                pipelineLogger("Phase5A: upload retryable failure: NETWORK_ERROR")
                UploadOutcome.RetryableFailure(RetryableFailureReason.NETWORK_ERROR)
            }
            is CapturesApiResult.InvalidResponse -> {
                pipelineLogger("Phase5A: invalid backend response")
                UploadOutcome.InvalidResponse(result.reason)
            }
            is CapturesApiResult.OtherHttpError -> {
                pipelineLogger("Phase5A: upload rejected status=${result.statusCode}")
                UploadOutcome.OtherHttpFailure(result.statusCode)
            }
            is CapturesApiResult.InvalidRequest -> {
                pipelineLogger("Phase5A: upload rejected reason=${result.reason}")
                UploadOutcome.InvalidRequest(result.reason)
            }
        }
    }

    private suspend fun acknowledgeAcceptedBatch(
        token: QueueBatchToken,
        accepted: Int,
        skipped: Int,
    ): UploadOutcome = when (val acknowledgment = queue.acknowledge(token)) {
        AcknowledgeResult.Stale -> UploadOutcome.AckConflict(AcknowledgmentSource.SUCCESS)
        else -> UploadOutcome.Uploaded(accepted, skipped, acknowledgment)
    }

    private suspend fun acknowledgeUnprocessableBatch(token: QueueBatchToken): UploadOutcome =
        when (val acknowledgment = queue.acknowledge(token)) {
            AcknowledgeResult.Stale -> UploadOutcome.AckConflict(AcknowledgmentSource.UNPROCESSABLE)
            else -> UploadOutcome.BatchDiscardedUnprocessable(acknowledgment)
        }

    private fun handleServerAlert(alert: com.example.accessibility_service.networking.ServerAlertResponse?) {
        if (alert == null) return
        val manager = notificationManager ?: return
        pipelineLogger("Phase5A: server alert received: ${alert.title}")
        val posted = manager.notifyServerAlert(
            title = alert.title,
            message = alert.message,
            alertType = alert.alertType,
            payload = alert.metadata,
        )
        if (!posted) {
            pipelineLogger("Phase5A: notification preconditions not met or post failed for alert: ${alert.title}")
        }
    }

    private fun handleServerCommands(
        commands: List<com.example.accessibility_service.networking.RawCaptureCommand>?,
    ) {
        if (commands == null) {
            pipelineLogger("Phase5A: commands snapshot absent; keeping existing block policy")
            return
        }
        val blockCommands = try {
            com.example.accessibility_service.networking.CaptureCommandInterpreter.parse(commands)
        } catch (error: kotlinx.coroutines.CancellationException) {
            throw error
        } catch (_: Exception) {
            pipelineLogger("Phase5A: block command parsing failed; keeping existing block policy")
            return
        }
        pipelineLogger(
            "Phase5A: applying block snapshot: rawCommands=${commands.size}, " +
                "validBlockUrls=${blockCommands.size}",
        )
        try {
            // An explicit empty list clears all local blocks; absent commands never call this.
            onBlockSnapshot(blockCommands)
        } catch (error: kotlinx.coroutines.CancellationException) {
            throw error
        } catch (_: Exception) {
            pipelineLogger("Phase5A: block snapshot handler failed; keeping existing block policy")
        }
    }

    private fun applyValidConfig(batchSize: Int, flushSeconds: Int) {
        val current = config
        config = UploadRuntimeConfig(
            batchSize = batchSize.takeIf { it in 1..MAX_BATCH_SIZE } ?: current.batchSize,
            flushSeconds = flushSeconds.takeIf { it > 0 } ?: current.flushSeconds,
        )
    }

    companion object {
        private const val PHASE5A_TAG = "Phase5A"
        const val DEFAULT_BATCH_SIZE = 30
        const val DEFAULT_FLUSH_SECONDS = 20
        const val MAX_BATCH_SIZE = CapturesApiClient.MAX_EVENTS_PER_REQUEST
    }
}

internal interface UploadTokenStore {
    suspend fun getToken(): String?
    suspend fun revokeToken(expectedToken: String)
}

internal interface UploadEventQueue {
    suspend fun peekBatch(maxCount: Int): QueuedCaptureBatch
    suspend fun acknowledge(token: QueueBatchToken): AcknowledgeResult
}

internal interface UploadCapturesClient {
    suspend fun sendCaptures(token: String, captures: List<QueuedCapture>): CapturesApiResult
}

private class NativeTokenStoreAdapter(
    private val delegate: NativeTokenStore,
) : UploadTokenStore {
    override suspend fun getToken(): String? = delegate.getToken()

    override suspend fun revokeToken(expectedToken: String) { delegate.clearTokenIfMatches(expectedToken) }
}

private class PersistentEventQueueAdapter(
    private val delegate: PersistentEventQueue,
) : UploadEventQueue {
    override suspend fun peekBatch(maxCount: Int): QueuedCaptureBatch = delegate.peekBatch(maxCount)

    override suspend fun acknowledge(token: QueueBatchToken): AcknowledgeResult = delegate.acknowledge(token)
}

private class CapturesApiClientAdapter(
    private val delegate: CapturesApiClient,
) : UploadCapturesClient {
    override suspend fun sendCaptures(
        token: String,
        captures: List<QueuedCapture>,
    ): CapturesApiResult = delegate.sendCaptures(token, captures)
}
