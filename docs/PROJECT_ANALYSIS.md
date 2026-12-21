# GiDA (`digital_assistant`) — Complete Project Analysis

> **Purpose of this document.** This is a single, self-contained reference for any developer or AI agent who needs to understand this repository without reading every file first. It was produced by reading the source code, tests, documentation and git history at commit `a2464b5` (merge of PR #10 `feature/UI-overhaul`, branch `main`). It describes **what exists in the code today**, not only what the docs claim.
>
> **Audience.** Written to be readable by a non-developer product owner *and* precise enough for engineers. Section 20 is a glossary of the Turkish terms that appear in the UI and code.
>
> **Status of the code.** No build or test was run while writing this document (`flutter`/`dart` were not on the machine's `PATH`); all statements come from static reading of the source and from the repository's docs/tests. Items that are known to be stale or contradictory are collected in Section 19.
>
> **Implementation update (native browser pipeline).** Sections 7, 8, 13, 15 and 17 describe the state at commit `a2464b5`, before the native rewrite. Since then the uncommitted working tree moves browser capture, `/v1/captures` upload, page-image crop upload, server block-command execution and the persistent website blacklist into the Kotlin `CaptureAccessibilityService`. The active Flutter runtime (`lib/app/gida_runtime.dart`) no longer listens to browser capture events or uploads/flushes them; the EventChannel is only an optional debug output. The Kotlin codec is v3 (still reading v2 social records), the web payload uses `sourceType: "web"` with URL-first text-only nodes, browser multipart uploads use the legacy `package_name` field, partial server acknowledgements quarantine the head batch durably until an explicit re-auth, and blocked sites persist in a session-scoped DataStore that is cleared on unpair/revocation. The legacy Dart `ContentSender` upload code and `lib/legacy/ui/home_screen.dart` remain in the tree as unreachable reference code. These changes still need a device build/test.

---

## Table of contents

1. [What this project is (plain language)](#1-what-this-project-is-plain-language)
2. [The two merged halves and the git history](#2-the-two-merged-halves-and-the-git-history)
3. [Repository map](#3-repository-map)
4. [System architecture](#4-system-architecture)
5. [App startup, pairing, authentication and revocation](#5-app-startup-pairing-authentication-and-revocation)
6. [Permissions the app asks for](#6-permissions-the-app-asks-for)
7. [Capture pipelines](#7-capture-pipelines)
8. [Blocking websites (local blacklist + overlay)](#8-blocking-websites-local-blacklist--overlay)
9. [App limits (daily usage limits)](#9-app-limits-daily-usage-limits)
10. [Screen time measurement and upload](#10-screen-time-measurement-and-upload)
11. [Installed-apps sync](#11-installed-apps-sync)
12. [Notifications](#12-notifications)
13. [Native ↔ Flutter bridge contract (all channels)](#13-native--flutter-bridge-contract-all-channels)
14. [Backend HTTP API contract](#14-backend-http-api-contract)
15. [Local storage inventory](#15-local-storage-inventory)
16. [Flutter UI (the new GiDA interface)](#16-flutter-ui-the-new-gida-interface)
17. [Legacy Flutter code (still used underneath the new UI)](#17-legacy-flutter-code-still-used-underneath-the-new-ui)
18. [Tests](#18-tests)
19. [Build, run and tooling](#19-build-run-and-tooling)
20. [Known discrepancies, stale docs, gaps and risks](#20-known-discrepancies-stale-docs-gaps-and-risks)
21. [Glossary (Turkish → English)](#21-glossary-turkish--english)

---

## 1. What this project is (plain language)

**GiDA** is an Android app (Flutter front end + native Kotlin Android service) that uses Android's **AccessibilityService** to see what a phone user is doing on their screen and to act on it. It talks to a remote backend at `https://api.152-70-40-87.nip.io`.

The app does five main jobs:

1. **Browser monitoring (the "Memduh" half).** When the user browses the web in Chrome, Firefox, Samsung Internet, Opera, Edge or Brave, GiDA reads the page URL, title, visible text, UI node tree and captures the images embedded in the page. It debounces page changes, sends the capture (text + cropped JPEG screenshots of in-page images) to the backend. The backend can reply with **commands** telling the phone to block a website; GiDA then shows a full-screen "This site is blocked by GiDA" overlay when that URL is visited.
2. **Social-app monitoring (the "team" half).** When the user opens WhatsApp, Instagram or Facebook, GiDA extracts a limited summary of on-screen text/nodes (max 100 nodes / 20 texts, throttled to once every 5 s per app), persists it in a durable on-device queue, uploads batches to the backend, and periodically takes full-screen screenshots (at most one at a time; first after a 1 s settle, then every 60 s while the app stays in the foreground) which it uploads as JPEG.
3. **Screen time.** It measures how long each app has been in the foreground today (Europe/Istanbul day) using Android usage events, shows it in the UI, syncs full daily totals (all measured packages, with up to 7 days of backfill) to the backend.
4. **Daily app limits.** It fetches per-app daily limits from the backend (`GET /v1/limits`, ETag-cached, kept fresh via SSE `limits_changed` events), monitors foreground apps, and posts a local Android notification when an app's daily limit is used up.
5. **Remote notifications.** It polls the backend notification inbox (`GET /v1/notifications/pending`), shows Android notifications, acknowledges each one, and uses a server-sent-events (SSE) stream only as a wake-up signal for new work. It also syncs the list of installed launcher apps to the backend.

A **device is paired** with the backend by entering a short pairing code in the app; the backend returns a device JWT that is stored encrypted on the phone. The device JWT is the single credential used by every network call (captures, screenshots, limits, screen time, device apps, notifications). If the backend ever answers `401`, the app clears/revokes the token and sends the user back to the pairing screen.

---

## 2. The two merged halves and the git history

The repository is a merge of two independently developed apps that both used the same package name (`com.example.accessibility_service` in Android, `accessibility_service` in Dart) and the same accessibility-service entry point:

| Half | Origin | What it contributed |
| --- | --- | --- |
| **Browser monitoring** | Memduh's app | `handleBrowser` / `processActiveWindow` in `CaptureAccessibilityService.kt`, URL extraction, node/image extraction, `takeScreenshot` + cropping, local blacklist and the Turkish block overlay; on the Flutter side `ContentSender`, `CapturedContent`, `AccessibilityService` (`com.gida.app/accessibility_events` + `com.gida.app/accessibility_control`), and the legacy browser dashboard (`lib/legacy/ui/home_screen.dart`, `log_screen.dart`). |
| **Social-app monitoring + backend integration** | Team's app | The `RISK_ANALYSIS_APPS` map (WhatsApp/Instagram/Facebook), `NodeWalker`/`ScreenSummary`, durable capture queue (`PersistentEventQueue`), `UploadCoordinator`/`CapturesApiClient`, screenshot queue + uploader, encrypted token store (`NativeTokenStore`), re-authentication flow, limits subsystem, screen-time measurement & sync, device-apps sync, notification inbox + SSE stream + persistent notification store, and the first "GiDA" UI iteration. |

### Commit / PR timeline (most recent first, condensed)

```
a2464b5  Merge PR #10 feature/UI-overhaul        (current HEAD of main)
  ├─ 9766f4a Sync installed apps and report screen time for all measured packages
  ├─ 00fe97d Remove View all from Home resources and shrink the welcome logo
  ├─ 6f984b2 Redesign the GiDA settings screen ...
  ├─ a68d24e Redesign the GiDA home screen ...
  ├─ ff99e76 Redesign the GiDA app usage screen and show seconds
  ├─ abd2a00 / 0c3ab10 / 6a037ec / e82896d / 6b1e022 ... UI overhaul commits
  └─ f976e97 UI Overhaul
8a93cb4  Add a daily usage limits page to Screen Time
0832a15  Fix Android app limit checks on app exit
4efb41a  Preserve daily Android screen time across reboots
a1fd1d7  Add Android daily app limit notifications
e9912b2  Fix screen time counting for stopped Android apps
3fecfd4  Exclude emulator downtime from screen time
20f8c54  Merge PR #9 feature/screen-time-upload
24c760e  Merge PR #8 combine-browser-functionality-from-memduh   (the two halves joined)
...      PR #7 notification-stream, PR #4 notifications, PR #2 Login-Sunucu_Api, PR #1 initial
c17b42b  "Delete placaeholder server package"  (removed the old FastAPI server/ folder)
```

- Remote: `origin` (GitHub, `sinemadalan/digital_assistant`); branches `main`, `origin/feature/UI-overhaul`, `origin/feature/app-limits`.
- The `eskiler/` ("old stuff") folder that used to hold older prototypes was removed by the owner and is not referenced by the app.
- There is **no backend source in this repository anymore**; the backend lives elsewhere. Every note in `README.md` about `server/main.py`, FastAPI, `http://127.0.0.1:8000`, `/image_capture`, `/capture`, etc. is stale (see Section 20).

---

## 3. Repository map

```text
.
├── README.md                     # Turkish overview — partly stale (see §20)
├── pubspec.yaml                  # Flutter app "accessibility_service", assets, deps
├── pubspec.lock
├── l10n.yaml                     # gen-l10n config: lib/l10n/app_en.arb template -> lib/l10n/generated/
├── analysis_options.yaml
├── assets/
│   └── images/gida_logo.png      # the only bundled asset (used by GidaLogo widget)
├── docs/
│   ├── stitch-ui-integration.md  # describes the GiDA UI overhaul, channels, deliberate deviations
│   ├── app-limits-contract.md    # /v1/limits, ETag, SSE limits_changed, local notification rules
│   ├── NOTIFICATIONS.md          # staged notification story (legacy → inbox), test button
│   ├── NOTIFICATION_API.md       # GET pending / ack / SSE stream contract
│   └── NOTIFICATION_STORAGE.md   # persistent inbox state machine and limits
├── lib/
│   ├── main.dart                 # 6 lines: runApp(const GidaApp())
│   ├── app/
│   │   ├── gida_app.dart         # MaterialApp, theme/locale persistence (flutter_secure_storage)
│   │   ├── gida_runtime.dart     # ChangeNotifier: enrollment, auth, permissions, captures, limits, health
│   │   ├── gida_strings.dart     # format helpers + 3 untranslated string constants
│   │   └── gida_theme.dart       # light/dark GidaColors + ThemeData
│   ├── screens/
│   │   ├── gida_shell.dart       # Root state machine: starting/welcome/pairing/permissions/dashboard/usage
│   │   ├── welcome_screen.dart
│   │   ├── pairing_screen.dart
│   │   ├── permissions_screen.dart
│   │   ├── home_screen.dart
│   │   ├── usage_screen.dart
│   │   └── settings_screen.dart
│   ├── widgets/
│   │   ├── gida_widgets.dart     # shared cards, buttons, status pills, GidaLogo, bottom nav, etc.
│   │   └── gida_onboarding_background.dart  # CustomPainter background
│   ├── services/
│   │   └── external_link_service.dart       # com.gida.app/external_links wrapper
│   ├── l10n/
│   │   ├── app_en.arb            # 119 keys (template)
│   │   ├── app_tr.arb            # 119 keys (identical key set)
│   │   └── generated/            # gitignored — produced by `flutter gen-l10n`
│   └── legacy/                   # older code retained and still imported by the new UI
│       ├── main.dart             # old entry point (NOT used; kept for reference)
│       ├── Util/
│       │   ├── accessibility_service_manager.dart  # com.your.package/* channels
│       │   ├── enroll_result.dart
│       │   └── user_auth_manager.dart              # flutter_secure_storage JWT + enroll helper
│       ├── models/captured_content.dart
│       ├── services/
│       │   ├── accessibility_service.dart          # com.gida.app/accessibility_events + control
│       │   ├── content_sender.dart                 # browser capture uploader + command parser
│       │   └── screen_time_service.dart            # com.gida.app/screen_time + usage_limits
│       ├── pages/  (control_panel.dart, login_page.dart, screen_time_page.dart, usage_limits_page.dart)
│       └── ui/     (home_screen.dart, log_screen.dart, screen_time_usage.dart)
├── test/                         # 9 Flutter test files
└── android/
    ├── settings.gradle.kts, build.gradle.kts, gradle.properties
    └── app/
        ├── build.gradle.kts
        └── src/
            ├── main/
            │   ├── AndroidManifest.xml
            │   ├── res/xml/accessibility_capture_service.xml
            │   └── kotlin/com/example/accessibility_service/
            │       ├── MainActivity.kt
            │       ├── CaptureAccessibilityService.kt
            │       ├── NativeTokenStore.kt
            │       ├── Util/            # NodeWalker, ScreenSummary, etc.
            │       ├── networking/      # CapturesApiClient, LimitsApiClient, NotificationsApiClient, DevicePostApiClient, stream transports, JSON parsers
            │       ├── persistence/     # PersistentEventQueue, CaptureBinaryCodec, ring-file storage
            │       ├── upload/          # UploadCoordinator, CaptureQueueBridge, CaptureInitializationBuffer, AccessibilityCaptureMapper
            │       ├── screenshot/      # ScreenshotQueue, ScreenshotUploadCoordinator, ScreenshotApiClient
            │       ├── screentime/      # ScreenTimeReader, ForegroundUsage, ScreenTimeSyncWorker, ScreenTimeSnapshot, CheckpointStore
            │       ├── limits/          # LimitsApiClient glue, LimitsStore, LimitsRefresher, AppLimitsRuntime, LimitMonitor
            │       ├── deviceapps/      # DeviceAppsSyncWorker, DeviceAppsSync, DeviceAppsPackageReceiver
            │       └── notification/    # polling controller, inbox cycle, stream runner, persistent store, presenter, channels
            └── test/kotlin/...          # 37 JVM unit-test files (no androidTest/)
```

**Key names to remember**

| Thing | Value |
| --- | --- |
| Dart package name | `accessibility_service` (so imports are `package:accessibility_service/...`) |
| Android namespace / applicationId | `com.example.accessibility_service` |
| Backend base URL (hard-coded) | `https://api.152-70-40-87.nip.io` |
| Accessibility service class | `com.example.accessibility_service.CaptureAccessibilityService` |
| App label shown by Android | `accessibility_service` (manifest); the UI brand is **GiDA** |

---

## 4. System architecture

```mermaid
flowchart TB
    subgraph Phone["Android phone"]
        subgraph Flutter["Flutter UI (lib/)"]
            UI["GiDA screens\nWelcome · Pairing · Permissions · Home · Usage · Settings"]
            RT["GidaRuntime (ChangeNotifier)"]
            CS["ContentSender (legacy, browser pipeline)"]
            STS["ScreenTimeService (legacy)"]
            AS["AccessibilityManager / AccessibilityService (legacy wrappers)"]
        end

        subgraph Native["Kotlin native layer (android/...)"]
            MA["MainActivity\nFlutter channels"]
            CAS["CaptureAccessibilityService\nAccessibilityService"]
            NTS["NativeTokenStore\nAES/GCM + DataStore"]
            Q["PersistentEventQueue\nmmap ring file"]
            UP["CaptureQueueBridge + UploadCoordinator"]
            SQ["PersistentScreenshotQueue + ScreenshotUploadCoordinator"]
            LIM["AppLimitsRuntime + LimitsStore + LimitMonitor"]
            ST["ScreenTimeReader + SyncWorker"]
            DA["DeviceAppsSyncWorker"]
            NOT["NotificationPollingController + InboxCycle + StreamRunner + PersistentNotificationStore"]
        end
    end

    subgraph Server["Backend https://api.152-70-40-87.nip.io"]
        API["/v1/enroll · /v1/captures · /v1/captures/screenshot\n/v1/limits · /v1/screen-time · /v1/device-apps\n/v1/notifications/pending · /ack · /stream · /health"]
    end

    UI --> RT
    RT --> CS
    RT --> STS
    RT --> AS
    AS <-->|"EventChannel accessibility_events\nMethodChannel accessibility_control"| MA
    AS <-->|"MethodChannel accessibility_commands\nEventChannels auth_status / accessibility_status"| MA
    MA <-->|"MethodChannel screen_time\nEventChannel usage_limits"| STS
    MA --- NTS
    CAS --- NTS
    CAS --> Q --> UP
    CAS --> SQ
    CAS --> LIM
    CAS --> NOT
    CAS --> ST
    CAS --> DA
    CAS -->|"browser JSON events"| MA
    CAS -->|"blockSite / clearBlacklist"| MA

    CS -->|"POST /v1/enroll, /v1/captures, /v1/captures/screenshot\nBearer JWT"| API
    UP -->|"POST /v1/captures"| API
    SQ -->|"POST /v1/captures/screenshot"| API
    LIM -->|"GET /v1/limits (ETag)"| API
    NOT -->|"GET pending, POST ack, SSE /stream"| API
    ST -->|"POST /v1/screen-time"| API
    DA -->|"POST /v1/device-apps"| API
    NTS -. "token changes flow" .-> UP
    NTS -.-> LIM
    NTS -.-> NOT
    NTS -.-> ST
    NTS -.-> DA
```

### The three "brains"

1. **Flutter (`lib/app/gida_runtime.dart`)** owns the UI state and drives the **browser** pipeline in Dart (`ContentSender`) plus screen-time/limits display. It never talks HTTP directly to notification/capture endpoints other than: `GET /health`, `POST /v1/enroll`, browser `POST /v1/captures`, browser `POST /v1/captures/screenshot` (all inside `ContentSender`).
2. **`CaptureAccessibilityService`** is the native brain. Once the user enables the accessibility permission, Android keeps this service alive independently of the Flutter activity. It owns the social-app capture pipeline, both native screenshot queues, the limits runtime, screen-time reader + WorkManager sync, device-apps sync and the notification poller/SSE stream.
3. **`NativeTokenStore`** is the single source of truth for the device JWT (encrypted at rest). It is written by Flutter (via channel) after enrollment and read by every native subsystem. Its `tokenChanges` StateFlow propagates to the queue uploader, limits refresher, notification poller, screen-time sync worker and device-apps worker.

### Foreground vs. background

- **Flutter activity alive:** both pipelines work. Browser captures go native → Flutter EventChannel → `ContentSender` → HTTP.
- **Flutter activity dead / service only:** only native subsystems keep working (social-app captures/screenshots, limits monitoring + notifications, screen-time sync, device-apps sync, notification inbox + SSE). Browser captures emitted by `CaptureAccessibilityService` are **dropped** when nobody is listening on the EventChannel (`eventSink == null`). The browser pipeline therefore requires the Flutter engine to be attached and listening. (See §20.)

---

## 5. App startup, pairing, authentication and revocation

### 5.1 Token storage — `NativeTokenStore`

* DataStore preferences file: **`native_auth_token_store`**.
* Stored keys: `device_id`, `device_name`, `server_url`, `ciphertext`, `iv`, `token_revoked`.
* Token encryption: **AES/GCM** with a key kept in the Android Keystore under alias **`digital_assistant_native_auth_token_aes`**; ciphertext and IV are stored as Base64 strings.
* `token_revoked == true` means the token was rejected by the server (401) and the device must pair again. While revoked, `getToken()` returns `null`.
* Key operations:
  * `getAuthInfo()` → map `{token, device_id, device_name, server_url}` (token decrypted only when not revoked).
  * `syncEnrollInfo(...)` (`setAuthInfo` channel method) — saves only if no active token exists (used for startup reconciliation).
  * `installFreshEnrollInfo(...)` (`installFreshAuthInfo` / `saveAuthInfo` channel methods) — always overwrites, clears the revoked flag, emits token change.
  * `clearAuth()` — removes stored data (logical revoke/unpair).
  * `clearTokenIfMatches(expectedToken)` — revokes **only** if the stored token is still the one that got a 401 (prevents a stale request from wiping a freshly re-enrolled token); sets `token_revoked = true` and keeps identity fields so the UI knows re-pairing is required.
  * `synchronizeExistingToken(...)` — startup path that respects the revoked flag.
  * `hasToken()` — quick check used by WorkManager scheduling.
  * Flows: `tokenChanges: StateFlow<String?>` and `reauthenticationChanges: StateFlow<Boolean>`.
* `DeviceTokenIdentity.deviceId(token)` decodes the JWT payload (no signature check — this is only for **local** storage scoping): requires three dot-separated parts, `typ == "device"`, and a canonical UUID in `sub`. The same UUID scopes the notification inbox store per device.

### 5.2 Flutter runtime initialization — `GidaRuntime.initialize()`

Called once from the GiDA shell. Order matters because native captures can arrive at any moment:

1. `_startListening()` — subscribes to `com.gida.app/accessibility_events` **before** any async auth work so early browser captures are not lost; every event is handed to `sender.enqueueContent(...)`.
2. `AccessibilityManager.isReauthenticationRequired()` and `AccessibilityManager.getAuthInfo()`.
3. A session is *complete* when `token`, `device_id`, `device_name`, `server_url` are all non-blank and `reauthenticationRequired == false`. If complete: `sender.setAuth(...)` and `_paired = true`. If the token is revoked: `_requiresPairing = true` (pairing screen with no back button). If anything throws: `sender.clearAuth()`, unpaired, `requiresPairing = true`.
4. Subscribes once to `reauthenticationRequiredStream` for the app's lifetime. If it turns `true` while paired and not currently pairing, `_handleUnauthorized()` runs: clears native auth (best effort), clears `ContentSender` auth, sets unpaired + `requiresPairing = true`. The shell then shows the pairing screen.
5. `_watchLimits()` — subscribes to the `com.gida.app/usage_limits` EventChannel (`ScreenTimeService.watchUsageLimits()`), storing `dailyLimits` and `limitsLoaded = true` (even on error, with `dailyLimits = null`).
6. `refreshPermissions()` — reads:
   * accessibility enabled → `isServiceEnabled` (`com.gida.app/accessibility_control`),
   * today's usage (`getTodayUsage` via `com.gida.app/screen_time`) → `usageAccessEnabled = list != null`; exceptions set `usageError`,
   * notification allowed → `notificationAvailability() == 'ready'` (via `com.your.package/accessibility_commands`).
7. `_checkServerHealth()` — `GET {base}/health` via `ContentSender.checkHealth()` (best-effort, only affects the stored `serverHealthy` flag).
8. `_initialized = true; notifyListeners()`.

On every `AppLifecycleState.resumed` (after init), permissions, usage and server health are refreshed again.

### 5.3 Pairing (`GidaRuntime.pair`)

1. `ContentSender.enroll(code, deviceName)` → `POST {base}/v1/enroll` with JSON `{ "code": ..., "device_name": ... }`; success requires HTTP 200/201 with non-empty `token` and `device_id`.
2. `enroll` itself does **not** yet set the sender's auth. `GidaRuntime.pair` validates token/device_id, then calls `AccessibilityManager.installFreshAuthInfo(token, deviceId, deviceName, sender.serverUrl)` → `com.your.package/accessibility_commands` method `installFreshAuthInfo` → `NativeTokenStore.installFreshEnrollInfo(...)`.
   * If storage fails: `sender.clearAuth()`, `requiresPairing` stays as-is and the UI shows `"This phone could not save its connection."` (`GidaStrings.pairingStorageError`).
3. `sender.resume()` (sets the in-memory bearer token), `_paired = true`, `_requiresPairing = false`, `_deviceName = deviceName`, refresh permissions, and if `sender.pendingCount > 0` flush the browser queue immediately.

**What happens natively when a token is installed:** `installFreshEnrollInfo` / `syncEnrollInfo` / `saveAuthInfo` callbacks (all funnel to the same helper in `MainActivity`) also trigger:
* `AppLimitsRuntime.get(context).requestRefresh()`,
* `CaptureAccessibilityService.notifyAuthTokenAvailable()` (wakes the capture queue bridge and screenshot uploader),
* `scheduleDeviceDataSync()` (WorkManager: `ScreenTimeSyncWorker` + `DeviceAppsSyncWorker`).

**Pairing error mapping in the UI** (`PairingScreen` + `app_*.arb`): 400 → invalid/expired code, 409 → code already used / duplicate, 429 → too many attempts, other HTTP codes → shown with the status, network failure → generic network error (never fabricates a pairing code). The code and phone-name fields start empty with hints.

**Revoking / unpairing** (`GidaRuntime.revokeAccess`, confirmed from Settings): `AccessibilityManager.clearAuth()` (`clearAuthInfo`) + `sender.clearAuth()`, reset UI state. The shell resets to onboarding.

### 5.4 Revocation triggered by the server (401 handling)

Every network client reacts to `401` by revoking **that same token**:

| Component | 401 behaviour |
| --- | --- |
| `ContentSender` (Dart, browser) | re-queues current batch, `_blocked = 'reenroll'`, clears auth, calls `onUnauthorized` → `GidaRuntime._handleUnauthorized()` (clears native auth, back to pairing). |
| `UploadCoordinator` (native captures) | `tokenStore.clearTokenIfMatches(token)` → `TokenRevoked` outcome; token change wakes `CaptureQueueBridge` which waits for a new token. |
| `ScreenshotUploadCoordinator` | `Unauthorized` result → `tokenStore.clearTokenIfMatches(token)`. |
| `LimitsRefresher` | `invalidateToken(token)` → `clearTokenIfMatches`. |
| `NotificationPollingController` / `NotificationInboxCycle` / ack | `UNAUTHORIZED` → `clearTokenIfMatches`. |
| `NotificationStreamRunner` | 401 → `clearTokenIfMatches`. |
| `ScreenTimeSyncWorker` / `DeviceAppsSyncWorker` | `Unauthorized` → `clearTokenIfMatches`. |

Once the token is cleared, the `tokenChanges` flow emits `null`, `reauthenticationChanges` emits `true`, and Flutter's `GidaRuntime` (listening to `com.your.package/auth_status`) resets to the pairing screen with `requiresPairing = true`.

### 5.5 Legacy Dart token handling (`lib/legacy/Util/user_auth_manager.dart`)

Still present and imported by the legacy `main.dart` / `login_page.dart`, **not** used by the GiDA runtime path. It keeps a duplicate JWT in `flutter_secure_storage` under key `JWT-Server-Auth-Token`, has `writeTokenIfNotExist`, `writeToken`, `deleteTokenFromSecureStorage`, `forceDeleteToken(areYouSure)`, `syncTokenToNative`, `synchronizeAuthStateOnStartup` and a debug `mockEnroll`. The new `GidaRuntime` bypasses this and relies solely on `NativeTokenStore` via channels. Treat the secure-storage copy as legacy/duplicate state.

---

## 6. Permissions the app asks for

| Permission | Where declared | Requested / checked from | Notes |
| --- | --- | --- | --- |
| `INTERNET` | Manifest | — | needed by all clients |
| `POST_NOTIFICATIONS` | Manifest | `PermissionsScreen` → `requestNotificationPermission` (`com.your.package/accessibility_commands`) | On Android 13+ with `targetSdk >= 33` a runtime prompt is shown. **However `targetSdk = 24`**, so the system prompt branch in `MainActivity` is not reached on Android 13+; the method falls back to opening the app's notification settings screen. |
| `PACKAGE_USAGE_STATS` | Manifest | `PermissionsScreen` → `openUsageAccessSettings` (`com.gida.app/screen_time`) → `Settings.ACTION_USAGE_ACCESS_SETTINGS` | Special access; user must toggle "Usage access" for the app manually. `getTodayUsage` returns `null` when not granted. |
| Accessibility service (`BIND_ACCESSIBILITY_SERVICE`) | Service declaration in Manifest + `res/xml/accessibility_capture_service.xml` | `PermissionsScreen` → `openSettings` / `openAccessibilitySettings` → `Settings.ACTION_ACCESSIBILITY_SETTINGS` | Service config: `canTakeScreenshot=true`, events `typeWindowStateChanged|typeWindowContentChanged`, flags `flagReportViewIds|flagRetrieveInteractiveWindows`, `canRetrieveWindowContent=true`, `notificationTimeout=500`. |

Other manifest facts:
* `<application android:allowBackup="false" android:usesCleartextTraffic="true">` (backup disabled for `flutter_secure_storage`; cleartext allowed even though the backend is HTTPS).
* `MainActivity`: `launchMode="singleTop"`, `taskAffinity=""`, `configChanges` for orientation/locale/etc.
* Receiver `DeviceAppsPackageReceiver` (`exported=false`) listens for `PACKAGE_ADDED` and `PACKAGE_REMOVED` (with `package` scheme).
* `<queries>` declares `MAIN/LAUNCHER` (required on Android 11+ to list launcher apps) and `PROCESS_TEXT`.

The accessibility service XML is the configuration that lets GiDA read window content and take screenshots on Android 11+.

---

## 7. Capture pipelines

The single `CaptureAccessibilityService.onAccessibilityEvent` routes events by package name. There are **two separate pipelines with different code paths, different transports, and different schemas**.

```mermaid
flowchart LR
    EV["AccessibilityEvent\n(state / content changed)"] --> LIMCHK{"limit monitor\nwindow-state update"}
    LIMCHK --> PAUSED{"AccessibilityState.isPaused?"}
    PAUSED -- "paused: skip capture" --> X1["(still connected)"]
    PAUSED -- "active" --> PKG{"package in\nbrowserPackages?"}

    PKG -- "yes" --> BR["handleBrowser"]
    BR --> BL{"URL in local\nblacklist?"}
    BL -- "yes, instant" --> OV["showBlockOverlay\n(full-screen)"]
    BL -- "no" --> DB["1200 ms debounce\n(cancel prior job)"]
    DB --> PAW["processActiveWindow\nURL · title · texts · nodes · image bounds"]
    PAW --> SS1{"image bounds exist &\nAPI >= 30?"}
    SS1 -- "yes" --> TS["takeScreenshot → crop images\nJPEG 85 → cacheDir/captures"]
    SS1 -- "no" --> EMIT
    TS --> EMIT["emit JSON to EventChannel\ncom.gida.app/accessibility_events"]
    EMIT --> DART["ContentSender.enqueueContent\n(Flutter side)"]
    DART --> ENR{"enrolled?"}
    ENR -- "no" --> DROP["delete local images\n(drop capture)"]
    ENR -- "yes" --> UP1["debounced / batched upload\nPOST /v1/captures + images to\n/v1/captures/screenshot"]
    UP1 --> CMD["server commands\n(blockSite) → AccessibilityManager\n→ handleBlockCommand"]

    PKG -- "no, in RISK_ANALYSIS_APPS?" --> APP["handleApp\n(throttle 1 summary / 5 s / package)"]
    APP --> WALK["NodeWalker → ScreenSummary\n(100 nodes, 20 texts, 120 chars)"]
    WALK --> MAP["AccessibilityCaptureMapper → QueuedCapture"]
    MAP --> BUF["CaptureInitializationBuffer\n(until queue ready)"]
    BUF --> PQ["PersistentEventQueue\n(event_queue/pending_captures.ring)"]
    PQ --> UC["CaptureQueueBridge + UploadCoordinator\nbatch 30, flush 20 s, backoff"]
    UC --> API1["POST /v1/captures"]
    API1 --> ACK["acknowledge batch\n(or retry / discard 422 / revoke 401)"]
    APP --> SS2["ScreenshotSettleMonitor\n1000 ms settle, ignore SeekBar/ProgressBar"]
    SS2 --> ONE["triggerScreenshot\n(max 1 at a time; first after settle,\nthen every 60 s while in foreground)"]
    ONE --> SQ["PersistentScreenshotQueue\nfilesDir/screenshots, max 20 files,\nJPEG 60, downscale 0.5"]
    SQ --> SU["ScreenshotUploadCoordinator\nPOST /v1/captures/screenshot"]
```

### 7.1 `AccessibilityState` (paused flag)

* `isServiceRunning: StateFlow<Boolean>` — true while the service is connected, drives the `com.your.package/accessibility_status` EventChannel.
* `isPaused: StateFlow<Boolean>` — set via `setPaused`. **Pause only skips capture-event processing**; it does not disconnect the service, and limit monitoring still receives window-state updates before the pause check. The service remains enabled in Android settings.

### 7.2 Browser pipeline (`handleBrowser` → `processActiveWindow`)

**Monitored browser packages** (`browserPackages`): `com.android.chrome`, `com.chrome.canary`, `com.chrome.beta`, `com.chrome.dev`, `org.mozilla.firefox`, `com.sec.android.app.sbrowser`, `com.opera.browser`, `com.microsoft.emmx`, `com.brave.browser`.

1. Only `TYPE_WINDOW_STATE_CHANGED` and `TYPE_WINDOW_CONTENT_CHANGED` are processed (other event types return immediately after the URL check).
2. **Instant blacklist check:** on every event the service tries to extract the live URL; if it matches the local blacklist, `showBlockOverlay` runs immediately with **no** debounce.
3. **Debounce:** `debounceHandler` (main looper) posts `processActiveWindow` after **1200 ms**, cancelling any pending job for that package. This waits for a page/DOM to settle.
4. `processActiveWindow(packageName, eventTypeStr)`:
   * `rootInActiveWindow` null → return.
   * `extractUrl(rootNode)` — looks for editable/URL-bar nodes (`EditText`/`AutoCompleteTextView`, view ids like `url_bar`, `search_box`, `location_bar`). If found, caches as `currentBrowserUrl` and re-checks the local blacklist (shows overlay and returns if blocked).
   * `findWebViewNode(rootNode)`, `extractTitle(rootNode)`, `extractScreenTextList(webView ?: root)` (max 250 text nodes), `extractNodesArray(rootNode)` (max 150 nodes, skips password fields), `extractImageBounds(rootNode)` (max 500 nodes scanned, keeps images ≥ 150×120 px, top ≥ 250, bottom ≤ 2350, max 8 non-overlapping).
   * `appName` = `"Chrome (Web)"` for Chrome else resolved app label.
   * `eventType` = **`WEB_NAVIGATION`** if the original event was a state change, otherwise **`WEB_PAGE_VISIBLE`**.
   * Sanitized URL (`sanitizeUrlForCapture`: scheme+host+port+path, query/fragment stripped) is inserted as the **first node** `{text: <cleanUrl>, visibleToUser: true}` (required by the "GiDA browser analyzer").
   * If URL, visible text and nodes are all empty → drop.
   * Builds JSON (see schema below). If image bounds exist **and API ≥ 30**, calls `takeScreenshot(DEFAULT_DISPLAY)`, copies the hardware bitmap, crops each image region, saves JPEG quality 85 to `cacheDir/captures/img_<ts>_<i>.jpg`, puts `image_paths`, and emits. On failure/exception it emits with empty `image_paths`.
   * `emitEvent(json)` sends `json.toString()` to `CaptureAccessibilityService.eventSink` (the EventChannel sink). **If Flutter is not listening (`eventSink == null`) the event is logged and dropped.**

**Browser event JSON schema** (EventChannel → Flutter):

```json
{
  "url": "https://example.com/page?x=1",
  "page_title": "Example",
  "visible_text": "joined screen text …",
  "browser_package": "com.android.chrome",
  "timestamp": "1760000000000",
  "packageName": "com.android.chrome",
  "appName": "Chrome (Web)",
  "eventType": "WEB_NAVIGATION | WEB_PAGE_VISIBLE",
  "event_type": "WEB_NAVIGATION | WEB_PAGE_VISIBLE",
  "sourceType": "web",
  "capturedAtDevice": "2026-12-21T12:34:56.789+03:00",
  "screenText": ["…"],
  "nodes": [{ "text": "<cleanUrl>", "visibleToUser": true }, { "text": "…", "...": "..." }],
  "isTargetApp": true,
  "isSupportedEventType": true,
  "image_paths": ["/data/.../cache/captures/img_1760000000000_0.jpg"]
}
```

(Other node fields come from `extractNodesArray`: text/contentDescription/className/viewId/clickable/editable etc.)

### 7.3 Flutter browser upload — `ContentSender` (`lib/legacy/services/content_sender.dart`)

`ContentSender` is a `ChangeNotifier` used directly by `GidaRuntime`. Base URL default `https://api.152-70-40-87.nip.io`, Dio HTTP client, connect timeout 12 s, receive timeout 15 s.

**State:** `pending` queue (max history 200), `_reviewQueue` (partial-acknowledgement quarantine), `batchSize` (default 30), `flushSeconds` (default 20), auth `{token, deviceId, deviceName, serverUrl}`, `_blocked` reason (`'reenroll'`, `'Review partial acknowledgement'`, `'HTTP <code>'`, etc.), `pendingCount`, `isFlushing`, `onStateChanged`, `onUnauthorized`, `onBlockCommand`.

**`enroll(code, deviceName)`:** `POST /v1/enroll` JSON `{code, device_name}`, returns `EnrollResult{success, statusCode, token, deviceId, errorMessage}`. Accepts 200/201 with `token` and `device_id`.

**`enqueueContent(CapturedContent)`** (called for every EventChannel event):
* Back-pressure: if `pending.length + reviewQueue.length >= 1000`, the event is dropped (and its local images deleted).
* History capped at 200 entries.
* If **not enrolled**: delete any local `image_paths` files immediately and keep nothing else. (The event is dropped.)
* If enrolled: add to `pending`; if the 20 s flush timer isn't running, start it; upload any `image_paths` via `POST /v1/captures/screenshot` (multipart fields `package_name` and `screenshot`), deleting files in `finally`; if `pending.length >= batchSize`, call `flushBatch()`.
* `CapturedContent.toCaptureEventJson()` (Dart model): sanitizes URL, ensures the clean URL is the first node, normalizes eventType (`TYPE_WINDOW_CONTENT_CHANGED` or empty → `WEB_PAGE_VISIBLE`), sets `sourceType: 'web'`, defaults package to `com.android.chrome` and appName to `Chrome (Web)`, `capturedAtDevice` from the timestamp.

**`flushBatch()`:**
* Sends the first `batchSize` events as `{ "events": [ ... ] }` to `POST /v1/captures` with `Authorization: Bearer <token>` (max 30 events, but respects server config clamped 1..50).
* On 200: parses `{accepted, skipped, config:{batch_size, flush_seconds}, commands}`.
  * `batch_size` is clamped 1..50; `flush_seconds` is applied only if ≥ 5.
  * If `accepted == batch.length && skipped == 0` → remove the batch, apply config, process commands.
  * Otherwise → **partial acknowledgement**: the batch is moved to `_reviewQueue`, `_blocked = 'Review partial acknowledgement'`. (Prevents silently losing unacknowledged events.)
* On **401**: batch goes back to the front of the queue, `_blocked = 'reenroll'`, `_clearAuth()`, `onUnauthorized()`.
* On other **4xx** except 408/429: batch re-queued, `_blocked = 'HTTP $code'`.
* On 5xx / 408 / 429 / network errors: exponential backoff: `delay = 1000ms << (attempts - 1)`, clamped to 1 s..300 s, with jitter `× (1.0 + (microsecond % 250) / 1000)`, up to 16 attempts (after 16 attempts it stops auto-retrying until the next enqueue/flush).

**Server commands** (from `commands` in the response) are parsed leniently: each entry can be a plain URL string or an object whose type/action/command key is `type`, `action` or `command`; URL from `url`, `target_url` or `domain`; reason from `reason`, `block_reason` or `message`. Each parsed command calls `onBlockCommand(url, reason)`, wired in `GidaRuntime` to `AccessibilityService.blockSite(url, reason)` → `com.gida.app/accessibility_control` method `blockSite`.

**Health:** `checkHealth()` → `GET {base}/health` (short timeout), returns bool.

**Screenshot upload from Dart:** `uploadScreenshot(images)` → `POST /v1/captures/screenshot` with header `Authorization: Bearer <token>`, multipart `package_name` + `screenshot` file. Local files are deleted regardless of success.

### 7.4 Social-app pipeline (`handleApp` → persistent queue → `UploadCoordinator`)

**Monitored packages (`RISK_ANALYSIS_APPS`):** `com.whatsapp` → WhatsApp, `com.instagram.android` → Instagram, `com.facebook.katana` → Facebook. This map is fixed in Kotlin; adding an app requires a code change.

**Capture summary (`handleApp`):**
* Throttled to **at most one summary per 5 s per package** (`SUMMARY_THROTTLE_MS = 5_000`).
* `NodeWalker` traverses the active window: max **100 nodes**, max **20 unique texts**, each text truncated to **120 chars**; collects `rootPackageName`, `windowBoundsInScreen`, node metadata (class, viewId, clickable/editable, bounds, etc.). Result is a `ScreenSummary`.
* `AccessibilityCaptureMapper.map(...)` converts it to a `QueuedCapture` with `capturedAtDevice` in ISO-8601 offset format (e.g. `2026-12-21T12:34:56.789+03:00`), `eventType` derived from the Android event type name (`TYPE_WINDOW_STATE_CHANGED`, `TYPE_WINDOW_CONTENT_CHANGED`, …), `isTargetApp = true`, `isSupportedEventType = true` for state/content changes.
* The capture is submitted to **`CaptureInitializationBuffer`** (bounded FIFO). If the persistent pipeline is not yet open, the buffer holds the capture (dropping the oldest when full, result `BUFFERED_AFTER_DROPPING_OLDEST`); when `PersistentEventQueue` + `CaptureQueueBridge` are ready the buffer is drained into the queue. A 5 s retry gate retries attaching the pipeline if initialization fails.

**Durable queue — `PersistentEventQueue` (`persistence/`):**
* A single ring/binary-codec file `event_queue/pending_captures.ring` under app files, default data capacity **4 MiB** (min 512 B), max 1,000 records per batch. Uses two header slots, forces writes every 16 mutations and on explicit `checkpoint()`. Survives process death and offline periods.
* API: `enqueue(capture)`, `peekBatch(maxCount)`, `acknowledge(token)` (or `AckConflict` if the batch changed), `pendingCount()`, `isEmpty()`, `clear()`, `diagnostics()`, `close()`.
* Binary codec: `CaptureBinaryCodec`.

**Upload orchestration — `CaptureQueueBridge` + `UploadCoordinator`:**
* Defaults: `batchSize = 30`, `flushSeconds = 20`, max batch = `CapturesApiClient.MAX_EVENTS_PER_REQUEST`.
* Triggers: enqueue threshold (`batchSize`), periodic flush timer, retry/flush after backoff, and a token becoming available (`requestUpload`). Serialized with mutexes (`tryLock`) so only one upload runs at a time.
* `UploadCoordinator` loop: `peekBatch` → `CapturesApiClient.sendCaptures(token, batch)` → outcome handling:
  * **Success** (`Uploaded`): apply server config (`batch_size`, `flush_seconds`), call `onSuccessfulUpload` (wired to `notificationPolling?.requestPoll()`), handle any legacy embedded `alert`, `queue.acknowledge(token)`. If ack conflicts (`AckConflict`) the batch is retried on next cycle.
  * **Unauthorized (401)**: `tokenStore.clearTokenIfMatches(token)`; outcome `TokenRevoked` (waits for re-enrollment).
  * **Unprocessable (422)**: batch is discarded/acknowledged (`BatchDiscardedUnprocessable`) to avoid a poison-pill loop.
  * **ServiceUnavailable (5xx) / Timeout / NetworkError / retryable**: schedule retry with exponential backoff (bridge-level, reset after success). Non-retryable failures (`InvalidResponse`, `OtherHttpError`, `InvalidRequest`) are reported without deleting the queue.
* Upload success/wake-up also kicks the notification poller (`requestPoll()`).

**`CapturesApiClient` (`networking/`):**
* `BASE_URL = "https://api.152-70-40-87.nip.io"`, path **`/v1/captures`**, `MAX_EVENTS_PER_REQUEST`.
* `UrlConnectionCapturesTransport` uses `HttpURLConnection` with Bearer token, JSON `{ "events": [...] }`, bounded response reading; parses status, body, `Retry-After`.
* `CapturesJsonSerializer` / `CapturesResponseParser` parse `accepted`, `skipped`, `config`, and a flexible `alert` object (legacy embedded-alert support, see §12.5).

### 7.5 Screenshot capture in social apps

* A **per-package settle monitor** watches accessibility events. It ignores progress/seek bar churn (`SeekBar`/`ProgressBar`) and applies a **1000 ms settle debounce** (`SCREENSHOT_DEBOUNCE_MS`) before triggering a screenshot.
* Only **one screenshot is processed at a time**. The first screenshot is taken after the user settles in the app; while the app stays in the foreground, repeats occur **every 60 seconds**. If the app is paused/backgrounded, periodic screenshots are skipped.
* `PersistentScreenshotQueue`: stores JPEG files under `filesDir/screenshots`, max **20 files**, JPEG quality **60**, downscale factor **0.5**; on startup reloads existing `.jpg` files (filename encodes package + timestamp); `peekScreenshot()` / `acknowledge(id)`; when full, the oldest is evicted.
* `ScreenshotUploadCoordinator`: mutex-serialized; reads token (`getToken()`), if none stops; loops `peekScreenshot` → `ScreenshotApiClient.uploadScreenshot(token, screenshot)` → on `Success` acknowledge & delete; `401 Unauthorized` → `clearTokenIfMatches(token)`; `404 NotFound` → acknowledge (server no longer knows it); `ServerError/OtherHttpError/NetworkError/Timeout` stop the loop and retry later.
* `ScreenshotApiClient`: multipart `POST {base}/v1/captures/screenshot` with fields `package_name` + `screenshot` (JPEG), Bearer token. (Note: `README` mentions an older `/image_capture` and `NetworkSyncManager("http://10.0.2.2:8000")`; neither is what the current code calls — see §20.)

### 7.6 Summary of differences between the two pipelines

| Aspect | Browser pipeline | Social-app pipeline |
| --- | --- | --- |
| Languages | Kotlin capture → Dart upload | all Kotlin/native |
| Destination | EventChannel `com.gida.app/accessibility_events` → Flutter `ContentSender` | `PersistentEventQueue` → `UploadCoordinator` |
| Works without Flutter engine? | **No** (events dropped when no listener) | **Yes** (accessibility service alone) |
| Debounce / throttle | 1200 ms per event | summary ≤ 1 per 5 s per app |
| Payload | URL, title, visible text, nodes, image bounds, cropped JPEGs of in-page images (quality 85) | text/node summary (100 nodes, 20 texts, 120 chars) + periodic full-screen JPEG (quality 60, downscale 0.5, every ~60 s) |
| Screenshots endpoint | `POST /v1/captures/screenshot` (per image, from Dart) | `POST /v1/captures/screenshot` (from native queue) |
| Queue | in-memory queue in Dart (history 200, back-pressure 1000, review queue for partial ack) | durable binary ring file on disk + persistent screenshot files |
| Local blocking | yes (`blockedSites`, overlay) | n/a |
| Event types | `WEB_NAVIGATION` / `WEB_PAGE_VISIBLE` | Android `TYPE_WINDOW_STATE_CHANGED` / `TYPE_WINDOW_CONTENT_CHANGED` names |

---

## 8. Blocking websites (local blacklist + overlay)

* **`blockedSites`** is an in-memory map in `CaptureAccessibilityService` (cleared when the service dies; there is no disk persistence). `handleBlockCommand(url, reason)` normalizes URL/host and stores `reason → url`.
* **`showBlockOverlay(url, reason)`** adds a `TYPE_ACCESSIBILITY_OVERLAY` full-screen view (Turkish text):
  * Title: `"Bu Site GiDA Tarafından Engellendi"` ("This site is blocked by GiDA")
  * URL badge with the blocked URL
  * Reason: the supplied reason, or default `"Güvenli internet politikası kapsamında bu sayfaya erişim kısıtlanmıştır."`
  * Button: `"Güvenli Sayfaya Dön"` ("Return to a safe page") → removes overlay and performs `GLOBAL_ACTION_BACK`.
* **Matching (`urlsMatch`):** normalized equality, prefix match, or same host → blocks navigations on the same site too.
* **Overlay removal:** when the browser navigates to a non-matching URL (handled in `processActiveWindow` / navigation events), or when the user leaves the browser (first non-browser event calls the "package change" logic and removes the overlay; `currentBrowserUrl` is reset).
* **Race-condition guard:** when a block command arrives, if the user is no longer in any browser (or is in another app), the URL is only added to the blacklist and the overlay is not shown (`"Race condition prevented: User is no longer in browser"`).
* **Clear:** `com.gida.app/accessibility_control` method `clearBlacklist` → `clearLocalBlacklist()` (clears map + removes overlay). Note: the Dart wrapper method is `AccessibilityService.clearBlacklist()`; the native handler is named **`clearBlacklist`** (not `clearBlockedSites`).
* Also reachable from Flutter via `AccessibilityService.blockSite(url:, reason:)` (used by `ContentSender.onBlockCommand`).

---

## 9. App limits (daily usage limits)

Documents: `docs/app-limits-contract.md`. Code: `limits/` + `networking/LimitsApiClient.kt` + `MainActivity` usage-limits channel + Flutter `UsageScreen`.

### 9.1 Server contract

* `GET {base}/v1/limits` with `Authorization: Bearer <token>` and optional `If-None-Match: <etag>`.
* Responses:
  * `200` → snapshot `{ version, timezone, limits: [{ package_name, app_label, daily_limit_ms, enabled }] }` plus `ETag` header.
  * `304 Not Modified` → keep cached snapshot.
  * `401` → token invalid.
  * other → failure (retry later). If `304` arrives but there is no cached snapshot, treat it as a failure/retry.
* Limits are keyed by package, have `daily_limit_ms`, `enabled`, optional `app_label`, and a `timezone` (expected `Europe/Istanbul`).
* **SSE** (`/v1/notifications/stream`): `limits_changed` event → `requestLimitsRefresh()`; `ready`/reconnect also triggers a limits refresh.

### 9.2 Storage & refresh — `LimitsStore`, `LimitsRefresher`

* DataStore preferences file **`app_limits`**; JSON snapshot + ETag + cache owner.
* The cache owner is **derived from the current token** (`limitsCacheOwner(token)` — a hash of the token/device identity). When the token changes, `AppLimitsRuntime` only exposes a snapshot whose owner matches the current token, so another device's limits never leak to the UI.
* `LimitsRefresher`: single-flight conditional refresh with `If-None-Match`; on `401` → `invalidateToken(token)`; on transient failures backs off: `15 s << failures`, capped at 15 min, up to 6 failures.
* `AppLimitsRuntime` (process-wide singleton, `AppLimitsRuntime.get(context)`): combines `tokens.tokenChanges` + cached snapshot, filters by owner, runs the refresh loop respecting retry delay, exposes `limitSnapshots: Flow<LimitsSnapshot?>` (null when no verified snapshot for the current owner) and `requestRefresh()`.

### 9.3 Local notification when a limit is reached — `LimitMonitor`

* Wakes on `TYPE_WINDOW_STATE_CHANGED` (foreground package changed) and re-checks **every 60 s while a limited app is in the foreground**, plus checks the package just exited using fresh usage. `ScreenTimeSyncWorker.runWorkerCheck()` can also invoke the check as a background safety net.
* Usage is read from today's usage (cached up to 5 s), day boundary in **Europe/Istanbul**.
* Condition: app is foreground, limit is `enabled`, and usage ≥ `daily_limit_ms`.
* Posts an Android notification with:
  * type `APP_LIMIT` → channel id **`app_usage_limits`**, importance DEFAULT;
  * title `"Günlük süre doldu"` ("Daily time is up");
  * message `"<app label> için günlük limitiniz olan <duration> doldurdunuz."` (duration formatted in Turkish by `durationInTurkish` in `LimitMonitor`);
  * tag `app-limit:<day>:<package>` (stable, replaces previous); notification id from `AppNotificationManager.nextNotificationId()`.
* **At most one notification per package per Istanbul day:** last-posted date per package is persisted in `LimitsStore`, so service restarts do not re-post.
* NOTE: the limit notification does **not** block or close the app; it only notifies.

### 9.4 UI exposure

`com.gida.app/usage_limits` EventChannel (registered in `MainActivity`):
* On listen: `runtime.requestRefresh()`; collects `runtime.limitSnapshots` on IO dispatcher; `IOException` → `events.error("LIMITS_READ_FAILED", ...)`, waits 15 s and retries; other exceptions end the stream.
* Each emission is a list of **enabled** limits mapped to `{packageName, appName, dailyLimitMs, iconPng}` (app name from `ScreenTimeReader.appPresentation`, falling back to `app_label` then package; icon PNG 96×96 or null); `null` when snapshot is null. Sorted? — map preserves snapshot map order; the UI handles ordering.

---

## 10. Screen time measurement and upload

### 10.1 Reading usage — `ScreenTimeReader`

* Uses `UsageStatsManager.queryEvents` for the period from the start of "yesterday" to now, and computes foreground intervals per package with `ForegroundUsage.kt`.
* **Day & timezone:** `ISTANBUL_ZONE = ZoneId.of("Europe/Istanbul")`. Day boundary is Istanbul midnight.
* Handles resume/pause/stop events, screen off/lock, and reboots (via boot-count checkpoints, see below); ignores emulator downtime; clamps per-package daily total to 24 h (86,400,000 ms).
* `readToday()` returns `TodayUsage{ foregroundMillisByPackage: Map<String, Long>, ... }` or `null` when usage access is missing / `SecurityException`. Other exceptions bubble to the channel.
* `appPresentation(packageName)` → `{ label, iconPng }`, label from PackageManager, icon rendered to 96×96 PNG bytes (null if unavailable).
* `getTodayUsage` channel rows: `{packageName, appName, durationMs, iconPng}`; `getTodayUsageDurations` returns `{package: ms}`.
* `openUsageAccessSettings` → `Settings.ACTION_USAGE_ACCESS_SETTINGS` (error `USAGE_SETTINGS_FAILED` on failure).
* Error code for channel failures: `USAGE_READ_FAILED`.

**Reboot-safe checkpoints:** `ScreenTimeCheckpointStore` (DataStore **`screen_time_checkpoints`**, corruption → empty). Stores `bootCount`, `latest` daily usage, optional `beforeBoot`; on boot-count change it salvages the pre-reboot day using the before-boot snapshot so time is not lost or double-counted. (Commits: *Preserve daily Android screen time across reboots*, *Exclude emulator downtime from screen time*.)

### 10.2 Syncing — `ScreenTimeSyncWorker` / `ScreenTimeSync`

* WorkManager worker, class `ScreenTimeSyncWorker`, unique periodic work (`15 min`) + immediate unique work when enrolled; constraint `NetworkType.CONNECTED`; exponential backoff 30 s.
* Scheduled from `scheduleDeviceDataSync()` (on `MainActivity.configureFlutterEngine` and on auth install/sync). Work is scheduled only if `NativeTokenStore.hasToken()`.
* `ScreenTimeSync` builds **`ScreenTimeSnapshot`** JSON: `{ "day": "YYYY-MM-DD", "timezone": "Europe/Istanbul", "measured_at": "<epoch ms>", "apps": [ { "package_name", "app_label", "foreground_ms" } ] }` containing **all measured packages** (not just the top list — commit `9766f4a`). Large days are chunked by `ScreenTimeSnapshot.requests()` (`MAX_APPS` per request, same measurement instant).
* Upload endpoint: **`POST {base}/v1/screen-time`** via `DevicePostApiClient(DevicePostEndpoint.SCREEN_TIME)` with Bearer token. Body may be a single snapshot or a chunked sequence.
* **Progress persistence:** DataStore **`screen_time_sync`** stores `last_successful_day`, `next_day_to_finalize`, `pending_snapshot`, `pending_final`. Backfills up to **7 previous days**, sends **today** live with `final = false`, and finalizes **yesterday** (`final = true`). A pending snapshot is retried before rebuilding.
* Outcomes: `Success` advances day/progress; `Unauthorized` → `clearTokenIfMatches`; `Dropped` (non-retryable 4xx) stops advancing for that day; `Retryable`/`Timeout`/`NetworkError` → `Result.retry()`.

**`DevicePostApiClient` result mapping (shared with device-apps):**

| HTTP / failure | Result |
| --- | --- |
| 2xx | `Success(status)` |
| 401 | `Unauthorized` |
| 429, 5xx | `Retryable(status)` |
| other 4xx | `Dropped(status)` |
| `SocketTimeoutException` | `Timeout` |
| `IOException` | `NetworkError` |

Endpoints enum: `SCREEN_TIME("/v1/screen-time")`, `DEVICE_APPS("/v1/device-apps")`.

---

## 11. Installed-apps sync

* **`DeviceAppsSyncWorker`** (WorkManager): queries `PackageManager.queryIntentActivities` for `ACTION_MAIN` + `CATEGORY_LAUNCHER`; builds JSON array of `{ "packageName", "appLabel", "isSystem" }` where `isSystem` is true if `FLAG_SYSTEM` or `FLAG_UPDATED_SYSTEM_APP`; label is omitted/null when blank or equal to the package name, truncated to 255 code points. Uses `<queries><intent MAIN/LAUNCHER>` in the manifest to see launcher apps on Android 11+.
* Upload: `POST {base}/v1/device-apps` (`DevicePostEndpoint.DEVICE_APPS`) via `DevicePostApiClient` with Bearer token; 401 → `clearTokenIfMatches`.
* Scheduling: `scheduleIfEnrolled(context)` (only if a token exists) enqueues **unique periodic work every 24 h** (initial delay 24 h, `KEEP`, network connected, exponential backoff 30 s) and an immediate one-time update (`device_apps_sync_now`, `APPEND_OR_REPLACE`). Called from `scheduleDeviceDataSync()`.
* **Package change receiver:** `DeviceAppsPackageReceiver` (manifest-registered, `exported=false`) on `PACKAGE_ADDED` / `PACKAGE_REMOVED` (ignores removal when `EXTRA_REPLACING` is true, i.e. updates) → `DeviceAppsSyncWorker.enqueueUpdate(context)`; uses `goAsync()` and finishes when the operation completes.
* Retry conditions: `IOException`, `SecurityException`, or `UserManager.isUserUnlocked == false` → `Result.retry()`.

---

## 12. Notifications

There are **three notification mechanisms** in the tree. The current production path is the **inbox** system; the legacy embedded alert and the test notification remain as auxiliary code.

### 12.1 Modern server notification inbox (production)

Docs: `docs/NOTIFICATION_API.md`, `docs/NOTIFICATION_STORAGE.md`, `docs/NOTIFICATIONS.md`.

**Backend endpoints:**

| Call | Endpoint | Purpose |
| --- | --- | --- |
| Poll | `GET {base}/v1/notifications/pending` (Bearer) | Returns typed JSON list of `ServerNotification`: canonical UUID `id`, open-ended `category`, validated `severity`, `title`, `body`, `created_at`, test flag. Page size `MAX_PAGE_SIZE`; client drains full pages. |
| Ack | `POST {base}/v1/notifications/{notificationId}/ack` (Bearer) | Acknowledge a displayed notification; server returns `204` on success, `404` = not found (treated as terminal `NOT_FOUND`), `401` = unauthorized. `Retry-After` supports delay-seconds and HTTP-date. Redirects are disabled; response body size is bounded. 429/5xx are retryable. |
| Stream | `GET {base}/v1/notifications/stream` (Bearer, SSE) | Wake-up only. Events: `notification` → request poller cycle; `ready` and stream reconnect → request poll and limits refresh; `limits_changed` → request limits refresh. Never fetches/presents itself. |

**Component map (`notification/`):**

* `NotificationPollingController` — single device-scoped poller created once per accessibility service instance (`notificationPollingController(context, scope)` in `NotificationPollingRuntime.kt`). Triggers: startup, periodic poll (`Random.nextLong(30_000, 60_001)` ms normally; extends to **15 min** while the SSE stream is connected), `requestPoll()` from successful capture upload (`onSuccessfulUpload`) and from permission recovery (`notifyNotificationPermissionAvailable`). Retry backoff `notificationRetryDelay(attempt)`: base `min(2000 << attempt, 60_000)` + 0–25 % jitter, capped at 60 s, and never shorter than server `Retry-After`. Watches `tokenChanges`: token change cancels the old session and creates a new one (session identity = token; inbox store scoped by `DeviceTokenIdentity.deviceId(token)`). On `401`/unauthenticated it calls `invalidateToken(token)` = `clearTokenIfMatches(token)`.
* `NotificationInboxCycle.run()` (testable one-cycle orchestrator):
  1. session still current? else `SESSION_CHANGED`;
  2. `cleanup()` — expire old records/tombstones;
  3. `resume()` — `delivery.resumePending(token)` retries acks that were saved but not yet acknowledged, and re-presents where needed;
  4. loop: session check → `canPresent()` (`AppNotificationManager.availability(CLASSIFICATION_ALERT) == READY`) else `DISPLAY_BLOCKED` → `canFetch()` (store capacity preflight) else `NO_CAPACITY` → `fetch()` (single GET, no auto-retry) → on `Success`: `deliver()` persists & presents & acks; if page size < `MAX_PAGE_SIZE` → `COMPLETE`; else continue draining;
  5. fetch error mapping: `Unauthorized` → `UNAUTHORIZED`; `RetryableHttpError(retryAfterMillis)` → `RETRY`; `Timeout`/`NetworkError` → `RETRY`; anything else → `CLIENT_ERROR`.
  * The cycle is guarded by a process-level mutex (`notificationInboxCycleMutex`) so a service-instance replacement cannot double-process.
* `NotificationDeliveryCoordinator` — **durable save → stable Android display → acknowledge**:
  * saves the fetched batch to `PersistentNotificationStore` before showing anything (state `READY_TO_DISPLAY`);
  * presents via `InboxNotificationPresenter` (uses `AppNotificationManager.notify(...)` with `NotificationType.CLASSIFICATION_ALERT`, channel `classification_alerts_v1`, stable integer ID per store entry, title/body from server);
  * marks `AWAITING_ACK`, then calls ack (and retries saved acks); `404` → terminal `NOT_FOUND`; success → `ACKNOWLEDGED` terminal.
  * Results: `COMPLETED`, `DISPLAY_BLOCKED`, `NO_VALID_TOKEN`, `UNAUTHORIZED`, `RETRYABLE_FAILURE`, `CLIENT_ERROR`, `STORAGE_ERROR`, `OWNER_CHANGED`, `SESSION_CHANGED`. Guarded by mutex; waits rather than dropping an already consumed batch.
  * Exactly-once display/sound is **not** guaranteed across a crash between display and ack (documented limitation).
* `NotificationStreamRunner` — opens the SSE stream (`UrlConnectionNotificationStreamTransport`, path `/v1/notifications/stream`), with retry/backoff; a `401` invalidates the token; otherwise reconnect; emits wake-ups to the poller and limits refresher. "SSE is only a wake-up source; all fetching, presentation and ack remain in NotificationInboxCycle."
* `PersistentNotificationStore` — DataStore (JSON serializer `NotificationStoreSerializer`, file `datastore/device_notification_inbox.json`) holding a single versioned snapshot keyed by device UUID. No corruption-reset handler (losing dedupe/ack state must not look like an empty inbox; it raises/storage-errors instead). Record states: `READY_TO_DISPLAY` → `AWAITING_ACK` → `ACKNOWLEDGED` / `NOT_FOUND` (terminal, kept as ID tombstones for dedupe). TTL: 7 days for normal notifications, 24 h for test notifications, capped by `first_received + TTL` for future timestamps. Limits: 10,000 records and 8 MiB. Capacity preflight reserves 100 entries before a fetch (`canFetchPage()`). On device change the inbox is cleared and old handles reject (`OWNER_CHANGED`); the Android notification-ID counter survives device changes; every entry has a stable integer ID.
* Presentation layer: `AppNotificationManager` (singleton via `getInstance(context)`, creates channels, `availability(type)`, `notify(AppNotification)`, `notifyServerAlert`, `nextNotificationId()`), `AndroidNotificationSender` (channels, permission checks, `NotificationManagerCompat`-style posting), `AppNotification(inbox)` / `NotificationModels.kt`, `InboxNotificationPresenter`, `NotificationModels`, `NotificationAvailability`, `NotificationStoreModels`, `DeviceTokenIdentity`.
* `NotificationType` enum and channel IDs:

| Type | Channel ID | Importance | Used by |
| --- | --- | --- | --- |
| `CLASSIFICATION_ALERT` | `classification_alerts_v1` | DEFAULT | notification inbox display, `testLocalNotification`, `notificationAvailability` check |
| `SERVER_ALERT` | `server_alerts_channel` | HIGH | `notifyServerAlert` for legacy embedded alerts from capture responses |
| `APP_LIMIT` | `app_usage_limits` | DEFAULT | daily app-limit notifications (`LimitMonitor`) |
| `PUSH_NOTIFICATION` | `push_notifications_channel` | DEFAULT | placeholder (Phase 2) |
| `SYSTEM_STATUS` | `system_status_channel` | LOW | placeholder |

* `NotificationAvailability` wire values: `READY("ready")`, `PERMISSION_REQUIRED("permission_required")`, `APP_DISABLED("app_disabled")`, `CHANNEL_DISABLED("channel_disabled")`, `UNAVAILABLE("unavailable")`. `AndroidNotificationSender.availability(type)`: permission missing → `PERMISSION_REQUIRED`; app notifications off → `APP_DISABLED`; channel importance `IMPORTANCE_NONE` → `CHANNEL_DISABLED`; else `READY`.

**Requesting notification permission:** `com.your.package/accessibility_commands` → `requestNotificationPermission`. Because `targetSdk = 24`, on Android 13+ `MainActivity` cannot use the runtime-permission prompt branch; it falls back to opening the app's notification settings. The Flutter `notificationAvailability()` call returns `ready` once the user has enabled notifications; calling it when `READY` also pings `CaptureAccessibilityService.notifyNotificationPermissionAvailable()` so the poller resumes (`DISPLAY_BLOCKED` recovery).

**Notification docs referenced but missing:** `NOTIFICATION_POLLING.md` and `notification-contract.md` are mentioned in `docs/NOTIFICATIONS.md` but do not exist in `docs/`; the authoritative implementation is the code above.

### 12.2 Legacy embedded alerts (capture response)

* `CapturesApiClient` parses an optional `alert` object in `/v1/captures` responses (`CapturesResponseParser`). `UploadCoordinator` forwards it to `AppNotificationManager.notifyServerAlert(...)` which posts `NotificationType.SERVER_ALERT` (`server_alerts_channel`, importance HIGH). This is a leftover from "Phase 1" before the inbox endpoint existed and does not go through the inbox store/ack flow.

### 12.3 Test notification

* Channel method `testLocalNotification` (`com.your.package/accessibility_commands`) posts a `CLASSIFICATION_ALERT` notification titled `"Test Notification"`, message `"Hello notification"`, `onlyAlertOnce = true`, returns `true/false` (or `NOTIFICATION_ERROR`). The legacy `ControlPanel` exposed a button for it; the redesigned GiDA UI does not expose it. Tests (`notification_permission_test.dart`) check that a failed test call does not report success.

### 12.4 Local app-limit notifications

See §9.3.

### 12.5 Notification flow summary

```mermaid
sequenceDiagram
    participant Svc as CaptureAccessibilityService
    participant PC as NotificationPollingController
    participant API as Backend
    participant Store as PersistentNotificationStore
    participant OS as Android notifications

    Svc->>PC: start (token from NativeTokenStore)
    alt SSE wakes up
      API-->>Svc: stream event notification / ready
      Svc->>PC: requestPoll()
    end
    PC->>PC: jittered 30–60 s periodic / upload success trigger
    PC->>Store: cleanup() + resumePending() (retry saved acks)
    loop until page < MAX_PAGE_SIZE
      PC->>PC: canPresent? (availability READY) & canFetch? (capacity)
      PC->>API: GET /v1/notifications/pending
      API-->>PC: list of ServerNotification
      PC->>Store: save batch (READY_TO_DISPLAY)
      PC->>OS: notify stable ID (once)
      PC->>Store: mark AWAITING_ACK
      PC->>API: ack (204 / 404 / 401)
      PC->>Store: ACKNOWLEDGED / NOT_FOUND
    end
```

---

## 13. Native ↔ Flutter bridge contract (all channels)

All channels are registered in `MainActivity.configureFlutterEngine`. Channel names are inconsistent (`com.gida.app/...` for the newer browser/screen-time APIs, `com.your.package/...` for the older control/auth APIs, `com.gida.app/external_links` for opening URLs).

### 13.1 EventChannels (native → Flutter)

| Channel | Payload | Source | Flutter consumer |
| --- | --- | --- | --- |
| `com.gida.app/accessibility_events` | JSON string (browser capture, see §7.2) | `CaptureAccessibilityService.eventSink` (set on listen, nulled on cancel) | `AccessibilityService.contentStream` → `GidaRuntime` → `ContentSender.enqueueContent` |
| `com.your.package/accessibility_status` | `bool` (`isServiceRunning`) | `AccessibilityState.isServiceRunning` StateFlow | `AccessibilityManager.serviceStatusStream` (legacy panel; not used by new GiDA UI) |
| `com.your.package/auth_status` | `bool` (`isReauthenticationRequired`) | `NativeTokenStore.reauthenticationChanges` | `AccessibilityManager.reauthenticationRequiredStream` (subscribed by `GidaRuntime`) |
| `com.gida.app/usage_limits` | list of `{packageName, appName, dailyLimitMs, iconPng}` or `null`; error `LIMITS_READ_FAILED` | `AppLimitsRuntime.limitSnapshots` | `ScreenTimeService.watchUsageLimits()` → `GidaRuntime._watchLimits()` |

### 13.2 MethodChannels (Flutter → native)

**`com.gida.app/accessibility_control`** (Dart wrapper: `lib/legacy/services/accessibility_service.dart`)

| Method | Arguments | Returns / notes |
| --- | --- | --- |
| `isServiceEnabled` | — | `bool` — true when `CaptureAccessibilityService` appears in `AccessibilityManager.getEnabledAccessibilityServiceList(...)` |
| `openAccessibilitySettings` | — | opens `ACTION_ACCESSIBILITY_DETAILS_SETTINGS` for this service (falls back to `Settings.ACTION_ACCESSIBILITY_SETTINGS`) |
| `blockSite` | `url` (String), `reason` (String, default `"Zararlı içerik tespit edildi"`) | `bool` — true if overlay shown immediately; always adds to local blacklist |
| `clearBlacklist` | — | `true`; clears map + overlay |
| `getAuthInfo` | — | `Map{token, device_id, device_name, server_url}` |
| `saveAuthInfo` | `token`, `device_id`, `device_name`, `server_url` | same handler as `installFreshEnrollInfo` |
| `clearAuthInfo` | — | clears stored auth |

**`com.your.package/accessibility_commands`** (Dart wrapper: `lib/legacy/Util/accessibility_service_manager.dart`)

| Method | Arguments | Returns / notes |
| --- | --- | --- |
| `setPaused` | `pause: bool` | sets `AccessibilityState.isPaused`; does not disconnect service |
| `openSettings` | — | opens accessibility settings (same as above) |
| `setAuthInfo` | `token`, `device_id`, `device_name`, `server_url` | `syncEnrollInfo` (only writes if no active token); returns `bool` accepted; triggers limits refresh / token-available / device-data sync when accepted |
| `installFreshAuthInfo` | `token`, `device_id`, `device_name`, `server_url` | overwrites token, clears revoked flag, returns `null`; triggers limits refresh / token-available / device-data sync; blank args → `INVALID_TOKEN`, storage failure → `TOKEN_STORAGE_ERROR` |
| `isReauthenticationRequired` | — | `bool`; error `TOKEN_STORAGE_ERROR` |
| `getAuthInfo` | — | map as above |
| `clearAuthInfo` | — | clears stored auth |
| `testLocalNotification` | — | `bool` posted; error `NOTIFICATION_ERROR` |
| `notificationAvailability` | — | wire string of `NotificationAvailability` for `CLASSIFICATION_ALERT`; when `ready`, also calls `CaptureAccessibilityService.notifyNotificationPermissionAvailable()` |
| `requestNotificationPermission` | — | runtime prompt only when SDK ≥ 33 **and** `targetSdkVersion ≥ 33` (never true here since targetSdk=24); otherwise opens app notification settings (or channel settings when `CHANNEL_DISABLED`); errors `PERMISSION_IN_PROGRESS`, `PERMISSION_ERROR`, `SETTINGS_ERROR`, `ACTIVITY_CLOSED` |

**`com.gida.app/screen_time`** (Dart wrapper: `lib/legacy/services/screen_time_service.dart`)

| Method | Arguments | Returns / notes |
| --- | --- | --- |
| `getTodayUsage` | — | `List<Map>{packageName, appName, durationMs, iconPng}` or `null` (usage access missing / SecurityException); error `USAGE_READ_FAILED` |
| `getTodayUsageDurations` | — | `Map<package, ms>` or `null` |
| `openUsageAccessSettings` | — | opens settings; error `USAGE_SETTINGS_FAILED` |
| `refreshUsageLimits` | — | `AppLimitsRuntime.requestRefresh()`; returns null |

**`com.gida.app/external_links`** (Dart wrapper: `lib/services/external_link_service.dart`)

| Method | Arguments | Returns / notes |
| --- | --- | --- |
| `openUrl` | `url` | validates http/https + non-empty host; `startActivity(ACTION_VIEW)`; errors `INVALID_URL` (native) / `ArgumentError` (Dart, before the call) and `URL_OPEN_FAILED` |

### 13.3 Native entry points not exposed over channels

* `CaptureAccessibilityService.notifyAuthTokenAvailable()` — called by `MainActivity` after auth save; wakes queue bridge and screenshot uploader.
* `CaptureAccessibilityService.notifyNotificationPermissionAvailable()` — called from `notificationAvailability` when READY.
* `CaptureAccessibilityService.activeService` — static handle used by `blockSite`/`clearBlacklist`.
* `AppLimitsRuntime.get(context).requestRefresh()` — called in `configureFlutterEngine`, `refreshUsageLimits`, and on auth install.
* `scheduleDeviceDataSync()` — called in `configureFlutterEngine` and after auth save.

---

## 14. Backend HTTP API contract

Base URL: **`https://api.152-70-40-87.nip.io`** (same in `ContentSender`, `user_auth_manager.defaultServerUrl`, `CapturesApiClient.BASE_URL`, `LimitsApiClient`, `NotificationsApiClient`, `UrlConnectionCapturesTransport`, stream transport, `DevicePostApiClient` — verify each client's base constant if the backend host changes; it is duplicated in several Kotlin/Dart files rather than centralized).

| # | Method & path | Auth | Request | Success | Used by |
| --- | --- | --- | --- | --- | --- |
| 1 | `GET /health` | none | — | 200 JSON (any 2xx = healthy) | `GidaRuntime` via `ContentSender.checkHealth()` |
| 2 | `POST /v1/enroll` | none (pairing code) | `{ "code", "device_name" }` | `200/201 { "token", "device_id", ... }` | `ContentSender.enroll`; errors 400/409/429 mapped by UI |
| 3 | `POST /v1/captures` | Bearer | `{ "events": [ ...browser or social capture... ] }` (≤30 per batch; server may return config lower/higher 1..50) | `200 { "accepted", "skipped", "config": { "batch_size", "flush_seconds" }, "commands": [ ... ], "alert": optional }` | Dart `ContentSender.flushBatch` (browser) and native `CapturesApiClient.sendCaptures` via `UploadCoordinator` (social) |
| 4 | `POST /v1/captures/screenshot` | Bearer | multipart: `package_name`, `screenshot` (JPEG) | 2xx | Dart `ContentSender` (browser page images, quality 85 crops) and native `ScreenshotApiClient` (social full-screen, quality 60, downscaled 0.5) |
| 5 | `GET /v1/limits` | Bearer + `If-None-Match` ETag | — | `200` snapshot `{version, timezone, limits:[{package_name, app_label, daily_limit_ms, enabled}]}` + `ETag`; `304` not modified | `LimitsApiClient` / `LimitsRefresher` |
| 6 | `POST /v1/screen-time` | Bearer | `{ "day", "timezone", "measured_at", "apps": [{package_name, app_label, foreground_ms, ...}], "final": bool }` (possibly chunked) | 2xx | `ScreenTimeSyncWorker` / `DevicePostApiClient(SCREEN_TIME)` |
| 7 | `POST /v1/device-apps` | Bearer | array `[{packageName, appLabel?, isSystem}]` | 2xx | `DeviceAppsSyncWorker` / `DevicePostApiClient(DEVICE_APPS)` |
| 8 | `GET /v1/notifications/pending` | Bearer | — | `200` list of `ServerNotification` (UUID id, category, severity, title, body, created_at, test flag); page size `MAX_PAGE_SIZE` (= 100) | `NotificationsApiClient.fetchPending` via `NotificationInboxCycle` |
| 9 | `POST /v1/notifications/{notificationId}/ack` | Bearer | — | `204`; `404` → NOT_FOUND; `401`; 429/5xx retryable with `Retry-After` | `NotificationsApiClient.acknowledge` via `NotificationDeliveryCoordinator` |
| 10 | `GET /v1/notifications/stream` (SSE) | Bearer | `Accept: text/event-stream` (transport-managed) | event stream: `notification`, `ready`, `limits_changed` | `NotificationStreamRunner` |

**Capture event fields** (superset across pipelines; both are accepted by `/v1/captures`):

```jsonc
// Browser event (from Dart CapturedContent.toCaptureEventJson / native processActiveWindow)
{
  "packageName": "com.android.chrome",
  "appName": "Chrome (Web)",
  "eventType": "WEB_NAVIGATION",           // or WEB_PAGE_VISIBLE
  "sourceType": "web",
  "capturedAtDevice": "2026-12-21T12:34:56.789+03:00",
  "url": "https://example.com/path",       // sanitized (scheme+host+port+path)
  "page_title": "…",
  "visible_text": "…",                      // joined text list
  "screenText": ["…"],
  "nodes": [
    { "text": "https://example.com/path", "visibleToUser": true },  // clean URL is always first node
    { "text": "…", "className": "…", "viewId": "…", "clickable": false, "editable": false, "bounds": {...}, "visibleToUser": true }
  ],
  "isTargetApp": true,
  "isSupportedEventType": true
  // image_paths stay local (Dart uploads files separately and deletes them)
}

// Social app event (from AccessibilityCaptureMapper → QueuedCapture)
{
  "packageName": "com.whatsapp",
  "appName": "WhatsApp",
  "eventType": "TYPE_WINDOW_CONTENT_CHANGED",  // Android event name
  "capturedAtDevice": "2026-12-21T12:34:56.789+03:00",
  "screenText": ["…"],                   // ≤ 20 texts, ≤ 120 chars each
  "nodes": [ { "text": "…", "contentDescription": "…", "className": "…", "viewIdResourceName": "…", "isClickable": false, "isEditable": false, "bounds": {...} } ], // ≤ 100 nodes
  "rootPackageName": "com.whatsapp",
  "windowBoundsInScreen": { ... },
  "isTargetApp": true,
  "isSupportedEventType": true
  // sourceType is not set here (web-only)
}
```

**Server commands** returned by `/v1/captures` (browser pipeline only): parsed leniently by `ContentSender`; any object or string with a URL (`url|target_url|domain`) and optional reason (`reason|block_reason|message`) becomes `onBlockCommand(url, reason)` → `blockSite` → local blacklist + overlay.

---

## 15. Local storage inventory

| Store | Type / name | Owner | Contents | Notes |
| --- | --- | --- | --- | --- |
| Native token | DataStore preferences **`native_auth_token_store`** | `NativeTokenStore` | `device_id`, `device_name`, `server_url`, `ciphertext`, `iv`, `token_revoked` | token AES/GCM-encrypted with AndroidKeyStore key `digital_assistant_native_auth_token_aes` |
| Flutter secure storage (legacy) | `flutter_secure_storage` key **`JWT-Server-Auth-Token`** | `lib/legacy/Util/user_auth_manager.dart` | duplicate JWT copy | not used by the GiDA runtime; leftover |
| UI preferences | `flutter_secure_storage` keys **`gida_ui_locale`**, **`gida_ui_brightness`** | `lib/app/gida_app.dart` | `'tr'`/`'en'`, brightness mode | persists language and theme across launches |
| Limits snapshot | DataStore preferences **`app_limits`** | `LimitsStore` | JSON snapshot (limits, version, etag, timezone), ETag, cache owner (hash/derived from token), last posted limit dates per package/day | owner-filtered on token change |
| Capture queue | ring file `filesDir/event_queue/pending_captures.ring` (+ metadata) | `PersistentEventQueue` | binary-encoded `QueuedCapture` records | default 4 MiB capacity, durable across restarts |
| Screenshot queue | JPEG files in `filesDir/screenshots` | `PersistentScreenshotQueue` | up to 20 files, quality 60, downscale 0.5, name embeds package+timestamp | reloaded at startup |
| Browser page-image crops | `cacheDir/captures/img_<ts>_<i>.jpg` | `CaptureAccessibilityService` → Dart `ContentSender` | cropped in-page images (JPEG 85) | deleted after upload attempt / if unenrolled |
| Screen time checkpoints | DataStore preferences **`screen_time_checkpoints`** (corruption → empty) | `ScreenTimeCheckpointStore` | `bootCount`, `latest` daily usage, optional `beforeBoot` | reboot-safe accounting |
| Screen time sync progress | DataStore preferences **`screen_time_sync`** | `ScreenTimeSync` | `last_successful_day`, `next_day_to_finalize`, `pending_snapshot`, `pending_final` | 7-day backfill |
| Notification inbox | DataStore file `datastore/device_notification_inbox.json` via `NotificationStoreSerializer` | `PersistentNotificationStore` | single versioned JSON snapshot keyed by device UUID; records with state, stable int id, timestamps; tombstones | 10,000 records / 8 MiB cap; 7-day TTL, 24 h for test; capacity reserve 100; no corruption reset |
| Blocked sites | in-memory map | `CaptureAccessibilityService` | URL/host → reason | not persisted |
| Flutter `ContentSender` state | in-memory | `ContentSender` | pending/review queues, config, auth copy | recreated on app process start; drops unenrolled captures |

**Android notification IDs:** `AppNotificationManager.idGenerator` starts at 1000; inbox entries have stable IDs from the persistent store's own counter (survives device change); `APP_LIMIT` uses `nextNotificationId()` with a stable `tag`.

---

## 16. Flutter UI (the new GiDA interface)

Entry point `lib/main.dart`:

```dart
void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const GidaApp());
}
```

### 16.1 `GidaApp` (`lib/app/gida_app.dart`)

* `MaterialApp(title: 'GiDA', theme: GidaTheme.light, darkTheme: GidaTheme.dark, themeMode: …)`, `localizationsDelegates` + `supportedLocales` from generated `GidaLocalizations`, `home: GidaShell(...)`.
* Persists language (`gida_ui_locale`) and brightness preference (`gida_ui_brightness`) in `flutter_secure_storage`; restores language only if it matches `GidaLocalizations.supportedLocales` (English `en` and Turkish `tr`); system brightness is the default until the user overrides.
* **Build prerequisite:** `lib/l10n/generated/gida_localizations.dart` is **not committed** (gitignored). It is produced by `flutter gen-l10n` using `l10n.yaml` (`arb-dir: lib/l10n`, `template-arb-file: app_en.arb`, `output-dir: lib/l10n/generated`, `output-class: GidaLocalizations`, synthetic-package / nullable-getter per config). Run `flutter pub get` then `flutter gen-l10n` before building/analyzing.
* Localization: `app_en.arb` and `app_tr.arb` each have **119 keys with identical key sets** (verified by parsing both files). Default template is English; Turkish strings are the primary product language in several places (server messages, legacy screens).

### 16.2 `GidaShell` (`lib/screens/gida_shell.dart`) — navigation state machine

States (roughly):

```
_StartingScreen (splash)  while runtime.isInitialized == false
   │ runtime.initialize()
   ▼
unpaired:
   requiresPairing || !_showWelcome  ──►  PairingScreen (no back when requiresPairing)
   else                              ──►  WelcomeScreen ──► PairingScreen (back allowed)
paired:
   _showPermissions ?                ──►  PermissionsScreen (Continue / Skip)
   else                              ──►  Dashboard:
                                              bottom nav: Home | Settings
                                              Home → "Usage" pushes UsageScreen (ValueKey('gida-usage')) as a separate route
```

* Revoking access (Settings → confirm dialog → `runtime.revokeAccess()`) resets the shell back to onboarding.
* `ValueKey` usage in `home_screen_test.dart` expects the usage route key `'gida-usage'`.
* Layout constraints: onboarding max width 390, main app content max width 430; custom `GidaOnboardingBackground` painter; light/dark color sets are local color classes per screen (`_HomeColors`, `_SettingsColors`, `_UsageColors`) built from `GidaColors` / `GidaTheme`.

### 16.3 Screens

| Screen | File | What it does |
| --- | --- | --- |
| **Welcome** | `welcome_screen.dart` | GiDA logo (`GidaLogo` using `assets/images/gida_logo.png`), tagline, "Get started" button → pairing; language toggle (TR/EN) and brightness toggle. |
| **Pairing** | `pairing_screen.dart` | Form with pairing code and phone name (both start empty with hints), validation, inline errors mapped from HTTP status (400 invalid code, 409 duplicate/used code, 429 too many attempts, other HTTP code shown, network error), "pairing response incomplete"/"could not save connection" storage errors; back to welcome when allowed. |
| **Permissions** | `permissions_screen.dart` | Three cards: accessibility service, usage access, notifications. Each button calls `GidaRuntime` (`openAccessibilitySettings`, `openUsageAccessSettings`, `requestNotificationPermission`); errors show a SnackBar (`permissionSettingsError`); Continue/Skip → dashboard. |
| **Home** | `home_screen.dart` | Permission status summary (accessibility, usage, notification), top 3 most-used apps (descending) with usage bars and limit progress, screen-time card navigation to Usage, resource cards that open `https://example.com` via `ExternalLinkService` (`openExternalUrl`), buttons to permissions / usage. |
| **Usage** | `usage_screen.dart` | Daily/Weekly toggle. Daily: total today, per-app chart and list with seconds (`formatGidaUsageDuration`), daily limit bars against `runtime.dailyLimits` (`limitsKnown` distinguishes "no limits" from "not loaded"), usage-permission-required state with shortcut to permissions. Weekly tab shows `weeklyDataUnavailable` / `weeklyAverageUnavailable` placeholders (no weekly data source exists yet). |
| **Settings** | `settings_screen.dart` | Device name + platform card ("Active" pill), language (Türkçe/English), theme (system/light/dark), sample parent/teacher rows (placeholders), resource links, "Android • GiDA v1.0", "Revoke access" (confirm dialog). |

### 16.4 Shared widgets (`lib/widgets/`)

* `gida_widgets.dart`: reusable `GidaSurfaceCard`, `GidaStatusPill`, `GidaLogo`, buttons, section headers, bottom navigation bar, and list rows; used across all screens.
* `gida_onboarding_background.dart`: `CustomPainter`-drawn background for onboarding screens.

### 16.5 Runtime API used by the UI (`GidaRuntime`)

* Getters: `isInitialized`, `isPairing`, `isPaired`, `requiresPairing`, `accessibilityEnabled`, `usageAccessEnabled`, `hasUsageError`, `notificationAllowed`, `serverHealthy`, `limitsLoaded`, `hasRequiredPermissions` (accessibility && usage), `deviceName`, `todayUsage`, `dailyLimits`, `todayTotal`.
* Methods: `initialize()`, `refreshPermissions()`, `refreshUsage()`, `openAccessibilitySettings()`, `openUsageAccessSettings()`, `requestNotificationPermission()`, `pair({code, deviceName})` → `PairingAttempt{success, statusCode, error}`, `revokeAccess()`, `openExternalUrl(url)`.
* `ChangeNotifier`; `ContentSender.onStateChanged = notifyListeners`; `ContentSender.onUnauthorized = _handleUnauthorized`; `ContentSender.onBlockCommand` → `AccessibilityService.blockSite`.

---

## 17. Legacy Flutter code (still used underneath the new UI)

`lib/legacy/` is **not** dead code: `GidaRuntime` and a few screens import the service/manager/model files. The legacy **screens/pages** are not reachable from the GiDA UI (the old entry point `lib/legacy/main.dart` is unused) but remain compiled.

**Actively imported by the new UI:**

| File | Imported by | Purpose |
| --- | --- | --- |
| `legacy/Util/accessibility_service_manager.dart` | `gida_runtime.dart` | `AccessibilityManager` — `com.your.package/accessibility_commands` + `auth_status` + `accessibility_status` wrappers (auth, pause, permission, notification methods) |
| `legacy/services/accessibility_service.dart` | `gida_runtime.dart` | `AccessibilityService` — `com.gida.app/accessibility_events` content stream + `com.gida.app/accessibility_control` (`isServiceEnabled`, `openAccessibilitySettings`, `blockSite`, `clearBlacklist`, auth passthroughs) |
| `legacy/services/content_sender.dart` | `gida_runtime.dart` | `ContentSender` — enrollment, browser queue/batching/backoff, command parsing, health check, image upload |
| `legacy/models/captured_content.dart` | `gida_runtime.dart` | `CapturedContent` model, URL sanitization, `toCaptureEventJson()` |
| `legacy/services/screen_time_service.dart` | `gida_runtime.dart`, `home_screen.dart`, `usage_screen.dart` | `ScreenTimeService`, `AppScreenTime`, `AppUsageLimit` — `com.gida.app/screen_time` + `usage_limits` |

**Legacy-only (not referenced by the new UI):**

* `legacy/main.dart` — old `RootApp` with tabs (Control Panel / Screen Time / Login etc.).
* `legacy/pages/control_panel.dart` — pause toggle, service status, notification availability/test button, re-authentication banner, access to Screen Time.
* `legacy/pages/login_page.dart` — old enrollment form + debug token field.
* `legacy/pages/screen_time_page.dart`, `legacy/pages/usage_limits_page.dart` — old screen time and limits pages (still tested by `screen_time_page_test.dart` and `usage_limits_page_test.dart`).
* `legacy/ui/home_screen.dart`, `legacy/ui/log_screen.dart`, `legacy/ui/screen_time_usage.dart` — old browser dashboard with URL test field, blocked count, pairing code, device name (default `'memduh-chrome-web'`), logs.
* `legacy/Util/user_auth_manager.dart`, `legacy/Util/enroll_result.dart` — duplicate secure-storage auth helper and enrollment result model.

The `README.md` section describing the test notification button and the "Flutter control panel" refers to this legacy UI, not the current GiDA screens.

---

## 18. Tests

### 18.1 Flutter tests (`test/`, 9 files)

| File | Scope |
| --- | --- |
| `auth_startup_test.dart` | `GidaRuntime.initialize()` reconciliation: valid native state synchronizes an existing secure token; revoked/missing/incomplete/error states end unpaired and require pairing; channel-failure behaviour. |
| `enrollment_auth_install_test.dart` | Successful enrollment installs the fresh token exactly once; failed enrollment never installs a fresh token. |
| `notification_permission_test.dart` | Revoked enrollment reported without leaving the panel; permission grant refreshes notification status; denial keeps pending explanation; channel settings changes picked up on resume; failed local test notification does not report success. |
| `home_screen_test.dart` | Usage opens as a separate route and back returns to Home; Home shows top three apps descending; seconds displayed for short sessions; progress measured only against apps with daily limits; permissions reachable from Usage; dark Home fits narrow screen with large text and scrolls. |
| `welcome_screen_test.dart` | Welcome screen rendering, locale/brightness controls, get-started navigation. |
| `permissions_screen_test.dart` | Permission cards and actions, error SnackBar, continue/skip. |
| `settings_screen_test.dart` | Settings rows, language/theme changes, revoke confirmation. |
| `screen_time_page_test.dart` | Legacy `ScreenTimePage`: usage list/null/refresh on resume. |
| `usage_limits_page_test.dart` | Legacy `UsageLimitsPage`: limits stream, usage fetch, empty/error states. |

Tests use fakes (`_PairedRuntime`, `_PermissionsRuntime`) extending `GidaRuntime` and mock method/event channels via `TestDefaultBinaryMessengerBinding`. Widget tests pump the real screens with generated localizations.

### 18.2 Android JVM unit tests (`android/app/src/test/kotlin/...`, 37 files)

No instrumented (`androidTest`) tests. Run with:

```powershell
cd android
.\gradlew.bat :app:testDebugUnitTest
```

Coverage areas by package:

* `persistence/`: `CaptureBinaryCodecTest`, `PersistentEventQueueTest` (durability, wraparound, ack conflicts, capacity, corruption).
* `upload/`: coordinator/bridge/buffer/mapper tests (outcomes, ack, backoff, token loss, early-buffer draining).
* `networking/`: `CapturesApiClientTest`, `CapturesJsonSerializerTest`, `CapturesResponseParserTest`, `UrlConnectionCapturesTransportTest`, limits/notifications/device-post/stream transport/parser tests.
* `notification/`: polling controller, inbox cycle, delivery coordinator, persistent store, serializer, stream runner, presenter, availability, token identity.
* `screentime/`: `ForegroundUsageTest` (Istanbul day, resume/pause/stop, screen off, reboot checkpoints, clamp), sync worker/sync/snapshot tests.
* `limits/`: store, refresher (ETag/304/401/backoff), runtime owner filtering, `LimitMonitor` (notification once per day, foreground cadence).
* `deviceapps/`: sync worker, sync logic, receiver.
* `screenshot/`: queue (max 20, JPEG 60, downscale 0.5), upload coordinator, API client.
* `NativeTokenStoreTest` (revocation, encryption round-trip, `clearTokenIfMatches`, fresh vs sync install), `Util/` node walker tests.

---

## 19. Build, run and tooling

**Toolchain expected by the repo**

* Flutter (README says "Flutter 3.44 or compatible current stable") and **Dart SDK `^3.12.2`** (`pubspec.yaml`), `flutter_lints`/`analysis_options.yaml` (not inspected further).
* Android SDK with **compileSdk 37**, `minSdk 24`, `targetSdk 24` (AGP `9.0.1`, Kotlin `2.3.20`, Gradle wrapper in `android/`), Java 17, core library desugaring enabled (`desugar_jdk_libs 2.1.5`).
* Android dependencies: WorkManager `2.12.0`, DataStore Preferences `1.2.1`, Lifecycle `2.8.7`, Coroutines Android `1.9.0`.
* Flutter dependencies (`pubspec.yaml`): `flutter_secure_storage ^11.0.0`, `http ^1.6.0`, `dio ^5.8.0+1`, `provider ^6.1.5`, `intl ^0.20.0`; `flutter.generate: true`; asset `assets/images/gida_logo.png`.

**Commands**

```powershell
# from repo root
flutter pub get
flutter gen-l10n          # REQUIRED: generates lib/l10n/generated/gida_localizations.dart (gitignored)
flutter run -d <device>   # Android device/emulator, Android 11 / API 30+ recommended for takeScreenshot
flutter test              # Dart/Flutter unit + widget tests

# native unit tests
cd android
.\gradlew.bat :app:testDebugUnitTest
```

* No backend needs to be started locally: all clients point at `https://api.152-70-40-87.nip.io` (device must have internet access).
* First-run flow on device: pair with a code from the backend → grant accessibility (`PermissionsScreen` → Settings → enable "accessibility_service") → grant usage access → enable notifications. After that, open a browser or one of the three social apps.
* The old `README.md` instructions to create a Python venv and run `server/main.py` no longer apply (the `server/` directory was deleted in `c17b42b`).

---

## 20. Known discrepancies, stale docs, gaps and risks

This section lists things that do **not** match between documentation, README, comments and code, plus known limitations. They matter because another agent reading only the README or docs would be misled.

### Stale or missing documentation

1. **`README.md` is largely out of date.**
   * Describes a bundled FastAPI server (`server/main.py`, `server/requirements.txt`, `http://127.0.0.1:8000`), `/capture`, `/image_capture`, `/captures/...` endpoints, JSONL storage, `server/saved_screenshots/` — **none of that exists**; the backend is remote at `https://api.152-70-40-87.nip.io` and the `server/` folder was deleted.
   * Mentions `NetworkSyncManager("http://10.0.2.2:8000")`, which is no longer how screenshots are uploaded (they go to `https://api.152-70-40-87.nip.io/v1/captures/screenshot` with a Bearer token).
   * Says screenshots are "JPEG quality 80" — the current native social screenshot queue uses quality **60** (downscale 0.5); browser image crops use **85**.
   * Says "screenshots are sent at most every 60 seconds" — that is true for the periodic cadence in the foreground, but the first screenshot fires ~1 s after the app settles.
   * Describes a "Flutter control panel" with Pause Service toggle and test notification button — those widgets exist only in the unused legacy pages (`lib/legacy/pages/control_panel.dart`); the GiDA UI has no pause control or test-notification button.
   * Claims the project is "Flutter UI + FastAPI server"; there is no server code here.
   * Project structure tree lists `lib/main.dart`, `accessibility_service_manager.dart`, `server/` etc. — does not reflect the `lib/app`, `lib/screens`, `lib/legacy` layout.
   * Mentions "Android 11/API 30+" recommendation for `takeScreenshot` — still accurate.
2. **Missing referenced docs:** `docs/NOTIFICATIONS.md` mentions `NOTIFICATION_POLLING.md` and `notification-contract.md`; neither exists in `docs/`.
3. **`docs/stitch-ui-integration.md`** references design assets (`assets/images/welcome_screen.png` and a path under `C:\Users\credit\Desktop\stitch_teen_digital_safety_ux_flow`) that are not in the repository; only `assets/images/gida_logo.png` exists. It also lists deliberate UI deviations / missing functionality (weekly data, parent/teacher links are placeholders) that match the code.

### Behavioural / architectural gaps worth knowing

4. **Browser capture requires the Flutter engine.** `CaptureAccessibilityService.processActiveWindow` emits through `eventSink`, which exists only while `MainActivity` is attached and Flutter is listening on `com.gida.app/accessibility_events`. When the activity is killed, browser captures are silently dropped (the social pipeline is unaffected). Also, the browser pipeline is the only one whose upload/batching lives in Dart, so it does not share the durable native queue.
5. **Dual upload paths and duplicated models.** Browser events are serialized twice (native `processActiveWindow` JSON + Dart `CapturedContent.toCaptureEventJson()`), and screenshots are uploaded by two different implementations (`ContentSender.uploadScreenshot` in Dart, `ScreenshotUploadCoordinator` in Kotlin) to the same endpoint with different image pipelines. Changes to `/v1/captures` or `/v1/captures/screenshot` may need to be made in both places.
6. **`targetSdk = 24`.** This is below Play Store requirements and, importantly, causes `MainActivity.requestNotificationPermission` to take the "open app notification settings" fallback instead of the Android 13 runtime permission prompt. It also means modern behaviour changes (exact alarms, foreground service types, etc.) do not apply, but the app relies on `takeScreenshot` which requires API 30+ device (not targetSdk).
7. **Base URL duplicated** in several files (`ContentSender`, `user_auth_manager.dart`, `CapturesApiClient.BASE_URL`, `LimitsApiClient`, `NotificationsApiClient`/stream transport, `DevicePostApiClient` or its transport). Changing the backend host requires editing all of them; there is no single config/constant.
8. **`allowBackup="false"` + `usesCleartextTraffic="true"`** in the manifest: cleartext is allowed even though current URLs are HTTPS.
9. **Legacy auth duplication:** `lib/legacy/Util/user_auth_manager.dart` still manages a second token copy in `flutter_secure_storage` (`JWT-Server-Auth-Token`), unused by `GidaRuntime`. Dead/confusing state; tests named `auth_startup_test` / `enrollment_auth_install_test` describe the new flow via channels, not this file.
10. **Two sets of channel names** (`com.gida.app/*` and `com.your.package/*`) for related functionality; `getAuthInfo`/`clearAuthInfo` exist on both `accessibility_control` and `accessibility_commands`, with `saveAuthInfo` (accessibility_control, fresh install) vs `setAuthInfo` (accessibility_commands, sync/only-if-empty) vs `installFreshAuthInfo` (accessibility_commands, fresh install).
11. **`AccessibilityManager` (Dart) routes auth calls to `com.your.package/accessibility_commands`**, while `AccessibilityService` (Dart) exposes auth calls on `com.gida.app/accessibility_control`. Both native handlers exist and mostly funnel to the same helpers, but the two Dart wrappers are not interchangeable; `GidaRuntime` uses `AccessibilityManager`.
12. **App-limits UI labels:** `UsageScreen` shows limit progress only for apps that have a daily limit (`_appRows` uses `limitsKnown`, and Home measures progress only against apps with limits — covered by `home_screen_test.dart`). The limits map is populated by the native EventChannel which emits only **enabled** limits; disabled limits are invisible in the UI.
13. **No weekly screen-time data.** `UsageScreen` weekly tab is a placeholder (`weeklyDataUnavailable`), and `HomeScreen` resource links are `https://example.com` placeholders, parent/teacher rows are placeholders.
14. **Limits notification is informational only** — reaching a daily limit posts a notification but does not block, close, or overlay the app.
15. **Blocked-site list is in-memory only** in the accessibility service: if Android restarts the service, previously pushed block commands are lost until the server sends them again. Clearing is via `clearBlacklist`/`clearLocalBlacklist`.
16. **Notification delivery is at-least-once-ish, not exactly-once:** a crash after Android display but before ack can re-display on resume; documented in `NOTIFICATION_STORAGE.md`.
17. **Notification store has no corruption-reset handler** by design: a corrupted inbox file produces `STORAGE_ERROR` rather than silently treating the inbox as empty.
18. **SSE is only a wake-up signal**; polling still runs periodically (30–60 s jitter, or up to 15 min when SSE is connected) and on successful capture upload. A device with no uploads and no SSE events still receives notifications within the polling interval.
19. **`serverHealthy` flag** is computed by `ContentSender.checkHealth()` against `/health`; the GiDA UI does not currently render it prominently (it is in runtime state only).
20. **L10n generation is mandatory and not committed.** A fresh clone will not compile with Flutter until `flutter gen-l10n` is run (or `flutter run`/`flutter pub get` triggers generation via `flutter.generate: true`); any agent doing static analysis should run codegen first. `GidaStrings` still contains three hard-coded English constants (`pairingResponseIncomplete`, `pairingStorageError`) not present in the ARB files.
21. **Legacy screens remain compiled** and tested (`screen_time_page_test.dart`, `usage_limits_page_test.dart`) even though unreachable from `lib/main.dart`; deleting them requires updating `GidaRuntime` imports (it depends on `legacy/services/*` and `legacy/Util/accessibility_service_manager.dart`).
22. **`eskiler/` folder** mentioned in earlier context is absent; do not reference it.
23. **No `android/app/src/androidTest/`**, no integration tests; tests here are JVM unit tests and Flutter widget/unit tests.

---

## 21. Glossary (Turkish → English)

| Turkish (UI/code) | English meaning |
| --- | --- |
| GiDA | The product name (brand) |
| Ebeveyn / Öğretmen | Parent / Teacher (placeholder rows in Settings) |
| Güvenli Sayfaya Dön | "Return to a safe page" (button on the block overlay) |
| Bu Site GiDA Tarafından Engellendi | "This site is blocked by GiDA" (overlay title) |
| Güvenli internet politikası kapsamında bu sayfaya erişim kısıtlanmıştır. | "Access to this page is restricted under the safe internet policy." (default block reason) |
| Zararlı içerik tespit edildi | "Harmful content detected" (default `blockSite` reason) |
| Günlük süre doldu | "Daily time is up" (limit notification title) |
| `<app> için günlük limitiniz olan <süre> doldurdunuz.` | "You have used up your daily limit of <duration> for <app>." |
| Günlük / Haftalık | Daily / Weekly (Usage screen toggle) |
| Ekran süresi | Screen time |
| Uygulama ve limitler | Apps and limits (section heading on Usage) |
| Dil | Language |
| Tema / Karanlık / Açık / Sistem | Theme / Dark / Light / System |
| Erişilebilirlik | Accessibility |
| Kullanım erişimi | Usage access |
| Bildirimler | Notifications |
| Cihaz adı | Device name |
| Bağlantıyı kes / Erişimi kaldır | Disconnect / Revoke access |
| Eşleştirme kodu | Pairing code |
| Telefon adı | Phone name |
| Günlük limit | Daily limit |
| Haftalık veri yok | "No weekly data" (placeholder) |
| Haftalık ortalama yok | "No weekly average" (placeholder) |
| Bilinmeyen telefon adı | Unknown phone name |
| etkin / aktif | active / enabled |
| cihaz | device |
| sunucu | server |
| uygulama | app / application |
| süre | duration |
| engellendi | blocked |
| kara liste | blacklist |
| bildirim | notification |

---

*End of document. Last generated from commit `a2464b5` on branch `main`.*
