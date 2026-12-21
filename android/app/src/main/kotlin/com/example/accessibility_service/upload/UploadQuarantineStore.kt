package com.example.accessibility_service.upload

import android.content.Context
import androidx.datastore.core.DataStore
import androidx.datastore.preferences.core.Preferences
import androidx.datastore.preferences.core.booleanPreferencesKey
import androidx.datastore.preferences.core.edit
import androidx.datastore.preferences.preferencesDataStore
import kotlinx.coroutines.flow.first

private val Context.uploadQuarantineDataStore by preferencesDataStore(name = "upload_quarantine")

/**
 * Remembers that the head capture batch received a partial acknowledgement and must not be
 * retried automatically after a service restart. Only an explicit re-auth clears the marker.
 */
internal interface UploadQuarantineStore {
    suspend fun isQuarantined(): Boolean
    suspend fun setQuarantined(quarantined: Boolean)
}

internal object NoOpUploadQuarantineStore : UploadQuarantineStore {
    override suspend fun isQuarantined(): Boolean = false
    override suspend fun setQuarantined(quarantined: Boolean) = Unit
}

internal class DataStoreUploadQuarantineStore internal constructor(
    private val dataStore: DataStore<Preferences>,
) : UploadQuarantineStore {
    constructor(context: Context) : this(context.applicationContext.uploadQuarantineDataStore)

    override suspend fun isQuarantined(): Boolean =
        dataStore.data.first()[quarantineKey] == true

    override suspend fun setQuarantined(quarantined: Boolean) {
        dataStore.edit { preferences ->
            if (quarantined) {
                preferences[quarantineKey] = true
            } else {
                preferences.remove(quarantineKey)
            }
        }
    }

    private companion object {
        private val quarantineKey = booleanPreferencesKey("captures_quarantined")
    }
}
