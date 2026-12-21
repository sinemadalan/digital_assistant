package com.example.accessibility_service

import android.accessibilityservice.AccessibilityServiceInfo
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.provider.Settings
import android.util.Log
import android.view.accessibility.AccessibilityManager
import androidx.lifecycle.lifecycleScope
import com.example.accessibility_service.blocking.BlockedSiteStore
import com.example.accessibility_service.deviceapps.DeviceAppsSyncWorker
import com.example.accessibility_service.limits.AppLimitsRuntime
import com.example.accessibility_service.screentime.ScreenTimeReader
import com.example.accessibility_service.screentime.ScreenTimeSyncWorker
import com.example.accessibility_service.upload.DataStoreUploadQuarantineStore
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.IOException
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.collectLatest
import kotlinx.coroutines.flow.flowOn
import kotlinx.coroutines.flow.retryWhen
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

class MainActivity : FlutterActivity() {
    private val EVENT_CHANNEL_STATUS = "com.your.package/accessibility_status"
    private val METHOD_CHANNEL_COMMANDS = "com.your.package/accessibility_commands"

    private val EVENT_CHANNEL = "com.gida.app/accessibility_events"
    private val METHOD_CHANNEL = "com.gida.app/accessibility_control"

    private val AUTH_EVENT_CHANNEL = "com.your.package/auth_status"
    private val nativeTokenStore by lazy { NativeTokenStore(applicationContext) }
    private val screenTimeReader by lazy { ScreenTimeReader(applicationContext) }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        registerScreenTimeChannel(flutterEngine)
        registerUsageLimitsChannel(flutterEngine)
        AppLimitsRuntime.get(applicationContext).requestRefresh()
        lifecycleScope.launch { scheduleDeviceDataSync() }

