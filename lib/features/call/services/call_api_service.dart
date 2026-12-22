import 'dart:convert';
import 'dart:async';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import '../../../core/constants/api_constants.dart';
import '../../../core/services/hive_cache_service.dart';
import '../../../core/utils/app_logger.dart';
import '../../auth/services/auth_api_service.dart';
import 'call_sound_manager.dart';
import 'streaming_service.dart';

class CallApiService {
  static Future<Map<String, dynamic>?> getCallSettings() async {
    return getCallConfig();
  }

  static Future<Map<String, dynamic>?> getCallConfig() async {
    try {
      final token = await AuthApiService.getToken();
      final savedUser = await AuthApiService.getSavedUser();
      final userId = savedUser?['id']?.toString() ?? savedUser?['account_id']?.toString();

      final headers = <String, String>{
        'Accept': 'application/json',
        if (token != null) 'Authorization': 'Bearer $token',
        if (userId != null) 'X-User-Id': userId,
      };

      final endpoints = [
        ApiConstants.callSettings,
        ApiConstants.callConfig,
        ApiConstants.callSettingsAlt,
        ApiConstants.ringtoneSettings,
        ApiConstants.ringtones,
        ApiConstants.bootstrapConfig,
      ];

      for (final ep in endpoints) {
        try {
          final url = Uri.parse(ep);
          final response = await http.get(url, headers: headers).timeout(const Duration(seconds: 6));
          if (response.statusCode == 200) {
            final decoded = jsonDecode(response.body);
            if (decoded is Map) {
              final data = decoded['data'] is Map
                  ? Map<String, dynamic>.from(decoded['data'] as Map)
                  : (decoded['data'] is List ? null : Map<String, dynamic>.from(decoded));

              final config = data ?? Map<String, dynamic>.from(decoded);
              final callConfig = (config['call_settings'] is Map ? Map<String, dynamic>.from(config['call_settings']) : null) ??
                  (config['ringtone_settings'] is Map ? Map<String, dynamic>.from(config['ringtone_settings']) : null) ??
                  config;

              final inUrl = callConfig['incoming_ringtone_url'] ?? callConfig['incoming_ringtone'] ?? callConfig['ringtone_url'];
              final outUrl = callConfig['outgoing_ringtone_url'] ?? callConfig['outgoing_ringtone'] ?? callConfig['dial_tone_url'];

              CallSoundManager.setDynamicRingtones(
                incomingUrl: inUrl?.toString(),
                outgoingUrl: outUrl?.toString(),
              );
              StreamingService.syncDriverFromConfig(callConfig);

              return callConfig;
            }
          }
        } catch (_) {}
      }
    } catch (e, st) {
      AppLogger.error('CallConfigError', e, st);
    }
    return null;
  }

  static Future<Map<String, dynamic>?> randomMatch({
    String callType = 'video',
    String gender = 'female',
    bool autoInitiate = false,
  }) async {
    try {
      final token = await AuthApiService.getToken();
      final savedUser = await AuthApiService.getSavedUser();
      final userId = savedUser?['id']?.toString() ?? savedUser?['account_id']?.toString();

      final url = Uri.parse(ApiConstants.callRandomMatch);
      final headers = <String, String>{
        'Content-Type': 'application/json',
        'Accept': 'application/json',
        if (token != null) 'Authorization': 'Bearer $token',
        if (userId != null) 'X-User-Id': userId,
      };

      final payload = {
        'call_type': callType,
        'gender': gender,
        'auto_initiate': autoInitiate,
      };

      final response = await http
          .post(url, headers: headers, body: jsonEncode(payload))
          .timeout(const Duration(seconds: 12));

      if (response.statusCode == 200) {
        final decoded = jsonDecode(response.body);
        if (decoded['status'] == true && decoded['data'] is Map) {
          return decoded['data'] as Map<String, dynamic>;
        }
      }
    } catch (e, st) {
      AppLogger.error('RandomMatchError', e, st);
    }
    return null;
  }

  /// Check call permission & user coin balance before opening call screen
  static Future<Map<String, dynamic>> checkCallPermission({
    required dynamic receiverId,
    String callType = 'video',
  }) async {
    try {
      final token = await AuthApiService.getToken();
      final savedUser = await AuthApiService.getSavedUser();
      final userId = savedUser?['id']?.toString() ?? savedUser?['user_id']?.toString() ?? savedUser?['account_id']?.toString();

      final url = Uri.parse(ApiConstants.checkCallPermission);
      final headers = <String, String>{
        'Content-Type': 'application/json',
        'Accept': 'application/json',
        if (token != null) 'Authorization': 'Bearer $token',
        if (userId != null) 'X-User-Id': userId,
      };

      final dynamic parsedReceiverId = int.tryParse(receiverId.toString()) ?? receiverId;
      final payload = {
        'receiver_id': parsedReceiverId,
        'call_type': callType,
      };

      final response = await http
          .post(url, headers: headers, body: jsonEncode(payload))
          .timeout(const Duration(seconds: 8));

      if (response.statusCode == 200 || response.statusCode == 402) {
        final decoded = jsonDecode(response.body);
        if (decoded is Map<String, dynamic>) {
          final bool canCall = decoded['can_call'] == true;
          final bool showModal = decoded['show_recharge_modal'] == true ||
              decoded['code'] == 'INSUFFICIENT_BALANCE' ||
              decoded['status'] == false ||
              !canCall;

          return {
            'status': decoded['status'] ?? canCall,
            'can_call': canCall,
            'code': decoded['code'],
            'message': decoded['message'],
            'show_recharge_modal': showModal,
            'user_gems': decoded['user_gems'] ?? decoded['current_coins'] ?? 0,
            'required_coins': decoded['required_coins'] ?? 100,
            'is_free_trial': decoded['is_free_trial'] == true,
            'free_duration_seconds': decoded['free_duration_seconds'] ?? 16,
            'recharge_modal_data': decoded['recharge_modal_data'] ??
                (decoded['data'] is Map ? (decoded['data'] as Map)['recharge_modal_data'] : null) ??
                decoded,
          };
        }
      }
    } catch (e, st) {
      AppLogger.error('CheckCallPermissionError', e, st);
    }
    // Fallback if endpoint is unavailable: allow initiateCall to perform server-side check
    return {'status': true, 'can_call': true};
  }

