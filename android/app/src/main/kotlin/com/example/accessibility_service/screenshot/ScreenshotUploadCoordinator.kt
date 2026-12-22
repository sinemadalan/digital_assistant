package com.example.accessibility_service.screenshot

import android.util.Log
import com.example.accessibility_service.NativeTokenStore
import kotlinx.coroutines.sync.Mutex

class ScreenshotUploadCoordinator(
    private val tokenStore: NativeTokenStore,
    private val queue: ScreenshotQueue,
    private val apiClient: ScreenshotApiClient,
    private val nowMillis: () -> Long = { System.currentTimeMillis() },
    private val logger: (String) -> Unit = { Log.i(TAG, it) },
) {
    private val uploadMutex = Mutex()
    private var retryAttempt = 0
    private var nextAttemptAtMillis = 0L
    private var haltedToken: String? = null

    suspend fun requestUpload() {
        if (!uploadMutex.tryLock()) {
            logger("Upload already in progress, skipping request")
            return
        }
        try {
            uploadAvailableScreenshots()
        } finally {
            uploadMutex.unlock()
        }
    }

    private suspend fun uploadAvailableScreenshots() {
        while (true) {
            val token = tokenStore.getToken()
            if (token.isNullOrBlank()) {
                logger("No valid token available, halting uploads")
                return
            }
            val screenshot = queue.peekScreenshot() ?: return

            // A new token (fresh pairing/re-auth) clears the route/auth pause.
            if (haltedToken != null && haltedToken != token) haltedToken = null
            if (haltedToken == token) {
                logger("Upload paused for current token; retaining ${screenshot.id}")
                return
            }
            val now = nowMillis()
            if (now < nextAttemptAtMillis) {
                logger("Retry backoff active; skipping upload trigger for ${screenshot.id}")
                return
            }

            logger("Attempting to upload screenshot: ${screenshot.id}")
            when (val result = apiClient.uploadScreenshot(token, screenshot)) {
                ScreenshotUploadResult.Success -> {
                    logger("Successfully uploaded screenshot: ${screenshot.id}")
                    queue.acknowledge(screenshot.id)
                    resetBackoff()
                }
                ScreenshotUploadResult.Unauthorized -> {
                    logger("Token unauthorized, revoking and halting screenshot uploads")
                    tokenStore.clearTokenIfMatches(token)
                    return
                }
                ScreenshotUploadResult.Forbidden -> {
                    logger("HTTP 403 for ${screenshot.id}; retaining screenshot and pausing uploads for current token")
                    haltedToken = token
                    return
                }
                ScreenshotUploadResult.NotFound -> {
                    // 404 means the route/base URL/deployment is wrong, not that the image is bad.
                    // Keep the bounded queue, do not re-enroll, and pause repeated attempts.
                    logger("Endpoint returned 404; retaining ${screenshot.id} and pausing uploads for current token")
                    haltedToken = token
                    return
                }
                ScreenshotUploadResult.BadRequest,
                ScreenshotUploadResult.TooLarge,
                ScreenshotUploadResult.Unprocessable,
                -> {
                    logger("Permanent HTTP error for ${screenshot.id}; discarding invalid upload")
                    queue.acknowledge(screenshot.id)
                    resetBackoff()
                }
                ScreenshotUploadResult.RateLimited -> {
                    logger("HTTP 429 uploading screenshot ${screenshot.id}; retaining and backing off")
                    scheduleBackoff()
                    return
                }
                is ScreenshotUploadResult.ServerError -> {
                    logger("Retryable ServerError (HTTP ${result.statusCode}) uploading screenshot ${screenshot.id}; retaining and backing off")
                    scheduleBackoff()
                    return
                }
                is ScreenshotUploadResult.NetworkError -> {
                    logger("Retryable NetworkError (${result.error.message}) uploading screenshot ${screenshot.id}; retaining and backing off")
                    scheduleBackoff()
                    return
                }
                ScreenshotUploadResult.Timeout -> {
                    logger("Retryable Timeout error uploading screenshot ${screenshot.id}; retaining and backing off")
                    scheduleBackoff()
                    return
                }
                is ScreenshotUploadResult.OtherHttpError -> when (result.statusCode) {
                    404, 405 -> {
                        logger("Endpoint returned ${result.statusCode}; retaining ${screenshot.id} and pausing uploads for current token")
                        haltedToken = token
                        return
                    }
                    408, 429 -> {
                        logger("Retryable HTTP ${result.statusCode} uploading screenshot ${screenshot.id}; retaining and backing off")
                        scheduleBackoff()
                        return
                    }
                    else -> {
                        logger("HTTP ${result.statusCode} uploading screenshot ${screenshot.id}; retaining and pausing uploads for current token")
                        haltedToken = token
                        return
                    }
                }
            }
        }
    }

    private fun scheduleBackoff() {
        val delaySeconds = when (retryAttempt) {
            0 -> 20L
            1 -> 40L
            2 -> 80L
            3 -> 160L
            else -> 300L
        }
        retryAttempt += 1
        nextAttemptAtMillis = nowMillis() + delaySeconds * 1_000L
        logger("Retry scheduled in ${delaySeconds}s")
    }

    private fun resetBackoff() {
        retryAttempt = 0
        nextAttemptAtMillis = 0L
    }

    companion object {
        private const val TAG = "ScreenshotUploadCoord"
    }
}
