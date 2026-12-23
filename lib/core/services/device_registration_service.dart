import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import '../constants/api_constants.dart';
import '../utils/app_logger.dart';
import '../../features/auth/services/auth_api_service.dart';
import 'firebase_push_service.dart';

class DeviceRegistrationService {
  static const String _prefKeyDeviceId = 'app_unique_device_id';
  static const String _prefKeyFcmToken = 'app_fcm_push_token';

  /// Generate or retrieve persistent hardware UUID
  static Future<String> getOrCreateDeviceId() async {
    final prefs = await SharedPreferences.getInstance();
    String? deviceId = prefs.getString(_prefKeyDeviceId);
    if (deviceId == null || deviceId.isEmpty) {
      final random = Random();
      final chars = 'abcdef0123456789';
      String generateSegment(int len) =>
          List.generate(len, (_) => chars[random.nextInt(chars.length)]).join();

      deviceId =
          '${generateSegment(8)}-${generateSegment(4)}-${generateSegment(4)}-${generateSegment(4)}-${generateSegment(12)}';
      await prefs.setString(_prefKeyDeviceId, deviceId);
    }
    return deviceId;
  }

  /// Save FCM or Push Notification token locally
  static Future<void> saveFcmToken(String token) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_prefKeyFcmToken, token);
  }

  /// Get stored FCM token
  static Future<String?> getFcmToken() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_prefKeyFcmToken);
  }

  /// Register device on the VPS server for push notifications and call wake-up
  static Future<Map<String, dynamic>?> registerDevice({
    String? fcmToken,
    dynamic userId,
  }) async {
    try {
      final token = await AuthApiService.getToken();
      final savedUser = await AuthApiService.getSavedUser();
      final effectiveUserId = userId ??
          savedUser?['id'] ??
          savedUser?['user_id'] ??
          savedUser?['account_id'];

      final deviceId = await getOrCreateDeviceId();
      final realToken = await FirebasePushService.getRealFcmToken();
      final activeFcmToken = FirebasePushService.isValidFcmToken(fcmToken)
          ? fcmToken!
          : (realToken ?? '');

      if (activeFcmToken.isEmpty) {
        return null;
      }

      // Also sync directly to /api/update-fcm-token so Laravel Admin Panel & push engine get the real token
      FirebasePushService.syncTokenToBackend(
        explicitToken: activeFcmToken,
        userId: effectiveUserId,
      );

      String deviceType = 'android';
      String deviceBrand = 'Android';
      String deviceModel = 'Android Smartphone';
      String osVersion = 'Web';
      if (kIsWeb) {
        deviceType = 'web';
        deviceBrand = 'Browser';
        deviceModel = 'Chrome Web';
        osVersion = 'Web';
      } else {
        if (Platform.isIOS) {
          deviceType = 'ios';
          deviceBrand = 'Apple';
          deviceModel = 'iPhone';
        } else if (Platform.isWindows) {
          deviceType = 'windows';
          deviceBrand = 'Desktop';
          deviceModel = 'PC';
        } else if (Platform.isMacOS) {
          deviceType = 'macos';
          deviceBrand = 'Apple';
          deviceModel = 'Mac';
        } else if (Platform.isLinux) {
          deviceType = 'linux';
          deviceBrand = 'Desktop';
          deviceModel = 'PC';
        }
        osVersion = Platform.operatingSystemVersion;
      }

      final payload = {
        'user_id': effectiveUserId,
        'fcm_token': activeFcmToken,
        'device_type': deviceType,
        'device_brand': deviceBrand,
        'device_model': deviceModel,
        'os_version': osVersion,
        'app_version': '1.0.0',
        'device_id': deviceId,
      };

      final headers = <String, String>{
        'Content-Type': 'application/json',
        'Accept': 'application/json',
        if (token != null && token.isNotEmpty) 'Authorization': 'Bearer $token',
        if (effectiveUserId != null) 'X-User-Id': effectiveUserId.toString(),
      };

      final url = Uri.parse(ApiConstants.appDeviceRegister);
      http.Response response;

      try {
        response = await http
            .post(url, headers: headers, body: jsonEncode(payload))
            .timeout(const Duration(seconds: 10));
      } catch (_) {
        final fallbackUrl = Uri.parse(ApiConstants.deviceRegister);
        response = await http
            .post(fallbackUrl, headers: headers, body: jsonEncode(payload))
            .timeout(const Duration(seconds: 10));
      }

      if (response.statusCode == 200 || response.statusCode == 201) {
        final decoded = jsonDecode(response.body);
        AppLogger.info('DeviceRegister', 'Device successfully registered: $deviceId');
        // Also sync with /api/update-fcm-token if user is logged in
        if (token != null && token.isNotEmpty) {
          updateFcmToken(fcmToken: activeFcmToken);
        }
        return decoded is Map<String, dynamic> ? decoded : {'status': true};
      }
    } catch (e, st) {
      AppLogger.error('DeviceRegisterError', e, st);
    }
    return null;
  }

  /// Sync FCM push notification token with Laravel backend (/api/update-fcm-token)
  static Future<Map<String, dynamic>> updateFcmToken({
    String? fcmToken,
  }) async {
    try {
      final token = await AuthApiService.getToken();
      final realToken = await FirebasePushService.getRealFcmToken();
      final activeFcmToken = FirebasePushService.isValidFcmToken(fcmToken)
          ? fcmToken!
          : (realToken ?? '');

      if (activeFcmToken.isEmpty) {
        return {'success': false, 'message': 'Waiting for real FCM token'};
      }

      String deviceType = 'android';
      String deviceBrand = 'Android';
      String deviceModel = 'Android Smartphone';
      if (kIsWeb) {
        deviceType = 'web';
        deviceBrand = 'Browser';
        deviceModel = 'Chrome Web';
      } else if (Platform.isIOS) {
        deviceType = 'ios';
        deviceBrand = 'Apple';
        deviceModel = 'iPhone';
      } else if (Platform.isWindows) {
        deviceType = 'windows';
        deviceBrand = 'Desktop';
        deviceModel = 'PC';
      } else if (Platform.isMacOS) {
        deviceType = 'macos';
        deviceBrand = 'Apple';
        deviceModel = 'Mac';
      }

      final payload = {
        'fcm_token': activeFcmToken,
        'device_type': deviceType,
        'device_brand': deviceBrand,
        'device_model': deviceModel,
      };

      final headers = <String, String>{
        'Content-Type': 'application/json',
        'Accept': 'application/json',
        if (token != null && token.isNotEmpty) 'Authorization': 'Bearer $token',
      };

      final response = await http
          .post(
            Uri.parse(ApiConstants.updateFcmToken),
            headers: headers,
            body: jsonEncode(payload),
          )
          .timeout(const Duration(seconds: 10));

      final decoded = jsonDecode(response.body);
      AppLogger.info('UpdateFcmToken', 'Token sync response: ${response.statusCode}');
      return decoded is Map<String, dynamic> ? decoded : {'status': response.statusCode == 200};
    } catch (e, st) {
      AppLogger.error('UpdateFcmTokenError', e, st);
      return {'status': false, 'message': e.toString()};
    }
  }
}