  static Future<Map<String, dynamic>> initiateCall({
    required dynamic receiverId,
    dynamic receiverAccountId,
    String callType = 'video',
    String? channelName,
    int? ratePerMinute,
    bool? isFreeTrial,
  }) async {
    try {
      final token = await AuthApiService.getToken();
      final savedUser = await AuthApiService.getSavedUser();
      final rawUserId = savedUser?['id'] ?? savedUser?['user_id'] ?? savedUser?['account_id'];
      final dynamic callerId = int.tryParse(rawUserId?.toString() ?? '') ?? rawUserId;
      final dynamic parsedReceiverId = int.tryParse(receiverId.toString()) ?? receiverId;
      final callerAccountId = savedUser?['account_id']?.toString() ?? rawUserId?.toString();

      // Prevent Self-Calling Loop
      if (callerId != null && parsedReceiverId != null && callerId.toString() == parsedReceiverId.toString()) {
        debugPrint('[CallApiService] Prevented self-calling loop: callerId == receiverId ($callerId)');
        return {
          'success': false,
          'message': 'Cannot call your own account.',
        };
      }

      final headers = <String, String>{
        'Content-Type': 'application/json',
        'Accept': 'application/json',
        if (token != null && token.isNotEmpty) 'Authorization': 'Bearer $token',
        if (rawUserId != null) 'X-User-Id': rawUserId.toString(),
        if (callerAccountId != null) 'X-Account-Id': callerAccountId,
      };

      final String autoRoomName = channelName ?? 'call_${callType}_${callerId}_${parsedReceiverId}_${DateTime.now().millisecondsSinceEpoch}';

      final payload = {
        'caller_id': callerId,
        'receiver_id': parsedReceiverId,
        'call_type': callType,
        'is_free_trial': isFreeTrial ?? false,
        'rate_per_minute': ratePerMinute ?? 100,
        'room_name': autoRoomName,
        'channel_name': autoRoomName,
        'user_id': callerId,
        'target_id': parsedReceiverId,
        'receiver_account_id': receiverAccountId ?? receiverId,
        'caller_account_id': callerAccountId,
      };

      final callEndpoints = [
        ApiConstants.callInitiate,
        '${ApiConstants.baseUrl}/calls/initiate',
        '${ApiConstants.baseUrl}/call/make-call',
        '${ApiConstants.baseUrl}/call/instant',
      ];

      http.Response? response;
      Map<String, dynamic> decoded = {};

      for (final endpoint in callEndpoints) {
        try {
          final res = await http
              .post(Uri.parse(endpoint), headers: headers, body: jsonEncode(payload))
              .timeout(const Duration(seconds: 10));

          Map<String, dynamic> localDecoded = {};
          try {
            final raw = jsonDecode(res.body);
            if (raw is Map<String, dynamic>) localDecoded = raw;
          } catch (_) {}

          if (res.statusCode == 200 || res.statusCode == 201 || res.statusCode == 402 || res.statusCode == 400 || res.statusCode == 401 || res.statusCode == 403 || res.statusCode == 422) {
            response = res;
            decoded = localDecoded;
            break;
          } else if (res.statusCode != 404) {
            response = res;
            decoded = localDecoded;
          }
        } catch (_) {
          continue;
        }
      }

      if (response == null) {
        return {
          'success': false,
          'message': 'Failed to connect to call server.',
        };
      }

      // ⚠️ Mandate 1: Handle 402 Payment Required / Insufficient Balance
      if (response.statusCode == 402 || decoded['code'] == 'INSUFFICIENT_BALANCE') {
        return {
          'success': false,
          'status': false,
          'can_call': false,
          'is_low_balance': true,
          'show_recharge_sheet': true,
          'code': 'INSUFFICIENT_BALANCE',
          'message': decoded['message'] ?? 'Insufficient balance to start call',
          'user_balance': decoded['user_balance'] ?? decoded['current_coins'] ?? 0,
          'required_coins': decoded['required_coins'] ?? decoded['rate_per_minute'] ?? 100,
          'recharge_modal_data': decoded,
        };
      }

      if (response.statusCode == 200 || response.statusCode == 201) {
        // 1. Check Offline Defense
        final bool isOffline = decoded['code'] == 'USER_OFFLINE' ||
            decoded['is_online'] == false ||
            (decoded['receiver'] is Map && (decoded['receiver'] as Map)['is_online'] == false);
        if (isOffline) {
          return {
            'success': false,
            'is_offline': true,
            'code': 'USER_OFFLINE',
            'message': decoded['message'] ?? 'Host is currently offline.',
          };
        }

        // 2. Check Busy Defense (In-call or In-live)
        final bool isBusy = decoded['code'] == 'USER_BUSY' ||
            decoded['is_busy'] == true ||
            (decoded['receiver'] is Map && (decoded['receiver'] as Map)['is_busy'] == true);
        if (isBusy) {
          return {
            'success': false,
            'is_busy': true,
            'code': 'USER_BUSY',
            'message': decoded['message'] ?? 'Host is currently busy in another call or live broadcast.',
          };
        }

        final String msg = (decoded['message'] ?? '').toString().toLowerCase();
        final bool isLowBalance = decoded['can_call'] == false ||
            decoded['show_recharge_modal'] == true ||
            decoded['code'] == 'INSUFFICIENT_BALANCE' ||
            decoded['code'] == 'LOW_BALANCE_DEPOSIT_REQUIRED' ||
            decoded['is_low_balance'] == true ||
            (decoded['status'] == false && decoded['success'] != true) ||
            msg.contains('insufficient') ||
            msg.contains('recharge and call') ||
            msg.contains('low balance') ||
            (msg.contains('coin') && (msg.contains('need') || msg.contains('not enough') || msg.contains('low')));

        if (isLowBalance) {
          return {
            'success': false,
            'is_low_balance': true,
            'code': decoded['code'] ?? 'INSUFFICIENT_BALANCE',
            'message': decoded['message'] ?? 'Insufficient coin balance. Please recharge now.',
            'current_coins': decoded['current_coins'] ?? decoded['user_balance'] ?? decoded['user_gems'] ?? 0,
            'required_coins': decoded['required_coins'] ?? decoded['rate_per_minute'] ?? 100,
            'recharge_modal_data': decoded['recharge_modal_data'] ??
                (decoded['data'] is Map ? (decoded['data'] as Map)['recharge_modal_data'] : null) ??
                decoded,
          };
        }

        final dataMap = decoded['data'] is Map ? decoded['data'] as Map<String, dynamic> : decoded;
        final dynamic rawCallId = dataMap['call_id'] ?? dataMap['id'] ?? dataMap['session_id'] ?? decoded['call_id'] ?? decoded['id'] ?? decoded['session_id'];
        final int? parsedCallId = rawCallId is int
            ? rawCallId
            : int.tryParse(rawCallId?.toString() ?? '');

        final dynamic outToneUrl = dataMap['outgoing_ringtone_url'] ?? dataMap['dial_tone_url'] ?? decoded['outgoing_ringtone_url'] ?? decoded['dial_tone_url'];
        if (outToneUrl != null && outToneUrl.toString().isNotEmpty) {
          CallSoundManager.setDynamicRingtones(outgoingUrl: outToneUrl.toString());
        }

        AppLogger.call('CallAPI', '✅ Call initiated: CallId: $parsedCallId, Channel: ${dataMap['channel_name'] ?? dataMap['room_name']}, FreeTrial: ${dataMap['is_free_trial']}, Token: ${(dataMap['token']?.toString() ?? '').isNotEmpty ? 'present' : 'none'}');

        return {
          'success': true,
          'is_free_trial': dataMap['is_free_trial'] == true || decoded['is_free_trial'] == true,
          'free_duration_seconds': dataMap['free_duration_seconds'] ?? decoded['free_duration_seconds'] ?? 10,
          'call_id': parsedCallId,
          'session_id': parsedCallId,
          'channel_name': dataMap['channel_name'] ?? dataMap['room_name'] ?? decoded['channel_name'] ?? decoded['room_name'] ?? autoRoomName,
          'room_name': dataMap['room_name'] ?? dataMap['channel_name'] ?? decoded['room_name'] ?? decoded['channel_name'] ?? autoRoomName,
          'rate_per_minute': dataMap['rate_per_minute'] ?? decoded['rate_per_minute'] ?? 100,
          'token': dataMap['token'] ?? dataMap['agora_token'] ?? dataMap['livekit_token'] ?? decoded['token'] ?? decoded['agora_token'] ?? decoded['livekit_token'],
          'agora_token': dataMap['agora_token'] ?? decoded['agora_token'],
          'agora_app_id': dataMap['agora_app_id'] ?? decoded['agora_app_id'],
          'agora_uid': dataMap['agora_uid'] ?? dataMap['uid'] ?? decoded['agora_uid'] ?? decoded['uid'],
          'uid': dataMap['uid'] ?? dataMap['agora_uid'] ?? decoded['uid'] ?? decoded['agora_uid'],
          'is_temp_token': dataMap['is_temp_token'] == true || decoded['is_temp_token'] == true,
          'is_agora': dataMap['is_agora'] == true || decoded['is_agora'] == true || dataMap['driver'] == 'agora' || decoded['driver'] == 'agora',
          'driver': dataMap['driver'] ?? decoded['driver'],
          'active_driver': dataMap['active_driver'] ?? decoded['active_driver'],
          'livekit_token': dataMap['livekit_token'] ?? decoded['livekit_token'],
          'livekit_url': dataMap['livekit_url'] ?? decoded['livekit_url'] ?? 'wss://chinchins.live/livekit',
          'dial_tone_url': outToneUrl,
          'outgoing_ringtone_url': outToneUrl,
          'data': dataMap,
          'message': decoded['message'] ?? 'Call initiated successfully.',
        };
      } else {
        AppLogger.error('CallAPI', '❌ Call initiation failed (${response.statusCode}): ${decoded['message']} (Code: ${decoded['code']})');
        // 1. Check Offline Defense on Error response (e.g. 400 Bad Request)
        final bool isOffline = decoded['code'] == 'USER_OFFLINE' ||
            decoded['is_online'] == false ||
            (decoded['receiver'] is Map && (decoded['receiver'] as Map)['is_online'] == false);
        if (isOffline) {
          return {
            'success': false,
            'is_offline': true,
            'code': 'USER_OFFLINE',
            'message': decoded['message'] ?? 'Host is currently offline.',
          };
        }

        // 2. Check Busy Defense on Error response
        final bool isBusy = decoded['code'] == 'USER_BUSY' ||
            decoded['is_busy'] == true ||
            (decoded['receiver'] is Map && (decoded['receiver'] as Map)['is_busy'] == true);
        if (isBusy) {
          return {
            'success': false,
            'is_busy': true,
            'code': 'USER_BUSY',
            'message': decoded['message'] ?? 'Host is currently busy in another call or live broadcast.',
          };
        }

        final String msg = (decoded['message'] ?? '').toString().toLowerCase();
        final bool isLowBalance = response.statusCode == 402 ||
            decoded['code'] == 'LOW_BALANCE_DEPOSIT_REQUIRED' ||
            decoded['code'] == 'INSUFFICIENT_BALANCE' ||
            decoded['is_low_balance'] == true ||
            decoded['show_recharge_modal'] == true ||
            msg.contains('insufficient') ||
            msg.contains('recharge and call') ||
            msg.contains('low balance') ||
            (msg.contains('coin') && (msg.contains('need') || msg.contains('not enough') || msg.contains('low')));

        if (isLowBalance) {
          return {
            'success': false,
            'is_low_balance': true,
            'code': decoded['code'] ?? 'INSUFFICIENT_BALANCE',
            'message': decoded['message'] ?? 'Insufficient coins balance. Please recharge now.',
            'current_coins': decoded['current_coins'] ?? decoded['user_balance'] ?? decoded['user_gems'] ?? 0,
            'required_coins': decoded['required_coins'] ?? decoded['rate_per_minute'] ?? 100,
            'recharge_modal_data': decoded['recharge_modal_data'] ??
                (decoded['data'] is Map ? (decoded['data'] as Map)['recharge_modal_data'] : null) ??
                decoded,
          };
        } else {
          return {
            'success': false,
            'message': decoded['message'] ?? 'Failed to initiate call (${response.statusCode})',
          };
        }
      }
    } catch (e, st) {
      AppLogger.error('InitiateCallError', e, st);
      return {
        'success': false,
        'message': 'Connection error: $e',
      };
    }
  }

