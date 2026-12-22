package com.example.accessibility_service

import android.accessibilityservice.AccessibilityService
import android.annotation.SuppressLint
import android.app.KeyguardManager
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.graphics.Bitmap
import android.graphics.Color
import android.graphics.PixelFormat
import android.graphics.Rect
import android.graphics.Typeface
import android.graphics.drawable.GradientDrawable
import android.icu.text.SimpleDateFormat
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.os.PowerManager
import android.util.Log
import android.util.TypedValue
import android.view.Display
import android.view.Gravity
import android.view.View
import android.view.WindowManager
import android.view.accessibility.AccessibilityEvent
import android.view.accessibility.AccessibilityNodeInfo
import android.widget.Button
import android.widget.LinearLayout
import android.widget.TextView
import androidx.annotation.RequiresApi
import androidx.core.content.ContextCompat
import com.example.accessibility_service.blocking.BlockedSiteMatcher
import com.example.accessibility_service.blocking.BlockedSiteStore
import com.example.accessibility_service.deviceapps.DeviceAppsSyncWorker
import com.example.accessibility_service.limits.AppLimitsRuntime
import com.example.accessibility_service.limits.LimitForegroundState
import com.example.accessibility_service.Util.NodeWalker
import com.example.accessibility_service.Util.BoundsInScreen
import com.example.accessibility_service.Util.ScreenSummary
import com.example.accessibility_service.notification.NotificationPollingController
import com.example.accessibility_service.notification.NotificationStreamRunner
import com.example.accessibility_service.notification.notificationPollingController
import com.example.accessibility_service.notification.notificationStreamRunner
import com.example.accessibility_service.networking.BlockSiteCommand
import com.example.accessibility_service.networking.CaptureCommandInterpreter
import com.example.accessibility_service.networking.CapturesApiClient
import com.example.accessibility_service.persistence.PersistentEventQueue
import com.example.accessibility_service.persistence.QueuedCapture
import com.example.accessibility_service.upload.AccessibilityCaptureMapper
import com.example.accessibility_service.upload.BrowserCaptureMapper
import com.example.accessibility_service.upload.CaptureInitializationBuffer
import com.example.accessibility_service.upload.CaptureSubmissionResult
import com.example.accessibility_service.upload.CaptureQueueBridge
import com.example.accessibility_service.upload.UploadCoordinator
import com.example.accessibility_service.upload.PipelineInitializationRetryGate
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.NonCancellable
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.cancel
import kotlinx.coroutines.delay
import kotlinx.coroutines.Job
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.launch
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import kotlinx.coroutines.withContext
import com.example.accessibility_service.screenshot.PersistentBrowserImageQueue
import com.example.accessibility_service.screenshot.PersistentScreenshotQueue
import com.example.accessibility_service.screenshot.ScreenshotUploadCoordinator
import com.example.accessibility_service.screenshot.MultipartScreenshotApiClient
import io.flutter.plugin.common.EventChannel
import org.json.JSONArray
import org.json.JSONObject
import java.io.File
import java.io.FileOutputStream
import java.time.OffsetDateTime
import java.util.Date
import java.util.Locale
import java.util.concurrent.atomic.AtomicBoolean
import java.util.concurrent.atomic.AtomicLong
import java.util.concurrent.ConcurrentHashMap

object AccessibilityState {
    private val _isServiceRunning = MutableStateFlow(false)
    val isServiceRunning: StateFlow<Boolean> = _isServiceRunning

    // Tracks if the user hit "Pause" in Flutter UI
    private val _isPaused = MutableStateFlow(false)
    val isPaused: StateFlow<Boolean> = _isPaused
    fun setRunning(isRunning: Boolean) {
        _isServiceRunning.value = isRunning
    }

    fun setPaused(pause: Boolean) {
        _isPaused.value = pause
    }
}
@SuppressLint("NewApi")
class CaptureAccessibilityService : AccessibilityService() {

    private val serviceScope = CoroutineScope(Dispatchers.Default + SupervisorJob())
    private val persistentLifecycleLock = Any()
    private val captureInitializationBuffer = CaptureInitializationBuffer()
    private var serviceDestroyed = false

    @Volatile
    private var persistentQueue: PersistentEventQueue? = null

    @Volatile
    private var captureQueueBridge: CaptureQueueBridge? = null

    @Volatile
    private var screenshotQueue: PersistentScreenshotQueue? = null

    @Volatile
    private var screenshotUploadCoordinator: ScreenshotUploadCoordinator? = null
    @Volatile
    private var browserImageQueue: PersistentBrowserImageQueue? = null
    @Volatile
    private var browserImageUploadCoordinator: ScreenshotUploadCoordinator? = null
    private var authRevocationJob: Job? = null
    @Volatile
    private var notificationPolling: NotificationPollingController? = null
    private var notificationStream: NotificationStreamRunner? = null
    private val appLimits by lazy { AppLimitsRuntime.get(applicationContext) }
    private var limitsForeground: LimitForegroundState? = null
    private var limitsMonitoringJob: Job? = null
    private val limitsPowerManager by lazy { getSystemService(PowerManager::class.java) }
    private val limitsKeyguardManager by lazy { getSystemService(KeyguardManager::class.java) }
    private val limitsScreenReceiver = object : BroadcastReceiver() {
        override fun onReceive(context: Context, intent: Intent) {
            if (intent.action == Intent.ACTION_SCREEN_OFF) {
                limitsForeground?.update(null)
            } else {
                updateLimitsForeground()
            }
        }
    }
    private val debounceJobs = ConcurrentHashMap<String, Job>()
    private val persistentInitializationGate by lazy {
        PipelineInitializationRetryGate(
            scope = serviceScope,
            initialize = ::initializePersistentCapturePipeline,
            pipelineLogger = { message -> Log.i(PHASE5A_TAG, message) },
        )
    }



    private val browserPackages = setOf(
        "com.android.chrome",
        "com.chrome.canary",
        "com.chrome.beta",
        "com.chrome.dev",
        "org.mozilla.firefox",
        "com.sec.android.app.sbrowser",
        "com.opera.browser",
        "com.microsoft.emmx",
        "com.brave.browser"
    )

    private val ignoredSystemPackages = setOf(
        "com.android.systemui",
        "android"
    )

    private val mainHandler = Handler(Looper.getMainLooper())
    private val debounceHandler = Handler(Looper.getMainLooper())
    private var pendingRunnable: Runnable? = null
    private val debounceDelay = 1200L

    // Yerel kara liste (normalize edilmiş URL/host -> engellenme sebebi)
    private val blockedSites = ConcurrentHashMap<String, String>()
    private val blockedSitesLock = Any()
    private val blockedSiteStore by lazy { BlockedSiteStore(applicationContext) }
    private val nativeTokenStore by lazy { NativeTokenStore(applicationContext) }
    private val blockedSitesPersistMutex = Mutex()
    private val blacklistGeneration = AtomicLong(0)
    @Volatile
    private var blacklistRestoreJob: Job? = null

    // Yarış durumu (Race Condition) koruması için canlı durum değişkenleri
    @Volatile
    private var currentForegroundPackage: String = ""

    @Volatile
    private var currentBrowserUrl: String = ""

    @Volatile
    private var isOverlayShowing: Boolean = false
    private var overlayView: View? = null
    private var overlayBlockedUrl: String = ""



