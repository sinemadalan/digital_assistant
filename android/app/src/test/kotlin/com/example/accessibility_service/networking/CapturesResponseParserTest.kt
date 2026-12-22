package com.example.accessibility_service.networking

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertThrows
import org.junit.Test

class CapturesResponseParserTest {
    @Test
    fun parsesValidSuccessConfigAndEmptyCommands() {
        val response = CapturesResponseParser.parse(validResponse(), sentEventCount = 1)

        assertEquals(1, response.accepted)
        assertEquals(0, response.skipped)
        assertEquals(30, response.config.batchSize)
        assertEquals(20, response.config.flushSeconds)
        assertEquals(emptyList<RawCaptureCommand>(), response.commands)
    }

    @Test
    fun parsesFullyAccountedBatches() {
        assertEquals(30, CapturesResponseParser.parse(validResponse(30, 0), 30).accepted)
        assertEquals(2, CapturesResponseParser.parse(validResponse(28, 2), 30).skipped)
        assertEquals(30, CapturesResponseParser.parse(validResponse(0, 30), 30).skipped)
        assertEquals(1, CapturesResponseParser.parse(validResponse(1, 0), 1).accepted)
    }

    @Test
    fun preservesCommandsAsRawJsonForTheInterpreter() {
        val response = CapturesResponseParser.parse(
            validResponse(commands = "[{\"type\":\"noop\"}, \"later\"]"),
            sentEventCount = 1,
        )

        assertEquals(listOf("{\"type\":\"noop\"}", "\"later\""), response.commands?.map { it.json })
    }

    @Test
    fun parsesDuplicatesAndLiveContractResponseWithFullSnapshot() {
        val json = """
            {
              "accepted": 3,
              "skipped": 2,
              "duplicates": 1,
              "skippedEvents": [
                {"index": 1, "eventId": null, "reason": "invalid_event_id"},
                {"index": 3, "eventId": "7065112e-6284-465e-94d0-5154384a939f", "reason": "invalid_event"}
              ],
              "config": {"batch_size": 30, "flush_seconds": 20},
              "commands": [
                {"type": "block_url", "id": "d5dcd196-42c2-4a6b-ab79-13f578e9c931", "domain": "example.com"},
                {"type": "block_url", "id": "2e4a788d-ec1c-4ec9-b0be-42c62f05fd53", "domain": "other.com", "reason": "İdev"}
              ]
            }
        """.trimIndent()

        val response = CapturesResponseParser.parse(json, sentEventCount = 5)

        assertEquals(3, response.accepted)
        assertEquals(2, response.skipped)
        assertEquals(1, response.duplicates)
        val commands = response.commands ?: error("Expected commands snapshot")
        assertEquals(2, commands.size)
        assertEquals("example.com", org.json.JSONObject(commands[0].json).getString("domain"))
        assertEquals("other.com", org.json.JSONObject(commands[1].json).getString("domain"))
    }

    @Test
    fun missingNullOrNonArrayCommandsPreserveExistingPolicyWithoutRejectingAcknowledgement() {
        val config = """{"batch_size":30,"flush_seconds":20}"""
        val cases = listOf(
            """{"accepted":1,"skipped":0,"config":$config}""",
            """{"accepted":1,"skipped":0,"config":$config,"commands":null}""",
            """{"accepted":1,"skipped":0,"config":$config,"commands":{}}""",
            """{"accepted":1,"skipped":0,"config":$config,"commands":"not-an-array"}""",
        )

        for (json in cases) {
            val response = CapturesResponseParser.parse(json, sentEventCount = 1)
            assertEquals(1, response.accepted)
            assertNull(response.commands)
        }
    }