  static Future<Map<String, dynamic>?> checkIncomingCall() async {
    try {
      final token = await AuthApiService.getToken();
      final savedUser = await AuthApiService.getSavedUser();
      final userId = savedUser?['id']?.toString() ?? savedUser?['user_id']?.toString();
      final accountId = savedUser?['account_id']?.toString();
      final phone = savedUser?['phone']?.toString();

      final queryParams = <String, String>{};
      if (userId != null && userId.isNotEmpty) {
        queryParams['user_id'] = userId;
        queryParams['receiver_id'] = userId;
        queryParams['target_id'] = userId;
      }
      if (accountId != null && accountId.isNotEmpty) {
        queryParams['account_id'] = accountId;
        queryParams['receiver_account_id'] = accountId;
        queryParams['target_account_id'] = accountId;
      }
      if (phone != null && phone.isNotEmpty) {
        queryParams['phone'] = phone;
      }

      final incomingUrls = [
        Uri.parse(ApiConstants.callIncoming).replace(queryParameters: queryParams.isNotEmpty ? queryParams : null),
        Uri.parse('${ApiConstants.baseUrl}/call/check-incoming').replace(queryParameters: queryParams.isNotEmpty ? queryParams : null),
      ];

      final headers = <String, String>{
        'Accept': 'application/json',
        if (token != null) 'Authorization': 'Bearer $token',
        if (userId != null) 'X-User-Id': userId,
        if (accountId != null) 'X-Account-Id': accountId,
      };

      for (final url in incomingUrls) {
        try {
          final response = await http.get(url, headers: headers).timeout(const Duration(seconds: 8));

          if (response.statusCode == 200) {
            final decoded = jsonDecode(response.body);
            if (decoded is Map) {
              final callSession = decoded['call_session'];
              final data = decoded['data'];
              final bool hasIncoming = decoded['has_incoming_call'] == true ||
                  decoded['is_incoming'] == true ||
                  (callSession != null && callSession is Map && callSession.isNotEmpty) ||
                  (decoded['status'] == true && data != null && data is Map && data.isNotEmpty && decoded['has_incoming_call'] != false) ||
                  (decoded['call_id'] != null || (data is Map && data['call_id'] != null));
              if (hasIncoming) {
                final Map<String, dynamic> result = {};
                if (callSession is Map) {
                  result.addAll(Map<String, dynamic>.from(callSession));
                }
                if (data is Map) {
                  result.addAll(Map<String, dynamic>.from(data));
                }
                decoded.forEach((k, v) {
                  if (k != 'data' && k != 'call_session' && !result.containsKey(k)) {
                    result[k.toString()] = v;
                  }
                });
                // Normalize call_id and id
                if (result['id'] != null && result['call_id'] == null) {
                  result['call_id'] = result['id'];
                }
                return result;
              }
            }
          }
        } catch (_) {
          continue;
        }
      }
    } catch (e, st) {
      AppLogger.error('CheckIncomingCallError', e, st);
    }
    return null;
  }

  static Future<Map<String, dynamic>?> waitIncomingCall({int timeoutSeconds = 15}) async {
    try {
      final token = await AuthApiService.getToken();
      final savedUser = await AuthApiService.getSavedUser();
      final userId = savedUser?['id']?.toString() ?? savedUser?['user_id']?.toString();
      final accountId = savedUser?['account_id']?.toString();
      final phone = savedUser?['phone']?.toString();

      final queryParams = <String, String>{
        'timeout': timeoutSeconds.toString(),
      };
      if (userId != null && userId.isNotEmpty) {
        queryParams['user_id'] = userId;
        queryParams['receiver_id'] = userId;
        queryParams['target_id'] = userId;
      }
      if (accountId != null && accountId.isNotEmpty) {
        queryParams['account_id'] = accountId;
        queryParams['receiver_account_id'] = accountId;
      }
      if (phone != null && phone.isNotEmpty) {
        queryParams['phone'] = phone;
      }

      final url = Uri.parse(ApiConstants.callWaitIncoming).replace(
        queryParameters: queryParams,
      );
      final headers = <String, String>{
        'Accept': 'application/json',
        if (token != null) 'Authorization': 'Bearer $token',
        if (userId != null) 'X-User-Id': userId,
        if (accountId != null) 'X-Account-Id': accountId,
      };

      final response = await http
          .get(url, headers: headers)
          .timeout(Duration(seconds: timeoutSeconds + 10));

      if (response.statusCode == 200) {
        final decoded = jsonDecode(response.body);
        if (decoded is Map) {
          final data = decoded['data'];
          final bool hasIncoming = decoded['has_incoming_call'] == true ||
              (decoded['status'] == true && data != null && data is Map && data.isNotEmpty && decoded['has_incoming_call'] != false) ||
              (decoded['call_id'] != null || (data is Map && data['call_id'] != null));
          if (hasIncoming) {
            final Map<String, dynamic> result = {};
            if (data is Map) {
              result.addAll(Map<String, dynamic>.from(data));
            }
            decoded.forEach((k, v) {
              if (k != 'data' && !result.containsKey(k)) {
                result[k.toString()] = v;
              }
            });
            return result;
          }
        }
      }
    } catch (_) {}
    return null;
  }

