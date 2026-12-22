package com.example.accessibility_service.networking

import com.example.accessibility_service.blocking.BlockedSiteMatcher
import java.util.Locale
import org.json.JSONException
import org.json.JSONObject
import org.json.JSONTokener

data class BlockSiteCommand(
    val id: String,
    val domain: String,
    val reason: String,
)

/**
 * Parser for the backend's block command:
 * `{"type":"block_url","id":"<uuid>","domain":"example.com","reason":"..."}`.
 *
 * The backend sends the full active policy on every successful capture response. Unknown
 * command types, malformed UUIDs and invalid domains are ignored so a future backend command
 * type cannot break capture uploads. `reason` falls back to the documented default.
 */
internal object CaptureCommandInterpreter {
    const val DEFAULT_BLOCK_REASON = "Bu site engellendi"
    private const val BLOCK_URL_TYPE = "block_url"
    private val UUID_REGEX = Regex(
        "^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$",
    )

    fun parse(commands: List<RawCaptureCommand>): List<BlockSiteCommand> = buildList {
        for (command in commands) {
            parseOne(command.json)?.let(::add)
        }
    }

    private fun parseOne(rawJson: String): BlockSiteCommand? {
        val value = try {
            JSONTokener(rawJson).nextValue()
        } catch (_: JSONException) {
            return null
        }
        return (value as? JSONObject)?.let(::parseObject)
    }

    private fun parseObject(command: JSONObject): BlockSiteCommand? {
        // Exact, case-sensitive type match; unknown types are ignored.
        if (command.opt("type") as? String != BLOCK_URL_TYPE) return null
        val id = (command.opt("id") as? String)
            ?.trim()
            ?.takeIf { UUID_REGEX.matches(it) }
            ?.lowercase(Locale.ROOT)
            ?: return null
        val domain = (command.opt("domain") as? String)
            ?.let(BlockedSiteMatcher::canonicalDomain)
            ?: return null
        val reason = (command.opt("reason") as? String)
            ?.trim()
            ?.takeIf { it.isNotEmpty() }
            ?: DEFAULT_BLOCK_REASON
        return BlockSiteCommand(id = id, domain = domain, reason = reason)
    }
}
