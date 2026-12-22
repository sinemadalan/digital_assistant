package com.example.accessibility_service.upload

import com.example.accessibility_service.networking.BlockSiteCommand
import com.example.accessibility_service.networking.CapturesApiResult
import com.example.accessibility_service.networking.CapturesConfig
import com.example.accessibility_service.networking.CapturesResponse
import com.example.accessibility_service.networking.InvalidRequestReason
import com.example.accessibility_service.networking.RawCaptureCommand
import com.example.accessibility_service.persistence.AcknowledgeResult
import com.example.accessibility_service.persistence.QueueBatchToken
import com.example.accessibility_service.persistence.QueuedCapture
import com.example.accessibility_service.persistence.QueuedCaptureBatch
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.async
import kotlinx.coroutines.test.runTest
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

class UploadCoordinatorTest {
    @Test
    fun noTokenReturnsWithoutTouchingQueueOrNetwork() = runTest {
        val tokenStore = FakeTokenStore(null)
        val queue = FakeQueue(batchOf(capture()))
        val client = FakeClient(success())

        val outcome = coordinator(tokenStore, queue, client).requestUpload()

        assertEquals(UploadOutcome.NoValidToken, outcome)
        assertEquals(0, queue.peekCalls)
        assertEquals(0, queue.acknowledgeCalls)
        assertEquals(0, client.calls)
    }

    @Test
    fun blankTokenIsNotUsable() = runTest {
        val queue = FakeQueue(batchOf(capture()))
        val client = FakeClient(success())

        assertEquals(
            UploadOutcome.NoValidToken,
            coordinator(FakeTokenStore("  "), queue, client).requestUpload(),
        )
        assertEquals(0, queue.peekCalls)
        assertEquals(0, client.calls)
    }

    @Test
    fun emptyQueueReturnsWithoutHttpOrAcknowledgment() = runTest {
        val queue = FakeQueue(QueuedCaptureBatch(emptyList(), null))
        val client = FakeClient(success())

        val outcome = coordinator(FakeTokenStore("token"), queue, client).requestUpload()

        assertEquals(UploadOutcome.QueueEmpty, outcome)
        assertEquals(listOf(30), queue.peekSizes)
        assertEquals(0, queue.acknowledgeCalls)
        assertEquals(0, client.calls)
    }

    @Test
    fun oneInvocationPeeksPostsAndAcknowledgesAtMostOneBatch() = runTest {
        val queue = FakeQueue(batchOf(capture(1), capture(2)))
        val client = FakeClient(success(accepted = 2))

        val outcome = coordinator(FakeTokenStore("token"), queue, client).requestUpload()

        assertTrue(outcome is UploadOutcome.Uploaded)
        assertEquals(1, queue.peekCalls)
        assertEquals(1, client.calls)
        assertEquals(1, queue.acknowledgeCalls)
        assertEquals(2, client.lastCaptures.size)
    }

    @Test
    fun concurrentRequestReturnsAlreadyRunningAndStartsNoSecondPost() = runTest {
        val enteredClient = CompletableDeferred<Unit>()
        val releaseClient = CompletableDeferred<Unit>()
        val client = FakeClient { _, captures ->
            enteredClient.complete(Unit)
            releaseClient.await()
            success(accepted = captures.size)
        }
        val coordinator = coordinator(
            FakeTokenStore("token"),
            FakeQueue(batchOf(capture())),
            client,
        )

        val first = async { coordinator.requestUpload() }
        enteredClient.await()
        val second = coordinator.requestUpload()
        releaseClient.complete(Unit)

        assertEquals(UploadOutcome.AlreadyRunning, second)
        assertTrue(first.await() is UploadOutcome.Uploaded)
        assertEquals(1, client.calls)
    }

    @Test
    fun successTreatsAllSafeAcknowledgmentResultsAsUploaded() = runTest {
        val safeResults = listOf(
            AcknowledgeResult.FullyAcknowledged,
            AcknowledgeResult.RemainingSuffixAcknowledged(evictedPrefixCount = 2),
            AcknowledgeResult.AlreadyEvicted,
        )

        for (acknowledgment in safeResults) {
            val queue = FakeQueue(batchOf(capture()), acknowledgment)
            val outcome = coordinator(
                FakeTokenStore("token"),
                queue,
                FakeClient(success()),
            ).requestUpload()

            assertEquals(UploadOutcome.Uploaded(1, 0, acknowledgment), outcome)
        }
    }

