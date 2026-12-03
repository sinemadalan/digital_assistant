import 'package:flutter/services.dart';

class AppScreenTime {
  const AppScreenTime({
    required this.packageName,
    required this.appName,
    required this.duration,
    this.iconPng,
  });

  final String packageName;
  final String appName;
  final Duration duration;
  final Uint8List? iconPng;
}

class ScreenTimeService {
  const ScreenTimeService();

  static const _channel = MethodChannel('com.gida.app/screen_time');

  /// Returns null when Android usage access is off.
  Future<List<AppScreenTime>?> getTodayUsage() async {
    final rows = await _channel.invokeListMethod<Map<Object?, Object?>>(
      'getTodayUsage',
    );
    if (rows == null) return null;

    return rows.map((row) {
      return AppScreenTime(
        packageName: row['packageName'] as String,
        appName: row['appName'] as String,
        duration: Duration(milliseconds: row['durationMs'] as int),
        iconPng: row['iconPng'] as Uint8List?,
      );
    }).toList()..sort((a, b) {
      final byDuration = b.duration.compareTo(a.duration);
      return byDuration != 0 ? byDuration : a.appName.compareTo(b.appName);
    });
  }

  Future<void> openUsageAccessSettings() =>
      _channel.invokeMethod<void>('openUsageAccessSettings');
}
