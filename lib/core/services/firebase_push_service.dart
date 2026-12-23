import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import '../../firebase_options.dart';
import '../../main.dart';
import '../../features/auth/services/auth_api_service.dart';
import '../constants/api_constants.dart';
import '../utils/app_logger.dart';
import 'callkit_service.dart';
import 'device_registration_service.dart';

/// Top-level background FCM handler (runs when app is backgrounded or terminated)
@pragma('vm:entry-point')
Future<void> firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  try {
    if (Firebase.apps.isEmpty) {
      await Firebase.initializeApp(
        options: DefaultFirebaseOptions.currentPlatform,
      );
    }
  } catch (_) {}

  final data = message.data;
  final type = (data['type'] ?? data['notification_type'] ?? '').toString().toLowerCase();
  final callId = (data['call_id'] ?? data['session_id'] ?? '').toString();

  if (type == 'incoming_call' || type == 'call' || callId.isNotEmpty) {
    await CallkitService.showIncomingCall(
      callId: callId.isNotEmpty ? callId : DateTime.now().millisecondsSinceEpoch.toString(),
      callerName: (data['caller_name'] ?? message.notification?.title ?? 'Incoming Call').toString(),
      callerAvatar: (data['caller_avatar'] ?? data['avatar'] ?? '').toString(),
      channelName: (data['channel_name'] ?? '').toString(),
      callType: (data['call_type'] ?? 'video').toString(),
      extraData: data,
    );
  }
}

class FirebasePushService {
  static bool _initialized = false;

  static bool isValidFcmToken(String? token) {
    if (token == null) return false;
    final trimmed = token.trim();
    if (trimmed.length < 32) return false;
    if (trimmed.startsWith('chinchins_push_token_')) return false;
    return true;
  }

  /// Initialize Firebase Core, Messaging, permissions, listeners, and real FCM token sync
  static Future<void> init() async {
    if (_initialized || kIsWeb) return;
    try {
      if (Firebase.apps.isEmpty) {
        await Firebase.initializeApp(
          options: DefaultFirebaseOptions.currentPlatform,
        );
      }

      FirebaseMessaging.onBackgroundMessage(firebaseMessagingBackgroundHandler);

      final messaging = FirebaseMessaging.instance;

      // Request notification permission on Android 13+ / iOS
      await messaging.requestPermission(
        alert: true,
        badge: true,
        sound: true,
        provisional: false,
      );

      // Foreground notification display
      await messaging.setForegroundNotificationPresentationOptions(
        alert: true,
        badge: true,
        sound: true,
      );

      // Listen for foreground messages
      FirebaseMessaging.onMessage.listen(_handleForegroundMessage);

      // Listen for token refresh and immediately sync to Laravel backend
      messaging.onTokenRefresh.listen((newToken) async {
        if (isValidFcmToken(newToken)) {
          await DeviceRegistrationService.saveFcmToken(newToken);
          await syncTokenToBackend(explicitToken: newToken);
        }
      });

      _initialized = true;
      AppLogger.info('FirebasePushService', 'Firebase Core & Messaging initialized');

      // Fetch real FCM token in background without blocking app startup
      syncTokenToBackend();
    } catch (e, st) {
      AppLogger.error('FirebasePushService.init', e, st);
    }
  }

  /// Fetch real FCM token from Firebase SDK (never returns dummy placeholder)
  static Future<String?> getRealFcmToken() async {
    if (kIsWeb) return null;
    try {
      if (Firebase.apps.isEmpty) {
        await Firebase.initializeApp(
          options: DefaultFirebaseOptions.currentPlatform,
        );
      }
      final token = await FirebaseMessaging.instance.getToken();
      if (isValidFcmToken(token)) {
        await DeviceRegistrationService.saveFcmToken(token!);
        return token;
      }
    } catch (e) {
      AppLogger.error('FirebasePushService.getRealFcmToken', e);
    }

    final saved = await DeviceRegistrationService.getFcmToken();
    return isValidFcmToken(saved) ? saved : null;
  }

