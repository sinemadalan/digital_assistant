package com.example.accessibility_service.deviceapps

import android.content.Context
import android.content.Intent
import android.content.pm.ApplicationInfo
import android.content.res.Resources
import android.os.UserManager
import android.util.Log
import androidx.work.BackoffPolicy
import androidx.work.Constraints
import androidx.work.CoroutineWorker
import androidx.work.ExistingPeriodicWorkPolicy
import androidx.work.ExistingWorkPolicy
import androidx.work.NetworkType
import androidx.work.OneTimeWorkRequestBuilder
import androidx.work.Operation
import androidx.work.PeriodicWorkRequestBuilder
import androidx.work.WorkManager
import androidx.work.WorkerParameters
import com.example.accessibility_service.NativeTokenStore
import com.example.accessibility_service.networking.DevicePostApiClient
import com.example.accessibility_service.networking.DevicePostEndpoint
import java.io.IOException
import java.util.concurrent.TimeUnit
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import kotlinx.coroutines.withContext

class DeviceAppsSyncWorker(context: Context, params: WorkerParameters) : CoroutineWorker(context, params) {
    override suspend fun doWork(): Result = withContext(Dispatchers.IO) {
        syncMutex.withLock {
            if (!applicationContext.getSystemService(UserManager::class.java).isUserUnlocked) {
                return@withLock Result.retry()
            }

            val tokens = NativeTokenStore(applicationContext)
            val sync = DeviceAppsSync(
                currentToken = tokens::getToken,
                readApps = ::readLauncherApps,
                send = DevicePostApiClient(DevicePostEndpoint.DEVICE_APPS)::send,
                revoke = { tokens.clearTokenIfMatches(it) },
                log = { Log.i(TAG, it) },
            )
            when (sync.run()) {
                DeviceAppsSyncOutcome.COMPLETE -> Result.success()
                DeviceAppsSyncOutcome.RETRY -> Result.retry()
            }
        }
    }

    @Suppress("DEPRECATION")
    private fun readLauncherApps(): List<DeviceApp> {
        val packageManager = applicationContext.packageManager
        val launcher = Intent(Intent.ACTION_MAIN).addCategory(Intent.CATEGORY_LAUNCHER)
        val matches = try {
            packageManager.queryIntentActivities(launcher, 0)
        } catch (error: RuntimeException) {
            throw IOException("The launcher query failed", error)
        }
        return matches.map { match ->
            val app = match.activityInfo.applicationInfo
            val label = try {
                packageManager.getApplicationLabel(app).toString()
                    .takeUnless { it.isBlank() || it == app.packageName }
            } catch (_: Resources.NotFoundException) {
                null
            }
            DeviceApp(
                packageName = app.packageName,
                appLabel = label,
                isSystem = (app.flags and systemFlags) != 0,
            )
        }
    }

    companion object {
        private const val TAG = "DeviceAppsSync"
        private const val WORK_NAME = "device_apps_sync"
        private val systemFlags = ApplicationInfo.FLAG_SYSTEM or ApplicationInfo.FLAG_UPDATED_SYSTEM_APP
        // Serialize the daily and immediate requests from collection through upload.
        private val syncMutex = Mutex()
        private val connected = Constraints.Builder().setRequiredNetworkType(NetworkType.CONNECTED).build()

        internal suspend fun scheduleIfEnrolled(context: Context) {
            if (!NativeTokenStore(context).hasToken()) return
            val daily = PeriodicWorkRequestBuilder<DeviceAppsSyncWorker>(24, TimeUnit.HOURS)
                .setInitialDelay(24, TimeUnit.HOURS)
                .setConstraints(connected)
                .setBackoffCriteria(BackoffPolicy.EXPONENTIAL, 30, TimeUnit.SECONDS)
                .build()
            WorkManager.getInstance(context).enqueueUniquePeriodicWork(WORK_NAME, ExistingPeriodicWorkPolicy.KEEP, daily)
            enqueueUpdate(context)
        }

        internal fun enqueueUpdate(context: Context): Operation {
            val update = OneTimeWorkRequestBuilder<DeviceAppsSyncWorker>()
                .setConstraints(connected)
                .setBackoffCriteria(BackoffPolicy.EXPONENTIAL, 30, TimeUnit.SECONDS)
                .build()
            // An event during upload needs a new query after the current request finishes.
            return WorkManager.getInstance(context).enqueueUniqueWork(
                "${WORK_NAME}_now", ExistingWorkPolicy.APPEND_OR_REPLACE, update,
            )
        }
    }
}