    companion object {
        private val nodewalker = NodeWalker();
        private const val TAG = "CaptureA11yService"
        private const val PHASE5A_TAG = "Phase5A"
        private const val SUMMARY_THROTTLE_MS = 5_000L
        private const val SCREENSHOT_DEBOUNCE_MS = 1_000L
        private val lastSummaryTimeByPackage = mutableMapOf<String, Long>()
        private val screenshotInProgress = AtomicBoolean(false)
        private val lastMeaningfulEventTimeByPackage = ConcurrentHashMap<String, AtomicLong>()
        private val isPackageSettled = ConcurrentHashMap<String, Boolean>()

        @Volatile
        var activeService: CaptureAccessibilityService? = null
        private val RISK_ANALYSIS_APPS = mapOf(
            "com.instagram.android" to "Instagram",
            "com.whatsapp" to "WhatsApp",
            "com.facebook.katana" to "Facebook",
        )

        fun notifyAuthTokenAvailable() {
            activeService?.captureQueueBridge?.onAuthTokenAvailable()
            activeService?.requestBrowserImageUpload()
        }

        fun notifyNotificationPermissionAvailable() {
            activeService?.notificationPolling?.requestPoll()
        }

        private fun eventName(eventType: Int): String {
            return try {
                AccessibilityEvent.eventTypeToString(eventType)
            } catch (_: Throwable) {
                when (eventType) {
                    AccessibilityEvent.TYPE_WINDOW_STATE_CHANGED -> "TYPE_WINDOW_STATE_CHANGED"
                    AccessibilityEvent.TYPE_WINDOW_CONTENT_CHANGED -> "TYPE_WINDOW_CONTENT_CHANGED"
                    AccessibilityEvent.TYPE_VIEW_SCROLLED -> "TYPE_VIEW_SCROLLED"
                    AccessibilityEvent.TYPE_VIEW_CLICKED -> "TYPE_VIEW_CLICKED"
                    else -> "TYPE_$eventType"
                }
            }
        }


        private const val TAG_GIDA = "GidaAccessibility"
        var eventSink: EventChannel.EventSink? = null


    }

    override fun onServiceConnected() {
        super.onServiceConnected()
        AccessibilityState.setRunning(true)
        activeService = this
        Log.i(TAG, "Capture accessibility service connected")
        startAuthRevocationWatcher()
        blacklistRestoreJob = serviceScope.launch { restoreBlockedSites() }
        serviceScope.launch { DeviceAppsSyncWorker.scheduleIfEnrolled(applicationContext) }
        appLimits.requestRefresh()
        if (limitsMonitoringJob == null) {
            val foreground = LimitForegroundState()
            limitsForeground = foreground
            val filter = IntentFilter().apply {
                addAction(Intent.ACTION_SCREEN_OFF)
                addAction(Intent.ACTION_SCREEN_ON)
                addAction(Intent.ACTION_USER_PRESENT)
            }
            ContextCompat.registerReceiver(this, limitsScreenReceiver, filter, ContextCompat.RECEIVER_NOT_EXPORTED)
            updateLimitsForeground()
            limitsMonitoringJob = serviceScope.launch(Dispatchers.IO) {
                appLimits.watchForeground(foreground)
            }
        }
        if (notificationPolling == null) {
            notificationPolling = notificationPollingController(applicationContext, serviceScope)
        }
        notificationPolling?.start()
        if (notificationStream == null) {
            notificationStream = notificationPolling?.let {
                notificationStreamRunner(applicationContext, serviceScope, it, appLimits::requestRefresh)
            }
        }
        notificationStream?.start()
        if (persistentInitializationGate.tryStart()) {
            initializePersistentCapturePipeline()
        } else {
            captureQueueBridge?.onServiceStarted()
        }
    }

    override fun onUnbind(intent: Intent?): Boolean {
        stopLimitsMonitoring()
        notificationStream?.close()
        notificationPolling?.stop()
        authRevocationJob?.cancel()
        authRevocationJob = null
        AccessibilityState.setRunning(false)
        if (activeService === this) activeService = null
        return super.onUnbind(intent)
    }

    override fun onDestroy() {
        stopLimitsMonitoring()
        removeBlockOverlay()
        notificationStream?.close()
        notificationPolling?.close()
        authRevocationJob?.cancel()
        authRevocationJob = null
        // Catch-all for when the service is destroyed
        AccessibilityState.setRunning(false)
        if (activeService === this) activeService = null
        persistentInitializationGate.close()
        val (bridge, queue) = synchronized(persistentLifecycleLock) {
            serviceDestroyed = true
            val resources = captureQueueBridge to persistentQueue
            captureQueueBridge = null
            persistentQueue = null
            screenshotQueue = null
            screenshotUploadCoordinator = null
            browserImageQueue = null
            browserImageUploadCoordinator = null
            resources
        }
        debounceJobs.values.forEach { it.cancel() }
        debounceJobs.clear()
        val discardedCaptures = captureInitializationBuffer.close()
        if (discardedCaptures > 0) {
            Log.w(TAG, "Discarded $discardedCaptures volatile capture(s) during service teardown")
        }
        bridge?.close()
        serviceScope.cancel()
        queue?.let {
            CoroutineScope(Dispatchers.IO + SupervisorJob()).launch {
                try {
                    it.close()
                } catch (error: Exception) {
                    Log.e(TAG, "Persistent capture queue close failed: ${error.javaClass.simpleName}")
                }
            }
        }
        super.onDestroy()
    }
    private fun updateLimitsForeground(eventPackage: String? = null) {
        val foreground = limitsForeground ?: return
        // A screen-on broadcast can arrive while keyguard is still showing. Window events
        // after unlock must use the current screen state even if USER_PRESENT was missed.
        val packageName = if (limitsPowerManager.isInteractive && !limitsKeyguardManager.isKeyguardLocked) {
            eventPackage ?: rootInActiveWindow?.packageName?.toString()
        } else {
            null
        }
        foreground.update(packageName)
    }

    private fun stopLimitsMonitoring() {
        val job = limitsMonitoringJob ?: return
        job.cancel()
        limitsMonitoringJob = null
        unregisterReceiver(limitsScreenReceiver)
        limitsForeground = null
    }

    private var parsingBrowser: Boolean = false;
    @RequiresApi(Build.VERSION_CODES.R)
    override fun onAccessibilityEvent(event: AccessibilityEvent?) {
        if (event == null) return
        if (limitsMonitoringJob?.isActive == true && event.eventType == AccessibilityEvent.TYPE_WINDOW_STATE_CHANGED) {
            updateLimitsForeground(event.packageName?.toString())
        }
        if (AccessibilityState.isPaused.value) return

        val packageName = event.packageName?.toString() ?: return

        if (packageName == this.packageName || ignoredSystemPackages.contains(packageName)) {
            return
        }
        // if (event.eventType == AccessibilityEvent.TYPE_WINDOW_CONTENT_CHANGED) {
        //     logWindowContentChanged(event, appName)
        // }

        if (browserPackages.contains(packageName)){
            parsingBrowser=true;
            return handleBrowser(event, packageName)
        }
        //else
        if (parsingBrowser){
            parsingBrowser=false;
            handlePackageChange(packageName);
        }
        // Kullanıcı tarayıcı dışındaki bir uygulamaya (örn. Ana Ekran, WhatsApp) geçtiyse
        //handlePackageChange(); TODO: HandlePackageChange once, parse browser vs regular app seperately.
       handleApp(event);
    }
    // Kullanıcı tarayıcı dışındaki bir uygulamaya (örn. Ana Ekran, WhatsApp) geçtiyse
    fun handlePackageChange(newPackage: String) {
        currentForegroundPackage = newPackage
        currentBrowserUrl = ""
        pendingRunnable?.let { debounceHandler.removeCallbacks(it) }
        if (isOverlayShowing) {
            Log.d(TAG_GIDA, "User left browser to $newPackage, removing block overlay")
            removeBlockOverlay()
        }

    }

