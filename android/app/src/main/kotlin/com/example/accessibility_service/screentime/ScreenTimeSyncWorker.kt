package com.example.accessibility_service.screentime

import android.content.Context
import android.util.Log
import androidx.datastore.preferences.core.booleanPreferencesKey
import androidx.datastore.preferences.core.edit
import androidx.datastore.preferences.core.stringPreferencesKey
import androidx.datastore.preferences.preferencesDataStore
import androidx.work.BackoffPolicy
import androidx.work.Constraints
import androidx.work.CoroutineWorker
import androidx.work.ExistingPeriodicWorkPolicy
import androidx.work.ExistingWorkPolicy
import androidx.work.NetworkType
import androidx.work.OneTimeWorkRequestBuilder
import androidx.work.PeriodicWorkRequestBuilder
import androidx.work.WorkManager
import androidx.work.WorkerParameters
import com.example.accessibility_service.NativeTokenStore
import com.example.accessibility_service.limits.AppLimitsRuntime
import com.example.accessibility_service.networking.DevicePostApiClient
import com.example.accessibility_service.networking.DevicePostEndpoint
import java.io.IOException
import java.time.Clock
import java.time.LocalDate
import java.util.concurrent.TimeUnit
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.coroutineScope
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.launch
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import kotlinx.coroutines.withContext
import org.json.JSONObject

private const val SYNC_NAME = "screen_time_sync"
private val Context.screenTimeStore by preferencesDataStore(name = SYNC_NAME)
private val lastSentKey = stringPreferencesKey("last_successful_day")
private val finalizeKey = stringPreferencesKey("next_day_to_finalize")
private val pendingKey = stringPreferencesKey("pending_snapshot")
private val finalKey = booleanPreferencesKey("pending_final")

class ScreenTimeSyncWorker(context: Context, params: WorkerParameters) : CoroutineWorker(context, params) {
    override suspend fun doWork(): Result = withContext(Dispatchers.IO) {
        coroutineScope {
            launch { AppLimitsRuntime.get(applicationContext).runWorkerCheck() }
            syncScreenTime()
        }
    }

    private suspend fun syncScreenTime(): Result =
        // The periodic request and an enrollment/startup request can run together.
        syncMutex.withLock {
            val tokens = NativeTokenStore(applicationContext)
            val token = tokens.getToken() ?: return@withLock Result.success()
            val reader = ScreenTimeReader(applicationContext)
            if (!reader.hasUsageAccess()) return@withLock Result.success()
            try {
                val store = applicationContext.screenTimeStore
                val prefs = store.data.first()
                val progress = ScreenTimeProgress(
                    lastSentDay = prefs[lastSentKey]?.let(LocalDate::parse),
                    finalizeFrom = prefs[finalizeKey]?.let(LocalDate::parse),
                    pending = prefs[pendingKey]?.let { ScreenTimeSnapshot(JSONObject(it)) },
                    pendingFinal = prefs[finalKey] ?: false,
                )
                val sync = ScreenTimeSync(
                    clock = Clock.system(ISTANBUL_ZONE),
                    readToday = reader::readToday,
                    readDay = { start, end -> reader.readDay(start, end, ISTANBUL_ZONE) },
                    label = { reader.appPresentation(it, includeIcon = false).label },
                    send = DevicePostApiClient(DevicePostEndpoint.SCREEN_TIME)::send,
                    revoke = { tokens.clearTokenIfMatches(it) },
                    save = { state ->
                        store.edit {
                            state.lastSentDay?.let { day -> it[lastSentKey] = day.toString() }
                            state.finalizeFrom?.let { day -> it[finalizeKey] = day.toString() }
                            if (state.pending == null) it.remove(pendingKey)
                            else it[pendingKey] = state.pending.encode()
                            it[finalKey] = state.pendingFinal
                        }
                    },
                    log = { day, count, result ->
                        Log.i("ScreenTimeSync", "day=$day apps=$count status=${result.statusCode ?: result.javaClass.simpleName}")
                    },
                )
                when (sync.run(token, progress)) {
                    SyncOutcome.COMPLETE -> Result.success()
                    SyncOutcome.RETRY -> Result.retry()
                }
            } catch (_: IOException) {
                // DataStore or usage history temporarily unavailable (e.g. before user unlock).
                Result.retry()
            }
        }

    companion object {
        private val syncMutex = Mutex()

        internal suspend fun scheduleIfEnrolled(context: Context) {
            if (!NativeTokenStore(context).hasToken()) return
            val manager = WorkManager.getInstance(context)
            val connected = Constraints.Builder().setRequiredNetworkType(NetworkType.CONNECTED).build()
            val periodic = PeriodicWorkRequestBuilder<ScreenTimeSyncWorker>(15, TimeUnit.MINUTES)
                .setConstraints(connected)
                .setBackoffCriteria(BackoffPolicy.EXPONENTIAL, 30, TimeUnit.SECONDS)
                .build()
            manager.enqueueUniquePeriodicWork(SYNC_NAME, ExistingPeriodicWorkPolicy.KEEP, periodic)
            val immediate = OneTimeWorkRequestBuilder<ScreenTimeSyncWorker>()
                .setConstraints(connected)
                .setBackoffCriteria(BackoffPolicy.EXPONENTIAL, 30, TimeUnit.SECONDS)
                .build()
            manager.enqueueUniqueWork("${SYNC_NAME}_now", ExistingWorkPolicy.KEEP, immediate)
        }
    }
}
