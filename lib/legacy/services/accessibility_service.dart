import 'dart:developer' as developer;

import 'dart:convert';
import 'dart:async';
import 'package:flutter/services.dart';
import '../models/captured_content.dart';

class AccessibilityService {
  static const EventChannel _eventChannel = EventChannel('com.gida.app/accessibility_events');
  static const MethodChannel _methodChannel = MethodChannel('com.gida.app/accessibility_control');

  Stream<CapturedContent>? _contentStream;

  Future<bool> isServiceEnabled() async {
    try {
      final bool? isEnabled = await _methodChannel.invokeMethod('isServiceEnabled');
      return isEnabled ?? false;
    } on PlatformException {
      return false;
    }
  }

  Future<void> openAccessibilitySettings() async {
    try {
      await _methodChannel.invokeMethod('openAccessibilitySettings');
    } on PlatformException catch (e) {
      developer.log('Failed to open accessibility settings.', name: 'accessibility_service', error: e);
    }
  }

  Future<bool> blockSite({required String url, required String reason}) async {
    try {
      final bool? blocked = await _methodChannel.invokeMethod('blockSite', {
        'url': url,
        'reason': reason,
      });
      return blocked ?? false;
    } on PlatformException catch (e) {
      developer.log('Failed to invoke blockSite.', name: 'accessibility_service', error: e);
      return false;
    }
  }

  Future<void> clearLocalBlacklist() async {
    try {
      await _methodChannel.invokeMethod('clearBlacklist');
    } on PlatformException catch (e) {
      developer.log('Failed to clear local blacklist.', name: 'accessibility_service', error: e);
    }
  }

  Future<Map<String, String?>> getAuthInfo() async {
    try {
      final Map<dynamic, dynamic>? res =
          await _methodChannel.invokeMethod('getAuthInfo');
      if (res == null) return {};
      return res.map((k, v) => MapEntry(k.toString(), v?.toString()));
    } on PlatformException {
      return {};
    }
  }

  Future<void> saveAuthInfo({
    String? token,
    String? deviceId,
    String? deviceName,
    String? serverUrl,
  }) async {
    try {
      await _methodChannel.invokeMethod('saveAuthInfo', {
        'token': token,
        'device_id': deviceId,
        'device_name': deviceName,
        'server_url': serverUrl,
      });
    } on PlatformException catch (e) {
      developer.log('Failed to save auth info.', name: 'accessibility_service', error: e);
    }
  }

  Future<void> clearAuthInfo() async {
    try {
      await _methodChannel.invokeMethod('clearAuthInfo');
    } on PlatformException catch (e) {
      developer.log('Failed to clear auth info.', name: 'accessibility_service', error: e);
    }
  }

  Stream<CapturedContent> get contentStream {
    _contentStream ??= _eventChannel.receiveBroadcastStream().map((dynamic event) {
      Map<String, dynamic> map;
      if (event is String) {
        map = jsonDecode(event) as Map<String, dynamic>;
      } else if (event is Map) {
        map = Map<String, dynamic>.from(event);
      } else {
        throw FormatException('Unexpected event type: ${event.runtimeType}');
      }
      return CapturedContent.fromMap(map);
    }).handleError((error) {
      developer.log('Error receiving from event channel.', name: 'accessibility_service', error: error);
    });
    return _contentStream!;
  }
}