    fun handleBrowser(event: AccessibilityEvent, browserPackage: String){
        currentForegroundPackage = browserPackage

        val eventType = event.eventType
        if (eventType != AccessibilityEvent.TYPE_WINDOW_STATE_CHANGED &&
            eventType != AccessibilityEvent.TYPE_WINDOW_CONTENT_CHANGED
        ) return

        // Anlık URL kontrolü: Eğer yerel kara listedeyse debounce beklemeden (0ms) anında engelle
        val rootNode = rootInActiveWindow
        if (rootNode != null) {
            val liveUrl = extractUrl(rootNode)
            if (liveUrl.isNotEmpty()) {
                currentBrowserUrl = liveUrl

                // Eğer kullanıcı engelli siteden başka güvenli bir siteye geçtiyse perdeyi kaldır
                if (isOverlayShowing && overlayBlockedUrl.isNotEmpty() && !urlsMatch(liveUrl, overlayBlockedUrl)) {
                    Log.d(TAG_GIDA, "User navigated away from blocked site to $liveUrl, removing overlay")
                    removeBlockOverlay()
                }

                // Yerel kara listede var mı?
                val cachedReason = findBlockReasonInLocalCache(liveUrl)
                if (cachedReason != null) {
                    pendingRunnable?.let { debounceHandler.removeCallbacks(it) }
                    Log.d(TAG_GIDA, "Instant local blacklist hit for $liveUrl")
                    showBlockOverlay(liveUrl, cachedReason)
                    return
                }
            }
        }

        val eventTypeStr = when (eventType) {
            AccessibilityEvent.TYPE_WINDOW_STATE_CHANGED -> "TYPE_WINDOW_STATE_CHANGED"
            AccessibilityEvent.TYPE_WINDOW_CONTENT_CHANGED -> "TYPE_WINDOW_CONTENT_CHANGED"
            else -> AccessibilityEvent.eventTypeToString(eventType)
        }

        // Proper debounce: cancel pending task and wait until DOM/media settles
        pendingRunnable?.let { debounceHandler.removeCallbacks(it) }
        val task = Runnable {
            processActiveWindow(browserPackage, eventTypeStr)
        }
        pendingRunnable = task
        debounceHandler.postDelayed(task, debounceDelay)

    }

    /**
     * Legacy Flutter method-channel entry point. Server commands use the strict `block_url`
     * parser; this overload only extracts a canonical host from a URL passed by old callers.
     */
    fun handleBlockCommand(targetUrl: String, reason: String): Boolean {
        val host = BlockedSiteMatcher.extractHost(targetUrl).ifEmpty { targetUrl.trim() }
        val domain = BlockedSiteMatcher.canonicalDomain(host) ?: return false
        val effectiveReason = reason.trim().takeIf { it.isNotEmpty() }
            ?: CaptureCommandInterpreter.DEFAULT_BLOCK_REASON
        return handleBlockCommand(
            BlockSiteCommand(
                id = java.util.UUID.randomUUID().toString(),
                domain = domain,
                reason = effectiveReason,
            ),
        )
    }

    /**
     * Legacy local add path (Flutter method channel). Server responses use [applyBlockSnapshot]
     * so blocks removed by the parent are also removed locally.
     */
    fun handleBlockCommand(command: BlockSiteCommand): Boolean {
        val keys = BlockedSiteMatcher.keysFor(command.domain)
        if (keys.isEmpty()) return false
        val hostKey = keys.first()

        synchronized(blockedSitesLock) {
            keys.forEach { key -> blockedSites[key] = command.reason }
        }
        persistBlockedSites()
        Log.d(
            TAG_GIDA,
            "Added to local blacklist: id='${command.id}', domain='$hostKey', reason='${command.reason}'",
        )

        // UploadCoordinator invokes this from a background coroutine; live window checks must run on main.
        if (Looper.myLooper() == Looper.getMainLooper()) {
            return showBlockIfStillOnTarget(command.domain, command.reason)
        }
        mainHandler.post { showBlockIfStillOnTarget(command.domain, command.reason) }
        return false
    }

    /**
     * Replaces the local block list with the full snapshot carried by a successful capture
     * response. Re-applying the same snapshot is idempotent; an empty snapshot clears all rules.
     */
    fun applyBlockSnapshot(commands: List<BlockSiteCommand>) {
        val snapshot = LinkedHashMap<String, String>()
        for (command in commands) {
            val keys = BlockedSiteMatcher.keysFor(command.domain)
            if (keys.isEmpty()) continue
            keys.forEach { key -> snapshot[key] = command.reason }
        }

        // An authoritative server snapshot must win over a startup restore that may still be in flight.
        blacklistGeneration.incrementAndGet()
        synchronized(blockedSitesLock) {
            blockedSites.clear()
            blockedSites.putAll(snapshot)
        }
        persistBlockedSites()
        Log.d(
            TAG_GIDA,
            "Applied server block snapshot: commands=${commands.size}, rules=${snapshot.size}",
        )
        mainHandler.post { refreshBlockOverlayForCurrentPolicy() }
    }

    private fun refreshBlockOverlayForCurrentPolicy() {
        val rootNode = rootInActiveWindow
        val activePkg = rootNode?.packageName?.toString() ?: currentForegroundPackage
        if (!browserPackages.contains(activePkg) && activePkg != this.packageName) {
            if (isOverlayShowing) {
                Log.d(TAG_GIDA, "Block policy changed while outside browser; removing overlay")
                removeBlockOverlay()
            }
            return
        }

        val liveExtractedUrl = if (rootNode != null && browserPackages.contains(activePkg)) {
            extractUrl(rootNode)
        } else {
            ""
        }
        if (liveExtractedUrl.isNotEmpty()) {
            currentBrowserUrl = liveExtractedUrl
        }
        val effectiveCurrentUrl = if (liveExtractedUrl.isNotEmpty()) liveExtractedUrl else currentBrowserUrl
        val reason = if (effectiveCurrentUrl.isNotEmpty()) {
            findBlockReasonInLocalCache(effectiveCurrentUrl)
        } else {
            null
        }
        if (reason != null) {
            showBlockOverlay(effectiveCurrentUrl, reason)
        } else if (isOverlayShowing) {
            Log.d(TAG_GIDA, "Current site is no longer blocked; removing overlay")
            removeBlockOverlay()
        }
    }

    private fun showBlockIfStillOnTarget(targetUrl: String, reason: String): Boolean {
        // 2. CANLI KONTROL (Race Condition Koruması): Kullanıcı hala tarayıcıda ve bu sitede mi?
        val rootNode = rootInActiveWindow
        val activePkg = rootNode?.packageName?.toString() ?: currentForegroundPackage

        if (!browserPackages.contains(activePkg) && activePkg != this.packageName) {
            Log.d(
                TAG_GIDA,
                "Race condition prevented: User is no longer in browser (activePkg=$activePkg). Target '$targetUrl' only added to blacklist."
            )
            return false
        }

        val liveExtractedUrl = if (rootNode != null && browserPackages.contains(activePkg)) {
            extractUrl(rootNode)
        } else {
            ""
        }

        if (liveExtractedUrl.isNotEmpty()) {
            currentBrowserUrl = liveExtractedUrl
        }

        val effectiveCurrentUrl = if (liveExtractedUrl.isNotEmpty()) liveExtractedUrl else currentBrowserUrl

        if (effectiveCurrentUrl.isEmpty() || !urlsMatch(effectiveCurrentUrl, targetUrl)) {
            Log.d(
                TAG_GIDA,
                "Race condition prevented: User already moved to '$effectiveCurrentUrl' (target was '$targetUrl'). Only added to blacklist."
            )
            return false
        }

        // 3. Kullanıcı hala aynı sıkıntılı sitede -> Engel ekranını hemen indir!
        Log.d(TAG_GIDA, "Live check passed! User is still on '$effectiveCurrentUrl'. Showing block overlay.")
        showBlockOverlay(effectiveCurrentUrl, reason)
        return true
    }

