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

class AppUsageLimit {
  const AppUsageLimit({
    required this.packageName,
    required this.appName,
    required this.dailyLimit,
    this.iconPng,
  });

  final String packageName;
  final String appName;
  final Duration dailyLimit;
  final Uint8List? iconPng;
}

class ScreenTimeService {
  const ScreenTimeService();

  static const _channel = MethodChannel('com.gida.app/screen_time');
  static const _limitsChannel = EventChannel('com.gida.app/usage_limits');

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

  /// Reads today's usage by package for screens that already have app details.
  Future<Map<String, Duration>?> getTodayUsageDurations() async {
    final durations = await _channel.invokeMapMethod<String, int>(
      'getTodayUsageDurations',
    );
    return durations?.map(
      (packageName, milliseconds) =>
          MapEntry(packageName, Duration(milliseconds: milliseconds)),
    );
  }

  Future<void> openUsageAccessSettings() =>
      _channel.invokeMethod<void>('openUsageAccessSettings');

  /// A null event means that there is no verified limit snapshot for this device.
  Stream<List<AppUsageLimit>?> watchUsageLimits() =>
      _limitsChannel.receiveBroadcastStream().map((event) {
        if (event == null) return null;
        return (event as List<Object?>).cast<Map<Object?, Object?>>().map((
          row,
        ) {
          return AppUsageLimit(
            packageName: row['packageName'] as String,
            appName: row['appName'] as String,
            dailyLimit: Duration(milliseconds: row['dailyLimitMs'] as int),
            iconPng: row['iconPng'] as Uint8List?,
          );
        }).toList()..sort((a, b) => a.appName.compareTo(b.appName));
      });

  Future<void> refreshUsageLimits() =>
      _channel.invokeMethod<void>('refreshUsageLimits');
}