  static Future<bool> sendHeartbeat({
    String status = 'online',
    String deviceType = 'android',
    String? fcmToken,
  }) async {
    try {
      final token = await AuthApiService.getToken();
      final savedUser = await AuthApiService.getSavedUser();
      final userId = savedUser?['id']?.toString() ?? savedUser?['account_id']?.toString();

      final url = Uri.parse(ApiConstants.userHeartbeat);
      final headers = <String, String>{
        'Content-Type': 'application/json',
        'Accept': 'application/json',
        if (token != null) 'Authorization': 'Bearer $token',
        if (userId != null) 'X-User-Id': userId,
      };

      final payload = {
        'status': status,
        'device_type': deviceType,
        if (fcmToken != null && fcmToken.isNotEmpty) 'fcm_token': fcmToken,
      };

      final response = await http
          .post(url, headers: headers, body: jsonEncode(payload))
          .timeout(const Duration(seconds: 6));

      return response.statusCode == 200;
    } catch (_) {
      return false;
    }
  }

  static Future<Map<String, dynamic>?> getCallStatus(dynamic callId, {String? channelName}) async {
    try {
      final token = await AuthApiService.getToken();
      final savedUser = await AuthApiService.getSavedUser();
      final userId = savedUser?['id']?.toString() ?? savedUser?['account_id']?.toString();

      final baseUri = Uri.parse(ApiConstants.callStatus(callId));
      final queryParams = <String, String>{};
      if (channelName != null && channelName.isNotEmpty) {
        queryParams['channel_name'] = channelName;
      }
      final url = queryParams.isNotEmpty ? baseUri.replace(queryParameters: queryParams) : baseUri;
      final headers = <String, String>{
        'Accept': 'application/json',
        if (token != null) 'Authorization': 'Bearer $token',
        if (userId != null) 'X-User-Id': userId,
      };

      final endpoints = [
        url.toString(),
        '${ApiConstants.baseUrl}/calls/$callId/status',
        '${ApiConstants.baseUrl}/call/status?call_id=$callId',
      ];

      for (final ep in endpoints) {
        try {
          final response = await http.get(Uri.parse(ep), headers: headers).timeout(const Duration(seconds: 6));
          if (response.statusCode == 200) {
            final decoded = jsonDecode(response.body);
            if (decoded is Map) {
              if (decoded['data'] is Map) {
                return Map<String, dynamic>.from(decoded['data']);
              }
              return Map<String, dynamic>.from(decoded);
            }
          }
        } catch (_) {}
      }
    } catch (e, st) {
      AppLogger.error('GetCallStatusError', e, st);
    }
    return null;
  }

  static Future<bool> confirmRinging({
    required dynamic callId,
    String? channelName,
  }) async {
    try {
      final token = await AuthApiService.getToken();
      final savedUser = await AuthApiService.getSavedUser();
      final userId = savedUser?['id']?.toString() ?? savedUser?['account_id']?.toString();

      final headers = <String, String>{
        'Content-Type': 'application/json',
        'Accept': 'application/json',
        if (token != null) 'Authorization': 'Bearer $token',
        if (userId != null) 'X-User-Id': userId,
      };

      final payload = {
        'call_id': callId,
        if (channelName != null && channelName.isNotEmpty) 'channel_name': channelName,
      };

      final endpoints = [
        ApiConstants.callRinging,
        '${ApiConstants.baseUrl}/calls/ringing',
      ];

      for (final ep in endpoints) {
        try {
          final response = await http
              .post(Uri.parse(ep), headers: headers, body: jsonEncode(payload))
              .timeout(const Duration(seconds: 8));
          if (response.statusCode == 200) return true;
        } catch (_) {}
      }
      return false;
    } catch (e, st) {
      AppLogger.error('ConfirmRingingError', e, st);
      return false;
    }
  }

  static Future<Map<String, dynamic>?> acceptCall({
    required dynamic callId,
    String? channelName,
  }) async {
    try {
      final token = await AuthApiService.getToken();
      final savedUser = await AuthApiService.getSavedUser();
      final userId = savedUser?['id']?.toString() ?? savedUser?['user_id']?.toString() ?? savedUser?['account_id']?.toString();
      final accountId = savedUser?['account_id']?.toString() ?? userId;

      final headers = <String, String>{
        'Content-Type': 'application/json',
        'Accept': 'application/json',
        if (token != null) 'Authorization': 'Bearer $token',
        if (userId != null) 'X-User-Id': userId,
        if (accountId != null) 'X-Account-Id': accountId,
      };

      final parsedCallId = int.tryParse(callId.toString()) ?? callId;
      final payload = {
        'call_id': parsedCallId,
        'user_id': userId,
        'receiver_id': userId,
        'account_id': accountId,
        if (channelName != null && channelName.isNotEmpty) 'channel_name': channelName,
        if (channelName != null && channelName.isNotEmpty) 'room_name': channelName,
      };

      debugPrint('[CallApiService] 🚀 Sending POST /api/call/accept for callId=$parsedCallId with payload: $payload');

      final endpoints = [
        ApiConstants.callAccept,
        '${ApiConstants.baseUrl}/calls/$parsedCallId/accept',
        '${ApiConstants.baseUrl}/call/answer',
      ];

      for (final endpoint in endpoints) {
        try {
          final response = await http
              .post(Uri.parse(endpoint), headers: headers, body: jsonEncode(payload))
              .timeout(const Duration(seconds: 10));

          debugPrint('[CallApiService] 📥 Accept Endpoint ($endpoint) status: ${response.statusCode}, body: ${response.body}');

          if (response.statusCode == 200 || response.statusCode == 201) {
            final decoded = jsonDecode(response.body);
            if (decoded is Map) {
              final resMap = decoded['data'] is Map
                  ? Map<String, dynamic>.from(decoded['data'])
                  : Map<String, dynamic>.from(decoded);
              return resMap;
            }
          }
        } catch (e) {
          debugPrint('[CallApiService] Error hitting $endpoint: $e');
          continue;
        }
      }
    } catch (e, st) {
      AppLogger.error('AcceptCallError', e, st);
    }
    return null;
  }

  static Future<bool> rejectCall({
    required dynamic callId,
    String reason = 'busy',
  }) async {
    try {
      AppLogger.call('CallAPI', 'POST /calls/reject for callId: $callId (Reason: $reason)');
      final token = await AuthApiService.getToken();
      final savedUser = await AuthApiService.getSavedUser();
      final userId = savedUser?['id']?.toString() ?? savedUser?['account_id']?.toString();

      final headers = <String, String>{
        'Content-Type': 'application/json',
        'Accept': 'application/json',
        if (token != null) 'Authorization': 'Bearer $token',
        if (userId != null) 'X-User-Id': userId,
      };

      final payload = {
        'call_id': callId,
        'reason': reason,
      };

      final endpoints = [
        ApiConstants.callReject,
        '${ApiConstants.baseUrl}/calls/reject',
        '${ApiConstants.baseUrl}/calls/$callId/reject',
      ];

      for (final ep in endpoints) {
        try {
          final response = await http
              .post(Uri.parse(ep), headers: headers, body: jsonEncode(payload))
              .timeout(const Duration(seconds: 8));
          if (response.statusCode == 200) {
            AppLogger.call('CallAPI', '✅ Reject call accepted by server');
            return true;
          }
        } catch (_) {}
      }
      return false;
    } catch (e, st) {
      AppLogger.error('RejectCallError', e, st);
      return false;
    }
  }

