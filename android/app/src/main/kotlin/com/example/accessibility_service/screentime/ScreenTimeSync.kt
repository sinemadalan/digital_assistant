package com.example.accessibility_service.screentime

import com.example.accessibility_service.networking.ScreenTimeApiResult
import java.time.Clock
import java.time.LocalDate

internal data class ScreenTimeProgress(
    val lastSentDay: LocalDate? = null,
    // The last live snapshot of a day still needs a final measurement at midnight.
    val finalizeFrom: LocalDate? = null,
    val pending: ScreenTimeSnapshot? = null,
    val pendingFinal: Boolean = false,
)

internal enum class SyncOutcome { COMPLETE, RETRY }

internal class ScreenTimeSync(
    private val clock: Clock,
    private val readToday: suspend () -> DailyAppUsage?,
    private val readDay: suspend (Long, Long) -> DailyAppUsage?,
    private val label: (String) -> String,
    private val send: suspend (String, String) -> ScreenTimeApiResult,
    private val revoke: suspend (String) -> Unit,
    private val save: suspend (ScreenTimeProgress) -> Unit,
    private val log: (LocalDate, Int, ScreenTimeApiResult) -> Unit,
) {
    suspend fun run(token: String, initial: ScreenTimeProgress): SyncOutcome {
        val today = LocalDate.now(clock)
        val oldest = today.minusDays(7)
        var state = initial

        suspend fun transmit(snapshot: ScreenTimeSnapshot, final: Boolean): SyncOutcome? {
            if (snapshot !== state.pending) {
                state = state.copy(finalizeFrom = state.finalizeFrom ?: snapshot.day, pending = snapshot, pendingFinal = final)
                save(state)
            }
            var accepted = true
            for (request in snapshot.requests()) {
                val result = send(token, request.toString())
                log(snapshot.day, request.getJSONArray("apps").length(), result)
                when (result) {
                    is ScreenTimeApiResult.Success -> Unit
                    is ScreenTimeApiResult.Dropped -> {
                        accepted = false
                        break
                    }
                    ScreenTimeApiResult.Unauthorized -> {
                        revoke(token)
                        return SyncOutcome.COMPLETE
                    }
                    is ScreenTimeApiResult.Retryable, ScreenTimeApiResult.NetworkError,
                    ScreenTimeApiResult.Timeout -> return SyncOutcome.RETRY
                }
            }
            state = ScreenTimeProgress(
                lastSentDay = if (accepted) snapshot.day else state.lastSentDay,
                finalizeFrom = if (final) snapshot.day.plusDays(1) else snapshot.day,
            )
            save(state)
            return null
        }

        // Recollect queued measurements made with legacy device-local day boundaries.
        val pending = state.pending?.takeIf { it.zoneId == clock.zone.id }
        if (pending != null && pending.day in oldest..today) {
            transmit(pending, state.pendingFinal)?.let { return it }
        }

        var day = (state.finalizeFrom ?: state.lastSentDay ?: today).coerceIn(oldest, today)
        while (day < today) {
            val next = day.plusDays(1)
            val startMs = day.atStartOfDay(clock.zone).toInstant().toEpochMilli()
            val endMs = next.atStartOfDay(clock.zone).toInstant().toEpochMilli()
            val usage = readDay(startMs, endMs) ?: return SyncOutcome.COMPLETE
            transmit(ScreenTimeSnapshot.from(usage, clock.zone, label), final = true)?.let { return it }
            day = next
        }
        val usage = readToday() ?: return SyncOutcome.COMPLETE
        val snapshot = ScreenTimeSnapshot.from(usage, clock.zone, label)
        // Midnight or a time-zone change during collection: re-plan the days before advancing the cursor.
        if (snapshot.day != today) return SyncOutcome.RETRY
        if (pending?.day == today && pending.encode() == snapshot.encode()) return SyncOutcome.COMPLETE
        return transmit(snapshot, final = false) ?: SyncOutcome.COMPLETE
    }
}