  /// Sync real FCM token to Laravel POST /api/update-fcm-token
  static Future<void> syncTokenToBackend({
    String? explicitToken,
    dynamic userId,
  }) async {
    try {
      final fcmToken = isValidFcmToken(explicitToken)
          ? explicitToken!
          : await getRealFcmToken();

      if (!isValidFcmToken(fcmToken)) {
        return;
      }

      final authToken = await AuthApiService.getToken();
      final savedUser = await AuthApiService.getSavedUser();
      final effectiveUserId = userId ??
          savedUser?['id'] ??
          savedUser?['user_id'] ??
          savedUser?['account_id'];

      final deviceId = await DeviceRegistrationService.getOrCreateDeviceId();

      final payload = <String, dynamic>{
        'fcm_token': fcmToken,
        'token': fcmToken,
        'device_id': deviceId,
        'device_type': kIsWeb ? 'web' : (Platform.isIOS ? 'ios' : 'android'),
        'device_brand': kIsWeb ? 'Browser' : (Platform.isIOS ? 'Apple' : 'Android'),
        'device_model': kIsWeb ? 'Chrome Web' : (Platform.isIOS ? 'iPhone' : 'Android Smartphone'),
        'os_version': kIsWeb ? 'Web' : Platform.operatingSystemVersion,
        'app_version': '1.0.10',
        'package_name': 'com.chinchins.chinchins_live',
        if (effectiveUserId != null) 'user_id': effectiveUserId,
      };

      final headers = <String, String>{
        'Content-Type': 'application/json',
        'Accept': 'application/json',
        if (authToken != null && authToken.isNotEmpty)
          'Authorization': 'Bearer $authToken',
        if (effectiveUserId != null) 'X-User-Id': effectiveUserId.toString(),
      };

      await http
          .post(
            Uri.parse('${ApiConstants.baseUrl}/update-fcm-token'),
            headers: headers,
            body: jsonEncode(payload),
          )
          .timeout(const Duration(seconds: 12));

      AppLogger.info('FirebasePushService', 'Real FCM token synced to backend');
    } catch (e) {
      AppLogger.error('FirebasePushService.syncTokenToBackend', e);
    }
  }

  static void _handleForegroundMessage(RemoteMessage message) {
    final data = message.data;
    final type = (data['type'] ?? data['notification_type'] ?? '').toString().toLowerCase();
    final callId = (data['call_id'] ?? data['session_id'] ?? '').toString();

    if (type == 'incoming_call' || type == 'call' || callId.isNotEmpty) {
      CallkitService.showIncomingCall(
        callId: callId.isNotEmpty ? callId : DateTime.now().millisecondsSinceEpoch.toString(),
        callerName: (data['caller_name'] ?? message.notification?.title ?? 'Incoming Call').toString(),
        callerAvatar: (data['caller_avatar'] ?? data['avatar'] ?? '').toString(),
        channelName: (data['channel_name'] ?? '').toString(),
        callType: (data['call_type'] ?? 'video').toString(),
        extraData: data,
      );
      return;
    }

    final title = message.notification?.title ?? data['title']?.toString();
    final body = message.notification?.body ?? data['body']?.toString() ?? data['message']?.toString();
    if ((title == null || title.isEmpty) && (body == null || body.isEmpty)) return;

    final ctx = ChinchinsLiveApp.navigatorKey.currentContext;
    if (ctx != null) {
      final text = [if (title != null && title.isNotEmpty) title, if (body != null && body.isNotEmpty) body].join(': ');
      ScaffoldMessenger.maybeOf(ctx)?.showSnackBar(
        SnackBar(
          content: Text(text, maxLines: 2, overflow: TextOverflow.ellipsis),
          duration: const Duration(seconds: 4),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }
}