    @Test
    fun successWithStaleAcknowledgmentReportsConflict() = runTest {
        val queue = FakeQueue(batchOf(capture()), AcknowledgeResult.Stale)

        val outcome = coordinator(
            FakeTokenStore("token"),
            queue,
            FakeClient(success()),
        ).requestUpload()

        assertEquals(UploadOutcome.AckConflict(AcknowledgmentSource.SUCCESS), outcome)
        assertEquals(1, queue.acknowledgeCalls)
    }

    @Test
    fun partialAcknowledgementStillAcknowledgesBatchAndReportsSkippedCount() = runTest {
        // Backend returns 200 with accepted + skipped == sent count. Accepted rows are already
        // stored, so replaying the batch would duplicate them; it must be acknowledged.
        for (counts in listOf(2 to 1, 1 to 2, 0 to 3)) {
            val queue = FakeQueue(batchOf(capture(1), capture(2), capture(3)))
            val outcome = coordinator(
                FakeTokenStore("token"),
                queue,
                FakeClient(success(accepted = counts.first, skipped = counts.second)),
            ).requestUpload()

            assertEquals(
                UploadOutcome.Uploaded(counts.first, counts.second, AcknowledgeResult.FullyAcknowledged),
                outcome,
            )
            assertEquals(1, queue.acknowledgeCalls)
        }
    }

    @Test
    fun appliesBlockUrlSnapshotFromSuccessfulCaptureResponse() = runTest {
        val queue = FakeQueue(batchOf(capture()))
        val commands = listOf(
            RawCaptureCommand(
                """{"type":"block_url","id":"11111111-1111-4111-8111-111111111111","domain":"blocked.example","reason":"Gambling"}""",
            ),
            RawCaptureCommand(
                """{"type":"block_url","id":"22222222-2222-4222-8222-222222222222","domain":"plain.example"}""",
            ),
            RawCaptureCommand("""{"type":"unknown","id":"33333333-3333-4333-8333-333333333333","domain":"ignored.example"}"""),
        )
        val client = FakeClient(success(commands = commands))
        val snapshots = mutableListOf<List<BlockSiteCommand>>()

        val outcome = coordinator(
            FakeTokenStore("token"),
            queue,
            client,
            onBlockSnapshot = { snapshot -> snapshots += snapshot },
        ).requestUpload()

        assertTrue(outcome is UploadOutcome.Uploaded)
        assertEquals(
            listOf(
                listOf(
                    BlockSiteCommand("11111111-1111-4111-8111-111111111111", "blocked.example", "Gambling"),
                    BlockSiteCommand("22222222-2222-4222-8222-222222222222", "plain.example", "Bu site engellendi"),
                ),
            ),
            snapshots,
        )
        assertEquals(1, queue.acknowledgeCalls)
    }

    @Test
    fun emptyCommandsSnapshotClearsAllBlocksThroughSingleCallback() = runTest {
        val queue = FakeQueue(batchOf(capture()))
        val snapshots = mutableListOf<List<BlockSiteCommand>>()

        val outcome = coordinator(
            FakeTokenStore("token"),
            queue,
            FakeClient(success(commands = emptyList())),
            onBlockSnapshot = { snapshot -> snapshots += snapshot },
        ).requestUpload()

        assertTrue(outcome is UploadOutcome.Uploaded)
        assertEquals(listOf(emptyList<BlockSiteCommand>()), snapshots)
        assertEquals(1, queue.acknowledgeCalls)
    }

    @Test
    fun missingCommandsSnapshotDoesNotInvokeBlockHandler() = runTest {
        val queue = FakeQueue(batchOf(capture()))
        val snapshots = mutableListOf<List<BlockSiteCommand>>()

        val outcome = coordinator(
            FakeTokenStore("token"),
            queue,
            FakeClient(success(commands = null)),
            onBlockSnapshot = { snapshot -> snapshots += snapshot },
        ).requestUpload()

        assertTrue(outcome is UploadOutcome.Uploaded)
        assertEquals(emptyList<List<BlockSiteCommand>>(), snapshots)
        assertEquals(1, queue.acknowledgeCalls)
    }

