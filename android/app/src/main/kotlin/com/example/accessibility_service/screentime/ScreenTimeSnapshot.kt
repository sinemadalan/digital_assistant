package com.example.accessibility_service.screentime

import java.time.Instant
import java.time.LocalDate
import java.time.ZoneId
import org.json.JSONArray
import org.json.JSONObject

/** Full daily totals. A large day uses multiple requests with the same measurement instant. */
internal class ScreenTimeSnapshot(private val json: JSONObject) {
    val day: LocalDate = LocalDate.parse(json.getString("day"))
    val zoneId: String = json.getString("timezone")
    private val apps = json.getJSONArray("apps")

    fun encode(): String = json.toString()

    fun requests(): Sequence<JSONObject> = sequence {
        if (apps.length() <= MAX_APPS) {
            yield(json)
        } else {
            for (start in 0 until apps.length() step MAX_APPS) {
                val batch = JSONArray()
                for (index in start until minOf(start + MAX_APPS, apps.length())) {
                    batch.put(apps.getJSONObject(index))
                }
                yield(envelope(day, zoneId, json.getString("measured_at"), batch))
            }
        }
    }

    companion object {
        private const val MAX_APPS = 500

        fun from(usage: DailyAppUsage, zone: ZoneId, label: (String) -> String): ScreenTimeSnapshot {
            val apps = JSONArray()
            for ((pkg, millis) in usage.foregroundMillisByPackage.toSortedMap()) {
                if (millis <= 0) continue
                val name = label(pkg)
                val end = name.offsetByCodePoints(0, minOf(255, name.codePointCount(0, name.length)))
                apps.put(JSONObject().put("package_name", pkg).put("app_label", name.substring(0, end))
                    .put("foreground_ms", millis.coerceAtMost(86_400_000L)))
            }
            val day = Instant.ofEpochMilli(usage.dayStartMs).atZone(zone).toLocalDate()
            return ScreenTimeSnapshot(envelope(day, zone.id, Instant.ofEpochMilli(usage.measuredAtMs).toString(), apps))
        }

        private fun envelope(day: LocalDate, zoneId: String, measuredAt: String, apps: JSONArray) =
            JSONObject().put("day", day.toString()).put("timezone", zoneId)
                .put("measured_at", measuredAt).put("apps", apps)
    }
}
