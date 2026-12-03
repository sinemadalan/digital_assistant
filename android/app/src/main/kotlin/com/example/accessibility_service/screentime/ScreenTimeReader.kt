package com.example.accessibility_service.screentime

import android.Manifest
import android.app.AppOpsManager
import android.app.KeyguardManager
import android.app.usage.UsageEvents
import android.app.usage.UsageStatsManager
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.content.res.Resources
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.drawable.Drawable
import android.os.PowerManager
import java.io.ByteArrayOutputStream
import java.util.Calendar
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext

internal data class DailyAppUsage(
    val dayStartMs: Long,
    val measuredAtMs: Long,
    val foregroundMillisByPackage: Map<String, Long>,
)

internal data class AppPresentation(val label: String, val iconPng: ByteArray?)

internal class ScreenTimeReader(context: Context) {
    private val appContext = context.applicationContext

    @Suppress("DEPRECATION")
    private fun hasUsageAccess(): Boolean {
        val appOps = appContext.getSystemService(AppOpsManager::class.java)
        return when (appOps.checkOpNoThrow(
            AppOpsManager.OPSTR_GET_USAGE_STATS,
            appContext.applicationInfo.uid,
            appContext.packageName,
        )) {
            AppOpsManager.MODE_ALLOWED -> true
            AppOpsManager.MODE_DEFAULT -> appContext.checkSelfPermission(
                Manifest.permission.PACKAGE_USAGE_STATS,
            ) == PackageManager.PERMISSION_GRANTED
            else -> false
        }
    }

    // A service can read the same daily totals without a Flutter engine or an Activity.
    suspend fun readToday(): DailyAppUsage? = withContext(Dispatchers.IO) {
        if (!hasUsageAccess()) return@withContext null

        val localDay = Calendar.getInstance()
        val nowMs = localDay.timeInMillis
        localDay.set(Calendar.HOUR_OF_DAY, 0)
        localDay.set(Calendar.MINUTE, 0)
        localDay.set(Calendar.SECOND, 0)
        localDay.set(Calendar.MILLISECOND, 0)
        val dayStartMs = localDay.timeInMillis
        // Recover a foreground activity or screen state that started before midnight.
        localDay.add(Calendar.DAY_OF_YEAR, -1)
        val usage = appContext.getSystemService(UsageStatsManager::class.java)
        val events = usage.queryEvents(localDay.timeInMillis, nowMs)
        if (!hasUsageAccess()) return@withContext null
        checkNotNull(events) { "Usage history is currently unavailable." }

        val screenAvailable = appContext.getSystemService(PowerManager::class.java).isInteractive &&
            !appContext.getSystemService(KeyguardManager::class.java).isKeyguardLocked
        val totals = calculateForegroundUsage(events.asForegroundEvents(), dayStartMs, nowMs, screenAvailable)
        val excludedPackages = systemSurfaces()
        DailyAppUsage(dayStartMs, nowMs, totals.filterKeys { it !in excludedPackages })
    }

    @Suppress("DEPRECATION")
    private fun systemSurfaces(): Set<String> {
        val homeIntent = Intent(Intent.ACTION_MAIN).addCategory(Intent.CATEGORY_HOME)
        val homePackages = appContext.packageManager.queryIntentActivities(homeIntent, 0)
            .map { it.activityInfo.packageName }
        return setOf("android", "com.android.systemui") + homePackages
    }

    @Suppress("DEPRECATION")
    fun appPresentation(packageName: String): AppPresentation = try {
        val pm = appContext.packageManager
        val app = pm.getApplicationInfo(packageName, 0)
        val label = pm.getApplicationLabel(app).toString().ifBlank { packageName }
        val iconPng = try {
            pm.getApplicationIcon(app).toPng()
        } catch (_: Resources.NotFoundException) {
            null
        }
        AppPresentation(label, iconPng)
    } catch (_: PackageManager.NameNotFoundException) {
        AppPresentation(packageName, null)
    }

    private fun Drawable.toPng(): ByteArray? {
        val bitmap = Bitmap.createBitmap(96, 96, Bitmap.Config.ARGB_8888)
        val originalBounds = copyBounds()
        return try {
            setBounds(0, 0, bitmap.width, bitmap.height)
            draw(Canvas(bitmap))
            ByteArrayOutputStream().use { stream ->
                if (bitmap.compress(Bitmap.CompressFormat.PNG, 100, stream)) stream.toByteArray() else null
            }
        } finally {
            bounds = originalBounds
            bitmap.recycle()
        }
    }

    private fun UsageEvents.asForegroundEvents(): Sequence<ForegroundUsageEvent> = sequence {
        val event = UsageEvents.Event()
        while (getNextEvent(event)) {
            val type = when (event.eventType) {
                // The legacy move-to-foreground/background events use the same values.
                UsageEvents.Event.ACTIVITY_RESUMED -> UsageEventType.RESUMED
                UsageEvents.Event.ACTIVITY_PAUSED -> UsageEventType.PAUSED
                UsageEvents.Event.SCREEN_INTERACTIVE -> UsageEventType.SCREEN_ON
                UsageEvents.Event.SCREEN_NON_INTERACTIVE -> UsageEventType.SCREEN_OFF
                UsageEvents.Event.KEYGUARD_SHOWN -> UsageEventType.LOCKED
                UsageEvents.Event.KEYGUARD_HIDDEN -> UsageEventType.UNLOCKED
                UsageEvents.Event.DEVICE_SHUTDOWN -> UsageEventType.SHUTDOWN
                UsageEvents.Event.DEVICE_STARTUP -> UsageEventType.STARTUP
                else -> continue
            }
            val activity = if (type == UsageEventType.RESUMED || type == UsageEventType.PAUSED) {
                val packageName = event.packageName ?: continue
                ForegroundActivity(packageName, event.className)
            } else {
                null
            }
            yield(ForegroundUsageEvent(event.timeStamp, type, activity))
        }
    }
}
