package com.example.accessibility_service.screenshot

import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.test.runTest
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.rules.TemporaryFolder
import java.io.ByteArrayInputStream
import java.io.ByteArrayOutputStream
import java.io.File
import java.io.InputStream
import java.io.OutputStream
import java.net.HttpURLConnection
import java.net.URL
import java.nio.charset.StandardCharsets

class ScreenshotApiClientTest {

    @get:Rule
    val tempFolder = TemporaryFolder()

    @Test
    fun successfulUploadSendsCorrectMultipartData() = runTest {
        val connection = RecordingConnection(201)
        val client = MultipartScreenshotApiClient(
            ioDispatcher = Dispatchers.Unconfined,
            connectionFactory = { connection }
        )

        val eventId = "11111111-1111-4111-8111-111111111111"
        val testFile = tempFolder.newFile("com.example.app_1797926400000_$eventId.jpg").apply {
            writeBytes("fake-jpeg-data".toByteArray())
        }
        val queuedScreenshot = QueuedScreenshot("id_123", testFile, "com.example.app", eventId)
        assertEquals("com.example.app_1797926400000_$eventId.jpg", queuedScreenshot.uploadFileName)

        val result = client.uploadScreenshot("secret-token", queuedScreenshot)

        assertEquals(ScreenshotUploadResult.Success, result)
        assertEquals("POST", connection.requestMethod)
        assertEquals("Bearer secret-token", connection.getRequestProperty("Authorization"))
        assertTrue(connection.getRequestProperty("Content-Type").startsWith("multipart/form-data; boundary=Boundary-"))
        
        val writtenBody = connection.written.toString(StandardCharsets.UTF_8.name())
        assertTrue(writtenBody.contains("name=\"packageName\""))
        assertTrue(writtenBody.contains("com.example.app"))
        assertTrue(writtenBody.contains("name=\"eventId\""))
        assertTrue(writtenBody.contains(eventId))
        assertFalse(writtenBody.contains("name=\"package_name\""))
        assertTrue(writtenBody.contains("name=\"screenshot\"; filename=\"com.example.app_1797926400000_$eventId.jpg\""))
        assertTrue(writtenBody.contains("Content-Type: image/jpeg"))
        assertTrue(writtenBody.contains("fake-jpeg-data"))
        
        assertTrue(connection.outputClosed)
        assertTrue(connection.disconnected)
    }

    @Test
    fun legacyQueuedFileStillUploadsWithContractFilenameAndStableEventId() = runTest {
        val connection = RecordingConnection(201)
        val client = MultipartScreenshotApiClient(
            ioDispatcher = Dispatchers.Unconfined,
            connectionFactory = { connection },
        )
        val eventId = "22222222-2222-4222-8222-222222222222"
        val testFile = tempFolder.newFile("legacy.jpg").apply { writeBytes("jpeg".toByteArray()) }
        val queuedScreenshot = QueuedScreenshot(
            id = "legacy",
            file = testFile,
            packageName = "com.android.chrome",
            eventId = eventId,
            capturedAtMillis = 1797926400123L,
        )

        val result = client.uploadScreenshot("secret-token", queuedScreenshot)

        assertEquals(ScreenshotUploadResult.Success, result)
        val writtenBody = connection.written.toString(StandardCharsets.UTF_8.name())
        assertTrue(writtenBody.contains("name=\"eventId\""))
        assertTrue(writtenBody.contains(eventId))
        assertTrue(
            writtenBody.contains(
                "name=\"screenshot\"; filename=\"com.android.chrome_1797926400123_$eventId.jpg\"",
            ),
        )
    }

    @Test
    fun unauthorizedReturnsUnauthorizedResult() = runTest {
        val connection = RecordingConnection(401)
        val client = MultipartScreenshotApiClient(
            ioDispatcher = Dispatchers.Unconfined,
            connectionFactory = { connection }
        )
        val testFile = tempFolder.newFile("test_screenshot.jpg")
        
        val result = client.uploadScreenshot("token", QueuedScreenshot("id1", testFile, "pkg"))
        
        assertEquals(ScreenshotUploadResult.Unauthorized, result)
        assertTrue(connection.disconnected)
    }

    @Test
    fun notFoundReturnsNotFoundResult() = runTest {
        val connection = RecordingConnection(404)
        val client = MultipartScreenshotApiClient(
            ioDispatcher = Dispatchers.Unconfined,
            connectionFactory = { connection }
        )
        val testFile = tempFolder.newFile("test_screenshot.jpg")
        
        val result = client.uploadScreenshot("token", QueuedScreenshot("id1", testFile, "pkg"))
        
        assertEquals(ScreenshotUploadResult.NotFound, result)
        assertTrue(connection.disconnected)
    }

    @Test
    fun serverErrorReturnsServerErrorResult() = runTest {
        val connection = RecordingConnection(502)
        val client = MultipartScreenshotApiClient(
            ioDispatcher = Dispatchers.Unconfined,
            connectionFactory = { connection }
        )
        val testFile = tempFolder.newFile("test_screenshot.jpg")
        
        val result = client.uploadScreenshot("token", QueuedScreenshot("id1", testFile, "pkg"))
        
        assertEquals(ScreenshotUploadResult.ServerError(502), result)
        assertTrue(connection.disconnected)
    }

    @Test
    fun mapsContractErrorStatusesToDistinctResults() = runTest {
        val cases = listOf(
            400 to ScreenshotUploadResult.BadRequest,
            403 to ScreenshotUploadResult.Forbidden,
            405 to ScreenshotUploadResult.OtherHttpError(405),
            413 to ScreenshotUploadResult.TooLarge,
            422 to ScreenshotUploadResult.Unprocessable,
            429 to ScreenshotUploadResult.RateLimited,
            503 to ScreenshotUploadResult.ServerError(503),
        )
        val testFile = tempFolder.newFile("test_screenshot.jpg")

        for ((status, expected) in cases) {
            val connection = RecordingConnection(status)
            val client = MultipartScreenshotApiClient(
                ioDispatcher = Dispatchers.Unconfined,
                connectionFactory = { connection },
            )
            val result = client.uploadScreenshot("token", QueuedScreenshot("id1", testFile, "pkg"))
            assertEquals(expected, result)
            assertTrue(connection.disconnected)
        }
    }
}

private class RecordingConnection(
    private val code: Int
) : HttpURLConnection(URL("https://example.invalid/v1/captures/screenshot")) {
    val written = ByteArrayOutputStream()
    var outputClosed = false
    var disconnected = false

    override fun connect() = Unit

    override fun disconnect() {
        disconnected = true
    }

    override fun usingProxy(): Boolean = false

    override fun getResponseCode(): Int = code

    override fun getInputStream(): InputStream = ByteArrayInputStream(ByteArray(0))

    override fun getErrorStream(): InputStream = ByteArrayInputStream(ByteArray(0))

    override fun getOutputStream(): OutputStream = object : OutputStream() {
        override fun write(value: Int) {
            written.write(value)
        }

        override fun write(bytes: ByteArray, offset: Int, length: Int) {
            written.write(bytes, offset, length)
        }

        override fun close() {
            outputClosed = true
        }
    }
}