  static Future<bool> cancelCall({
    required dynamic callId,
    String reason = 'timeout_missed',
  }) async {
    try {
      AppLogger.call('CallAPI', 'POST /calls/cancel for callId: $callId (Reason: $reason)');
      final token = await AuthApiService.getToken();
      final savedUser = await AuthApiService.getSavedUser();
      final userId = savedUser?['id']?.toString() ?? savedUser?['user_id']?.toString() ?? savedUser?['account_id']?.toString();
      final accountId = savedUser?['account_id']?.toString() ?? userId;

      final headers = <String, String>{
        'Content-Type': 'application/json',
        'Accept': 'application/json',
        if (token != null) 'Authorization': 'Bearer $token',
        if (userId != null) 'X-User-Id': userId,
        if (accountId != null) 'X-Account-Id': accountId,
      };

      final payload = {
        'call_id': callId,
        'reason': reason,
        'user_id': userId,
        'account_id': accountId,
      };

      final endpoints = [
        ApiConstants.callCancel,
        '${ApiConstants.baseUrl}/calls/cancel',
        '${ApiConstants.baseUrl}/calls/$callId/cancel',
        if (callId != null) ApiConstants.callCancelById(callId),
      ];

      for (final ep in endpoints) {
        try {
          final response = await http
              .post(Uri.parse(ep), headers: headers, body: jsonEncode(payload))
              .timeout(const Duration(seconds: 8));
          if (response.statusCode == 200) {
            AppLogger.call('CallAPI', '✅ Cancel call accepted by server');
            return true;
          }
        } catch (_) {}
      }
      return false;
    } catch (e, st) {
      AppLogger.error('CancelCallError', e, st);
      return false;
    }
  }

  /// 🔴 Strict Mandate: Call End Engine (POST /api/call/end)
  static Future<Map<String, dynamic>?> endCall({
    required dynamic callId,
    String? channelName,
    int durationSeconds = 0,
    String reason = 'ended',
  }) async {
    try {
      AppLogger.call('CallAPI', 'POST /calls/end for callId: $callId (Duration: ${durationSeconds}s, Reason: $reason)');
      final token = await AuthApiService.getToken();
      final savedUser = await AuthApiService.getSavedUser();
      final userId = savedUser?['id']?.toString() ?? savedUser?['user_id']?.toString() ?? savedUser?['account_id']?.toString();
      final accountId = savedUser?['account_id']?.toString() ?? userId;

      final headers = <String, String>{
        'Content-Type': 'application/json',
        'Accept': 'application/json',
        if (token != null) 'Authorization': 'Bearer $token',
        if (userId != null) 'X-User-Id': userId,
        if (accountId != null) 'X-Account-Id': accountId,
      };

      final payload = {
        'call_id': callId,
        'user_id': userId,
        'account_id': accountId,
        'duration_seconds': durationSeconds,
        'duration': durationSeconds,
        'reason': reason,
        if (channelName != null && channelName.isNotEmpty) 'channel_name': channelName,
      };

      final endpoints = [
        ApiConstants.callEnd,
        '${ApiConstants.baseUrl}/calls/end',
        if (callId != null) ApiConstants.callEndById(callId),
      ];

      for (final endpoint in endpoints) {
        try {
          final response = await http
              .post(Uri.parse(endpoint), headers: headers, body: jsonEncode(payload))
              .timeout(const Duration(seconds: 8));

          if (response.statusCode == 200 || response.statusCode == 201) {
            final decoded = jsonDecode(response.body);
            AppLogger.call('CallAPI', '✅ Call ended on server successfully ($endpoint)');
            if (decoded is Map<String, dynamic>) {
              return decoded;
            }
          }
        } catch (_) {}
      }
    } catch (e, st) {
      AppLogger.error('EndCallError', e, st);
    }
    return null;
  }

  static Future<bool> notifyCallConnected({
    required dynamic callId,
    String mediaStatus = 'connected',
  }) async {
    try {
      AppLogger.call('CallAPI', 'POST /calls/connected for callId: $callId (Media: $mediaStatus)');
      final token = await AuthApiService.getToken();
      final savedUser = await AuthApiService.getSavedUser();
      final userId = savedUser?['id']?.toString() ?? savedUser?['account_id']?.toString();

      final url = Uri.parse(ApiConstants.callConnected);
      final headers = <String, String>{
        'Content-Type': 'application/json',
        'Accept': 'application/json',
        if (token != null) 'Authorization': 'Bearer $token',
        if (userId != null) 'X-User-Id': userId,
      };

      final payload = {
        'call_id': callId,
        'media_status': mediaStatus,
      };

      final response = await http
          .post(url, headers: headers, body: jsonEncode(payload))
          .timeout(const Duration(seconds: 8));

      return response.statusCode == 200 || response.statusCode == 201;
    } catch (e, st) {
      AppLogger.error('NotifyCallConnectedError', e, st);
      return false;
    }
  }

  static Future<List<Map<String, dynamic>>> getIceServers() async {
    try {
      final token = await AuthApiService.getToken();
      final savedUser = await AuthApiService.getSavedUser();
      final userId = savedUser?['id']?.toString() ?? savedUser?['account_id']?.toString();

      final url = Uri.parse(ApiConstants.callIceServers);
      final headers = <String, String>{
        'Accept': 'application/json',
        if (token != null) 'Authorization': 'Bearer $token',
        if (userId != null) 'X-User-Id': userId,
      };

      final response = await http.get(url, headers: headers).timeout(const Duration(seconds: 8));
      if (response.statusCode == 200) {
        final decoded = jsonDecode(response.body);
        if (decoded['status'] == true && decoded['data'] != null) {
          final iceData = decoded['data'];
          if (iceData is Map && iceData['iceServers'] is List) {
            return List<Map<String, dynamic>>.from(
              (iceData['iceServers'] as List).map((e) => e is Map ? Map<String, dynamic>.from(e) : {'urls': e}),
            );
          } else if (iceData is List) {
            return List<Map<String, dynamic>>.from(
              iceData.map((e) => e is Map ? Map<String, dynamic>.from(e) : {'urls': e}),
            );
          }
        }
      }
    } catch (e, st) {
      AppLogger.error('GetIceServersError', e, st);
    }
    return [
      {
        'urls': [
          'stun:stun.l.google.com:19302',
          'stun:stun1.l.google.com:19302',
          'stun:stun2.l.google.com:19302',
          'stun:stun3.l.google.com:19302',
          'stun:stun4.l.google.com:19302',
          'stun:stun.cloudflare.com:3478',
          'stun:global.stun.twilio.com:3478',
          'stun:stun.relay.metered.ca:80',
        ],
      },
      {
        'urls': [
          'turn:openrelay.metered.ca:80',
          'turn:openrelay.metered.ca:80?transport=tcp',
          'turn:openrelay.metered.ca:443',
          'turn:openrelay.metered.ca:443?transport=tcp',
          'turns:openrelay.metered.ca:443?transport=tcp',
          'turns:openrelay.metered.ca:5349',
          'turn:global.relay.metered.ca:80',
          'turn:global.relay.metered.ca:80?transport=tcp',
          'turn:global.relay.metered.ca:443',
          'turn:global.relay.metered.ca:443?transport=tcp',
          'turns:global.relay.metered.ca:443?transport=tcp',
          'turns:global.relay.metered.ca:5349',
          'turn:standard.relay.metered.ca:80',
          'turn:standard.relay.metered.ca:80?transport=tcp',
          'turn:standard.relay.metered.ca:443',
          'turn:standard.relay.metered.ca:443?transport=tcp',
          'turns:standard.relay.metered.ca:443?transport=tcp',
          'turns:standard.relay.metered.ca:5349',
        ],
        'username': 'openrelay',
        'credential': 'openrelay',
      },
    ];
  }