    fun clearLocalBlacklist() {
        blacklistGeneration.incrementAndGet()
        synchronized(blockedSitesLock) {
            blockedSites.clear()
        }
        removeBlockOverlay()
        persistBlockedSites()
    }

    private fun startAuthRevocationWatcher() {
        if (authRevocationJob?.isActive == true) return
        authRevocationJob = serviceScope.launch {
            nativeTokenStore.reauthenticationChanges.collect { revoked ->
                if (revoked && nativeTokenStore.getToken() == null) {
                    Log.i(TAG_GIDA, "Authentication revoked; clearing persisted website blacklist")
                    clearLocalBlacklist()
                }
            }
        }
    }

    private suspend fun restoreBlockedSites() {
        try {
            val generation = blacklistGeneration.get()
            // A clear issued before/during startup must never be undone by a late restore.
            if (generation > 0) return
            if (nativeTokenStore.isReauthenticationRequired()) {
                blockedSiteStore.clear()
                return
            }
            val token = nativeTokenStore.getToken()
            if (token == null) {
                blockedSiteStore.clear()
                return
            }
            val restored = blockedSiteStore.load(BlockedSiteStore.sessionFingerprint(token))
            if (blacklistGeneration.get() != generation || blacklistGeneration.get() > 0) return
            if (restored.isEmpty()) return
            blockedSitesPersistMutex.withLock {
                synchronized(blockedSitesLock) {
                    if (blacklistGeneration.get() != generation || blacklistGeneration.get() > 0) return
                    restored.forEach { (key, reason) -> blockedSites.putIfAbsent(key, reason) }
                }
            }
            Log.i(TAG_GIDA, "Restored ${blockedSites.size} blocked website rule(s)")
        } catch (error: CancellationException) {
            throw error
        } catch (error: Exception) {
            Log.w(TAG_GIDA, "Unable to restore persisted website blacklist: ${error.javaClass.simpleName}")
        }
    }

    private fun persistBlockedSites() {
        serviceScope.launch {
            withContext(NonCancellable) {
                try {
                    // Never overwrite the persisted rules before the startup restore has merged them.
                    blacklistRestoreJob?.join()
                    blockedSitesPersistMutex.withLock {
                        // Snapshot under the map lock so add/clear operations always persist a consistent map.
                        val token = nativeTokenStore.getToken()
                        if (token == null) {
                            // No active session: never leave old rules behind for a future pairing.
                            blockedSiteStore.clear()
                        } else {
                            val snapshot = synchronized(blockedSitesLock) { HashMap(blockedSites) }
                            blockedSiteStore.save(
                                snapshot,
                                BlockedSiteStore.sessionFingerprint(token),
                            )
                        }
                    }
                } catch (error: CancellationException) {
                    throw error
                } catch (error: Exception) {
                    Log.w(TAG_GIDA, "Unable to persist website blacklist: ${error.javaClass.simpleName}")
                }
            }
        }
    }

    private fun urlsMatch(urlA: String, urlB: String): Boolean = BlockedSiteMatcher.urlsMatch(urlA, urlB)

    private fun findBlockReasonInLocalCache(url: String): String? =
        BlockedSiteMatcher.findReason(blockedSites, url)

    private fun showBlockOverlay(blockedUrl: String, reason: String) {
        mainHandler.post {
            try {
                if (isOverlayShowing && overlayView != null) {
                    overlayBlockedUrl = blockedUrl
                    return@post
                }

                val wm = getSystemService(WINDOW_SERVICE) as WindowManager
                val params = WindowManager.LayoutParams(
                    WindowManager.LayoutParams.MATCH_PARENT,
                    WindowManager.LayoutParams.MATCH_PARENT,
                    WindowManager.LayoutParams.TYPE_ACCESSIBILITY_OVERLAY,
                    WindowManager.LayoutParams.FLAG_LAYOUT_IN_SCREEN or
                            WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON,
                    PixelFormat.TRANSLUCENT
                ).apply {
                    gravity = Gravity.CENTER
                }

                val rootLayout = LinearLayout(this).apply {
                    orientation = LinearLayout.VERTICAL
                    gravity = Gravity.CENTER
                    setBackgroundColor(Color.parseColor("#F2141824"))
                    setPadding(dp(28), dp(28), dp(28), dp(28))
                }

                val cardLayout = LinearLayout(this).apply {
                    orientation = LinearLayout.VERTICAL
                    gravity = Gravity.CENTER_HORIZONTAL
                    setPadding(dp(24), dp(32), dp(24), dp(28))
                    background = GradientDrawable().apply {
                        setColor(Color.parseColor("#1E2436"))
                        cornerRadius = dp(20).toFloat()
                        setStroke(dp(2), Color.parseColor("#EF4444"))
                    }
                }

                val iconText = TextView(this).apply {
                    text = "🛡️"
                    setTextSize(TypedValue.COMPLEX_UNIT_SP, 48f)
                    gravity = Gravity.CENTER
                }

                val titleText = TextView(this).apply {
                    text = "Bu Site GiDA Tarafından Engellendi"
                    setTextSize(TypedValue.COMPLEX_UNIT_SP, 20f)
                    setTextColor(Color.WHITE)
                    typeface = Typeface.DEFAULT_BOLD
                    gravity = Gravity.CENTER
                    setPadding(0, dp(16), 0, dp(8))
                }

                val urlBadge = TextView(this).apply {
                    text = blockedUrl
                    setTextSize(TypedValue.COMPLEX_UNIT_SP, 13f)
                    setTextColor(Color.parseColor("#FCA5A5"))
                    gravity = Gravity.CENTER
                    setPadding(dp(12), dp(6), dp(12), dp(6))
                    background = GradientDrawable().apply {
                        setColor(Color.parseColor("#3B1D27"))
                        cornerRadius = dp(8).toFloat()
                    }
                }

                val reasonText = TextView(this).apply {
                    text = reason.ifEmpty { "Güvenli internet politikası kapsamında bu sayfaya erişim kısıtlanmıştır." }
                    setTextSize(TypedValue.COMPLEX_UNIT_SP, 15f)
                    setTextColor(Color.parseColor("#D1D5DB"))
                    gravity = Gravity.CENTER
                    setPadding(0, dp(16), 0, dp(24))
                }

                val backButton = Button(this).apply {
                    text = "Güvenli Sayfaya Dön"
                    setTextSize(TypedValue.COMPLEX_UNIT_SP, 16f)
                    setTextColor(Color.WHITE)
                    typeface = Typeface.DEFAULT_BOLD
                    isAllCaps = false
                    setPadding(dp(24), dp(12), dp(24), dp(12))
                    background = GradientDrawable().apply {
                        setColor(Color.parseColor("#EF4444"))
                        cornerRadius = dp(12).toFloat()
                    }
                    setOnClickListener {
                        removeBlockOverlay()
                        // Kullanıcıyı engellenen sayfadan geri çıkar
                        performGlobalAction(GLOBAL_ACTION_BACK)
                    }
                }

                cardLayout.addView(iconText)
                cardLayout.addView(titleText)
                cardLayout.addView(urlBadge)
                cardLayout.addView(reasonText)
                cardLayout.addView(backButton)
                rootLayout.addView(cardLayout)

                wm.addView(rootLayout, params)
                overlayView = rootLayout
                overlayBlockedUrl = blockedUrl
                isOverlayShowing = true
            } catch (e: Exception) {
                Log.e(TAG_GIDA, "Error showing accessibility block overlay", e)
            }
        }
    }

    private fun removeBlockOverlay() {
        mainHandler.post {
            try {
                overlayView?.let { view ->
                    val wm = getSystemService(WINDOW_SERVICE) as WindowManager
                    wm.removeViewImmediate(view)
                }
            } catch (e: Exception) {
                Log.w(TAG_GIDA, "Error removing block overlay: ${e.message}")
            } finally {
                overlayView = null
                overlayBlockedUrl = ""
                isOverlayShowing = false
            }
        }
    }

