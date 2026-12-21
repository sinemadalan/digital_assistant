import 'dart:async';

import 'package:flutter/widgets.dart';

import 'gida_strings.dart';

import '../legacy/Util/accessibility_service_manager.dart';
import '../legacy/models/captured_content.dart';
import '../legacy/services/accessibility_service.dart';
import '../legacy/services/content_sender.dart';
import '../legacy/services/screen_time_service.dart';
import '../services/external_link_service.dart';

class PairingAttempt {
  const PairingAttempt({required this.success, this.statusCode, this.error});

  final bool success;
  final int? statusCode;
  final String? error;
}

class GidaRuntime extends ChangeNotifier with WidgetsBindingObserver {
  GidaRuntime() {
    WidgetsBinding.instance.addObserver(this);
    sender.onStateChanged = notifyListeners;
    sender.onUnauthorized = _handleUnauthorized;
    sender.onBlockCommand = (url, reason) async {
      await _accessibility.blockSite(url: url, reason: reason);
    };
  }

  final AccessibilityService _accessibility = AccessibilityService();
  final ScreenTimeService _screenTime = const ScreenTimeService();
  final ContentSender sender = ContentSender();

  StreamSubscription<CapturedContent>? _captureSubscription;
  StreamSubscription<bool>? _reauthSubscription;
  StreamSubscription<List<AppUsageLimit>?>? _limitsSubscription;
  bool _initialized = false;
  bool _initializing = false;
  bool _pairing = false;
  bool _paired = false;
  bool _requiresPairing = false;
  bool _accessibilityEnabled = false;
  bool _usageAccessEnabled = false;
  bool _usageError = false;
  bool _notificationAllowed = false;
  bool _serverHealthy = false;
  bool _limitsLoaded = false;
  String? _deviceName;
  List<AppScreenTime>? _todayUsage;
  List<AppUsageLimit>? _dailyLimits;

  bool get isInitialized => _initialized;
  bool get isPairing => _pairing;
  bool get isPaired => _paired;
  bool get requiresPairing => _requiresPairing;
  bool get accessibilityEnabled => _accessibilityEnabled;
  bool get usageAccessEnabled => _usageAccessEnabled;
  bool get hasUsageError => _usageError;
  bool get notificationAllowed => _notificationAllowed;
  bool get serverHealthy => _serverHealthy;
  bool get limitsLoaded => _limitsLoaded;
  bool get hasRequiredPermissions =>
      _accessibilityEnabled && _usageAccessEnabled;
  String? get deviceName => _deviceName;
  List<AppScreenTime>? get todayUsage => _todayUsage;
  List<AppUsageLimit>? get dailyLimits => _dailyLimits;
  Duration get todayTotal => (_todayUsage ?? const <AppScreenTime>[]).fold(
    Duration.zero,
    (total, app) => total + app.duration,
  );

  Future<void> initialize() async {
    if (_initialized || _initializing) return;
    _initializing = true;
    // Attach before native startup reads so capture events are not lost while
    // auth and permission state are being restored.
    _startListening();
    try {
      final reauthenticationRequired =
          await AccessibilityManager.isReauthenticationRequired();
      final authInfo = await AccessibilityManager.getAuthInfo();
      final token = authInfo?['token'];
      final deviceId = authInfo?['device_id'];
      final savedName = authInfo?['device_name'];
      final serverUrl = authInfo?['server_url'];
      final hasCompleteSession =
          token?.trim().isNotEmpty == true &&
          deviceId?.trim().isNotEmpty == true &&
          savedName?.trim().isNotEmpty == true &&
          serverUrl?.trim().isNotEmpty == true;
      final hasActiveSession = hasCompleteSession && !reauthenticationRequired;
      sender.setAuth(
        token: hasActiveSession ? token : null,
        deviceId: hasActiveSession ? deviceId : null,
        deviceName: hasActiveSession ? savedName : null,
        savedServerUrl: serverUrl,
      );
      _deviceName = savedName;
      _paired = hasActiveSession;
      _requiresPairing = reauthenticationRequired;
    } catch (_) {
      sender.clearAuth();
      _paired = false;
      _requiresPairing = true;
    }

    // Observe native revocation updates for the full app lifetime.
    _reauthSubscription ??= AccessibilityManager.reauthenticationRequiredStream
        .listen((required) {
          if (required && !_pairing && _paired) {
            unawaited(_handleUnauthorized());
          }
        }, onError: (_) {});
    _watchLimits();
    await refreshPermissions();
    unawaited(_checkServerHealth());
    _initialized = true;
    _initializing = false;
    notifyListeners();
  }

