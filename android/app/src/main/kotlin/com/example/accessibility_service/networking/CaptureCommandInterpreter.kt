package com.example.accessibility_service.networking

import org.json.JSONException
import org.json.JSONObject
import org.json.JSONTokener

data class BlockSiteCommand(
    val url: String,
    val reason: String,
)

/**
 * Lenient parser for the server's capture-response commands.
 *
 * Mirrors the legacy Dart ContentSender contract: a plain URL string blocks that URL,
 * while an object may provide its URL under url/target_url/domain and its reason under
 * reason/block_reason/message. Objects without a URL are ignored.
 */
internal object CaptureCommandInterpreter {
    const val DEFAULT_BLOCK_REASON = "Sunucu tarafından engellendi"

    private val urlKeys = listOf("url", "target_url", "domain")
    private val reasonKeys = listOf("reason", "block_reason", "message")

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
        return when (value) {
            is JSONObject -> parseObject(value)
            is String -> value.trim().takeIf { it.isNotEmpty() }
                ?.let { BlockSiteCommand(it, DEFAULT_BLOCK_REASON) }
            else -> null
        }
    }

    private fun parseObject(command: JSONObject): BlockSiteCommand? {
        val url = firstPresentString(command, urlKeys) ?: return null
        if (url.isEmpty()) return null
        val reason = firstPresentString(command, reasonKeys) ?: DEFAULT_BLOCK_REASON
        return BlockSiteCommand(url, reason)
    }

    private fun firstPresentString(command: JSONObject, keys: List<String>): String? {
        for (key in keys) {
            if (!command.has(key) || command.isNull(key)) continue
            val value = command.opt(key)
            if (value == null || value == JSONObject.NULL) continue
            return value.toString()
        }
        return null
    }
}