    private fun dp(value: Int): Int {
        return TypedValue.applyDimension(
            TypedValue.COMPLEX_UNIT_DIP,
            value.toFloat(),
            resources.displayMetrics
        ).toInt()
    }

    private fun sanitizeUrlForCapture(rawUrl: String): String {
        var trimmed = rawUrl.trim()
        if (trimmed.isEmpty()) return ""
        if (!trimmed.startsWith("http://", ignoreCase = true) && !trimmed.startsWith("https://", ignoreCase = true)) {
            trimmed = "https://$trimmed"
        }
        return try {
            val uri = java.net.URI(trimmed)
            val scheme = uri.scheme ?: "https"
            val host = uri.host ?: return trimmed.substringBefore('?').substringBefore('#')
            val portPart = if (uri.port != -1 && uri.port != 80 && uri.port != 443) ":${uri.port}" else ""
            val path = uri.path ?: "/"
            val cleanPath = if (path.isEmpty()) "/" else path
            "$scheme://$host$portPart$cleanPath"
        } catch (e: Exception) {
            trimmed.substringBefore('?').substringBefore('#')
        }
    }

    private fun processActiveWindow(browserPackage: String, eventTypeStr: String) {
        val rootNode = rootInActiveWindow ?: return

        val url = extractUrl(rootNode)
        if (url.isNotEmpty()) {
            currentBrowserUrl = url
            val cachedReason = findBlockReasonInLocalCache(url)
            if (cachedReason != null) {
                Log.d(TAG_GIDA, "Blocked site detected during processActiveWindow: $url")
                showBlockOverlay(url, cachedReason)
                return
            }
        }

        val webViewNode = findWebViewNode(rootNode)
        val title = extractTitle(rootNode)
        val screenTextList = extractScreenTextList(webViewNode ?: rootNode)
        val visibleText = screenTextList.joinToString(" ")
        val rawNodes = extractNodesArray(rootNode)
        val imageBounds = extractImageBounds(rootNode)
        val appName = if (browserPackage == "com.android.chrome") "Chrome (Web)" else resolveAppName(browserPackage)
        val eventType = if (eventTypeStr.contains("STATE_CHANGED", ignoreCase = true)) "WEB_NAVIGATION" else "WEB_PAGE_VISIBLE"

        // URL'yi ilk görünür düğüm olarak ekle (GiDA browser analyzer için zorunlu)
        val cleanUrl = sanitizeUrlForCapture(url)
        val nodesArray = JSONArray()
        if (cleanUrl.isNotEmpty()) {
            nodesArray.put(JSONObject().apply {
                put("text", cleanUrl)
                put("visibleToUser", true)
            })
        }
        for (i in 0 until rawNodes.length()) {
            val n = rawNodes.getJSONObject(i)
            if (n.optString("text") != cleanUrl) {
                nodesArray.put(n)
            }
        }

        Log.d(TAG_GIDA, "Processing window $browserPackage ($appName) -> URL: $url | Texts: ${screenTextList.size} | Nodes: ${nodesArray.length()} | Images: ${imageBounds.size}")

        if (url.isEmpty() && visibleText.isEmpty() && nodesArray.length() == 0) {
            return
        }

        val currentTime = System.currentTimeMillis()
        val isoFormatter = SimpleDateFormat("yyyy-MM-dd'T'HH:mm:ss.SSSXXX", Locale.US)
        val capturedAtIso = isoFormatter.format(Date(currentTime))

        // Native browser capture: no Flutter engine or Dart queue is involved from here on.
        val rawNodeTexts = buildList {
            for (i in 0 until rawNodes.length()) {
                val node = rawNodes.getJSONObject(i)
                val text = node.optString("text", "").trim()
                val description = node.optString("contentDescription", "").trim()
                val chosen = text.ifEmpty { description }
                if (chosen.isNotEmpty()) add(chosen)
            }
        }
        val browserCapture = BrowserCaptureMapper.map(
            packageName = browserPackage,
            appName = appName,
            eventType = eventType,
            capturedAtDevice = capturedAtIso,
            cleanUrl = cleanUrl,
            rawNodeTexts = rawNodeTexts,
            screenText = screenTextList,
        )
        submitCapture(browserCapture)

        // Optional debug copy for Flutter listeners; native upload does not depend on this.
        val json = JSONObject().apply {
            // UI & local fields
            put("url", url)
            put("page_title", title)
            put("visible_text", visibleText)
            put("browser_package", browserPackage)
            put("timestamp", currentTime.toString())
            // GiDA /v1/captures contract
            put("eventId", browserCapture.eventId)
            put("packageName", browserPackage)
            put("appName", appName)
            put("eventType", eventType)
            put("event_type", eventType)
            put("sourceType", "web")
            put("capturedAtDevice", capturedAtIso)
            put("screenText", JSONArray(screenTextList))
            put("nodes", nodesArray)
            put("isTargetApp", true)
            put("isSupportedEventType", true)
        }

        if (imageBounds.isNotEmpty() && Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            try {
                takeScreenshot(
                    Display.DEFAULT_DISPLAY,
                    mainExecutor,
                    object : TakeScreenshotCallback {
                        override fun onSuccess(screenshotResult: ScreenshotResult) {
                            serviceScope.launch(Dispatchers.IO) {
                                var swBitmap: Bitmap? = null
                                try {
                                    val hardwareBuffer = screenshotResult.hardwareBuffer
                                    try {
                                        val hwBitmap = Bitmap.wrapHardwareBuffer(
                                            hardwareBuffer,
                                            screenshotResult.colorSpace,
                                        )
                                        swBitmap = hwBitmap?.copy(Bitmap.Config.ARGB_8888, false)
                                    } finally {
                                        hardwareBuffer.close()
                                    }

                                    val imagePaths = swBitmap?.let { bitmap ->
                                        cropAndEnqueueImages(bitmap, imageBounds, browserPackage)
                                    } ?: emptyList()

                                    json.put("image_paths", JSONArray(imagePaths))
                                    emitEvent(json)
                                    if (imagePaths.isNotEmpty()) {
                                        try {
                                            browserImageUploadCoordinator?.requestUpload()
                                        } catch (e: CancellationException) {
                                            throw e
                                        } catch (e: Exception) {
                                            Log.w(
                                                TAG_GIDA,
                                                "Browser image upload trigger failed: ${e.javaClass.simpleName}",
                                            )
                                        }
                                    }
                                } catch (e: CancellationException) {
                                    throw e
                                } catch (e: Exception) {
                                    Log.e(TAG_GIDA, "Exception processing browser screenshot", e)
                                    json.put("image_paths", JSONArray())
                                    emitEvent(json)
                                } finally {
                                    swBitmap?.recycle()
                                }
                            }
                        }

                        override fun onFailure(errorCode: Int) {
                            Log.w(TAG_GIDA, "takeScreenshot failed with code: $errorCode")
                            json.put("image_paths", JSONArray())
                            emitEvent(json)
                        }
                    }
                )
            } catch (e: Exception) {
                Log.e(TAG_GIDA, "Exception calling takeScreenshot", e)
                json.put("image_paths", JSONArray())
                emitEvent(json)
            }
        } else {
            json.put("image_paths", JSONArray())
            emitEvent(json)
        }
    }

    private fun resolveAppName(packageName: String): String {
        return try {
            val appInfo = packageManager.getApplicationInfo(packageName, 0)
            packageManager.getApplicationLabel(appInfo).toString()
        } catch (e: Exception) {
            packageName
        }
    }

