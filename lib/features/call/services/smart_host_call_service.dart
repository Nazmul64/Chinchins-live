import 'dart:convert';
import 'package:http/http.dart' as http;
import '../../../core/constants/api_constants.dart';
import '../../auth/services/auth_api_service.dart';

/// Client for the 3-Module Smart Host Calling System:
/// 1. Promotional Engine (Admin-controlled dynamic Free Trial durations, zero-balance support)
/// 2. Calling Engine (Available User Pool, Direct & Random Host Calling, Paid Billing, Post-Call Chat)
/// 3. Snapshot Engine (Host's OWN local camera feed ONLY -> Chat Image Message)
class SmartHostCallService {
  static String get _prefix => '${ApiConstants.baseUrl}/smart-calls';

  static Future<Map<String, String>> _headers() async {
    final token = await AuthApiService.getToken();
    return {
      'Accept': 'application/json',
      'Content-Type': 'application/json',
      if (token != null && token.isNotEmpty) 'Authorization': 'Bearer $token',
    };
  }

  /// Register user/host in the Available Pool & update online presence
  static Future<Map<String, dynamic>?> updatePresence({
    bool isOnline = true,
    String availability = 'available',
  }) async {
    try {
      final res = await http
          .post(
            Uri.parse('$_prefix/presence'),
            headers: await _headers(),
            body: jsonEncode({
              'is_online': isOnline,
              'availability': availability,
            }),
          )
          .timeout(const Duration(seconds: 6));
      if (res.statusCode == 200) {
        final decoded = jsonDecode(res.body);
        if (decoded is Map) return Map<String, dynamic>.from(decoded);
      }
    } catch (_) {}
    return null;
  }

  /// Fetch live Admin-configured promotional calling & billing policy (zero hardcoded values)
  static Future<Map<String, dynamic>?> getPolicy() async {
    try {
      final res = await http
          .get(Uri.parse('$_prefix/policy'), headers: await _headers())
          .timeout(const Duration(seconds: 6));
      if (res.statusCode == 200) {
        final decoded = jsonDecode(res.body);
        if (decoded is Map && decoded['data'] is Map) {
          return Map<String, dynamic>.from(decoded['data']);
        }
      }
    } catch (_) {}
    return null;
  }

  /// Discover available online users (including zero-balance users eligible for Free Trial)
  static Future<List<Map<String, dynamic>>> getAvailableUsers({int limit = 30}) async {
    try {
      final res = await http
          .get(Uri.parse('$_prefix/available-users?limit=$limit'), headers: await _headers())
          .timeout(const Duration(seconds: 8));
      if (res.statusCode == 200) {
        final decoded = jsonDecode(res.body);
        final list = decoded is Map ? decoded['data'] : decoded;
        if (list is List) {
          return list.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
        }
      }
    } catch (_) {}
    return [];
  }

  /// Host Direct Call to a specific available User
  static Future<Map<String, dynamic>> initiateDirectCall({
    required int targetUserId,
    String callType = 'video',
  }) async {
    try {
      final res = await http
          .post(
            Uri.parse('$_prefix/host/direct-call'),
            headers: await _headers(),
            body: jsonEncode({
              'target_user_id': targetUserId,
              'call_type': callType,
            }),
          )
          .timeout(const Duration(seconds: 10));
      final decoded = jsonDecode(res.body);
      if (decoded is Map) return Map<String, dynamic>.from(decoded);
    } catch (e) {
      return {'success': false, 'message': 'Connection error: $e'};
    }
    return {'success': false, 'message': 'Failed to initiate call'};
  }

  /// Host Random Call (Laravel automatically picks an eligible User from Available Pool)
  static Future<Map<String, dynamic>> initiateRandomCall({String callType = 'video'}) async {
    try {
      final res = await http
          .post(
            Uri.parse('$_prefix/host/random-call'),
            headers: await _headers(),
            body: jsonEncode({'call_type': callType}),
          )
          .timeout(const Duration(seconds: 10));
      final decoded = jsonDecode(res.body);
      if (decoded is Map) return Map<String, dynamic>.from(decoded);
    } catch (e) {
      return {'success': false, 'message': 'Connection error: $e'};
    }
    return {'success': false, 'message': 'No available user found'};
  }

  /// User accepts call -> returns authoritative server-assigned trial_duration
  static Future<Map<String, dynamic>> acceptCall(int callSessionId) async {
    try {
      final res = await http
          .post(
            Uri.parse('$_prefix/$callSessionId/accept'),
            headers: await _headers(),
          )
          .timeout(const Duration(seconds: 8));
      final decoded = jsonDecode(res.body);
      if (decoded is Map) return Map<String, dynamic>.from(decoded);
    } catch (_) {}
    return {'success': false};
  }

  /// Server-controlled idempotent billing tick (0 coins during free trial, paid after)
  static Future<Map<String, dynamic>> billingTick({
    required int callSessionId,
    required int elapsedSeconds,
    required String idempotencyKey,
  }) async {
    try {
      final res = await http
          .post(
            Uri.parse('$_prefix/$callSessionId/billing-tick'),
            headers: await _headers(),
            body: jsonEncode({
              'elapsed_seconds': elapsedSeconds,
              'idempotency_key': idempotencyKey,
            }),
          )
          .timeout(const Duration(seconds: 8));
      final decoded = jsonDecode(res.body);
      if (decoded is Map) return Map<String, dynamic>.from(decoded);
    } catch (_) {}
    return {'success': false, 'action': 'continue'};
  }

