package com.example.accessibility_service.screentime

import android.content.Context
import androidx.datastore.core.DataStore
import androidx.datastore.core.handlers.ReplaceFileCorruptionHandler
import androidx.datastore.preferences.core.Preferences
import androidx.datastore.preferences.core.edit
import androidx.datastore.preferences.core.emptyPreferences
import androidx.datastore.preferences.core.stringPreferencesKey
import androidx.datastore.preferences.preferencesDataStore
import kotlinx.coroutines.flow.first
import org.json.JSONException
import org.json.JSONObject

private val Context.screenTimeCheckpointDataStore by preferencesDataStore(
    name = "screen_time_checkpoints",
    corruptionHandler = ReplaceFileCorruptionHandler { emptyPreferences() },
)

internal data class ScreenTimeCheckpoint(
    val bootCount: Int,
    val latest: DailyAppUsage,
    val beforeBoot: DailyAppUsage?,
) {
    fun recoveryFor(currentBootCount: Int): DailyAppUsage? =
        if (bootCount >= 0 && currentBootCount >= 0 && bootCount != currentBootCount) latest else beforeBoot
}

internal class ScreenTimeCheckpointStore(private val store: DataStore<Preferences>) {
    constructor(context: Context) : this(context.applicationContext.screenTimeCheckpointDataStore)

    suspend fun load(dayStartMs: Long): ScreenTimeCheckpoint? {
        val stored = store.data.first()[dayKey(dayStartMs)] ?: return null
        return try {
            val json = JSONObject(stored)
            val latest = json.getJSONObject("latest").toUsage(dayStartMs)
            val beforeBoot = json.optJSONObject("before_boot")?.toUsage(dayStartMs)
                ?.takeIf { it.measuredAtMs <= latest.measuredAtMs }
            ScreenTimeCheckpoint(json.getInt("boot_count"), latest, beforeBoot)
        } catch (_: JSONException) {
            null
        }
    }

    suspend fun save(checkpoint: ScreenTimeCheckpoint) {
        val stored = JSONObject()
            .put("boot_count", checkpoint.bootCount)
            .put("latest", checkpoint.latest.toJson())
            .put("before_boot", checkpoint.beforeBoot?.toJson())
            .toString()
        store.edit { prefs ->
            prefs[dayKey(checkpoint.latest.dayStartMs)] = stored
            // Keep the days the upload worker can still finalize.
            val days = prefs.asMap().keys.mapNotNull { it.name.toLongOrNull() }
            days.sortedDescending().drop(8).forEach { prefs.remove(dayKey(it)) }
        }
    }

    private fun dayKey(dayStartMs: Long) = stringPreferencesKey(dayStartMs.toString())

    private fun DailyAppUsage.toJson(): JSONObject = JSONObject()
        .put("measured_at_ms", measuredAtMs)
        .put("foreground_ms", JSONObject(foregroundMillisByPackage))

    private fun JSONObject.toUsage(dayStartMs: Long): DailyAppUsage {
        val measuredAtMs = getLong("measured_at_ms")
        if (measuredAtMs < dayStartMs) throw JSONException("Invalid screen time measurement time")
        val packages = getJSONObject("foreground_ms")
        val totals = buildMap {
            for (pkg in packages.keys()) {
                val millis = packages.getLong(pkg)
                if (millis in 1..(measuredAtMs - dayStartMs)) put(pkg, millis)
            }
        }
        return DailyAppUsage(dayStartMs, measuredAtMs, totals)
    }
}