    private fun emitEvent(json: JSONObject) {
        mainHandler.post {
            eventSink?.let { sink ->
                sink.success(json.toString())
                Log.d(TAG_GIDA, "Sent debug capture to Flutter EventSink (${json.optJSONArray("image_paths")?.length() ?: 0} images)")
            }
        }
    }

    private fun findWebViewNode(node: AccessibilityNodeInfo): AccessibilityNodeInfo? {
        val queue = ArrayDeque<AccessibilityNodeInfo>()
        queue.add(node)
        var count = 0
        while (queue.isNotEmpty() && count < 100) {
            val current = queue.removeFirst()
            count++
            val className = current.className?.toString() ?: ""
            if (className.contains("WebView", ignoreCase = true)) {
                return current
            }
            for (i in 0 until current.childCount) {
                current.getChild(i)?.let { queue.add(it) }
            }
        }
        return null
    }

    private fun extractImageBounds(rootNode: AccessibilityNodeInfo): List<Rect> {
        val boundsList = mutableListOf<Rect>()
        // 1. MUST HAVE A WEBVIEW: If there is no WebView (e.g. typing in address bar, home screen), do NOT capture images!
        val webViewNode = findWebViewNode(rootNode) ?: return emptyList()

        val queue = ArrayDeque<AccessibilityNodeInfo>()
        queue.add(webViewNode)
        var count = 0

        while (queue.isNotEmpty() && count < 500) {
            val current = queue.removeFirst()
            count++

            val className = current.className?.toString() ?: ""
            val viewId = current.viewIdResourceName?.toString() ?: ""

            // Exclude browser controls and buttons
            val isBrowserControl = viewId.contains("com.android.chrome:id") ||
                    viewId.contains("toolbar") ||
                    viewId.contains("button") ||
                    className.contains("Button", ignoreCase = true)

            // True web images inside WebView
            val isImage = (className.contains("Image", ignoreCase = true) ||
                    className.contains("Picture", ignoreCase = true) ||
                    viewId.contains("image", ignoreCase = true) ||
                    viewId.contains("photo", ignoreCase = true) ||
                    viewId.contains("img", ignoreCase = true)) && !isBrowserControl

            if (isImage && current.isVisibleToUser) {
                val rect = Rect()
                current.getBoundsInScreen(rect)

                // Minimum size: 150x120 to ignore small arrows, icons, and bullets, and must be in web view area
                if (rect.width() >= 150 && rect.height() >= 120 && rect.top >= 250 && rect.bottom <= 2350) {
                    val isDuplicateOrSub = boundsList.any { existing ->
                        (Math.abs(existing.left - rect.left) < 30 && Math.abs(existing.top - rect.top) < 30) ||
                                existing.contains(rect)
                    }
                    if (!isDuplicateOrSub) {
                        boundsList.add(rect)
                        if (boundsList.size >= 8) break
                    }
                }
            }

            for (i in 0 until current.childCount) {
                current.getChild(i)?.let { queue.add(it) }
            }
        }
        return boundsList
    }

    private suspend fun cropAndEnqueueImages(
        bitmap: Bitmap,
        imageBounds: List<Rect>,
        browserPackage: String,
    ): List<String> {
        val queue = browserImageQueue
        if (queue == null) {
            Log.w(TAG_GIDA, "Browser image queue unavailable; skipping ${imageBounds.size} crop(s)")
            return emptyList()
        }
        val savedPaths = mutableListOf<String>()
        val captureDir = File(cacheDir, "captures")
        if (!captureDir.exists()) {
            captureDir.mkdirs()
        }

        val timestamp = System.currentTimeMillis()
        for ((index, rect) in imageBounds.withIndex()) {
            var cropped: Bitmap? = null
            var tempFile: File? = null
            try {
                val x = rect.left.coerceIn(0, bitmap.width - 1)
                val y = rect.top.coerceIn(0, bitmap.height - 1)
                val w = rect.width().coerceAtMost(bitmap.width - x)
                val h = rect.height().coerceAtMost(bitmap.height - y)

                if (w > 50 && h > 50) {
                    val crop = Bitmap.createBitmap(bitmap, x, y, w, h)
                    cropped = crop
                    val file = File(captureDir, "img_${timestamp}_$index.jpg")
                    tempFile = file
                    FileOutputStream(file).use { out ->
                        crop.compress(Bitmap.CompressFormat.JPEG, 85, out)
                    }
                    val queued = queue.enqueueFile(file, browserPackage)
                    if (queued != null) {
                        savedPaths.add(queued.file.absolutePath)
                        tempFile = null // moved into durable queue storage
                    } else {
                        file.delete()
                        tempFile = null
                    }
                }
            } catch (e: CancellationException) {
                throw e
            } catch (e: Exception) {
                Log.e(TAG_GIDA, "Error cropping/enqueueing browser image index $index", e)
            } finally {
                tempFile?.delete()
                cropped?.recycle()
            }
        }
        return savedPaths
    }

    private fun extractTitle(rootNode: AccessibilityNodeInfo): String {
        val webViewNode = findWebViewNode(rootNode)
        val title = webViewNode?.contentDescription?.toString()?.trim() ?: ""
        if (title.isNotEmpty()) return title
        return rootNode.text?.toString() ?: ""
    }

    private fun extractUrl(node: AccessibilityNodeInfo): String {
        val queue = ArrayDeque<AccessibilityNodeInfo>()
        queue.add(node)
        while (queue.isNotEmpty()) {
            val current = queue.removeFirst()
            val className = current.className?.toString() ?: ""
            val viewId = current.viewIdResourceName?.toString() ?: ""

            if (className.contains("EditText", ignoreCase = true) ||
                className.contains("AutoCompleteTextView", ignoreCase = true) ||
                viewId.contains("url_bar", ignoreCase = true) ||
                viewId.contains("search_box", ignoreCase = true) ||
                viewId.contains("location_bar", ignoreCase = true)) {
                val text = current.text?.toString()
                if (!text.isNullOrEmpty()) {
                    return text
                }
            }

            for (i in 0 until current.childCount) {
                current.getChild(i)?.let { queue.add(it) }
            }
        }
        return ""
    }

    private fun extractScreenTextList(node: AccessibilityNodeInfo): List<String> {
        val list = mutableListOf<String>()
        val queue = ArrayDeque<AccessibilityNodeInfo>()
        queue.add(node)
        var count = 0
        while (queue.isNotEmpty() && count < 250) {
            val current = queue.removeFirst()
            count++

            if (current.isVisibleToUser) {
                val text = current.text?.toString()?.trim()
                val desc = current.contentDescription?.toString()?.trim()
                if (!text.isNullOrEmpty() && text.length > 1) {
                    list.add(text)
                } else if (!desc.isNullOrEmpty() && desc.length > 1) {
                    list.add(desc)
                }
            }

            for (i in 0 until current.childCount) {
                current.getChild(i)?.let { queue.add(it) }
            }
        }
        return list
    }

    private fun extractNodesArray(rootNode: AccessibilityNodeInfo): JSONArray {
        val arr = JSONArray()
        val queue = ArrayDeque<AccessibilityNodeInfo>()
        queue.add(rootNode)
        var count = 0
        while (queue.isNotEmpty() && count < 150) {
            val current = queue.removeFirst()
            count++

            // Parola ve gizli alanları ASLA toplama
            if (current.isPassword) {
                continue
            }

            if (current.isVisibleToUser) {
                val text = current.text?.toString()?.trim()
                val desc = current.contentDescription?.toString()?.trim()
                val className = current.className?.toString()
                val viewId = current.viewIdResourceName?.toString()

                if (!text.isNullOrEmpty() || !desc.isNullOrEmpty()) {
                    val nodeText = if (!text.isNullOrEmpty()) text else desc
                    val nodeObj = JSONObject().apply {
                        put("text", nodeText)
                        if (!desc.isNullOrEmpty()) put("contentDescription", desc)
                        put("visibleToUser", true)
                        put("className", className ?: JSONObject.NULL)
                        put("viewIdResourceName", viewId ?: JSONObject.NULL)
                        put("isClickable", current.isClickable)
                        put("isEditable", current.isEditable)
                    }
                    arr.put(nodeObj)
                }
            }

            for (i in 0 until current.childCount) {
                current.getChild(i)?.let { queue.add(it) }
            }
        }
        return arr
    }

