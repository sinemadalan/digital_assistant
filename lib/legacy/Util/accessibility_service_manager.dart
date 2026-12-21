import 'package:flutter/services.dart';

class AccessibilityManager {
  static const EventChannel _eventChannel = EventChannel(
    'com.your.package/accessibility_status',
  );
  static const MethodChannel _methodChannel = MethodChannel(
    'com.your.package/accessibility_commands',
  );

  /// Returns a stream that actively listens to the Android service lifecycle.
  /// Use this in a StreamBuilder in your UI.
  static Stream<bool> get serviceStatusStream {
    return _eventChannel.receiveBroadcastStream().map((event) => event as bool);
  }

  static const EventChannel _authEventChannel = EventChannel(
    'com.your.package/auth_status',
  );

  static Stream<bool> get reauthenticationRequiredStream =>
      _authEventChannel.receiveBroadcastStream().map((event) => event as bool);

  /// Tells the native side to pause (stop listening to events) or resume.
  static Future<void> setPaused(bool pause) async {
    await _methodChannel.invokeMethod('setPaused', {'pause': pause});
  }

  /// Opens the Android Accessibility Settings page.
  static Future<void> openSettings() async {
    await _methodChannel.invokeMethod('openSettings');
  }

  /// Persists the authentication token in Android's native encrypted store.
  static Future<bool> setAuthInfo(String token, String deviceId, String deviceName, String serverUrl) async {
    if (token.trim().isEmpty) {
      throw ArgumentError('Token must not be blank');
    }
    return await _methodChannel.invokeMethod<bool>('setAuthInfo', {
          'token': token,
          'device_id': deviceId,
          'device_name': deviceName,
          'server_url': serverUrl,
        }) ??
        false;
  }

  /// get the authentication token in Android's native store.

  static Future<Map<String, String?>?> getAuthInfo() {
    return _methodChannel.invokeMapMethod<String, String?>('getAuthInfo');
  }

  /// Installs a token returned by a successful enrollment and clears revocation.
  static Future<void> installFreshAuthInfo(String token, String deviceId, String deviceName, String serverUrl) async {
    if (token.trim().isEmpty) {
      throw ArgumentError('Token must not be blank');
    }
    await _methodChannel.invokeMethod('installFreshAuthInfo', {
      'token': token,
      'device_id': deviceId,
      'device_name': deviceName,
      'server_url': serverUrl,
    });
  }

  /// Reads the persistent native state set when an upload receives HTTP 401.
  static Future<bool> isReauthenticationRequired() async {
    return await _methodChannel.invokeMethod<bool>(
          'isReauthenticationRequired',
        ) ??
        true;
  }

  /// Removes the authentication token from Android's native encrypted store.
  static Future<void> clearAuth() async {
    await _methodChannel.invokeMethod('clearAuthInfo');
  }

  static Future<String> notificationAvailability() async {
    return await _methodChannel.invokeMethod<String>(
          'notificationAvailability',
        ) ??
        'unavailable';
  }

  static Future<void> requestNotificationPermission() async {
    await _methodChannel.invokeMethod('requestNotificationPermission');
  }

  /// Sends a local test notification with "Hello notification" message.
  static Future<bool> testLocalNotification() async {
    return await _methodChannel.invokeMethod<bool>('testLocalNotification') ??
        false;
  }
}
