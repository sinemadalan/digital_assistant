package com.example.accessibility_service.blocking

import android.content.Context
import androidx.datastore.core.DataStore
import androidx.datastore.preferences.core.Preferences
import androidx.datastore.preferences.core.edit
import androidx.datastore.preferences.core.stringPreferencesKey
import androidx.datastore.preferences.preferencesDataStore
import java.security.MessageDigest
import kotlinx.coroutines.flow.first
import org.json.JSONArray
import org.json.JSONException
import org.json.JSONObject

private val Context.blockedSiteDataStore by preferencesDataStore(name = "blocked_sites")

/** Persists the local website block list in private app storage across service restarts. */
internal class BlockedSiteStore internal constructor(
    private val dataStore: DataStore<Preferences>,
) {
    constructor(context: Context) : this(context.applicationContext.blockedSiteDataStore)

    suspend fun load(sessionFingerprint: String): Map<String, String> {
        val preferences = dataStore.data.first()
        if (preferences[blockedSitesSessionKey] != sessionFingerprint) {
            // Rules from an old pairing/revoked token must never apply to a new session.
            if (preferences[blockedSitesKey] != null || preferences[blockedSitesSessionKey] != null) {
                clear()
            }
            return emptyMap()
        }
        val raw = preferences[blockedSitesKey] ?: return emptyMap()
        return try {
            val array = JSONArray(raw)
            buildMap {
                for (index in 0 until array.length()) {
                    val entry = array.getJSONObject(index)
                    val key = entry.optString("key")
                    val reason = entry.optString("reason")
                    if (key.isNotBlank()) put(key, reason)
                }
            }
        } catch (_: JSONException) {
            emptyMap()
        }
    }

    suspend fun save(entries: Map<String, String>, sessionFingerprint: String) {
        if (entries.isEmpty()) {
            clear()
            return
        }
        val array = JSONArray()
        for ((key, reason) in entries) {
            array.put(JSONObject().put("key", key).put("reason", reason))
        }
        dataStore.edit { preferences ->
            preferences[blockedSitesKey] = array.toString()
            preferences[blockedSitesSessionKey] = sessionFingerprint
        }
    }

    suspend fun clear() {
        dataStore.edit { preferences ->
            preferences.remove(blockedSitesKey)
            preferences.remove(blockedSitesSessionKey)
        }
    }

    companion object {
        /** Stable non-reversible session marker; raw bearer tokens are never persisted here. */
        fun sessionFingerprint(token: String): String {
            val digest = MessageDigest.getInstance("SHA-256")
                .digest(token.toByteArray(Charsets.UTF_8))
            return buildString(digest.size * 2) {
                for (byte in digest) {
                    val value = byte.toInt() and 0xFF
                    append(HEX[value ushr 4])
                    append(HEX[value and 0x0F])
                }
            }
        }

        private const val HEX = "0123456789abcdef"
        private val blockedSitesKey = stringPreferencesKey("blocked_sites_json")
        private val blockedSitesSessionKey = stringPreferencesKey("blocked_sites_session")
    }
}