    private fun handleApp(event: AccessibilityEvent){
        val packageName = event.packageName?.toString() ?: return
        val appName = RISK_ANALYSIS_APPS[packageName] ?: return
        // --- SCREENSHOT LOGIC ---
        val now = System.currentTimeMillis()
        val isIgnorable = isIgnorableEvent(event)

        val lastMeaningfulEventTime = lastMeaningfulEventTimeByPackage.getOrPut(packageName) { AtomicLong(now) }
        if (!isIgnorable) {
            lastMeaningfulEventTime.set(now)
        }

        val activeJob = debounceJobs[packageName]
        if (activeJob == null || !activeJob.isActive) {
            // No job running, or it finished. Launch a new one.
            debounceJobs[packageName] = serviceScope.launch {
                monitorScreenSettle(packageName, lastMeaningfulEventTime)
            }
        } else if (isPackageSettled[packageName] == true && !isIgnorable) {
            // Screen was settled (watching video), but now it's moving again.
            // Cancel the video timer and restart the debounce monitor.
            activeJob.cancel()
            debounceJobs[packageName] = serviceScope.launch {
                monitorScreenSettle(packageName, lastMeaningfulEventTime)
            }
        }
        // If the job is active AND it's NOT settled, we do absolutely nothing!
        // The active job will naturally wake up, see the updated lastEventTime, and sleep again.

        // --- SUMMARY LOGIC ---
        val lastSummaryTime = lastSummaryTimeByPackage[packageName] ?: 0L
        val shouldSendSummary = now - lastSummaryTime >= SUMMARY_THROTTLE_MS

        if (!shouldSendSummary) return

        lastSummaryTimeByPackage[packageName] = now
        val capturedAt = OffsetDateTime.now()
        val capturedEventName = eventName(event.eventType)

        Log.d(TAG, "Captured event for $appName: $capturedEventName")

        val screenSummary = collectScreenSummary()
        Log.d(
            TAG,
            "Captured screen summary: app=$appName, event=$capturedEventName, " +
                    "package=$packageName, nodeCount=${screenSummary.nodeCount}, " +
                    "textCount=${screenSummary.texts.size}"
        )

        val queuedCapture = AccessibilityCaptureMapper.map(
            packageName = packageName,
            appName = appName,
            eventType = capturedEventName,
            screenSummary = screenSummary,
            isTargetApp = RISK_ANALYSIS_APPS.containsKey(packageName),
            isSupportedEventType = event.eventType == AccessibilityEvent.TYPE_WINDOW_STATE_CHANGED ||
                    event.eventType == AccessibilityEvent.TYPE_WINDOW_CONTENT_CHANGED,
            capturedAt = capturedAt,
        )
        submitCapture(queuedCapture)
    }

    private fun submitCapture(queuedCapture: QueuedCapture) {
        val submission = captureInitializationBuffer.submit(queuedCapture)
        when (submission) {
            CaptureSubmissionResult.BUFFERED_AFTER_DROPPING_OLDEST ->
                Log.w(TAG, "Capture initialization buffer was full; its oldest capture was discarded")

            CaptureSubmissionResult.UNAVAILABLE ->
                Log.w(TAG, "Persistent capture pipeline is unavailable; capture was not submitted")

            CaptureSubmissionResult.SUBMITTED,
            CaptureSubmissionResult.BUFFERED,
                -> Unit
        }
    }

    private suspend fun monitorScreenSettle(packageName: String, lastMeaningfulEventTime: AtomicLong) {
        isPackageSettled[packageName] = false

        // 1. Debounce Phase (Wait for Screen to Settle)
        while (true) {
            val timeSinceLastEvent = System.currentTimeMillis() - lastMeaningfulEventTime.get()
            if (timeSinceLastEvent >= SCREENSHOT_DEBOUNCE_MS) {
                break // Screen has settled!
            }
            delay(SCREENSHOT_DEBOUNCE_MS - timeSinceLastEvent)
        }

        // 2. Screen Settled! Take one-shot screenshot.
        Log.d(TAG, "SCREENSHOT: Screen has settled, taking screenshot")
        triggerScreenshot(packageName)
        isPackageSettled[packageName] = true

        // 3. Periodic Video Timer Phase
        // Keep this modular so it can be easily commented out or disabled if needed.
        while (true) {
            delay(60_000L) // 1 minute timer for video watching
            if (AccessibilityState.isPaused.value) continue

            Log.d(TAG, "SCREENSHOT: Periodic video screenshot triggered for $packageName")
            triggerScreenshot(packageName)
        }
    }

    private fun triggerScreenshot(packageName: String) {
        if (!screenshotInProgress.compareAndSet(false, true)) return

        takeScreenshot(Display.DEFAULT_DISPLAY, mainExecutor, object : TakeScreenshotCallback {
            override fun onFailure(p0: Int) {
                screenshotInProgress.set(false)
                Log.e(TAG, "SCREENSHOT: Error taking screenshot $p0")
            }

            override fun onSuccess(screenshotResult: ScreenshotResult) {
                Log.d(TAG, "Success taking screenshot")
                serviceScope.launch {
                    var bitmap: Bitmap? = null
                    try {
                        Log.d(TAG, "SCREENSHOT: Processing image")
                        bitmap = Bitmap.wrapHardwareBuffer(
                            screenshotResult.hardwareBuffer,
                            screenshotResult.colorSpace,
                        ) ?: throw IllegalStateException("Could not create bitmap from screenshot")

                        screenshotQueue?.enqueue(bitmap, packageName)
                        screenshotUploadCoordinator?.requestUpload()
                    } catch (error: Exception) {
                        Log.e(TAG, "SCREENSHOT: Screenshot processing failed: ${error.message}", error)
                    } finally {
                        bitmap?.recycle()
                        screenshotResult.hardwareBuffer.close()
                        screenshotInProgress.set(false)
                    }
                }
            }
        })
    }

    override fun onInterrupt() {
        Log.i(TAG, "Capture accessibility service interrupted")
    }

    private fun collectScreenSummary(): ScreenSummary {
        val rootNode = rootInActiveWindow ?: return ScreenSummary()
        val rootPackageName = rootNode.packageName?.toString()
        val windowBounds = readWindowBounds(rootNode)
        return nodewalker.walk(rootNode).copy(
            rootPackageName = rootPackageName,
            windowBoundsInScreen = windowBounds,
        )
    }

    private fun readWindowBounds(rootNode: AccessibilityNodeInfo): BoundsInScreen? {
        // Use the root's own window, not a later active-window snapshot.
        return try {
            val window = rootNode.window ?: return null
            try {
                val bounds = Rect()
                window.getBoundsInScreen(bounds)
                BoundsInScreen(bounds.left, bounds.top, bounds.right, bounds.bottom)
            } finally {
                @Suppress("DEPRECATION")
                window.recycle()
            }
        } catch (_: RuntimeException) {
            // Unavailable window metadata must not discard the capture.
            null
        }
    }

