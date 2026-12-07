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
import android.provider.Settings
import java.io.ByteArrayOutputStream
import java.io.IOException
import java.time.Instant
import java.time.ZoneId
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import kotlinx.coroutines.withContext

internal val ISTANBUL_ZONE: ZoneId = ZoneId.of("Europe/Istanbul")
private val screenTimeReadMutex = Mutex()

internal data class DailyAppUsage(
    val dayStartMs: Long,
    val measuredAtMs: Long,
    val foregroundMillisByPackage: Map<String, Long>,
)

internal data class AppPresentation(val label: String, val iconPng: ByteArray?)

internal class ScreenTimeReader(context: Context) {
    private val appContext = context.applicationContext
    private val checkpoints = ScreenTimeCheckpointStore(appContext)

    @Suppress("DEPRECATION")
    fun hasUsageAccess(): Boolean {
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

    // The screen, upload, and limit checks all measure the same Istanbul day.
    suspend fun readToday(): DailyAppUsage? = withContext(Dispatchers.IO) {
        screenTimeReadMutex.withLock {
            val now = Instant.now()
            val start = now.atZone(ISTANBUL_ZONE).toLocalDate().atStartOfDay(ISTANBUL_ZONE).toInstant()
            readUsage(start.toEpochMilli(), now.toEpochMilli(), live = true, zone = ISTANBUL_ZONE)
        }
    }

    suspend fun readDay(dayStartMs: Long, endMs: Long, zone: ZoneId): DailyAppUsage? = withContext(Dispatchers.IO) {
        screenTimeReadMutex.withLock {
            readUsage(dayStartMs, endMs, live = false, zone = zone)
        }
    }

    private suspend fun readUsage(dayStartMs: Long, endMs: Long, live: Boolean, zone: ZoneId): DailyAppUsage? {
        if (!hasUsageAccess()) return null
        val bootCount = Settings.Global.getInt(appContext.contentResolver, Settings.Global.BOOT_COUNT, -1)
        val saved = checkpoints.load(dayStartMs)
        val recovery = saved?.recoveryFor(bootCount)?.takeIf { it.measuredAtMs <= endMs }
        // Recover a foreground activity or screen state that started before midnight.
        val previousDay = Instant.ofEpochMilli(dayStartMs).atZone(zone).minusDays(1).toInstant()
        val usage = appContext.getSystemService(UsageStatsManager::class.java)
        val events = try {
            usage.queryEvents(previousDay.toEpochMilli(), endMs)
        } catch (error: SecurityException) {
            if (!hasUsageAccess()) return null
            throw error
        }
        if (!hasUsageAccess()) return null
        if (events == null) throw IOException("Usage history is currently unavailable.")

        val screenAvailable = live && appContext.getSystemService(PowerManager::class.java).isInteractive &&
            !appContext.getSystemService(KeyguardManager::class.java).isKeyguardLocked
        val totals = calculateForegroundUsage(events.asForegroundEvents(), dayStartMs, endMs, screenAvailable, recovery)
        val excludedPackages = systemSurfaces()
        val measured = DailyAppUsage(dayStartMs, endMs, totals.filterKeys { it !in excludedPackages })
        if (live && (saved == null || endMs >= saved.latest.measuredAtMs)) {
            checkpoints.save(ScreenTimeCheckpoint(bootCount, measured, recovery))
        }
        return measured
    }

    @Suppress("DEPRECATION")
    private fun systemSurfaces(): Set<String> {
        val homeIntent = Intent(Intent.ACTION_MAIN).addCategory(Intent.CATEGORY_HOME)
        val homePackages = appContext.packageManager.queryIntentActivities(homeIntent, 0)
            .map { it.activityInfo.packageName }
        return setOf("android", "com.android.systemui") + homePackages
    }

    @Suppress("DEPRECATION")
    fun appPresentation(packageName: String, includeIcon: Boolean = true): AppPresentation = try {
        val pm = appContext.packageManager
        val app = pm.getApplicationInfo(packageName, 0)
        val label = pm.getApplicationLabel(app).toString().ifBlank { packageName }
        val iconPng = if (!includeIcon) null else try {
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
                UsageEvents.Event.ACTIVITY_STOPPED -> UsageEventType.STOPPED
                UsageEvents.Event.SCREEN_INTERACTIVE -> UsageEventType.SCREEN_ON
                UsageEvents.Event.SCREEN_NON_INTERACTIVE -> UsageEventType.SCREEN_OFF
                UsageEvents.Event.KEYGUARD_SHOWN -> UsageEventType.LOCKED
                UsageEvents.Event.KEYGUARD_HIDDEN -> UsageEventType.UNLOCKED
                UsageEvents.Event.DEVICE_SHUTDOWN -> UsageEventType.SHUTDOWN
                UsageEvents.Event.DEVICE_STARTUP -> UsageEventType.STARTUP
                else -> continue
            }
            val activity = when (type) {
                UsageEventType.RESUMED, UsageEventType.PAUSED, UsageEventType.STOPPED ->
                    ForegroundActivity(event.packageName ?: continue, event.className)
                else -> null
            }
            yield(ForegroundUsageEvent(event.timeStamp, type, activity))
        }
    }
}
