package com.example.accessibility_service.upload

import androidx.datastore.core.DataStore
import androidx.datastore.preferences.core.Preferences
import androidx.datastore.preferences.core.emptyPreferences
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import kotlinx.coroutines.test.runTest
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class UploadQuarantineStoreTest {
    @Test
    fun quarantineFlagRoundTripsAndClears() = runTest {
        val dataStore = FakePreferencesDataStore()
        val store = DataStoreUploadQuarantineStore(dataStore)

        assertFalse(store.isQuarantined())

        store.setQuarantined(true)
        assertTrue(store.isQuarantined())

        store.setQuarantined(false)
        assertFalse(store.isQuarantined())
    }
}

private class FakePreferencesDataStore : DataStore<Preferences> {
    private val state = MutableStateFlow<Preferences>(emptyPreferences())
    private val mutex = Mutex()

    override val data: Flow<Preferences> = state

    override suspend fun updateData(
        transform: suspend (t: Preferences) -> Preferences,
    ): Preferences = mutex.withLock {
        transform(state.value).also { state.value = it }
    }
}
