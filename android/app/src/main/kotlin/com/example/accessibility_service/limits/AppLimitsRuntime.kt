package com.example.accessibility_service.limits

import android.content.Context
import android.os.SystemClock
import android.util.Log
import com.example.accessibility_service.NativeTokenStore
import com.example.accessibility_service.networking.LimitsApiClient
import com.example.accessibility_service.notification.AppNotificationManager
import com.example.accessibility_service.screentime.ISTANBUL_ZONE
import com.example.accessibility_service.screentime.ScreenTimeReader
import java.io.IOException
import java.time.Clock
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.channels.Channel
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.collectLatest
import kotlinx.coroutines.flow.combine
import kotlinx.coroutines.flow.distinctUntilChanged
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.flow.retryWhen
import kotlinx.coroutines.launch
import kotlinx.coroutines.withTimeoutOrNull

internal class AppLimitsRuntime private constructor(context: Context) {
    private val store = LimitsStore(context)
    private val tokens = NativeTokenStore(context)
    private val reader = ScreenTimeReader(context)
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.IO)
    private val refreshRequests = Channel<Unit>(Channel.CONFLATED)
    private val limits = combine(tokens.tokenChanges, store.cached) { token, cached ->
        if (token != null && cached != null && cached.first == limitsCacheOwner(token)) cached.second else null
    }.distinctUntilChanged()
    private val refresher = LimitsRefresher(
        store,
        LimitsApiClient(),
        currentToken = tokens::getToken,
        invalidateToken = { tokens.clearTokenIfMatches(it) },
        nowMillis = SystemClock::elapsedRealtime,
        log = { Log.i(TAG, it) },
    )
    private val monitor = LimitMonitor(
        clock = Clock.system(ISTANBUL_ZONE),
        elapsedMillis = SystemClock::elapsedRealtime,
        loadLimits = { limits.first() },
        readToday = reader::readToday,
        appLabel = { reader.appPresentation(it, includeIcon = false).label },
        post = { AppNotificationManager.getInstance(context).notify(it) },
        state = store,
        log = { Log.d(TAG, it) },
    )

    init {
        scope.launch {
            for (request in refreshRequests) {
                var waitMs = refresher.refresh()
                while (waitMs != null) {
                    withTimeoutOrNull(waitMs) { refreshRequests.receive() }
                    waitMs = refresher.refresh()
                }
            }
        }
    }

    fun requestRefresh() {
        refreshRequests.trySend(Unit)
    }

    suspend fun runWorkerCheck() {
        if (refresher.refresh() != null) requestRefresh()
        monitor.check()
    }

    suspend fun watchForeground(foreground: StateFlow<String?>) {
        monitorForeground(foreground, limits, monitor::check)
    }

    companion object {
        private const val TAG = "AppLimits"
        @Volatile private var instance: AppLimitsRuntime? = null

        fun get(context: Context): AppLimitsRuntime =
            instance ?: synchronized(this) {
                instance ?: AppLimitsRuntime(context.applicationContext).also { instance = it }
            }
    }
}

internal suspend fun monitorForeground(
    foreground: Flow<String?>,
    limits: Flow<LimitsSnapshot?>,
    check: suspend (String) -> Unit,
) {
    var previousPackage: String? = null
    combine(foreground, limits) { pkg, snapshot -> pkg to pkg?.let { snapshot?.limits?.get(it) } }
        .distinctUntilChanged()
        .retryWhen { cause, _ ->
            if (cause !is IOException) return@retryWhen false
            delay(15_000L)
            true
        }
        .collectLatest { (pkg, limit) ->
            val previous = previousPackage
            previousPackage = pkg
            if (previous != null && previous != pkg) check(previous)
            if (pkg == null) return@collectLatest
            check(pkg)
            if (limit?.enabled != true) return@collectLatest
            while (true) {
                delay(60_000L)
                check(pkg)
            }
        }
}
