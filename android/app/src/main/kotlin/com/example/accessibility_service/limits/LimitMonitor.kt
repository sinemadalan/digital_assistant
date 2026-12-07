package com.example.accessibility_service.limits

import com.example.accessibility_service.notification.AppNotification
import com.example.accessibility_service.notification.NotificationType
import com.example.accessibility_service.screentime.DailyAppUsage
import com.example.accessibility_service.screentime.ISTANBUL_ZONE
import java.io.IOException
import java.time.Clock
import java.time.LocalDate
import kotlinx.coroutines.NonCancellable
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import kotlinx.coroutines.withContext

internal interface LimitNotificationState {
    suspend fun wasPosted(packageName: String, day: LocalDate): Boolean
    suspend fun markPosted(packageName: String, day: LocalDate)
}

internal class LimitMonitor(
    private val clock: Clock,
    private val elapsedMillis: () -> Long,
    private val loadLimits: suspend () -> LimitsSnapshot?,
    private val readToday: suspend () -> DailyAppUsage?,
    private val appLabel: (String) -> String,
    private val post: (AppNotification) -> Boolean,
    private val state: LimitNotificationState,
    private val log: (String) -> Unit,
) {
    private val mutex = Mutex()
    private var cachedUsage: DailyAppUsage? = null
    private var cachedAtMs = 0L
    private val pendingRecords = mutableMapOf<String, LocalDate>()

    /** Without a package, check every enabled limit against a single usage reading. */
    suspend fun check(packageName: String? = null) = checkPackages(packageName?.let { setOf(it) }, freshUsage = false)

    suspend fun checkExited(packages: Set<String>) = checkPackages(packages, freshUsage = true)

    private suspend fun checkPackages(packages: Set<String>?, freshUsage: Boolean) = mutex.withLock {
        try {
            val initial = loadLimits()?.limits.orEmpty()
            val hasEnabledLimit = packages?.any { initial[it]?.enabled == true } ?: initial.values.any { it.enabled }
            if (!hasEnabledLimit) {
                packages?.forEach { log("package=$it notification=skipped limit=disabled_or_missing") }
                return@withLock
            }

            val day = today()
            val usage = usageFor(day, freshUsage) ?: return@withLock
            // The cache may have been replaced while Android was reading usage history.
            val current = loadLimits()?.limits.orEmpty()
            for (pkg in packages ?: current.keys) {
                checkLimit(pkg, current[pkg], day, usage)
            }
        } catch (_: IOException) {
            log("monitor unavailable: usage history or local storage")
        } catch (_: SecurityException) {
            log("monitor unavailable: usage access")
        }
    }

    private suspend fun usageFor(day: LocalDate, fresh: Boolean): DailyAppUsage? {
        val startMs = day.atStartOfDay(ISTANBUL_ZONE).toInstant().toEpochMilli()
        val cached = cachedUsage
        if (!fresh && cached != null && cached.dayStartMs == startMs && elapsedMillis() - cachedAtMs < 5_000L) {
            return cached
        }
        val usage = readToday()?.takeIf { it.dayStartMs == startMs }
        cachedUsage = usage
        cachedAtMs = elapsedMillis()
        return usage
    }

    private suspend fun checkLimit(
        pkg: String,
        limit: AppLimit?,
        day: LocalDate,
        usage: DailyAppUsage,
    ) {
        if (limit?.enabled != true) {
            log("package=$pkg notification=skipped limit=disabled_or_missing")
            return
        }
        val usedMs = usage.foregroundMillisByPackage[pkg] ?: 0L
        val reached = usedMs >= limit.dailyLimitMs
        log("package=$pkg usageMs=$usedMs limitMs=${limit.dailyLimitMs} reached=$reached")
        if (!reached || today() != day) return
        if (pendingRecords[pkg] == day) {
            savePosted(pkg, day)
            log("package=$pkg notification=skipped already_posted day=$day")
            return
        }
        if (state.wasPosted(pkg, day)) {
            log("package=$pkg notification=skipped already_posted day=$day")
            return
        }

        val label = appLabel(pkg).takeUnless { it.isBlank() || it == pkg }
            ?: limit.appLabel?.takeUnless { it.isBlank() } ?: pkg
        val duration = durationInTurkish(limit.dailyLimitMs)
        withContext(NonCancellable) {
            if (today() != day) return@withContext
            val posted = post(AppNotification(
                id = 0,
                tag = "app-limit:$day:$pkg",
                type = NotificationType.APP_LIMIT,
                title = "Günlük süre doldu",
                message = "$label için günlük limitiniz olan $duration doldurdunuz.",
                timestampMs = clock.millis(),
                onlyAlertOnce = true,
            ))
            if (!posted) {
                log("package=$pkg notification=failed permission_or_posting")
                return@withContext
            }
            pendingRecords[pkg] = day
            log("package=$pkg notification=posted day=$day")
            savePosted(pkg, day)
        }
    }

    private suspend fun savePosted(pkg: String, day: LocalDate) {
        state.markPosted(pkg, day)
        pendingRecords.remove(pkg)
    }

    private fun today(): LocalDate = LocalDate.now(clock.withZone(ISTANBUL_ZONE))
}

private fun durationInTurkish(milliseconds: Long): String {
    val totalMinutes = milliseconds / 60_000
    val hours = totalMinutes / 60
    val minutes = totalMinutes % 60
    return when {
        minutes == 0L -> "$hours saati"
        hours == 0L -> "$minutes dakikayı"
        else -> "$hours saat $minutes dakikayı"
    }
}