  static Future<bool> sendSignal({
    required dynamic callId,
    String? channelName,
    required String type,
    required Map<String, dynamic> payload,
  }) async {
    try {
      final token = await AuthApiService.getToken();
      final savedUser = await AuthApiService.getSavedUser();
      final userId = savedUser?['id']?.toString() ?? savedUser?['user_id']?.toString() ?? savedUser?['account_id']?.toString();
      final accountId = savedUser?['account_id']?.toString() ?? userId;

      final url = Uri.parse(ApiConstants.callSignalSend);
      final headers = <String, String>{
        'Content-Type': 'application/json',
        'Accept': 'application/json',
        if (token != null) 'Authorization': 'Bearer $token',
        if (userId != null) 'X-User-Id': userId,
        if (accountId != null) 'X-Account-Id': accountId,
      };

      final bodyData = <String, dynamic>{
        'call_id': callId,
        'type': type,
        'payload': payload,
        'sdp': payload['sdp'],
        'candidate': payload['candidate'],
        'sender_id': userId,
        'user_id': userId,
        'account_id': accountId,
        'sender_account_id': accountId,
        'sender_role': payload['sender_role'] ?? (type == 'offer' ? 'caller' : 'receiver'),
      };
      if (channelName != null && channelName.isNotEmpty) {
        bodyData['channel_name'] = channelName;
      }

      final response = await http
          .post(url, headers: headers, body: jsonEncode(bodyData))
          .timeout(const Duration(seconds: 8));

      // Dual-relay to RESTful routes for complete backend compatibility
      if (callId != null) {
        try {
          if (type == 'offer' && payload['sdp'] != null) {
            http.post(
              Uri.parse(ApiConstants.callOfferById(callId)),
              headers: headers,
              body: jsonEncode({'sdp': payload['sdp']}),
            ).catchError((_) => http.Response('', 404));
          } else if (type == 'answer' && payload['sdp'] != null) {
            http.post(
              Uri.parse(ApiConstants.callAnswerById(callId)),
              headers: headers,
              body: jsonEncode({'sdp': payload['sdp']}),
            ).catchError((_) => http.Response('', 404));
          } else if (type == 'candidate' && payload['candidate'] != null) {
            http.post(
              Uri.parse(ApiConstants.callIceCandidateById(callId)),
              headers: headers,
              body: jsonEncode({
                'candidate': payload['candidate'],
                'sdpMid': payload['sdpMid'],
                'sdpMLineIndex': payload['sdpMLineIndex'],
              }),
            ).catchError((_) => http.Response('', 404));
          }
        } catch (_) {}
      }

      return response.statusCode == 200 || response.statusCode == 201;
    } catch (e, st) {
      AppLogger.error('SendSignalError ($type)', e, st);
      return false;
    }
  }

  static Future<List<Map<String, dynamic>>> receiveSignals({
    dynamic callId,
    String? channelName,
    int? lastSignalId,
    bool autoRead = false,
  }) async {
    try {
      final token = await AuthApiService.getToken();
      final savedUser = await AuthApiService.getSavedUser();
      final userId = savedUser?['id']?.toString() ?? savedUser?['user_id']?.toString() ?? savedUser?['account_id']?.toString();
      final accountId = savedUser?['account_id']?.toString() ?? userId;

      final queryParams = <String, String>{
        'auto_read': autoRead ? '1' : '0',
      };
      if (callId != null) {
        queryParams['call_id'] = callId.toString();
        queryParams['call_session_id'] = callId.toString();
      }
      if (channelName != null && channelName.isNotEmpty) {
        queryParams['channel_name'] = channelName;
      }
      if (lastSignalId != null && lastSignalId > 0) {
        queryParams['last_signal_id'] = lastSignalId.toString();
      }

      final url = Uri.parse(ApiConstants.callSignalReceive).replace(queryParameters: queryParams);
      final headers = <String, String>{
        'Accept': 'application/json',
        if (token != null) 'Authorization': 'Bearer $token',
        if (userId != null) 'X-User-Id': userId,
        if (accountId != null) 'X-Account-Id': accountId,
      };

      final response = await http.get(url, headers: headers).timeout(const Duration(seconds: 4));

      if (response.statusCode == 200) {
        final decoded = jsonDecode(response.body);
        if (decoded['status'] == true && decoded['data'] is List) {
          return List<Map<String, dynamic>>.from(decoded['data']);
        } else if (decoded['data'] is List) {
          return List<Map<String, dynamic>>.from(decoded['data']);
        }
      }
    } catch (e, st) {
      AppLogger.error('ReceiveSignalsError', e, st);
    }
    return [];
  }

  static Future<Map<String, dynamic>> deductIntervalPulse({
    required int callId,
    required int elapsedSeconds,
    int coins = 100,
  }) async {
    try {
      final token = await AuthApiService.getToken();
      final savedUser = await AuthApiService.getSavedUser();
      final userId = savedUser?['id']?.toString() ?? savedUser?['account_id']?.toString();

      final url = Uri.parse(ApiConstants.callDeductInterval);
      final headers = <String, String>{
        'Content-Type': 'application/json',
        'Accept': 'application/json',
        if (token != null) 'Authorization': 'Bearer $token',
        if (userId != null) 'X-User-Id': userId,
      };

      final payload = {
        'call_id': callId,
        'elapsed_seconds': elapsedSeconds,
        'coins': coins,
      };

      final response = await http
          .post(url, headers: headers, body: jsonEncode(payload))
          .timeout(const Duration(seconds: 10));

      Map<String, dynamic> decoded = {};
      try {
        final raw = jsonDecode(response.body);
        if (raw is Map<String, dynamic>) {
          decoded = raw;
        }
      } catch (_) {}

      if (response.statusCode == 200) {
        return {
          'success': true,
          'is_free_trial': decoded['is_free_trial'] == true,
          'free_seconds_remaining': decoded['free_seconds_remaining'] ?? 0,
          'current_coins': decoded['data']?['current_coins'],
          'coins_deducted': decoded['data']?['coins_deducted'] ?? 0,
          'host_earned_coins': decoded['data']?['host_earned_coins'] ?? 0,
          'should_terminate_call': false,
          'message': decoded['message'] ?? 'Interval processed',
        };
      } else if (response.statusCode == 402 || decoded['code'] == 'LOW_BALANCE_DEPOSIT_REQUIRED') {
        return {
          'success': false,
          'code': 'LOW_BALANCE_DEPOSIT_REQUIRED',
          'should_terminate_call': true,
          'redirect_to_deposit': true,
          'message': decoded['message'] ?? 'Your balance is insufficient to continue calling. Please deposit now.',
          'current_coins': decoded['current_coins'] ?? 0,
        };
      } else {
        return {
          'success': false,
          'should_terminate_call': decoded['should_terminate_call'] == true,
          'message': decoded['message'] ?? 'Pulse error (${response.statusCode})',
        };
      }
    } catch (e, st) {
      AppLogger.error('DeductPulseError', e, st);
      return {
        'success': false,
        'should_terminate_call': false,
        'message': 'Pulse connection issue: $e',
      };
    }
  }

  static Future<Map<String, dynamic>?> getRechargeSheet({dynamic hostId, dynamic userId}) async {
    try {
      final token = await AuthApiService.getToken();
      final savedUser = await AuthApiService.getSavedUser();
      final currentUid = userId ?? savedUser?['id']?.toString() ?? savedUser?['account_id']?.toString();

      final queryParams = <String, String>{};
      if (currentUid != null) queryParams['user_id'] = currentUid.toString();
      if (hostId != null) queryParams['host_id'] = hostId.toString();

      final url = Uri.parse(ApiConstants.callRechargeSheet).replace(queryParameters: queryParams.isNotEmpty ? queryParams : null);
      final headers = <String, String>{
        'Accept': 'application/json',
        if (token != null) 'Authorization': 'Bearer $token',
        if (currentUid != null) 'X-User-Id': currentUid.toString(),
      };

      final response = await http.get(url, headers: headers).timeout(const Duration(seconds: 8));
      if (response.statusCode == 200) {
        final decoded = jsonDecode(response.body);
        if (decoded['status'] == true && decoded['data'] is Map) {
          return Map<String, dynamic>.from(decoded['data']);
        }
      }
    } catch (e, st) {
      AppLogger.error('GetRechargeSheetError', e, st);
    }
    return null;
  }