    @Test
    fun unknownOrMalformedCommandsStillReplacePolicyWithEmptySnapshot() = runTest {
        val queue = FakeQueue(batchOf(capture()))
        val snapshots = mutableListOf<List<BlockSiteCommand>>()
        val commands = listOf(
            RawCaptureCommand("""{"type":"unknown","domain":"ignored.example"}"""),
            RawCaptureCommand("{not-json"),
        )

        val outcome = coordinator(
            FakeTokenStore("token"),
            queue,
            FakeClient(success(commands = commands)),
            onBlockSnapshot = { snapshot -> snapshots += snapshot },
        ).requestUpload()

        assertTrue(outcome is UploadOutcome.Uploaded)
        assertEquals(listOf(emptyList<BlockSiteCommand>()), snapshots)
        assertEquals(1, queue.acknowledgeCalls)
    }

    @Test
    fun blockSnapshotHandlerFailureDoesNotAbortUploadOrAcknowledgement() = runTest {
        val queue = FakeQueue(batchOf(capture()))
        val commands = listOf(
            RawCaptureCommand(
                """{"type":"block_url","id":"11111111-1111-4111-8111-111111111111","domain":"first.example","reason":"Drugs"}""",
            ),
            RawCaptureCommand(
                """{"type":"block_url","id":"22222222-2222-4222-8222-222222222222","domain":"second.example","reason":"Fraud"}""",
            ),
        )
        val received = mutableListOf<List<BlockSiteCommand>>()

        val outcome = coordinator(
            FakeTokenStore("token"),
            queue,
            FakeClient(success(commands = commands)),
            onBlockSnapshot = { snapshot ->
                received += snapshot
                error("handler failure")
            },
        ).requestUpload()

        assertTrue(outcome is UploadOutcome.Uploaded)
        assertEquals(1, received.size)
        assertEquals(2, received.single().size)
        assertEquals(1, queue.acknowledgeCalls)
    }

    @Test
    fun nonSuccessResponsesDoNotApplyBlockSnapshot() = runTest {
        val apiResults = listOf(
            CapturesApiResult.Unauthorized,
            CapturesApiResult.Unprocessable,
            CapturesApiResult.ServiceUnavailable,
            CapturesApiResult.RetryableServerError(500),
            CapturesApiResult.Timeout,
            CapturesApiResult.NetworkError(IllegalStateException("offline")),
            CapturesApiResult.InvalidResponse("bad response"),
        )

        for (apiResult in apiResults) {
            val queue = FakeQueue(batchOf(capture()))
            val snapshots = mutableListOf<List<BlockSiteCommand>>()
            coordinator(
                FakeTokenStore("token"),
                queue,
                FakeClient(apiResult),
                onBlockSnapshot = { snapshot -> snapshots += snapshot },
            ).requestUpload()

            assertEquals(emptyList<List<BlockSiteCommand>>(), snapshots)
        }
    }

    @Test
    fun partialAcknowledgementStillAppliesSnapshotAndAcknowledgesBatch() = runTest {
        val queue = FakeQueue(batchOf(capture()))
        val snapshots = mutableListOf<List<BlockSiteCommand>>()

        val outcome = coordinator(
            FakeTokenStore("token"),
            queue,
            FakeClient(success(accepted = 0, skipped = 1, commands = listOf(
                RawCaptureCommand(
                    """{"type":"block_url","id":"11111111-1111-4111-8111-111111111111","domain":"blocked.example"}""",
                ),
            ))),
            onBlockSnapshot = { snapshot -> snapshots += snapshot },
        ).requestUpload()

        assertEquals(UploadOutcome.Uploaded(0, 1, AcknowledgeResult.FullyAcknowledged), outcome)
        assertEquals(1, queue.acknowledgeCalls)
        assertEquals(
            listOf(
                listOf(
                    BlockSiteCommand("11111111-1111-4111-8111-111111111111", "blocked.example", "Bu site engellendi"),
                ),
            ),
            snapshots,
        )
    }

    @Test
    fun unauthorizedDoesNotAckAndRevokesTokenSoNextRequestDoesNotPost() = runTest {
        val tokenStore = FakeTokenStore("rejected-token")
        val queue = FakeQueue(batchOf(capture()))
        val client = FakeClient(CapturesApiResult.Unauthorized)
        val coordinator = coordinator(tokenStore, queue, client)

        val first = coordinator.requestUpload()
        val second = coordinator.requestUpload()

        assertEquals(UploadOutcome.TokenRevoked, first)
        assertEquals(UploadOutcome.NoValidToken, second)
        assertEquals(1, tokenStore.revokeCalls)
        assertTrue(tokenStore.reauthenticationRequired)
        assertEquals(1, queue.peekCalls)
        assertEquals(0, queue.acknowledgeCalls)
        assertEquals(1, client.calls)
    }