    @Test
    fun parsesOptionalServerAlertWhenPresent() {
        val json = """
            {
              "accepted": 1,
              "skipped": 0,
              "config": {"batch_size": 30, "flush_seconds": 20},
              "commands": [],
              "alert": {
                "title": "Suspicious Activity",
                "message": "Potential credential prompt detected.",
                "alert_type": "SECURITY_WARNING",
                "metadata": {
                  "confidence": "0.98",
                  "category": "phishing"
                }
              }
            }
        """.trimIndent()

        val response = CapturesResponseParser.parse(json, sentEventCount = 1)
        val alert = response.alert

        org.junit.Assert.assertNotNull(alert)
        assertEquals("Suspicious Activity", alert?.title)
        assertEquals("Potential credential prompt detected.", alert?.message)
        assertEquals("SECURITY_WARNING", alert?.alertType)
        assertEquals("0.98", alert?.metadata?.get("confidence"))
        assertEquals("phishing", alert?.metadata?.get("category"))
    }

    @Test
    fun parsesAlertWithFallbackDefaults() {
        val json = """
            {
              "accepted": 1,
              "skipped": 0,
              "config": {"batch_size": 30, "flush_seconds": 20},
              "commands": [],
              "alert": {
                "type": "MALWARE_RISK",
                "description": "App displays suspicious overlay"
              }
            }
        """.trimIndent()

        val response = CapturesResponseParser.parse(json, sentEventCount = 1)
        val alert = response.alert

        org.junit.Assert.assertNotNull(alert)
        assertEquals("MALWARE_RISK", alert?.title)
        assertEquals("App displays suspicious overlay", alert?.message)
        assertEquals("MALWARE_RISK", alert?.alertType)
        assertEquals(emptyMap<String, String>(), alert?.metadata)
    }

    @Test
    fun parsesResponseWithoutAlertAsNull() {
        val response = CapturesResponseParser.parse(validResponse(), sentEventCount = 1)
        org.junit.Assert.assertNull(response.alert)
    }

    @Test
    fun rejectsMissingOrNonIntegerCounts() {
        assertInvalid("""{"skipped":0,"config":{"batch_size":30,"flush_seconds":20},"commands":[]}""")
        assertInvalid("""{"accepted":0,"config":{"batch_size":30,"flush_seconds":20},"commands":[]}""")
        assertInvalid("""{"accepted":1.5,"skipped":0,"config":{"batch_size":30,"flush_seconds":20},"commands":[]}""")
    }

    @Test
    fun rejectsNegativeCounts() {
        assertInvalid(validResponse(accepted = -1))
    }

    @Test
    fun acceptsPartialAndAllSkippedCountsButRejectsUnaccountedTotals() {
        val partial = CapturesResponseParser.parse(validResponse(accepted = 29, skipped = 1), 30)
        assertEquals(29, partial.accepted)
        assertEquals(1, partial.skipped)

        val allSkipped = CapturesResponseParser.parse(validResponse(accepted = 0, skipped = 30), 30)
        assertEquals(0, allSkipped.accepted)
        assertEquals(30, allSkipped.skipped)

        // accepted + skipped must equal the submitted element count on every HTTP 200.
        assertInvalid(validResponse(accepted = 29, skipped = 0), sentCount = 30)
        assertInvalid(validResponse(accepted = 31, skipped = 0), sentCount = 30)
        assertInvalid(validResponse(accepted = 0, skipped = 0), sentCount = 1)
    }

    @Test
    fun rejectsMissingOrMalformedRequiredConfig() {
        assertInvalid("""{"accepted":1,"skipped":0,"commands":[]}""")
        assertInvalid("""{"accepted":1,"skipped":0,"config":{"batch_size":"30","flush_seconds":20},"commands":[]}""")
    }

    @Test
    fun rejectsMalformedJsonAndHtml() {
        assertInvalid("{not-json")
        assertInvalid("<html>ok</html>")
    }

    private fun assertInvalid(body: String, sentCount: Int = 1) {
        assertThrows(InvalidCapturesResponseException::class.java) {
            CapturesResponseParser.parse(body, sentCount)
        }
    }
}
