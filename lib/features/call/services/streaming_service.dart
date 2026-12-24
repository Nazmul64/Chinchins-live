import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import '../../../core/constants/api_constants.dart';
import '../../../core/models/model_profile.dart';
import '../../../core/utils/app_logger.dart';
import '../../auth/services/auth_api_service.dart';
import '../screens/agora_call_screen.dart';
import '../screens/video_call_screen.dart';

class StreamingService {
  /// Global lock to prevent overlapping or duplicate incoming calls during active session
  static bool isCallActive = false;

  /// Cached admin-configured streaming engine from /api/call/config (Agora is #1 default)
  static bool cachedIsAgora = true;
  static String cachedAgoraAppId = '055d57db64394a149625cd4efbb0ebfc';

  /// Sync active streaming driver & Agora App ID from backend config
  static void syncDriverFromConfig(Map<String, dynamic> config) {
    final driver = (config['active_driver'] ?? config['active_engine'] ?? config['driver'])?.toString().toLowerCase();
    if (config['is_agora'] == true || driver == 'agora') {
      cachedIsAgora = true;
    } else if (config['is_agora'] == false || driver == 'vps_webrtc' || driver == 'webrtc' || driver == 'livekit') {
      cachedIsAgora = false;
    }
    final appId = (config['agora_app_id'] ?? config['app_id'])?.toString().trim();
    if (appId != null && appId.isNotEmpty) {
      cachedAgoraAppId = appId;
    }
  }

  /// Fetch the active streaming engine & credentials from Laravel API Engine
  /// Supports POST /api/calls, POST /api/stream/session-token, and POST /api/calls/initiate
  static Future<Map<String, dynamic>> fetchSessionToken({
    required String channelName,
    String callType = 'video',
    String role = 'publisher',
    dynamic targetUserId,
  }) async {
    try {
      final token = await AuthApiService.getToken();
      final savedUser = await AuthApiService.getSavedUser();
      final userId = savedUser?['id']?.toString() ?? savedUser?['account_id']?.toString();

      final headers = {
        'Accept': 'application/json',
        'Content-Type': 'application/json',
        if (token != null && token.isNotEmpty) 'Authorization': 'Bearer $token',
        if (userId != null) 'X-User-Id': userId,
      };

      final payload = {
        'channel_name': channelName,
        'call_type': callType,
        'role': role,
        if (targetUserId != null) 'target_user_id': targetUserId,
      };

      // 1. Try primary RESTful calling endpoint: /api/calls
      var response = await http.post(
        Uri.parse('${ApiConstants.baseUrl}/calls'),
        headers: headers,
        body: jsonEncode(payload),
      ).timeout(const Duration(seconds: 6));

      // 2. Fallback to /api/stream/session-token if 404
      if (response.statusCode == 404) {
        response = await http.post(
          Uri.parse('${ApiConstants.baseUrl}/stream/session-token'),
          headers: headers,
          body: jsonEncode(payload),
        ).timeout(const Duration(seconds: 6));
      }

      // 3. Fallback to /api/calls/initiate if still 404
      if (response.statusCode == 404) {
        response = await http.post(
          Uri.parse('${ApiConstants.baseUrl}/calls/initiate'),
          headers: headers,
          body: jsonEncode(payload),
        ).timeout(const Duration(seconds: 6));
      }

      if (response.statusCode == 200) {
        final decoded = jsonDecode(response.body);
        if (decoded is Map<String, dynamic>) {
          return decoded;
        }
      }
    } catch (e, st) {
      AppLogger.error('StreamingService.fetchSessionToken error', e, st);
    }

    // Default to Agora Cloud Engine (no VPS required)
    return {
      'driver': 'agora',
      'is_agora': true,
      'agora_app_id': cachedAgoraAppId,
      'channel_name': channelName,
      'call_type': callType,
    };
  }

  /// Refresh Agora RTC token automatically before expiry
  static Future<String> refreshAgoraToken({
    required String channelName,
    required int uid,
    String role = 'publisher',
  }) async {
    try {
      final token = await AuthApiService.getToken();
      final headers = {
        'Accept': 'application/json',
        'Content-Type': 'application/json',
        if (token != null && token.isNotEmpty) 'Authorization': 'Bearer $token',
      };

      final payload = {
        'channel_name': channelName,
        'uid': uid,
        'role': role,
      };

      var response = await http.post(
        Uri.parse('${ApiConstants.baseUrl}/agora/token/refresh'),
        headers: headers,
        body: jsonEncode(payload),
      ).timeout(const Duration(seconds: 6));

      if (response.statusCode == 404) {
        response = await http.post(
          Uri.parse('${ApiConstants.baseUrl}/stream/token/refresh'),
          headers: headers,
          body: jsonEncode(payload),
        ).timeout(const Duration(seconds: 6));
      }

      if (response.statusCode == 200) {
        final decoded = jsonDecode(response.body);
        if (decoded is Map) {
          final String? newToken = decoded['token']?.toString() ??
              decoded['rtc_token']?.toString() ??
              decoded['data']?['token']?.toString();
          if (newToken != null && newToken.isNotEmpty) {
            return newToken;
          }
        }
      }
    } catch (e) {
      AppLogger.error('StreamingService.refreshAgoraToken error', e);
    }
    return '';
  }

