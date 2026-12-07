package com.example.accessibility_service.limits

import com.example.accessibility_service.networking.LimitsApiClient
import com.example.accessibility_service.networking.LimitsApiResult
import java.io.IOException
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock

internal class LimitsRefresher(
    private val store: LimitsStore,
    private val api: LimitsApiClient,
    private val currentToken: suspend () -> String?,
    private val invalidateToken: suspend (String) -> Unit,
    private val nowMillis: () -> Long,
    private val log: (String) -> Unit,
) {
    private val mutex = Mutex()
    private var retryOwner: String? = null
    private var failures = 0
    private var retryAtMs = 0L

    /** Returns the delay before retrying, if a retry is needed. */
    suspend fun refresh(): Long? = mutex.withLock {
        val token = currentToken() ?: return@withLock null
        val owner = limitsCacheOwner(token)
        if (owner != retryOwner) {
            retryOwner = owner
            resetBackoff()
        }
        val waitMs = retryAtMs - nowMillis()
        if (waitMs > 0) return@withLock waitMs

        var cached: LimitsSnapshot? = null
        var status: Int? = null
        try {
            cached = store.cached.first()?.takeIf { it.first == owner }?.second
            val result = api.fetch(token, cached?.etag)
            status = result.statusCode
            if (currentToken() != token) return@withLock null
            when (result) {
                is LimitsApiResult.Updated -> {
                    store.replace(owner, result.snapshot)
                    cached = result.snapshot
                }
                LimitsApiResult.NotModified -> if (cached == null) return@withLock retry(status, cached)
                LimitsApiResult.Unauthorized -> invalidateToken(token)
                is LimitsApiResult.Failed -> return@withLock retry(status, cached)
            }
            resetBackoff()
            log("refresh status=$status version=${cached?.version} limits=${cached?.limits?.size ?: 0}")
            null
        } catch (_: IOException) {
            retry(status, cached)
        }
    }

    private fun resetBackoff() {
        failures = 0
        retryAtMs = 0
    }

    private fun retry(status: Int?, cached: LimitsSnapshot?): Long {
        val delayMs = (15_000L shl failures).coerceAtMost(15 * 60_000L)
        failures = (failures + 1).coerceAtMost(6)
        retryAtMs = nowMillis() + delayMs
        log("refresh status=${status ?: "unavailable"} version=${cached?.version} limits=${cached?.limits?.size ?: 0} retryMs=$delayMs")
        return delayMs
    }
}
