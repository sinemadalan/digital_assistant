import 'dart:async';
import 'dart:convert';
import 'dart:developer' as developer;

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;
import './accessibility_service_manager.dart';
import './enroll_result.dart';

final storage = FlutterSecureStorage();
const authKey = "JWT-Server-Auth-Token";
const defaultServerUrl = "https://api.152-70-40-87.nip.io";
typedef EnrollmentPost =
    Future<http.Response> Function(
      Uri url, {
      Map<String, String>? headers,
      Object? body,
      Encoding? encoding,
    });

Future<bool> checkIfTokenExists() async {
  return !await AccessibilityManager.isReauthenticationRequired();
}

Future<bool> writeTokenIfNotExist(String val, String deviceId, String deviceName, String serverUrl) async {
  if (await checkIfTokenExists() == true) {
    return false;
  }
  await writeToken(val, deviceId, deviceName, serverUrl);
  return true;
}

Future<void> writeToken(String val, String deviceId, String deviceName, String serverUrl) async {
  if (val.trim().isEmpty) {
    throw ArgumentError('Token must not be blank');
  }
  await storage.write(key: authKey, value: val);
  await syncTokenToNative(val, deviceId, deviceName, serverUrl);
}

Future<void> deleteTokenFromSecureStorage() async {
  await storage.delete(key: authKey);
}

Future<void> forceDeleteToken(bool areYouSure) async {
  if (areYouSure == true) {
    await AccessibilityManager.clearAuth();
    await deleteTokenFromSecureStorage();
  }
}

Future<bool> syncTokenToNative(String token, String deviceId, String deviceName, String serverUrl) async {
  if (token.trim().isEmpty) {
    return false;
  }
  try {
    return await AccessibilityManager.setAuthInfo(token, deviceId, deviceName, serverUrl);
  } catch (e) {
    developer.log(
      'Failed to synchronize the authentication token to Android.',
      name: 'user_auth_manager',
      error: e,
    );
    return false;
  }
}

Future<bool> synchronizeAuthStateOnStartup({
  Future<bool> Function()? readReauthenticationRequired,
  Future<String?> Function()? readSecureToken,
  Future<void> Function()? deleteSecureToken,
  Future<bool> Function(String token)? synchronizeNativeToken,
}) async {
  final readReauth =
      readReauthenticationRequired ??
      AccessibilityManager.isReauthenticationRequired;

  final bool reauthenticationRequired;
  try {
    reauthenticationRequired = await readReauth();
  } catch (e) {
    developer.log(
      'Unable to determine native authentication state; token sync skipped.',
      name: 'user_auth_manager',
      error: e,
    );
    return false;
  }

  if (reauthenticationRequired) {
    await (deleteSecureToken ?? deleteTokenFromSecureStorage)();
    return false;
  }

  final authInfo = await AccessibilityManager.getAuthInfo();
  final token = authInfo?["token"];
  if (token == null || token.trim().isEmpty) {
    return false;
  }

  final bool accepted;
  try {
    accepted =
        await (synchronizeNativeToken ?? AccessibilityManager.setAuthInfo)(
          token,
          authInfo?["device_id"],
          authInfo?["device_name"],
          authInfo?["server_url"],
        );
  } catch (e) {
    developer.log(
      'Failed to synchronize the authentication token to Android.',
      name: 'user_auth_manager',
      error: e,
    );
    return false;
  }

  if (!accepted) {
    await (deleteSecureToken ?? deleteTokenFromSecureStorage)();
    return false;
  }

  return true;
}

Future<void> _installFreshEnrollmentInfo(String token, String deviceId, String deviceName, String serverUrl) async {
  if (token.trim().isEmpty) {
    throw ArgumentError('Token must not be blank');
  }
  await storage.write(key: authKey, value: token);
  await AccessibilityManager.installFreshAuthInfo(token, deviceId, deviceName, serverUrl);
}

Future<EnrollResult> mockEnrollDeviceIfTokenNotExist(
  String enrollmentCode,
  String deviceName, {
  Future<bool> Function()? tokenExists,
  Future<void> Function(bool areYouSure)? deleteExistingToken,
  EnrollmentPost? postEnrollment,
  Future<void> Function(String token,
      String deviceId, String deviceName, String serverUrl
      )? installEnrollmentInfo,
}) async {
  try {
    if (await (tokenExists ?? checkIfTokenExists)()) {
      return EnrollResult.tokenAlreadyExists;
    }
    await (deleteExistingToken ?? forceDeleteToken)(true);

    final url = Uri.parse('https://api.152-70-40-87.nip.io/v1/enroll');

    final response = await (postEnrollment ?? http.post)(
      url,
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({'code': enrollmentCode, 'device_name': deviceName}),
    );

    if (response.statusCode == 200 || response.statusCode == 201) {
      final Map<String, dynamic> responseData = jsonDecode(response.body);

      final String token = responseData['token'];
      final String devId = responseData['device_id'];
      await (installEnrollmentInfo ?? _installFreshEnrollmentInfo)(token, devId, deviceName, defaultServerUrl);

      return EnrollResult.success;
    } else if (response.statusCode == 400) {
      return EnrollResult.invalidCode;
    } else if (response.statusCode == 409) {
      return EnrollResult.duplicateEnrollment;
    } else {
      return EnrollResult.serverError;
    }
  } catch (e) {
    developer.log(
      'Network or parsing error during enrollment.',
      name: 'user_auth_manager',
      error: e,
    );
    return EnrollResult.networkError;
  }
}

Future<EnrollResult> skipEnrollWithKeyForDebug(
  String token,
  String deviceName,
) async {
  if (await checkIfTokenExists()) {
    return EnrollResult.duplicateEnrollment;
  }
  await _installFreshEnrollmentInfo(token, "debug-id", "debug-device", defaultServerUrl);

  return EnrollResult.success;
}