    @Test
    fun unprocessableAcknowledgesAndDiscardsBatch() = runTest {
        val queue = FakeQueue(
            batchOf(capture()),
            AcknowledgeResult.RemainingSuffixAcknowledged(evictedPrefixCount = 1),
        )

        val outcome = coordinator(
            FakeTokenStore("token"),
            queue,
            FakeClient(CapturesApiResult.Unprocessable),
        ).requestUpload()

        assertEquals(
            UploadOutcome.BatchDiscardedUnprocessable(
                AcknowledgeResult.RemainingSuffixAcknowledged(evictedPrefixCount = 1),
            ),
            outcome,
        )
        assertEquals(1, queue.acknowledgeCalls)
    }

    @Test
    fun unprocessableWithStaleAcknowledgmentReportsConflict() = runTest {
        val queue = FakeQueue(batchOf(capture()), AcknowledgeResult.Stale)

        val outcome = coordinator(
            FakeTokenStore("token"),
            queue,
            FakeClient(CapturesApiResult.Unprocessable),
        ).requestUpload()

        assertEquals(UploadOutcome.AckConflict(AcknowledgmentSource.UNPROCESSABLE), outcome)
        assertEquals(1, queue.acknowledgeCalls)
    }

    @Test
    fun retryableFailuresPreserveQueueAndTokenWithoutAutomaticRetry() = runTest {
        val cases = listOf(
            CapturesApiResult.ServiceUnavailable to RetryableFailureReason.SERVICE_UNAVAILABLE,
            CapturesApiResult.RetryableServerError(500) to RetryableFailureReason.SERVER_ERROR,
            CapturesApiResult.Timeout to RetryableFailureReason.TIMEOUT,
            CapturesApiResult.NetworkError(IllegalStateException("offline")) to RetryableFailureReason.NETWORK_ERROR,
        )

        for ((apiResult, expectedReason) in cases) {
            val tokenStore = FakeTokenStore("token")
            val queue = FakeQueue(batchOf(capture()))
            val client = FakeClient(apiResult)

            val outcome = coordinator(tokenStore, queue, client).requestUpload()

            assertEquals(UploadOutcome.RetryableFailure(expectedReason), outcome)
            assertEquals(0, queue.acknowledgeCalls)
            assertEquals(0, tokenStore.revokeCalls)
            assertEquals(1, client.calls)
        }
    }

    @Test
    fun failSafeApiResultsDoNotAckOrRevoke() = runTest {
        val cases = listOf(
            CapturesApiResult.InvalidResponse("bad response") to UploadOutcome.InvalidResponse("bad response"),
            CapturesApiResult.OtherHttpError(500) to UploadOutcome.OtherHttpFailure(500),
            CapturesApiResult.InvalidRequest(InvalidRequestReason.TOO_MANY_EVENTS) to
                UploadOutcome.InvalidRequest(InvalidRequestReason.TOO_MANY_EVENTS),
        )

        for ((apiResult, expectedOutcome) in cases) {
            val tokenStore = FakeTokenStore("token")
            val queue = FakeQueue(batchOf(capture()))

            val outcome = coordinator(tokenStore, queue, FakeClient(apiResult)).requestUpload()

            assertEquals(expectedOutcome, outcome)
            assertEquals(0, queue.acknowledgeCalls)
            assertEquals(0, tokenStore.revokeCalls)
        }
    }

    @Test
    fun validConfigUpdatesRuntimeStateAndNextPeekSize() = runTest {
        val queue = FakeQueue(batchOf(capture()))
        val client = FakeClient(success(batchSize = 40, flushSeconds = 25))
        val coordinator = coordinator(FakeTokenStore("token"), queue, client)

        assertEquals(UploadRuntimeConfig(30, 20), coordinator.runtimeConfig)
        coordinator.requestUpload()
        coordinator.requestUpload()

        assertEquals(UploadRuntimeConfig(40, 25), coordinator.runtimeConfig)
        assertEquals(listOf(30, 40), queue.peekSizes)
    }

    @Test
    fun batchSizeFiftyIsAcceptedAndOutOfRangeValuesPreserveCurrentValue() = runTest {
        val results = ArrayDeque(
            listOf(
                success(batchSize = 50),
                success(batchSize = 51),
                success(batchSize = 0),
            ),
        )
        val coordinator = coordinator(
            FakeTokenStore("token"),
            FakeQueue(batchOf(capture())),
            FakeClient { _, _ -> results.removeFirst() },
        )

        coordinator.requestUpload()
        assertEquals(50, coordinator.runtimeConfig.batchSize)
        coordinator.requestUpload()
        assertEquals(50, coordinator.runtimeConfig.batchSize)
        coordinator.requestUpload()
        assertEquals(50, coordinator.runtimeConfig.batchSize)
    }

