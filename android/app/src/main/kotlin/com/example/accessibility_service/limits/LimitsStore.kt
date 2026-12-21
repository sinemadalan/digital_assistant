package com.example.accessibility_service.limits

import android.content.Context
import androidx.datastore.core.DataStore
import androidx.datastore.preferences.core.Preferences
import androidx.datastore.preferences.core.edit
import androidx.datastore.preferences.core.stringPreferencesKey
import androidx.datastore.preferences.preferencesDataStore
import com.example.accessibility_service.screentime.ISTANBUL_ZONE
import java.security.MessageDigest
import java.time.LocalDate
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.flow.map
import org.json.JSONArray
import org.json.JSONException
import org.json.JSONObject

private val Context.limitsDataStore by preferencesDataStore(name = "app_limits")

internal data class AppLimit(
    val packageName: String,
    val appLabel: String?,
    val dailyLimitMs: Long,
    val enabled: Boolean,
)

internal data class LimitsSnapshot(
    val version: Long,
    val etag: String?,
    val timezone: String,
    val limits: Map<String, AppLimit>,
)

internal class LimitsStore(private val store: DataStore<Preferences>) : LimitNotificationState {
    constructor(context: Context) : this(context.applicationContext.limitsDataStore)

    val cached = store.data.map { prefs ->
        val owner = prefs[ownerKey] ?: return@map null
        val body = prefs[limitsKey] ?: return@map null
        try {
            owner to parseLimits(body, prefs[etagKey])
        } catch (_: JSONException) {
            null
        } catch (_: IllegalArgumentException) {
            null
        }
    }

    suspend fun replace(owner: String, snapshot: LimitsSnapshot) {
        val rows = JSONArray()
        snapshot.limits.values.forEach { limit ->
            rows.put(JSONObject()
                .put("package_name", limit.packageName)
                .put("app_label", limit.appLabel ?: JSONObject.NULL)
                .put("daily_limit_ms", limit.dailyLimitMs)
                .put("enabled", limit.enabled))
        }
        val body = JSONObject()
            .put("version", snapshot.version)
            .put("timezone", snapshot.timezone)
            .put("limits", rows)
        store.edit { prefs ->
            prefs[ownerKey] = owner
            prefs[limitsKey] = body.toString()
            if (snapshot.etag == null) prefs.remove(etagKey) else prefs[etagKey] = snapshot.etag
        }
    }

    override suspend fun wasPosted(packageName: String, day: LocalDate): Boolean =
        store.data.first()[postedKey(packageName)] == day.toString()

    override suspend fun markPosted(packageName: String, day: LocalDate) {
        store.edit { it[postedKey(packageName)] = day.toString() }
    }

    companion object {
        private val ownerKey = stringPreferencesKey("cache_owner")
        private val limitsKey = stringPreferencesKey("limits")
        private val etagKey = stringPreferencesKey("etag")
        private fun postedKey(packageName: String) = stringPreferencesKey("posted_day.$packageName")
    }
}

// Keep the conditional cache scoped to the enrollment without storing the bearer token.
internal fun limitsCacheOwner(token: String): String =
    MessageDigest.getInstance("SHA-256").digest(token.toByteArray(Charsets.UTF_8))
        .joinToString("") { "%02x".format(it) }

internal fun parseLimits(body: String, etag: String?): LimitsSnapshot {
    val json = JSONObject(body)
    val version = json.integer("version")
    val timezone = json.get("timezone") as? String
    require(version >= 0 && timezone != null && timezone == ISTANBUL_ZONE.id)
    val rows = json.getJSONArray("limits")
    val limits = buildMap {
        for (index in 0 until rows.length()) {
            val row = rows.getJSONObject(index)
            val pkg = row.get("package_name") as? String
            val label = row.opt("app_label")
            val limit = row.integer("daily_limit_ms")
            val enabled = row.get("enabled") as? Boolean
            require(!pkg.isNullOrBlank() && pkg !in this)
            require(label == null || label == JSONObject.NULL || label is String)
            require(limit in 60_000L..86_400_000L && enabled != null)
            put(pkg, AppLimit(pkg, label as? String, limit, enabled))
        }
    }
    return LimitsSnapshot(version, etag, timezone, limits)
}

private fun JSONObject.integer(key: String): Long = when (val value = get(key)) {
    is Int -> value.toLong()
    is Long -> value
    else -> throw JSONException("Expected an integer for $key")
}
