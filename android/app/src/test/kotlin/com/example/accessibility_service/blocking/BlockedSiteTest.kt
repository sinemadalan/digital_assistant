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
        assertEquals(listOf("www.example.com", "www.example.com/gambling/?x=1"), keys)

        val blocked = keys.associateWith { "Gambling" }
        assertEquals("Gambling", BlockedSiteMatcher.findReason(blocked, "https://www.example.com/other"))
        assertEquals("Gambling", BlockedSiteMatcher.findReason(blocked, "https://WWW.example.com/gambling/?x=1"))
        assertNull(BlockedSiteMatcher.findReason(blocked, "https://unrelated.example/"))
        assertNull(BlockedSiteMatcher.findReason(blocked, "https://www.example.com.evil.test/"))
        assertNull(BlockedSiteMatcher.findReason(blocked, "https://notwww.example.com/"))
        // Blocking www.example.com must not block the parent host example.com.
        assertNull(BlockedSiteMatcher.findReason(blocked, "https://example.com/"))
    }

    @Test
    fun blockedDomainMatchesHostAndDotBoundarySubdomainsOnly() {
        val blocked = mapOf("example.com" to "Gambling")
        assertEquals("Gambling", BlockedSiteMatcher.findReason(blocked, "https://example.com/path"))
        assertEquals("Gambling", BlockedSiteMatcher.findReason(blocked, "https://www.example.com/path"))
        assertEquals("Gambling", BlockedSiteMatcher.findReason(blocked, "https://a.b.example.com:8443/path?x=1"))
        assertNull(BlockedSiteMatcher.findReason(blocked, "https://notexample.com/"))
        assertNull(BlockedSiteMatcher.findReason(blocked, "https://example.com.evil.test/"))
        assertNull(BlockedSiteMatcher.findReason(blocked, "https://example.org/"))
        assertTrue(BlockedSiteMatcher.hostMatches("www.example.com", "example.com"))
        assertFalse(BlockedSiteMatcher.hostMatches("notexample.com", "example.com"))
    }

    @Test
    fun canonicalDomainRejectsSchemesPortsPathsAndInvalidLabels() {
        assertEquals("example.com", BlockedSiteMatcher.canonicalDomain(" Example.COM. "))
        assertEquals("sub.example.com", BlockedSiteMatcher.canonicalDomain("sub.example.com"))
        assertNull(BlockedSiteMatcher.canonicalDomain(""))
        assertNull(BlockedSiteMatcher.canonicalDomain("localhost"))
        assertNull(BlockedSiteMatcher.canonicalDomain("https://example.com"))
        assertNull(BlockedSiteMatcher.canonicalDomain("example.com/path"))
        assertNull(BlockedSiteMatcher.canonicalDomain("example.com:443"))
        assertNull(BlockedSiteMatcher.canonicalDomain("example..com"))
        assertNull(BlockedSiteMatcher.canonicalDomain("-example.com"))
        assertNull(BlockedSiteMatcher.canonicalDomain("127.0.0.1"))
        assertNull(BlockedSiteMatcher.canonicalDomain("example.123"))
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
    fun storeReplacesSnapshotAndEmptySnapshotClearsPersistedRules() = runTest {
        val dataStore = FakePreferencesDataStore()
        val session = BlockedSiteStore.sessionFingerprint("session-token")
        val store = BlockedSiteStore(dataStore)
        store.save(mapOf("example.com" to "Gambling", "other.com" to "Drugs"), session)

        // A snapshot omitting a domain removes that domain from persisted storage.
        store.save(mapOf("other.com" to "Updated"), session)
        assertEquals(
            mapOf("other.com" to "Updated"),
            BlockedSiteStore(dataStore).load(session),
        )

        // An explicit empty snapshot clears all persisted rules.
        store.save(emptyMap(), session)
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