    private fun logWindowContentChanged(event: AccessibilityEvent, appName: String) {
        try {
            val changeTypes = describeContentChangeTypes(event.contentChangeTypes)
            val sourceNode = try {
                event.source
            } catch (_: Throwable) {
                null
            }
            try {
                val sourceDetails = if (sourceNode != null) {
                    val bounds = Rect()
                    try {
                        sourceNode.getBoundsInScreen(bounds)
                    } catch (_: Throwable) {
                    }
                    val viewId = try {
                        sourceNode.viewIdResourceName ?: "none"
                    } catch (_: Throwable) {
                        "unknown"
                    }
                    val className = try {
                        sourceNode.className?.toString() ?: "unknown"
                    } catch (_: Throwable) {
                        "unknown"
                    }
                    val textPreview = try {
                        sourceNode.text?.let { "\"${it.toString().replace("\n", " ").take(60)}\"" } ?: "null"
                    } catch (_: Throwable) {
                        "null"
                    }
                    val descPreview = try {
                        sourceNode.contentDescription?.let { "\"$it\"" } ?: "null"
                    } catch (_: Throwable) {
                        "null"
                    }
                    val stateDesc = if (Build.VERSION.SDK_INT >= 30) {
                        try {
                            sourceNode.stateDescription?.let { "\"$it\"" } ?: "null"
                        } catch (_: Throwable) {
                            "null"
                        }
                    } else {
                        "N/A"
                    }
                    val isClickable = try {
                        sourceNode.isClickable
                    } catch (_: Throwable) {
                        false
                    }
                    val isEnabled = try {
                        sourceNode.isEnabled
                    } catch (_: Throwable) {
                        false
                    }
                    val isScrollable = try {
                        sourceNode.isScrollable
                    } catch (_: Throwable) {
                        false
                    }

                    "viewId=$viewId, class=$className, text=$textPreview, desc=$descPreview, " +
                            "state=$stateDesc, bounds=[${bounds.left},${bounds.top}][${bounds.right},${bounds.bottom}], " +
                            "clickable=$isClickable, scrollable=$isScrollable, enabled=$isEnabled"
                } else {
                    "source=null (root/window-level change or node recycled)"
                }

                val eventText = if (event.text.isNotEmpty()) " | eventText=${event.text}" else ""
                Log.i(TAG, "[$appName] WINDOW_CONTENT_CHANGED -> types=[$changeTypes] | $sourceDetails$eventText")
            } finally {
                try {
                    @Suppress("DEPRECATION")
                    sourceNode?.recycle()
                } catch (_: Throwable) {
                }
            }
        } catch (t: Throwable) {
            Log.e(TAG, "[$appName] Error in logWindowContentChanged: ${t.message}", t)
        }
    }

    private fun describeContentChangeTypes(changeTypes: Int): String {
        if (changeTypes == 0) return "CONTENT_CHANGE_TYPE_UNDEFINED"
        val types = mutableListOf<String>()
        if (changeTypes and 1 != 0) types.add("SUBTREE")
        if (changeTypes and 2 != 0) types.add("TEXT")
        if (changeTypes and 4 != 0) types.add("CONTENT_DESCRIPTION")
        if (changeTypes and 8 != 0) types.add("PANE_TITLE")
        if (changeTypes and 16 != 0) types.add("PANE_APPEARED")
        if (changeTypes and 32 != 0) types.add("PANE_DISAPPEARED")
        if (changeTypes and 64 != 0) types.add("STATE_DESCRIPTION")
        if (changeTypes and 128 != 0) types.add("DRAG_STARTED")
        if (changeTypes and 256 != 0) types.add("DRAG_DROPPED")
        if (changeTypes and 512 != 0) types.add("DRAG_CANCELLED")
        if (changeTypes and 1024 != 0) types.add("ERROR")
        if (changeTypes and 2048 != 0) types.add("ENABLED")
        return if (types.isEmpty()) "UNKNOWN ($changeTypes)" else types.joinToString("|")
    }

    private fun isIgnorableEvent(event: AccessibilityEvent): Boolean {
        // Fast path check directly on event properties to avoid IPC cost of event.source
        val className = event.className?.toString() ?: return false
        return when (className) {
            "android.widget.SeekBar",
            "android.widget.ProgressBar" -> true

            else -> false
        }
    }

    private fun requestBrowserImageUpload() {
        val coordinator = browserImageUploadCoordinator ?: return
        serviceScope.launch {
            try {
                coordinator.requestUpload()
            } catch (error: CancellationException) {
                throw error
            } catch (error: Exception) {
                Log.w(TAG, "Browser image upload failed: ${error.javaClass.simpleName}")
            }
        }
    }

    private fun initializePersistentCapturePipeline() {
        serviceScope.launch {
            var openedQueue: PersistentEventQueue? = null
            var bridge: CaptureQueueBridge? = null
            try {
                openedQueue = PersistentEventQueue.open(applicationContext)
                val coordinator = UploadCoordinator(
                    tokenStore = nativeTokenStore,
                    queue = openedQueue,
                    apiClient = CapturesApiClient(),
                    onSuccessfulUpload = { notificationPolling?.requestPoll() },
                    onBlockSnapshot = { commands -> applyBlockSnapshot(commands) },
                )
                bridge = CaptureQueueBridge(
                    scope = serviceScope,
                    queue = openedQueue,
                    uploader = coordinator,
                    diagnosticLogger = { message -> Log.w(TAG, message) },
                    pipelineLogger = { message -> Log.i(PHASE5A_TAG, message) },
                )
                val newScreenshotQueue = PersistentScreenshotQueue(applicationContext)
                val newScreenshotCoordinator = ScreenshotUploadCoordinator(
                    tokenStore = nativeTokenStore,
                    queue = newScreenshotQueue,
                    apiClient = MultipartScreenshotApiClient(),
                )
                val newBrowserImageQueue = PersistentBrowserImageQueue(applicationContext)
                val newBrowserImageCoordinator = ScreenshotUploadCoordinator(
                    tokenStore = nativeTokenStore,
                    queue = newBrowserImageQueue,
                    apiClient = MultipartScreenshotApiClient(),
                    logger = { message -> Log.i("BrowserImageUpload", message) },
                )
                val installed = synchronized(persistentLifecycleLock) {
                    if (serviceDestroyed) {
                        false
                    } else {
                        persistentQueue = openedQueue
                        captureQueueBridge = bridge

                        // Initialize social and browser screenshot pipelines
                        screenshotQueue = newScreenshotQueue
                        screenshotUploadCoordinator = newScreenshotCoordinator
                        browserImageQueue = newBrowserImageQueue
                        browserImageUploadCoordinator = newBrowserImageCoordinator
                        true
                    }
                }
                if (installed) {
                    openedQueue = null
                    val attachResult = captureInitializationBuffer.attach(bridge)
                    if (attachResult.rejectedCount > 0) {
                        Log.w(TAG, "Persistent bridge rejected ${attachResult.rejectedCount} buffered capture(s)")
                    }
                    bridge.onServiceStarted()
                    screenshotUploadCoordinator?.requestUpload()
                    browserImageUploadCoordinator?.requestUpload()
                    persistentInitializationGate.initializationSucceeded()
                    bridge = null
                }
            } catch (error: CancellationException) {
                throw error
            } catch (error: Exception) {
                Log.e(TAG, "Persistent capture pipeline initialization failed: ${error.javaClass.simpleName}")
                synchronized(persistentLifecycleLock) {
                    if (bridge != null && captureQueueBridge === bridge) {
                        captureQueueBridge = null
                        screenshotQueue = null
                        screenshotUploadCoordinator = null
                        browserImageQueue = null
                        browserImageUploadCoordinator = null
                    }
                    if (openedQueue == null && persistentQueue != null) {
                        openedQueue = persistentQueue
                        persistentQueue = null
                    }
                }
                persistentInitializationGate.initializationFailed()
            } finally {
                withContext(NonCancellable) {
                    bridge?.close()
                    openedQueue?.close()
                }
            }
        }
    }


}
