package com.example.accessibility_service.blocking

import java.net.URI
import java.util.Locale

internal object BlockedSiteMatcher {
    /**
     * Canonicalizes a plain hostname received in a `block_url` command. Schemes, paths, ports,
     * queries and fragments are rejected rather than silently reinterpreted.
     */
    fun canonicalDomain(raw: String): String? {
        val value = raw.trim().lowercase(Locale.ROOT).trimEnd('.')
        if (value.isEmpty() || value.length > MAX_DOMAIN_LENGTH) return null
        if (!value.contains('.')) return null
        if (value.startsWith('.') || value.contains("..")) return null
        val labels = value.split('.')
        if (labels.any { label ->
                label.isEmpty() ||
                    label.length > MAX_LABEL_LENGTH ||
                    label.startsWith('-') ||
                    label.endsWith('-') ||
                    label.any { it !in 'a'..'z' && it !in '0'..'9' && it != '-' }
            }
        ) return null
        // The backend rejects IP addresses and numeric public suffixes; reject them here too.
        if (labels.last().all { it in '0'..'9' }) return null
        return value
    }

    fun normalizeUrl(rawUrl: String): String {
        var value = rawUrl.trim().lowercase(Locale.ROOT)
        value = value.removePrefix("https://").removePrefix("http://")
        return value.trimEnd('/')
    }

    fun extractHost(rawUrl: String): String {
        val trimmed = rawUrl.trim()
        if (trimmed.isEmpty()) return ""
        val withScheme = if (trimmed.contains("://")) trimmed else "https://$trimmed"
        val parsedHost = try {
            URI(withScheme).host
        } catch (_: Exception) {
            null
        } ?: fallbackHost(trimmed)
        val normalized = parsedHost?.trim()?.lowercase(Locale.ROOT)?.trimEnd('.') ?: return ""
        // Do not treat page titles or other non-domain strings as hosts.
        return if (normalized.contains('.') && normalized.all { it in 'a'..'z' || it in '0'..'9' || it == '.' || it == '-' }) {
            normalized
        } else {
            ""
        }
    }

    private fun fallbackHost(rawUrl: String): String? {
        var value = rawUrl.substringBefore('?').substringBefore('#').substringBefore('/')
        if (value.contains('@')) value = value.substringAfterLast('@')
        value = value.substringBefore(':')
        return value.trim().takeIf { it.isNotEmpty() }
    }

    /** True when [host] is [blockedDomain] itself or a dot-boundary subdomain of it. */
    fun hostMatches(host: String, blockedDomain: String): Boolean {
        if (host.isEmpty() || blockedDomain.isEmpty()) return false
        return host == blockedDomain || host.endsWith(".$blockedDomain")
    }

    /** Directional match: is [urlA] covered by the rule/target [urlB]? */
    fun urlsMatch(urlA: String, urlB: String): Boolean {
        val normA = normalizeUrl(urlA)
        val normB = normalizeUrl(urlB)
        if (normA.isEmpty() || normB.isEmpty()) return false
        if (normA == normB) return true
        val hostA = extractHost(urlA)
        val hostB = extractHost(urlB)
        if (hostA.isNotEmpty() || hostB.isNotEmpty()) {
            // Both sides must resolve to hosts and the checked host must be the blocked host
            // itself or a dot-boundary subdomain (never example.com.evil.test or notexample.com).
            return hostA.isNotEmpty() && hostB.isNotEmpty() && hostMatches(hostA, hostB)
        }
        // Non-domain keys only match on a path-segment boundary, not arbitrary string prefixes.
        return normA.startsWith("$normB/") || normB.startsWith("$normA/")
    }

    /** Keys stored for a block command: the canonical host and, when valid, its normalized URL. */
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

    private const val MAX_DOMAIN_LENGTH = 253
    private const val MAX_LABEL_LENGTH = 63
}
