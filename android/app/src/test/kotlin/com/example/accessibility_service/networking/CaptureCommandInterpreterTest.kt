package com.example.accessibility_service.networking

import org.junit.Assert.assertEquals
import org.junit.Test

class CaptureCommandInterpreterTest {
    @Test
    fun parsesProposedBlockUrlCommandAndAppliesDefaultReason() {
        val commands = listOf(
            RawCaptureCommand(
                """{"type":"block_url","id":"11111111-1111-4111-8111-111111111111","domain":"example.com","reason":"Gambling"}""",
            ),
            RawCaptureCommand(
                """{"type":"block_url","id":"AAAAAAAA-AAAA-4AAA-8AAA-AAAAAAAAAAAA","domain":"WWW.Example.COM."}""",
            ),
            RawCaptureCommand(
                """{"type":"block_url","id":"22222222-2222-4222-8222-222222222222","domain":"news.example","reason":"   "}""",
            ),
            RawCaptureCommand(
                """{"type":"block_url","id":"33333333-3333-4333-8333-333333333333","domain":"xn--bcher-kva.example","reason":null}""",
            ),
        )

        assertEquals(
            listOf(
                BlockSiteCommand("11111111-1111-4111-8111-111111111111", "example.com", "Gambling"),
                BlockSiteCommand("aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa", "www.example.com", "Bu site engellendi"),
                BlockSiteCommand("22222222-2222-4222-8222-222222222222", "news.example", "Bu site engellendi"),
                BlockSiteCommand("33333333-3333-4333-8333-333333333333", "xn--bcher-kva.example", "Bu site engellendi"),
            ),
            CaptureCommandInterpreter.parse(commands),
        )
    }

    @Test
    fun ignoresUnknownTypesLegacyShapesAndMalformedCommands() {
        val commands = listOf(
            RawCaptureCommand("\"https://plain.example/\""),
            RawCaptureCommand("""{"url":"https://legacy.example","reason":"Legacy"}"""),
            RawCaptureCommand("""{"type":"block","id":"11111111-1111-4111-8111-111111111111","domain":"example.com"}"""),
            RawCaptureCommand("""{"type":"BLOCK_URL","id":"11111111-1111-4111-8111-111111111111","domain":"example.com"}"""),
            RawCaptureCommand("""{"type":"block_url","domain":"example.com"}"""),
            RawCaptureCommand("""{"type":"block_url","id":"not-a-uuid","domain":"example.com"}"""),
            RawCaptureCommand("""{"type":"block_url","id":"11111111-1111-4111-8111-111111111111","domain":"https://example.com/path"}"""),
            RawCaptureCommand("""{"type":"block_url","id":"11111111-1111-4111-8111-111111111111","domain":"example.com:443"}"""),
            RawCaptureCommand("""{"type":"block_url","id":"11111111-1111-4111-8111-111111111111","domain":"localhost"}"""),
            RawCaptureCommand("""{"type":"block_url","id":"11111111-1111-4111-8111-111111111111","domain":"127.0.0.1"}"""),
            RawCaptureCommand("null"),
            RawCaptureCommand("42"),
            RawCaptureCommand("[1,2]"),
            RawCaptureCommand("{not-json"),
        )

        assertEquals(emptyList<BlockSiteCommand>(), CaptureCommandInterpreter.parse(commands))
    }
}