  static Future<Map<String, dynamic>?> getQuickMessages() async {
    try {
      final token = await AuthApiService.getToken();
      final headers = <String, String>{
        'Accept': 'application/json',
        if (token != null) 'Authorization': 'Bearer $token',
      };

      final urls = [
        ApiConstants.callQuickMessages,
        ApiConstants.callQuickMessagesAlt,
      ];

      for (final endpoint in urls) {
        try {
          final response = await http.get(Uri.parse(endpoint), headers: headers).timeout(const Duration(seconds: 5));
          if (response.statusCode == 200) {
            final decoded = jsonDecode(response.body);
            if (decoded['data'] is Map) {
              return Map<String, dynamic>.from(decoded['data']);
            } else if (decoded['data'] is List) {
              return {'messages': decoded['data']};
            } else if (decoded is List) {
              return {'messages': decoded};
            }
          }
        } catch (_) {}
      }
    } catch (_) {}
    return null;
  }

  static Future<bool> sendQuickMessage({
    required dynamic callId,
    required dynamic receiverId,
    required String message,
  }) async {
    try {
      final res = await sendCallChatMessage(
        callSessionId: callId,
        receiverId: receiverId,
        message: message,
        type: 'quick_reply',
      );
      return res != null;
    } catch (_) {
      return false;
    }
  }

  /// ⚡ Get Call History (0.00ms Hive Local Cache + API Network Sync)
  static Future<List<Map<String, dynamic>>> getCallHistory({int page = 1, int perPage = 30}) async {
    try {
      final token = await AuthApiService.getToken();
      final savedUser = await AuthApiService.getSavedUser();
      final userId = savedUser?['id']?.toString() ?? savedUser?['account_id']?.toString();

      final headers = <String, String>{
        'Accept': 'application/json',
        if (token != null) 'Authorization': 'Bearer $token',
        if (userId != null) 'X-User-Id': userId,
      };

      final queryParams = <String, String>{
        'page': page.toString(),
        'per_page': perPage.toString(),
      };

      var url = Uri.parse(ApiConstants.callHistory).replace(queryParameters: queryParams);
      var response = await http.get(url, headers: headers).timeout(const Duration(seconds: 8));

      if (response.statusCode == 404) {
        url = Uri.parse('${ApiConstants.baseUrl}/calls/history').replace(queryParameters: queryParams);
        response = await http.get(url, headers: headers).timeout(const Duration(seconds: 8));
      }

      if (response.statusCode == 200) {
        final decoded = jsonDecode(response.body);
        List? list;
        if (decoded['data'] is List) {
          list = decoded['data'] as List;
        } else if (decoded['data'] is Map && decoded['data']['data'] is List) {
          list = decoded['data']['data'] as List;
        } else if (decoded['calls'] is List) {
          list = decoded['calls'] as List;
        }

        if (list != null) {
          final history = list.map((e) => Map<String, dynamic>.from(e as Map)).toList();
          await HiveCacheService.saveCallHistory(history);
          return history;
        }
      }
    } catch (e, st) {
      AppLogger.error('GetCallHistoryError', e, st);
    }

    // Return cached list on failure
    return HiveCacheService.getCachedCallHistory();
  }


  // ==========================================
  // V2.0 CALL MINIMIZE & RESTORE SYNCHRONIZATION
  // ==========================================

  static Future<bool> minimizeCall({required dynamic callSessionId}) async {
    try {
      final token = await AuthApiService.getToken();
      final url = Uri.parse(ApiConstants.callMinimize);
      final headers = <String, String>{
        'Content-Type': 'application/json',
        'Accept': 'application/json',
        if (token != null) 'Authorization': 'Bearer $token',
      };
      final payload = {'call_session_id': callSessionId?.toString() ?? ''};
      final response = await http.post(url, headers: headers, body: jsonEncode(payload)).timeout(const Duration(seconds: 5));
      return response.statusCode == 200;
    } catch (_) {
      return false;
    }
  }

  static Future<bool> restoreCall({required dynamic callSessionId}) async {
    try {
      final token = await AuthApiService.getToken();
      final url = Uri.parse(ApiConstants.callRestore);
      final headers = <String, String>{
        'Content-Type': 'application/json',
        'Accept': 'application/json',
        if (token != null) 'Authorization': 'Bearer $token',
      };
      final payload = {'call_session_id': callSessionId?.toString() ?? ''};
      final response = await http.post(url, headers: headers, body: jsonEncode(payload)).timeout(const Duration(seconds: 5));
      return response.statusCode == 200;
    } catch (_) {
      return false;
    }
  }

  // ==========================================
  // V2.0 CAMERA & BEAUTY FILTERS
  // ==========================================

  static Future<Map<String, dynamic>?> getFilters() async {
    try {
      final token = await AuthApiService.getToken();
      final url = Uri.parse(ApiConstants.callFilters);
      final headers = <String, String>{
        'Accept': 'application/json',
        if (token != null) 'Authorization': 'Bearer $token',
      };
      final response = await http.get(url, headers: headers).timeout(const Duration(seconds: 6));
      if (response.statusCode == 200) {
        final decoded = jsonDecode(response.body);
        if (decoded is Map<String, dynamic>) {
          return decoded['data'] is Map<String, dynamic> ? decoded['data'] : decoded;
        }
      }
    } catch (_) {}
    return null;
  }

  // ==========================================
  // V2.0 IN-CALL CHAT & LIVE IMAGE SHARING
  // ==========================================

  static Future<Map<String, dynamic>?> sendCallChatMessage({
    required dynamic callSessionId,
    required dynamic receiverId,
    required String message,
    String type = 'text',
    String? imageUrl,
  }) async {
    try {
      final token = await AuthApiService.getToken();
      final savedUser = await AuthApiService.getSavedUser();
      final userId = savedUser?['id']?.toString() ?? savedUser?['user_id']?.toString() ?? savedUser?['account_id']?.toString();
      final senderName = savedUser?['name'] ?? savedUser?['display_name'] ?? 'User';
      final senderAvatar = savedUser?['avatar'] ?? savedUser?['avatar_url'];

      final headers = <String, String>{
        'Content-Type': 'application/json',
        'Accept': 'application/json',
        if (token != null) 'Authorization': 'Bearer $token',
        if (userId != null) 'X-User-Id': userId,
      };

      final payload = {
        'call_session_id': callSessionId?.toString(),
        'call_id': callSessionId?.toString(),
        'receiver_id': receiverId is int ? receiverId : (int.tryParse('$receiverId') ?? receiverId),
        'sender_id': userId,
        'sender_name': senderName,
        'sender_avatar': senderAvatar,
        'message': message,
        'type': type,
        'is_in_call': true,
        'in_call': true,
        'context': 'in_call',
        if (imageUrl != null) 'image_url': imageUrl,
        if (imageUrl != null) 'media_url': imageUrl,
      };

      final endpoints = [
        ApiConstants.callMessageSend,
        ApiConstants.callMessageSendAlt,
        ApiConstants.callSendMessage,
        ApiConstants.callChatSend,
      ];

      for (final endpoint in endpoints) {
        try {
          final response = await http
              .post(Uri.parse(endpoint), headers: headers, body: jsonEncode(payload))
              .timeout(const Duration(seconds: 6));

          if (response.statusCode == 200 || response.statusCode == 201) {
            final decoded = jsonDecode(response.body);
            if (decoded is Map) {
              return Map<String, dynamic>.from(decoded['data'] is Map ? decoded['data'] : decoded);
            }
          }
        } catch (_) {
          continue;
        }
      }
    } catch (e, st) {
      AppLogger.error('sendCallChatMessage error', e, st);
    }
    return null;
  }

