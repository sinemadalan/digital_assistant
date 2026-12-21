package com.example.accessibility_service.blocking

internal object BlockedSiteMatcher {
    fun normalizeUrl(rawUrl: String): String = rawUrl.trim()
        .lowercase()
        .removePrefix("https://")
        .removePrefix("http://")
        .removePrefix("www.")
        .trimEnd('/')

    fun extractHost(rawUrl: String): String {
        val norm = normalizeUrl(rawUrl)
        val host = norm.substringBefore('/').substringBefore('?')
        // Do not treat page titles or other non-domain strings as hosts.
        return if (host.contains('.')) host else ""
    }

    fun urlsMatch(urlA: String, urlB: String): Boolean {
        val normA = normalizeUrl(urlA)
        val normB = normalizeUrl(urlB)
        if (normA.isEmpty() || normB.isEmpty()) return false
        if (normA == normB) return true
        val hostA = extractHost(urlA)
        val hostB = extractHost(urlB)
        if (hostA.isNotEmpty() || hostB.isNotEmpty()) {
            // Both sides must resolve to the same host; prefix matching across hosts would let
            // example.com match example.com.evil.test.
            return hostA.isNotEmpty() && hostA == hostB
        }
        // Non-domain keys only match on a path-segment boundary, not arbitrary string prefixes.
        return normA.startsWith("$normB/") || normB.startsWith("$normA/")
    }

    /** Keys stored for a block command: the normalized URL and, when valid, its host. */
    fun keysFor(rawUrl: String): List<String> {
        val normalized = normalizeUrl(rawUrl)
        if (normalized.isEmpty()) return emptyList()
        val host = extractHost(rawUrl).ifEmpty { normalized }
        return listOf(host, normalized).distinct()
    }

    fun findReason(blockedSites: Map<String, String>, url: String): String? {
        val norm = normalizeUrl(url)
        if (norm.isEmpty()) return null
        blockedSites[norm]?.let { return it }
        val host = extractHost(url)
        if (host.isNotEmpty()) {
            blockedSites[host]?.let { return it }
        }
        for ((blockedKey, reason) in blockedSites) {
            if (urlsMatch(url, blockedKey)) return reason
        }
        return null
    }
}
