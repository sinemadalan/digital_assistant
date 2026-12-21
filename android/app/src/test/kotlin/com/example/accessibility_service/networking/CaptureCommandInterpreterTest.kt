package com.example.accessibility_service.networking

import org.junit.Assert.assertEquals
import org.junit.Test

class CaptureCommandInterpreterTest {
    @Test
    fun parsesObjectUrlAndReasonWithDartCompatibleFallbacks() {
        val commands = listOf(
            RawCaptureCommand("{\"url\":\"https://a.example\",\"reason\":\"Drugs\"}"),
            RawCaptureCommand("{\"target_url\":\"https://b.example\",\"block_reason\":\"Gambling\"}"),
            RawCaptureCommand("{\"domain\":\"c.example\",\"message\":\"Fraud\"}"),
            RawCaptureCommand("{\"url\":\"https://d.example\"}"),
        )

        assertEquals(
            listOf(
                BlockSiteCommand("https://a.example", "Drugs"),
                BlockSiteCommand("https://b.example", "Gambling"),
                BlockSiteCommand("c.example", "Fraud"),
                BlockSiteCommand("https://d.example", "Sunucu tarafından engellendi"),
            ),
            CaptureCommandInterpreter.parse(commands),
        )
    }

    @Test
    fun nullUrlFallsThroughToNextUrlKeyAndEmptyUrlIsIgnored() {
        val commands = listOf(
            RawCaptureCommand("{\"url\":null,\"target_url\":\"https://fallback.example\",\"reason\":null,\"message\":\"Fallback reason\"}"),
            RawCaptureCommand("{\"url\":\"\"}"),
            RawCaptureCommand("{\"type\":\"block\",\"reason\":\"No URL\"}"),
        )

        assertEquals(
            listOf(BlockSiteCommand("https://fallback.example", "Fallback reason")),
            CaptureCommandInterpreter.parse(commands),
        )
    }

    @Test
    fun plainStringCommandsAreTrimmedAndBlankStringsAreIgnored() {
        val commands = listOf(
            RawCaptureCommand("\"  https://plain.example/path  \""),
            RawCaptureCommand("\"   \""),
        )

        assertEquals(
            listOf(BlockSiteCommand("https://plain.example/path", "Sunucu tarafından engellendi")),
            CaptureCommandInterpreter.parse(commands),
        )
    }

    @Test
    fun ignoresNonBlockingJsonValuesAndMalformedCommands() {
        val commands = listOf(
            RawCaptureCommand("null"),
            RawCaptureCommand("42"),
            RawCaptureCommand("[1,2]"),
            RawCaptureCommand("{\"url\":\"https://still.example\",\"reason\":\"\"}"),
        )

        assertEquals(
            listOf(BlockSiteCommand("https://still.example", "")),
            CaptureCommandInterpreter.parse(commands),
        )
    }
}