  void _startListening() {
    if (_captureSubscription != null) return;
    _captureSubscription = _accessibility.contentStream.listen((content) async {
      await sender.enqueueContent(content);
    });
  }

  void _watchLimits() {
    _limitsSubscription ??= _screenTime.watchUsageLimits().listen(
      (limits) {
        _dailyLimits = limits;
        _limitsLoaded = true;
        notifyListeners();
      },
      onError: (_) {
        _dailyLimits = null;
        _limitsLoaded = true;
        notifyListeners();
      },
    );
  }

  Future<void> refreshPermissions() async {
    try {
      _accessibilityEnabled = await _accessibility.isServiceEnabled();
    } catch (_) {
      _accessibilityEnabled = false;
    }
    try {
      _todayUsage = await _screenTime.getTodayUsage();
      _usageAccessEnabled = _todayUsage != null;
      _usageError = false;
    } catch (_) {
      _usageError = true;
    }
    try {
      _notificationAllowed =
          await AccessibilityManager.notificationAvailability() == 'ready';
    } catch (_) {
      _notificationAllowed = false;
    }
    notifyListeners();
  }

  Future<void> refreshUsage() async {
    try {
      _todayUsage = await _screenTime.getTodayUsage();
      _usageAccessEnabled = _todayUsage != null;
      _usageError = false;
    } catch (_) {
      _usageError = true;
    }
    notifyListeners();
  }

  Future<void> _checkServerHealth() async {
    _serverHealthy = await sender.checkHealth();
    notifyListeners();
  }

  Future<void> openAccessibilitySettings() =>
      AccessibilityManager.openSettings();

  Future<void> openUsageAccessSettings() =>
      _screenTime.openUsageAccessSettings();

  Future<void> requestNotificationPermission() async {
    await AccessibilityManager.requestNotificationPermission();
    await refreshPermissions();
  }

  Future<PairingAttempt> pair({
    required String code,
    required String deviceName,
  }) async {
    _pairing = true;
    notifyListeners();
    final enrollment = await sender.enroll(code: code, deviceName: deviceName);

    if (!enrollment.success) {
      _pairing = false;
      notifyListeners();
      return PairingAttempt(
        success: false,
        statusCode: enrollment.statusCode,
        error: enrollment.errorMessage,
      );
    }

    final token = enrollment.token;
    final deviceId = enrollment.deviceId;
    if (token == null ||
        token.trim().isEmpty ||
        deviceId == null ||
        deviceId.trim().isEmpty) {
      sender.clearAuth();
      _pairing = false;
      notifyListeners();
      return const PairingAttempt(
        success: false,
        error: GidaStrings.pairingResponseIncomplete,
      );
    }

    try {
      await AccessibilityManager.installFreshAuthInfo(
        token,
        deviceId,
        deviceName,
        sender.serverUrl,
      );
    } catch (_) {
      sender.clearAuth();
      _pairing = false;
      notifyListeners();
      return const PairingAttempt(
        success: false,
        error: GidaStrings.pairingStorageError,
      );
    }

    sender.resume();
    _paired = true;
    _requiresPairing = false;
    _deviceName = deviceName;
    _pairing = false;
    unawaited(refreshPermissions());
    if (sender.pendingCount > 0) {
      unawaited(sender.flushBatch());
    }
    notifyListeners();
    return const PairingAttempt(success: true);
  }

  Future<void> revokeAccess() async {
    await AccessibilityManager.clearAuth();
    sender.clearAuth();
    _paired = false;
    _requiresPairing = false;
    _deviceName = null;
    notifyListeners();
  }

  Future<void> openExternalUrl(String url) => ExternalLinkService.open(url);

  Future<void> _handleUnauthorized() async {
    try {
      await AccessibilityManager.clearAuth();
    } catch (_) {
      // The UI still returns to pairing; a later retry can clear native state.
    }
    sender.clearAuth();
    _paired = false;
    _requiresPairing = true;
    notifyListeners();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && _initialized) {
      unawaited(refreshPermissions());
      unawaited(refreshUsage());
      unawaited(_checkServerHealth());
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _captureSubscription?.cancel();
    _reauthSubscription?.cancel();
    _limitsSubscription?.cancel();
    sender.onStateChanged = null;
    sender.onUnauthorized = null;
    sender.onBlockCommand = null;
    super.dispose();
  }
}