        EventChannel(flutterEngine.dartExecutor.binaryMessenger, EVENT_CHANNEL).setStreamHandler(
            object : EventChannel.StreamHandler {
                override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                    CaptureAccessibilityService.eventSink = events
                }

                override fun onCancel(arguments: Any?) {
                    CaptureAccessibilityService.eventSink = null
                }
            }
        )

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, METHOD_CHANNEL).setMethodCallHandler { call, result ->
            when (call.method) {
                "isServiceEnabled" -> {
                    result.success(isAccessibilityServiceEnabled())
                }

                "openAccessibilitySettings" -> {
                    openAccessibilitySettings();
                    result.success(null)
                }

                "blockSite" -> {
                    val url = call.argument<String>("url") ?: ""
                    val reason = call.argument<String>("reason") ?: "Zararlı içerik tespit edildi"
                    val blockedImmediately = CaptureAccessibilityService.activeService?.handleBlockCommand(url, reason) ?: false
                    result.success(blockedImmediately)
                }

                "clearBlacklist" -> {
                    CaptureAccessibilityService.activeService?.clearLocalBlacklist()
                    result.success(true)
                }

                "getAuthInfo" -> {
                    getAuthInfo(result)
                }

                "saveAuthInfo" -> {

                    installFreshEnrollInfo(call, result);
                }

                "clearAuthInfo" -> {
                    clearAuthInfo(result)
                }
            }
        }

        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "com.gida.app/external_links",
        ).setMethodCallHandler { call, result ->
            if (call.method != "openUrl") {
                result.notImplemented()
                return@setMethodCallHandler
            }
            val value = call.argument<String>("url")
            val uri = value?.let { Uri.parse(it) }
            if (uri == null ||
                uri.scheme !in setOf("https", "http") ||
                uri.host.isNullOrBlank()
            ) {
                result.error("INVALID_URL", "A valid web address is required.", null)
                return@setMethodCallHandler
            }
            try {
                startActivity(Intent(Intent.ACTION_VIEW, uri))
                result.success(null)
            } catch (_: Exception) {
                result.error("URL_OPEN_FAILED", "Unable to open this link.", null)
            }
        }

        // 1. EventChannel: Stream the status from Android to Flutter
        EventChannel(flutterEngine.dartExecutor.binaryMessenger, EVENT_CHANNEL_STATUS)
            .setStreamHandler(object : EventChannel.StreamHandler {
                private var job: Job? = null

                override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                    // When Flutter starts listening, observe the StateFlow
                    job = lifecycleScope.launch {
                        AccessibilityState.isServiceRunning.collect { isRunning ->
                            events?.success(isRunning)
                        }
                    }
                }

                override fun onCancel(arguments: Any?) {
                    job?.cancel()
                }
            })

        EventChannel(flutterEngine.dartExecutor.binaryMessenger, AUTH_EVENT_CHANNEL)
            .setStreamHandler(object : EventChannel.StreamHandler {
                private var job: Job? = null
                override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                    job = lifecycleScope.launch {
                        try {
                            nativeTokenStore.reauthenticationChanges.collect { events?.success(it) }
                        } catch (error: kotlinx.coroutines.CancellationException) {
                            throw error
                        } catch (_: Exception) {
                            events?.error("AUTH_STORAGE_ERROR", "Unable to read enrollment status.", null)
                        }
                    }
                }

                override fun onCancel(arguments: Any?) {
                    job?.cancel(); job = null
                }
            })

        // 2. MethodChannel: Receive commands from Flutter to Android
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, METHOD_CHANNEL_COMMANDS)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "setPaused" -> {
                        val pause = call.argument<Boolean>("pause") ?: false
                        AccessibilityState.setPaused(pause)
                        result.success(null)
                    }
                    "openSettings" -> {
                        openAccessibilitySettings()
                        result.success(null)
                    }

                    "setAuthInfo" -> {
                        syncEnrollInfo(call, result);
                    }

                    "installFreshAuthInfo" -> {
                        installFreshEnrollInfo(call, result);
                    }

                    "isReauthenticationRequired" -> {
                        lifecycleScope.launch {
                            try {
                                result.success(nativeTokenStore.isReauthenticationRequired())
                            } catch (e: Exception) {
                                result.error(
                                    "TOKEN_STORAGE_ERROR",
                                    "Unable to read the native authentication state.",
                                    null,
                                )
                            }
                        }
                    }
                    "getAuthInfo" -> {
                        getAuthInfo(result)
                    }
                    "clearAuthInfo" -> {
                        clearAuthInfo(result);
                    }

                    "testLocalNotification" -> {
                        try {
                            val manager = com.example.accessibility_service.notification.AppNotificationManager.getInstance(applicationContext)
                            val posted = manager.notify(
                                com.example.accessibility_service.notification.AppNotification(
                                    id = manager.nextNotificationId(),
                                    type = com.example.accessibility_service.notification.NotificationType.CLASSIFICATION_ALERT,
                                    title = "Test Notification",
                                    message = "Hello notification",
                                    onlyAlertOnce = true,
                                )
                            )
                            result.success(posted)
                        } catch (e: Exception) {
                            result.error("NOTIFICATION_ERROR", "Failed to send test notification: ${e.message}", null)
                        }
                    }

                    "notificationAvailability" -> {
                        val manager = com.example.accessibility_service.notification.AppNotificationManager.getInstance(applicationContext)
                        val availability = manager.availability(
                            com.example.accessibility_service.notification.NotificationType.CLASSIFICATION_ALERT,
                        )
                        if (availability == com.example.accessibility_service.notification.NotificationAvailability.READY) {
                            CaptureAccessibilityService.notifyNotificationPermissionAvailable()
                        }
                        result.success(availability.wireValue)
                    }

                    "requestNotificationPermission" -> requestNotificationPermission(result)
                    else -> result.notImplemented()
                }
            }
    }


    private fun registerScreenTimeChannel(flutterEngine: FlutterEngine) {
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "com.gida.app/screen_time")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "getTodayUsage", "getTodayUsageDurations" -> lifecycleScope.launch {
                        try {
                            val usage = screenTimeReader.readToday()
                            if (call.method == "getTodayUsageDurations") {
                                result.success(usage?.foregroundMillisByPackage)
                                return@launch
                            }
                            val apps = usage?.let {
                                withContext(Dispatchers.IO) {
                                    it.foregroundMillisByPackage.map { (packageName, durationMs) ->
                                        val presentation = screenTimeReader.appPresentation(packageName)
                                        mapOf(
                                            "packageName" to packageName,
                                            "appName" to presentation.label,
                                            "durationMs" to durationMs,
                                            "iconPng" to presentation.iconPng,
                                        )
                                    }
                                }
                            }
                            result.success(apps)
                        } catch (error: CancellationException) {
                            throw error
                        } catch (_: SecurityException) {
                            result.success(null)
                        } catch (_: Exception) {
                            result.error("USAGE_READ_FAILED", "Unable to read app usage.", null)
                        }
                    }
                    "openUsageAccessSettings" -> {
                        try {
                            startActivity(Intent(Settings.ACTION_USAGE_ACCESS_SETTINGS))
                            result.success(null)
                        } catch (_: Exception) {
                            result.error("USAGE_SETTINGS_FAILED", "Unable to open usage access settings.", null)
                        }
                    }
                    "refreshUsageLimits" -> {
                        AppLimitsRuntime.get(applicationContext).requestRefresh()
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            }
    }

    private fun registerUsageLimitsChannel(flutterEngine: FlutterEngine) {
        EventChannel(flutterEngine.dartExecutor.binaryMessenger, "com.gida.app/usage_limits")
            .setStreamHandler(object : EventChannel.StreamHandler {
                private var limitsJob: Job? = null

                override fun onListen(arguments: Any?, events: EventChannel.EventSink) {
                    limitsJob?.cancel()
                    val runtime = AppLimitsRuntime.get(applicationContext)
                    runtime.requestRefresh()
                    limitsJob = lifecycleScope.launch {
                        try {
                            runtime.limitSnapshots
                                .flowOn(Dispatchers.IO)
                                .retryWhen { error, _ ->
                                    if (error !is IOException) return@retryWhen false
                                    events.error("LIMITS_READ_FAILED", "Unable to read app limits.", null)
                                    delay(15_000L)
                                    true
                                }
                                .collectLatest { snapshot ->
                                    val apps = withContext(Dispatchers.IO) {
                                        snapshot?.limits?.values?.filter { it.enabled }?.map { limit ->
                                            val presentation = screenTimeReader.appPresentation(limit.packageName)
                                            val name = presentation.label.takeUnless { it == limit.packageName || it.isBlank() }
                                                ?: limit.appLabel?.takeIf { it.isNotBlank() } ?: limit.packageName
                                            mapOf(
                                                "packageName" to limit.packageName,
                                                "appName" to name,
                                                "dailyLimitMs" to limit.dailyLimitMs,
                                                "iconPng" to presentation.iconPng,
                                            )
                                        }
                                    }
                                    events.success(apps)
                                }
                        } catch (error: CancellationException) {
                            throw error
                        } catch (_: Exception) {
                            events.error("LIMITS_READ_FAILED", "Unable to read app limits.", null)
                            events.endOfStream()
                        }
                    }
                }

                override fun onCancel(arguments: Any?) {
                    limitsJob?.cancel()
                    limitsJob = null
                }
            })
    }

    private fun getAuthInfo(result: MethodChannel.Result) {
        lifecycleScope.launch {
            try {
                val map = mapOf(
                    "token" to nativeTokenStore.getToken(),
                    "device_id" to nativeTokenStore.getDeviceId(),
                    "device_name" to nativeTokenStore.getDeviceName(),
                    "server_url" to nativeTokenStore.getServerUrl()
                )
                result.success(map)

            } catch (e: Exception) {
                result.error(
                    "TOKEN_STORAGE_ERROR",
                    "Unable to retrieve auth info",
                    null,
                )
                return@launch
            }
        }
    }

    private suspend fun clearWebsiteBlacklist() {
        try {
            // Clear persisted website blocks even when the accessibility service is not running.
            BlockedSiteStore(applicationContext).clear()
            CaptureAccessibilityService.activeService?.clearLocalBlacklist()
        } catch (error: CancellationException) {
            throw error
        } catch (error: Exception) {
            Log.w("MainActivity", "Unable to clear website blacklist: ${error.javaClass.simpleName}")
        }
        try {
            // A fresh pairing/unpair is an explicit recovery action for a quarantined batch.
            DataStoreUploadQuarantineStore(applicationContext).setQuarantined(false)
        } catch (error: CancellationException) {
            throw error
        } catch (error: Exception) {
            Log.w("MainActivity", "Unable to clear upload quarantine: ${error.javaClass.simpleName}")
        }
    }

    private fun clearAuthInfo(result: MethodChannel.Result) {
        lifecycleScope.launch {
            try {
                nativeTokenStore.clearAuth()
                clearWebsiteBlacklist()
            } catch (e: CancellationException) {
                throw e
            } catch (e: Exception) {
                result.error(
                    "TOKEN_STORAGE_ERROR",
                    "Unable to clear the authentication token.",
                    null,
                )
                return@launch
            }
            result.success(null)
        }

    }


    private fun syncEnrollInfo(call: MethodCall, result: MethodChannel.Result){
        val token: String? = call.argument<String>("token")
        val device_id: String? = call.argument<String>("device_id")
        val device_name: String? = call.argument<String>("device_name")
        val server_url: String? = call.argument<String>("server_url")
        if (token.isNullOrBlank() || device_name.isNullOrBlank() || device_id.isNullOrBlank() || server_url.isNullOrBlank()) {
            result.error("INVALID_TOKEN", "Authentication token must not be blank.", null)
        } else {
            lifecycleScope.launch {
                try {
                    val accepted = nativeTokenStore.saveEnrollInfo(token, device_name, device_id, server_url)
                    if (accepted) {
                        AppLimitsRuntime.get(applicationContext).requestRefresh()
                        CaptureAccessibilityService.notifyAuthTokenAvailable()
                        scheduleDeviceDataSync()
                    }
                    result.success(accepted)
                } catch (e: Exception) {
                    result.error(
                        "TOKEN_STORAGE_ERROR",
                        "Unable to persist the authentication token.",
                        null,
                    )
                    return@launch
                }
            }
        }

    }
    private fun installFreshEnrollInfo(call: MethodCall, result: MethodChannel.Result){
        val token: String? = call.argument<String>("token")
        val device_id: String? = call.argument<String>("device_id")
        val device_name: String? = call.argument<String>("device_name")
        val server_url: String? = call.argument<String>("server_url")
        if (token.isNullOrBlank() || device_name.isNullOrBlank() || device_id.isNullOrBlank() || server_url.isNullOrBlank()) {
            result.error("INVALID_TOKEN", "Authentication token must not be blank.", null)
        } else {
            lifecycleScope.launch {
                try {
                    nativeTokenStore.installFreshEnrollInfo(token, device_name, device_id, server_url)
                    // A fresh pairing starts a new session; never inherit website rules from an old token.
                    clearWebsiteBlacklist()
                    AppLimitsRuntime.get(applicationContext).requestRefresh()
                    CaptureAccessibilityService.notifyAuthTokenAvailable(clearQuarantine = true)
                    scheduleDeviceDataSync()
                    result.success(null)
                } catch (e: CancellationException) {
                    throw e
                } catch (e: Exception) {
                    result.error(
                        "TOKEN_STORAGE_ERROR",
                        "Unable to persist the authentication token.",
                        null,
                    )
                    return@launch
                }
            }
        }

    }
    private var notificationPermissionResult: MethodChannel.Result? = null

    private fun requestNotificationPermission(result: MethodChannel.Result) {
        if (notificationPermissionResult != null) {
            result.error("PERMISSION_IN_PROGRESS", "A permission request is already active.", null)
            return
        }
        val manager = com.example.accessibility_service.notification.AppNotificationManager.getInstance(applicationContext)
        val state = manager.availability(com.example.accessibility_service.notification.NotificationType.CLASSIFICATION_ALERT)
        // Older targets cannot control Android 13's notification permission prompt; settings remain usable.
        if (android.os.Build.VERSION.SDK_INT >= 33 && applicationInfo.targetSdkVersion >= 33 &&
            state == com.example.accessibility_service.notification.NotificationAvailability.PERMISSION_REQUIRED
        ) {
            notificationPermissionResult = result
            try {
                requestPermissions(arrayOf(android.Manifest.permission.POST_NOTIFICATIONS), NOTIFICATION_PERMISSION_REQUEST)
            } catch (_: Exception) {
                notificationPermissionResult = null
                result.error("PERMISSION_ERROR", "Unable to request notification permission.", null)
            }
            return
        }
        try {
            val intent = if (android.os.Build.VERSION.SDK_INT >= 26) {
                val channelBlocked = state == com.example.accessibility_service.notification.NotificationAvailability.CHANNEL_DISABLED
                Intent(if (channelBlocked) Settings.ACTION_CHANNEL_NOTIFICATION_SETTINGS else Settings.ACTION_APP_NOTIFICATION_SETTINGS)
                    .putExtra(Settings.EXTRA_APP_PACKAGE, packageName)
                    .apply {
                        if (channelBlocked) putExtra(
                            Settings.EXTRA_CHANNEL_ID,
                            com.example.accessibility_service.notification.NotificationType.CLASSIFICATION_ALERT.channelId,
                        )
                    }
            } else {
                Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, android.net.Uri.parse("package:$packageName"))
            }
            startActivity(intent)
            result.success(null)
        } catch (_: Exception) {
            result.error("SETTINGS_ERROR", "Unable to open notification settings.", null)
        }
    }

    override fun onRequestPermissionsResult(requestCode: Int, permissions: Array<out String>, grantResults: IntArray) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode == NOTIFICATION_PERMISSION_REQUEST) {
            notificationPermissionResult?.success(null)
            notificationPermissionResult = null
        }
    }

    private suspend fun scheduleDeviceDataSync() {
        ScreenTimeSyncWorker.scheduleIfEnrolled(applicationContext)
        DeviceAppsSyncWorker.scheduleIfEnrolled(applicationContext)
    }

    override fun onDestroy() {
        notificationPermissionResult?.error("ACTIVITY_CLOSED", "Permission request was interrupted.", null)
        notificationPermissionResult = null
        super.onDestroy()
    }

    private companion object { const val NOTIFICATION_PERMISSION_REQUEST = 8401 }

    private fun openAccessibilitySettings() {
        try {
            val intent = Intent("android.settings.ACCESSIBILITY_DETAILS_SETTINGS")
            val componentName = ComponentName(this, CaptureAccessibilityService::class.java).flattenToString()
            intent.putExtra("android.intent.extra.COMPONENT_NAME", componentName)
            startActivity(intent)
        } catch (e: Exception) {
            startActivity(Intent(Settings.ACTION_ACCESSIBILITY_SETTINGS))
        }
    }
    private fun isAccessibilityServiceEnabled(): Boolean {
        val am = getSystemService(Context.ACCESSIBILITY_SERVICE) as AccessibilityManager
        val enabledServices = am.getEnabledAccessibilityServiceList(AccessibilityServiceInfo.FEEDBACK_ALL_MASK)
        for (service in enabledServices) {
            if (service.resolveInfo.serviceInfo.packageName == packageName &&
                service.resolveInfo.serviceInfo.name == CaptureAccessibilityService::class.java.name) {
                return true
            }
        }
        return false
    }
}