  /// Check active driver from public endpoint
  static Future<String> getActiveDriver() async {
    try {
      final url = Uri.parse('${ApiConstants.baseUrl}/stream/driver');
      final response = await http.get(url, headers: {'Accept': 'application/json'}).timeout(const Duration(seconds: 6));
      if (response.statusCode == 200) {
        final decoded = jsonDecode(response.body);
        if (decoded is Map) {
          final data = decoded['data'] ?? decoded;
          if (data['active_driver'] != null) return data['active_driver'].toString();
          if (data['driver'] != null) return data['driver'].toString();
        }
      }
    } catch (_) {}
    return 'agora';
  }

  /// Instantly launch Call Screen in 0.00ms and connect in background
  static void startDynamicCall({
    required BuildContext context,
    required ModelProfile model,
    required String channelName,
    int? callId,
    String callType = 'video',
    bool isFreeTrial = false,
    int freeDurationSeconds = 16,
    int ratePerMinute = 100,
    bool isIncoming = false,
    String? dialToneUrl,
    Map<String, dynamic>? initialSessionData,
  }) {
    // Set global call active lock immediately
    isCallActive = true;

    // 1. Extract driver and configuration according to Dual-Engine Specification
    final sessionData = initialSessionData;
    final bool isAgoraExplicit = sessionData != null
        ? (sessionData['is_agora'] == true ||
            sessionData['engine'] == 'agora' ||
            sessionData['driver'] == 'agora' ||
            sessionData['active_driver'] == 'agora' ||
            sessionData['call']?['is_agora'] == true ||
            sessionData['call']?['engine'] == 'agora' ||
            sessionData['call']?['driver'] == 'agora' ||
            sessionData['data']?['is_agora'] == true ||
            sessionData['data']?['engine'] == 'agora' ||
            sessionData['data']?['active_driver'] == 'agora' ||
            sessionData['data']?['driver'] == 'agora')
        : cachedIsAgora;

    final String? agoraAppId = sessionData != null
        ? (sessionData['agora_app_id']?.toString() ??
            sessionData['app_id']?.toString() ??
            sessionData['call']?['agora_app_id']?.toString() ??
            sessionData['call']?['app_id']?.toString() ??
            sessionData['data']?['agora_app_id']?.toString() ??
            sessionData['data']?['app_id']?.toString() ??
            (isAgoraExplicit ? cachedAgoraAppId : null))
        : (isAgoraExplicit ? cachedAgoraAppId : null);

    final String? agoraToken = sessionData != null
        ? (sessionData['agora_token']?.toString() ??
            sessionData['token']?.toString() ??
            sessionData['rtc_token']?.toString() ??
            sessionData['call']?['agora_token']?.toString() ??
            sessionData['call']?['token']?.toString() ??
            sessionData['data']?['agora_token']?.toString() ??
            sessionData['data']?['token']?.toString() ??
            sessionData['data']?['rtc_token']?.toString())
        : null;

    final bool isAgoraEngine = isAgoraExplicit ||
        (agoraAppId != null && agoraAppId.isNotEmpty && agoraToken != null && agoraToken.isNotEmpty);

    if (!context.mounted) return;

    final isReplace = isIncoming;

    if (isAgoraEngine) {
      final dynamic rawUid = sessionData?['agora_uid'] ??
          sessionData?['uid'] ??
          sessionData?['call']?['uid'] ??
          sessionData?['call']?['agora_uid'] ??
          sessionData?['data']?['agora_uid'] ??
          sessionData?['data']?['uid'] ??
          sessionData?['user_id'];
      final int agoraUid = rawUid is int ? rawUid : (int.tryParse(rawUid?.toString() ?? '0') ?? 0);
      final effectiveAppId = (agoraAppId != null && agoraAppId.isNotEmpty)
          ? agoraAppId
          : cachedAgoraAppId;

      final page = MaterialPageRoute(
        builder: (context) => AgoraCallScreen(
          model: model,
          callId: callId,
          channelName: sessionData?['channel_name']?.toString() ??
              sessionData?['call']?['channel_name']?.toString() ??
              channelName,
          appId: effectiveAppId,
          token: agoraToken ?? '',
          uid: agoraUid,
          isTempToken: sessionData?['is_temp_token'] == true,
          isFreeTrial: isFreeTrial,
          freeDurationSeconds: freeDurationSeconds,
          ratePerMinute: ratePerMinute,
          isIncoming: isIncoming,
          dialToneUrl: dialToneUrl,
          isVideo: callType == 'video',
        ),
      );

      if (isReplace) {
        Navigator.pushReplacement(context, page);
      } else {
        Navigator.push(context, page);
      }
    } else {
      final page = MaterialPageRoute(
        builder: (context) => VideoCallScreen(
          model: model,
          callId: callId,
          channelName: channelName,
          callType: callType,
          isFreeTrial: isFreeTrial,
          freeDurationSeconds: freeDurationSeconds,
          ratePerMinute: ratePerMinute,
          isIncoming: isIncoming,
          dialToneUrl: dialToneUrl,
          initialSessionData: sessionData,
        ),
      );

      if (isReplace) {
        Navigator.pushReplacement(context, page);
      } else {
        Navigator.push(context, page);
      }
    }
  }
}