  /// End/reject/cancel call -> records immutable promotional cost & triggers automatic Chat follow-up
  static Future<Map<String, dynamic>> endCall({
    required int callSessionId,
    String endReason = 'ended',
    int? durationSeconds,
  }) async {
    try {
      final res = await http
          .post(
            Uri.parse('$_prefix/$callSessionId/end'),
            headers: await _headers(),
            body: jsonEncode({
              'end_reason': endReason,
              if (durationSeconds != null) 'duration_seconds': durationSeconds,
            }),
          )
          .timeout(const Duration(seconds: 8));
      final decoded = jsonDecode(res.body);
      if (decoded is Map) return Map<String, dynamic>.from(decoded);
    } catch (_) {}
    return {'success': false};
  }

  /// Get Host's snapshot permission & configuration
  static Future<Map<String, dynamic>?> getHostSnapshotConfig() async {
    try {
      final res = await http
          .get(Uri.parse('$_prefix/host/snapshot-config'), headers: await _headers())
          .timeout(const Duration(seconds: 6));
      if (res.statusCode == 200) {
        final decoded = jsonDecode(res.body);
        if (decoded is Map && decoded['data'] is Map) {
          return Map<String, dynamic>.from(decoded['data']);
        }
      }
    } catch (_) {}
    return null;
  }

  /// Update Host's transparent local-camera snapshot consent & enable toggle
  static Future<bool> updateHostSnapshotConfig({
    required bool enabled,
    required bool consentAccepted,
    String captureMode = 'manual',
  }) async {
    try {
      final res = await http
          .post(
            Uri.parse('$_prefix/host/snapshot-config'),
            headers: await _headers(),
            body: jsonEncode({
              'enabled': enabled,
              'consent_accepted': consentAccepted,
              'capture_mode': captureMode,
            }),
          )
          .timeout(const Duration(seconds: 6));
      return res.statusCode == 200;
    } catch (_) {
      return false;
    }
  }

  /// Upload a compressed frame from the Host's OWN local camera feed ONLY -> creates Chat Image Message
  static Future<Map<String, dynamic>> uploadHostLocalSnapshot({
    required int callSessionId,
    required String localImagePath,
  }) async {
    try {
      final token = await AuthApiService.getToken();
      final req = http.MultipartRequest('POST', Uri.parse('$_prefix/$callSessionId/host-snapshot'));
      req.headers['Accept'] = 'application/json';
      if (token != null && token.isNotEmpty) {
        req.headers['Authorization'] = 'Bearer $token';
      }
      req.fields['source_feed'] = 'host_local_camera';
      req.files.add(await http.MultipartFile.fromPath('image', localImagePath));

      final streamed = await req.send().timeout(const Duration(seconds: 15));
      final body = await streamed.stream.bytesToString();
      final decoded = jsonDecode(body);
      if (decoded is Map) return Map<String, dynamic>.from(decoded);
    } catch (e) {
      return {'success': false, 'message': 'Snapshot upload error: $e'};
    }
    return {'success': false, 'message': 'Snapshot upload failed'};
  }

  /// Fetch existing Profile Gallery images of ONLY the SAME Host in the active Call Session
  static Future<Map<String, dynamic>> getHostGalleryForCall({
    required int hostId,
    int? callSessionId,
  }) async {
    try {
      final params = <String, String>{};
      if (callSessionId != null && callSessionId > 0) {
        params['call_session_id'] = '$callSessionId';
      }
      final uri = Uri.parse('${ApiConstants.baseUrl}/hosts/$hostId/gallery')
          .replace(queryParameters: params.isNotEmpty ? params : null);
      final res = await http.get(uri, headers: await _headers()).timeout(const Duration(seconds: 6));
      if (res.statusCode == 200) {
        final decoded = jsonDecode(res.body);
        if (decoded is Map && decoded['data'] is Map) {
          return Map<String, dynamic>.from(decoded['data']);
        }
      }
    } catch (_) {}
    return {
      'enabled': true,
      'auto_slide': true,
      'loop': true,
      'slide_duration_ms': 3500,
      'animation_type': 'fade',
      'overlay_opacity': 0.55,
      'images': <String>[],
    };
  }

  /// Continue an ALREADY ACTIVE call into Paid Mode after verified Recharge
  static Future<Map<String, dynamic>> continueCall(int callSessionId) async {
    try {
      final res = await http
          .post(Uri.parse('$_prefix/$callSessionId/continue'), headers: await _headers())
          .timeout(const Duration(seconds: 8));
      final decoded = jsonDecode(res.body);
      if (decoded is Map) return Map<String, dynamic>.from(decoded);
    } catch (_) {}
    return {'success': false, 'message': 'Unable to verify call continuation'};
  }

  /// Fetch live call session status & remaining trial/paid info
  static Future<Map<String, dynamic>?> getCallStatus(int callSessionId) async {
    try {
      final res = await http
          .get(Uri.parse('$_prefix/$callSessionId/status'), headers: await _headers())
          .timeout(const Duration(seconds: 6));
      if (res.statusCode == 200) {
        final decoded = jsonDecode(res.body);
        if (decoded is Map && decoded['data'] is Map) {
          return Map<String, dynamic>.from(decoded['data']);
        }
      }
    } catch (_) {}
    return null;
  }

  /// Fetch user's/host's smart call history
  static Future<List<Map<String, dynamic>>> getCallHistory() async {
    try {
      final res = await http
          .get(Uri.parse('$_prefix/history'), headers: await _headers())
          .timeout(const Duration(seconds: 8));
      if (res.statusCode == 200) {
        final decoded = jsonDecode(res.body);
        final list = decoded is Map ? decoded['data'] : decoded;
        if (list is List) {
          return list.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
        }
      }
    } catch (_) {}
    return [];
  }
}