    @Test
    fun nonPositiveFlushSecondsPreservesCurrentValue() = runTest {
        val results = ArrayDeque(
            listOf(
                success(flushSeconds = 45),
                success(flushSeconds = 0),
                success(flushSeconds = -1),
            ),
        )
        val coordinator = coordinator(
            FakeTokenStore("token"),
            FakeQueue(batchOf(capture())),
            FakeClient { _, _ -> results.removeFirst() },
        )

        repeat(3) { coordinator.requestUpload() }

        assertEquals(45, coordinator.runtimeConfig.flushSeconds)
    }

    @Test
    fun invalidServerConfigDoesNotPreventSuccessfulAcknowledgment() = runTest {
        val queue = FakeQueue(batchOf(capture()))
        val coordinator = coordinator(
            FakeTokenStore("token"),
            queue,
            FakeClient(success(batchSize = 500, flushSeconds = 0)),
        )

        val outcome = coordinator.requestUpload()

        assertTrue(outcome is UploadOutcome.Uploaded)
        assertEquals(UploadRuntimeConfig(30, 20), coordinator.runtimeConfig)
        assertEquals(1, queue.acknowledgeCalls)
    }

    @Test
    fun forwardsServerAlertToNotificationManagerOnSuccess() = runTest {
        val queue = FakeQueue(batchOf(capture()))
        val alert = com.example.accessibility_service.networking.ServerAlertResponse(
            title = "Warning",
            message = "Unusual screen content",
            alertType = "CONTENT_ALERT",
            metadata = mapOf("score" to "0.95"),
        )
        val successResult = CapturesApiResult.Success(
            CapturesResponse(
                accepted = 1,
                skipped = 0,
                config = CapturesConfig(30, 20),
                commands = emptyList(),
                alert = alert,
            )
        )
        val client = FakeClient(successResult)
        val sender = FakeNotificationSender()
        val notificationManager = com.example.accessibility_service.notification.AppNotificationManager(sender)

        val coordinator = coordinator(
            FakeTokenStore("token"),
            queue,
            client,
            notificationManager = notificationManager,
        )

        val outcome = coordinator.requestUpload()
        assertTrue(outcome is UploadOutcome.Uploaded)
        assertEquals(1, sender.postedNotifications.size)
        val posted = sender.postedNotifications.first()
        assertEquals(com.example.accessibility_service.notification.NotificationType.SERVER_ALERT, posted.type)
        assertEquals("Warning", posted.title)
        assertEquals("Unusual screen content", posted.message)
        assertEquals("CONTENT_ALERT", posted.payload["alertType"])
        assertEquals("0.95", posted.payload["score"])
    }

    @Test
    fun doesNotPostNotificationWhenAlertIsNull() = runTest {
        val queue = FakeQueue(batchOf(capture()))
        val client = FakeClient(success())
        val sender = FakeNotificationSender()
        val notificationManager = com.example.accessibility_service.notification.AppNotificationManager(sender)

        val coordinator = coordinator(
            FakeTokenStore("token"),
            queue,
            client,
            notificationManager = notificationManager,
        )

        val outcome = coordinator.requestUpload()
        assertTrue(outcome is UploadOutcome.Uploaded)
        assertEquals(0, sender.postedNotifications.size)
    }


    @Test
    fun successfulHttpUploadTriggersNotificationCheckWithoutDependingOnQueueAck() = runTest {
        var triggers = 0
        val coordinator = UploadCoordinator(
            FakeTokenStore("token"), FakeQueue(batchOf(capture()), AcknowledgeResult.Stale),
            FakeClient(success()), onSuccessfulUpload = { triggers++ },
        )
        assertTrue(coordinator.requestUpload() is UploadOutcome.AckConflict)
        assertEquals(1, triggers)
    }

