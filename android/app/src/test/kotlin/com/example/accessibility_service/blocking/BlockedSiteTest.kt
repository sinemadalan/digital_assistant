package com.example.accessibility_service.blocking

import androidx.datastore.core.DataStore
import androidx.datastore.preferences.core.Preferences
import androidx.datastore.preferences.core.emptyPreferences
import androidx.datastore.preferences.core.stringPreferencesKey
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import kotlinx.coroutines.test.runTest
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class BlockedSiteTest {
    @Test
    fun matcherStoresHostAndNormalizedUrlAndMatchesSubpages() {
        val keys = BlockedSiteMatcher.keysFor("https://www.Example.com/gambling/?x=1")
        assertEquals(listOf("example.com", "example.com/gambling/?x=1"), keys)

        val blocked = keys.associateWith { "Gambling" }
        assertEquals("Gambling", BlockedSiteMatcher.findReason(blocked, "https://example.com/other"))
        assertEquals("Gambling", BlockedSiteMatcher.findReason(blocked, "https://EXAMPLE.com/gambling/?x=1"))
        assertNull(BlockedSiteMatcher.findReason(blocked, "https://unrelated.example/"))
        assertNull(BlockedSiteMatcher.findReason(blocked, "https://example.com.evil.test/"))
        assertNull(BlockedSiteMatcher.findReason(blocked, "https://notexample.com/"))
    }

    @Test
    fun matcherIgnoresNonDomainTitlesAndEmptyTargets() {
        assertEquals(emptyList<String>(), BlockedSiteMatcher.keysFor("   "))
        assertEquals(listOf("google"), BlockedSiteMatcher.keysFor("Google"))
        assertEquals("", BlockedSiteMatcher.extractHost("Google"))
        assertFalse(BlockedSiteMatcher.urlsMatch("https://google.com/", "google"))
        assertTrue(BlockedSiteMatcher.urlsMatch("https://example.com/a/b", "https://example.com/a"))
    }

    @Test
    fun sessionFingerprintIsStableAndDistinguishesTokens() {
        val first = BlockedSiteStore.sessionFingerprint("token-a")
        assertEquals(first, BlockedSiteStore.sessionFingerprint("token-a"))
        assertNotEquals(first, BlockedSiteStore.sessionFingerprint("token-b"))
        assertEquals(64, first.length)
    }

    @Test
    fun storeRoundTripsAndClearsAcrossInstances() = runTest {
        val dataStore = FakePreferencesDataStore()
        val session = BlockedSiteStore.sessionFingerprint("session-token")
        val first = BlockedSiteStore(dataStore)
        val entries = mapOf(
            "example.com" to "Gambling",
            "example.com/path" to "Gambling",
            "other.example" to "Drugs",
        )

        first.save(entries, session)
        val reopened = BlockedSiteStore(dataStore)
        assertEquals(entries, reopened.load(session))

        reopened.clear()
        assertEquals(emptyMap<String, String>(), BlockedSiteStore(dataStore).load(session))
    }

    @Test
    fun storeClearsRulesWhenSessionChanges() = runTest {
        val dataStore = FakePreferencesDataStore()
        val store = BlockedSiteStore(dataStore)
        store.save(mapOf("example.com" to "Gambling"), BlockedSiteStore.sessionFingerprint("old-token"))

        val newSession = BlockedSiteStore.sessionFingerprint("new-token")
        assertEquals(emptyMap<String, String>(), store.load(newSession))
        // The mismatched session data was deleted, not merely hidden.
        assertEquals(emptyMap<String, String>(), store.load(BlockedSiteStore.sessionFingerprint("old-token")))
    }

    @Test
    fun storeTreatsCorruptStoredJsonAsEmpty() = runTest {
        val dataStore = FakePreferencesDataStore()
        val session = BlockedSiteStore.sessionFingerprint("session-token")
        dataStore.updateData { preferences ->
            preferences.toMutablePreferences().apply {
                this[stringPreferencesKey("blocked_sites_json")] = "{not-json"
                this[stringPreferencesKey("blocked_sites_session")] = session
            }
        }

        assertEquals(emptyMap<String, String>(), BlockedSiteStore(dataStore).load(session))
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