  static Future<List<Map<String, dynamic>>> getCallChatMessages({
    required dynamic callId,
    dynamic callSessionId,
  }) async {
    try {
      final token = await AuthApiService.getToken();
      final url = Uri.parse(
        callSessionId != null
            ? '${ApiConstants.callChatMessages}?call_session_id=$callSessionId'
            : ApiConstants.callMessages(callId),
      );
      final headers = <String, String>{
        'Accept': 'application/json',
        if (token != null) 'Authorization': 'Bearer $token',
      };
      final response = await http.get(url, headers: headers).timeout(const Duration(seconds: 6));
      if (response.statusCode == 200) {
        final decoded = jsonDecode(response.body);
        final dynamic rawList = decoded['data'] is Map ? decoded['data']['messages'] : decoded['data'];
        if (rawList is List) {
          return rawList.map((e) => Map<String, dynamic>.from(e as Map)).toList();
        }
      }
    } catch (_) {}
    return [];
  }

  static Future<String?> uploadLiveImage(File imageFile) async {
    try {
      final token = await AuthApiService.getToken();
      final uri = Uri.parse(ApiConstants.callUploadImage);
      final request = http.MultipartRequest('POST', uri);
      if (token != null) {
        request.headers['Authorization'] = 'Bearer $token';
      }
      request.headers['Accept'] = 'application/json';

      final multipartFile = await http.MultipartFile.fromPath('image', imageFile.path);
      request.files.add(multipartFile);

      final streamedResponse = await request.send().timeout(const Duration(seconds: 20));
      final response = await http.Response.fromStream(streamedResponse);

      if (response.statusCode == 200 || response.statusCode == 201) {
        final decoded = jsonDecode(response.body);
        if (decoded is Map) {
          final dynamic data = decoded['data'] ?? decoded;
          return data['image_url']?.toString() ?? data['file_url']?.toString() ?? data['url']?.toString();
        }
      }
    } catch (e) {
      debugPrint('Error uploading live image: $e');
    }
    return null;
  }

  // ==========================================
  // V2.0 USER FOLLOW / UNFOLLOW SYSTEM
  // ==========================================

  static Future<Map<String, dynamic>> followUser(dynamic userId, {String source = 'call'}) async {
    try {
      final token = await AuthApiService.getToken();
      final url = Uri.parse(ApiConstants.userFollow);
      final headers = <String, String>{
        'Content-Type': 'application/json',
        'Accept': 'application/json',
        if (token != null) 'Authorization': 'Bearer $token',
      };
      final payload = {
        'user_id': int.tryParse(userId.toString()) ?? userId,
        'source': source,
      };
      final response = await http.post(url, headers: headers, body: jsonEncode(payload)).timeout(const Duration(seconds: 8));
      if (response.statusCode == 200 || response.statusCode == 201) {
        final decoded = jsonDecode(response.body);
        return {
          'success': true,
          'is_following': decoded['is_following'] ?? true,
          'message': decoded['message'] ?? 'Followed successfully',
          'data': decoded['data'] ?? decoded,
        };
      }
    } catch (_) {}
    return {'success': false, 'is_following': false};
  }

  static Future<Map<String, dynamic>> unfollowUser(dynamic userId) async {
    try {
      final token = await AuthApiService.getToken();
      final url = Uri.parse(ApiConstants.userUnfollow);
      final headers = <String, String>{
        'Content-Type': 'application/json',
        'Accept': 'application/json',
        if (token != null) 'Authorization': 'Bearer $token',
      };
      final payload = {
        'user_id': int.tryParse(userId.toString()) ?? userId,
      };
      final response = await http.post(url, headers: headers, body: jsonEncode(payload)).timeout(const Duration(seconds: 8));
      if (response.statusCode == 200) {
        final decoded = jsonDecode(response.body);
        return {
          'success': true,
          'is_following': decoded['is_following'] ?? false,
          'message': decoded['message'] ?? 'Unfollowed successfully',
          'data': decoded['data'] ?? decoded,
        };
      }
    } catch (_) {}
    return {'success': false, 'is_following': true};
  }

  static Future<Map<String, dynamic>> getFollowStatus(dynamic userId) async {
    try {
      final token = await AuthApiService.getToken();
      final url = Uri.parse(ApiConstants.userFollowStatus(userId));
      final headers = <String, String>{
        'Accept': 'application/json',
        if (token != null) 'Authorization': 'Bearer $token',
      };
      final response = await http.get(url, headers: headers).timeout(const Duration(seconds: 6));
      if (response.statusCode == 200) {
        final decoded = jsonDecode(response.body);
        final dynamic data = decoded['data'] ?? decoded;
        if (data is Map) {
          return {
            'is_following': data['is_following'] == true,
            'is_followed_by': data['is_followed_by'] == true,
            'followers_count': data['followers_count'] ?? data['target_followers_count'] ?? 0,
            'following_count': data['following_count'] ?? data['my_following_count'] ?? 0,
          };
        }
      }
    } catch (_) {}
    return {'is_following': false, 'is_followed_by': false, 'followers_count': 0, 'following_count': 0};
  }

  // ==========================================
  // V2.0 LIVE BROADCAST & STREAMING ROOM
  // ==========================================

  static Future<List<Map<String, dynamic>>> getLiveStreams() async {
    try {
      final token = await AuthApiService.getToken();
      final url = Uri.parse(ApiConstants.liveStreams);
      final headers = <String, String>{
        'Accept': 'application/json',
        if (token != null) 'Authorization': 'Bearer $token',
      };
      final response = await http.get(url, headers: headers).timeout(const Duration(seconds: 8));
      if (response.statusCode == 200) {
        final decoded = jsonDecode(response.body);
        final dynamic list = decoded['data'] is List ? decoded['data'] : (decoded['streams'] is List ? decoded['streams'] : null);
        if (list is List) {
          return list.map((e) => Map<String, dynamic>.from(e as Map)).toList();
        }
      }
    } catch (_) {}
    return [];
  }

  static Future<Map<String, dynamic>?> createLiveStream({required String title, String? coverUrl}) async {
    try {
      final token = await AuthApiService.getToken();
      final url = Uri.parse(ApiConstants.liveCreate);
      final headers = <String, String>{
        'Content-Type': 'application/json',
        'Accept': 'application/json',
        if (token != null) 'Authorization': 'Bearer $token',
      };
      final payload = {
        'title': title,
        if (coverUrl != null) 'cover_url': coverUrl,
      };
      final response = await http.post(url, headers: headers, body: jsonEncode(payload)).timeout(const Duration(seconds: 10));
      if (response.statusCode == 200 || response.statusCode == 201) {
        final decoded = jsonDecode(response.body);
        return decoded['data'] is Map ? decoded['data'] as Map<String, dynamic> : decoded as Map<String, dynamic>;
      }
    } catch (_) {}
    return null;
  }




  static Future<bool> sendLiveMessage(dynamic liveId, String message) async {
    try {
      final token = await AuthApiService.getToken();
      final url = Uri.parse(ApiConstants.liveSendMessageUri(liveId));
      final headers = <String, String>{
        'Content-Type': 'application/json',
        'Accept': 'application/json',
        if (token != null) 'Authorization': 'Bearer $token',
      };
      final payload = {'message': message, 'room_id': liveId.toString()};
      final response = await http.post(url, headers: headers, body: jsonEncode(payload)).timeout(const Duration(seconds: 6));
      return response.statusCode == 200 || response.statusCode == 201;
    } catch (_) {
      return false;
    }
  }

  static Future<bool> sendLiveGift(dynamic liveId, dynamic giftId, int quantity) async {
    try {
      final token = await AuthApiService.getToken();
      final url = Uri.parse(ApiConstants.liveSendGiftUri(liveId));
      final headers = <String, String>{
        'Content-Type': 'application/json',
        'Accept': 'application/json',
        if (token != null) 'Authorization': 'Bearer $token',
      };
      final payload = {'gift_id': giftId, 'quantity': quantity, 'room_id': liveId.toString()};
      final response = await http.post(url, headers: headers, body: jsonEncode(payload)).timeout(const Duration(seconds: 6));
      return response.statusCode == 200 || response.statusCode == 201;
    } catch (_) {
      return false;
    }
  }
}