    @Test
    fun notificationTriggerFailureDoesNotFailCaptureUploadAndRejectedUploadDoesNotTrigger() = runTest {
        val successCoordinator = UploadCoordinator(
            FakeTokenStore("token"), FakeQueue(batchOf(capture())), FakeClient(success()),
            onSuccessfulUpload = { error("Notification trigger failed") },
        )
        assertTrue(successCoordinator.requestUpload() is UploadOutcome.Uploaded)
        var triggers = 0
        val failedCoordinator = UploadCoordinator(
            FakeTokenStore("token"), FakeQueue(batchOf(capture())), FakeClient(CapturesApiResult.Unauthorized),
            onSuccessfulUpload = { triggers++ },
        )
        assertEquals(UploadOutcome.TokenRevoked, failedCoordinator.requestUpload())
        assertEquals(0, triggers)
    }

    private fun coordinator(
        tokenStore: FakeTokenStore,
        queue: FakeQueue,
        client: FakeClient,
        notificationManager: com.example.accessibility_service.notification.AppNotificationManager? = null,
        onBlockSnapshot: (List<BlockSiteCommand>) -> Unit = { _ -> },
    ) = UploadCoordinator(
        tokenStore,
        queue,
        client,
        notificationManager = notificationManager,
        onBlockSnapshot = onBlockSnapshot,
    )

    private fun success(
        accepted: Int = 1,
        skipped: Int = 0,
        duplicates: Int = 0,
        batchSize: Int = 30,
        flushSeconds: Int = 20,
        commands: List<RawCaptureCommand>? = emptyList(),
    ): CapturesApiResult.Success = CapturesApiResult.Success(
        CapturesResponse(
            accepted = accepted,
            skipped = skipped,
            config = CapturesConfig(batchSize, flushSeconds),
            commands = commands,
            duplicates = duplicates,
        ),
    )

    private fun batchOf(vararg captures: QueuedCapture): QueuedCaptureBatch = QueuedCaptureBatch(
        captures = captures.toList(),
        acknowledgmentToken = QueueBatchToken(
            readPosition = 0,
            sequences = captures.indices.map { it.toLong() + 1 },
            droppedDueToCapacity = 0,
            ownerMarker = Any(),
            nonCapacityHeadChangeEpoch = 0,
        ),
    )

    private fun capture(index: Int = 1) = QueuedCapture(
        packageName = "com.example.$index",
        appName = "Example $index",
        eventType = "TYPE_WINDOW_CONTENT_CHANGED",
        capturedAtDevice = "2026-09-01T12:00:00+03:00",
        screenText = listOf("content $index"),
        nodes = emptyList(),
        isTargetApp = true,
        isSupportedEventType = true,
    )
}

private class FakeTokenStore(initialToken: String?) : UploadTokenStore {
    private var token = initialToken
    var getCalls = 0
    var revokeCalls = 0
    var reauthenticationRequired = false

    override suspend fun getToken(): String? {
        getCalls += 1
        return token
    }

    override suspend fun revokeToken(expectedToken: String) {
        revokeCalls += 1
        token = null
        reauthenticationRequired = true
    }
}

private class FakeQueue(
    private val batch: QueuedCaptureBatch,
    private val acknowledgeResult: AcknowledgeResult = AcknowledgeResult.FullyAcknowledged,
) : UploadEventQueue {
    var peekCalls = 0
    val peekSizes = mutableListOf<Int>()
    var acknowledgeCalls = 0

    override suspend fun peekBatch(maxCount: Int): QueuedCaptureBatch {
        peekCalls += 1
        peekSizes += maxCount
        return batch
    }

    override suspend fun acknowledge(token: QueueBatchToken): AcknowledgeResult {
        acknowledgeCalls += 1
        return acknowledgeResult
    }
}

private class FakeClient(
    private val response: suspend (String, List<QueuedCapture>) -> CapturesApiResult,
) : UploadCapturesClient {
    constructor(result: CapturesApiResult) : this({ _, _ -> result })

    var calls = 0
    var lastCaptures: List<QueuedCapture> = emptyList()

    override suspend fun sendCaptures(
        token: String,
        captures: List<QueuedCapture>,
    ): CapturesApiResult {
        calls += 1
        lastCaptures = captures
        return response(token, captures)
    }
}

private class FakeNotificationSender(
    var allowSend: Boolean = true,
) : com.example.accessibility_service.notification.AppNotificationSender {
    val postedNotifications = mutableListOf<com.example.accessibility_service.notification.AppNotification>()

    override fun canSendNotifications(): Boolean = allowSend

    override fun show(notification: com.example.accessibility_service.notification.AppNotification): Boolean {
        if (!canSendNotifications()) return false
        postedNotifications.add(notification)
        return true
    }

    override fun cancel(id: Int) {}
}
