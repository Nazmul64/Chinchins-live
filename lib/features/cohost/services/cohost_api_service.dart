import 'dart:convert';
import 'package:http/http.dart' as http;
import '../../../core/constants/api_constants.dart';
import '../../auth/services/auth_api_service.dart';
import '../models/cohost_models.dart';

class CohostApiService {
  static Future<Map<String, String>> _headers() async {
    final token = await AuthApiService.getToken();
    return {
      'Accept': 'application/json',
      'Content-Type': 'application/json',
      if (token != null && token.isNotEmpty) 'Authorization': 'Bearer $token',
    };
  }

  static Future<List<CohostUser>> getEligibleHosts({String search = ''}) async {
    try {
      final uri = Uri.parse(ApiConstants.cohostEligibleHosts).replace(
        queryParameters: search.trim().isNotEmpty ? {'search': search.trim()} : null,
      );
      final res = await http.get(uri, headers: await _headers()).timeout(const Duration(seconds: 8));
      if (res.statusCode == 200) {
        final decoded = jsonDecode(res.body);
        if (decoded is Map && decoded['data'] is List) {
          return (decoded['data'] as List)
              .whereType<Map>()
              .map((e) => CohostUser.fromJson(Map<String, dynamic>.from(e)))
              .toList();
        }
      }
    } catch (_) {}
    return [];
  }

  static Future<Map<String, dynamic>> inviteHost({
    required int liveStreamId,
    required int inviteeId,
    int expiresIn = 45,
  }) async {
    try {
      final res = await http
          .post(
            Uri.parse(ApiConstants.cohostInvite),
            headers: await _headers(),
            body: jsonEncode({
              'live_stream_id': liveStreamId,
              'invitee_id': inviteeId,
              'expires_in': expiresIn,
            }),
          )
          .timeout(const Duration(seconds: 10));
      final decoded = jsonDecode(res.body);
      if (decoded is Map<String, dynamic>) return decoded;
    } catch (e) {
      return {'status': false, 'message': e.toString()};
    }
    return {'status': false, 'message': 'Failed to send Co-host invitation'};
  }

  static Future<Map<String, dynamic>> acceptInvitation(int invitationId) async {
    try {
      final res = await http
          .post(
            Uri.parse(ApiConstants.cohostAccept),
            headers: await _headers(),
            body: jsonEncode({'invitation_id': invitationId}),
          )
          .timeout(const Duration(seconds: 10));
      final decoded = jsonDecode(res.body);
      if (decoded is Map<String, dynamic>) return decoded;
    } catch (e) {
      return {'status': false, 'message': e.toString()};
    }
    return {'status': false, 'message': 'Failed to accept invitation'};
  }

  static Future<bool> rejectInvitation(int invitationId) async {
    try {
      final res = await http
          .post(
            Uri.parse(ApiConstants.cohostReject),
            headers: await _headers(),
            body: jsonEncode({'invitation_id': invitationId}),
          )
          .timeout(const Duration(seconds: 8));
      return res.statusCode == 200;
    } catch (_) {
      return false;
    }
  }

  static Future<bool> cancelInvitation(int invitationId) async {
    try {
      final res = await http
          .post(
            Uri.parse(ApiConstants.cohostCancel),
            headers: await _headers(),
            body: jsonEncode({'invitation_id': invitationId}),
          )
          .timeout(const Duration(seconds: 8));
      return res.statusCode == 200;
    } catch (_) {
      return false;
    }
  }

  static Future<Map<String, List<CohostInvitationModel>>> getInvitations() async {
    try {
      final res = await http.get(Uri.parse(ApiConstants.cohostInvitations), headers: await _headers()).timeout(const Duration(seconds: 8));
      if (res.statusCode == 200) {
        final decoded = jsonDecode(res.body);
        final data = decoded is Map ? decoded['data'] : null;
        if (data is Map) {
          final incoming = (data['incoming'] is List ? data['incoming'] as List : [])
              .whereType<Map>()
              .map((e) => CohostInvitationModel.fromJson(Map<String, dynamic>.from(e)))
              .toList();
          final outgoing = (data['outgoing'] is List ? data['outgoing'] as List : [])
              .whereType<Map>()
              .map((e) => CohostInvitationModel.fromJson(Map<String, dynamic>.from(e)))
              .toList();
          return {'incoming': incoming, 'outgoing': outgoing};
        }
      }
    } catch (_) {}
    return {'incoming': [], 'outgoing': []};
  }

  static Future<CohostSessionModel?> getStatus({int? liveStreamId}) async {
    try {
      final uri = Uri.parse(ApiConstants.cohostStatus).replace(
        queryParameters: liveStreamId != null ? {'live_stream_id': liveStreamId.toString()} : null,
      );
      final res = await http.get(uri, headers: await _headers()).timeout(const Duration(seconds: 8));
      if (res.statusCode == 200) {
        final decoded = jsonDecode(res.body);
        if (decoded is Map && decoded['data'] is Map) {
          return CohostSessionModel.fromJson(Map<String, dynamic>.from(decoded['data']));
        }
      }
    } catch (_) {}
    return null;
  }

  /// Confirm successful RTC participant join (triggers VS animation & CohostParticipantJoined)
  static Future<CohostSessionModel?> confirmJoined(int sessionId) async {
    try {
      final res = await http
          .post(
            Uri.parse(ApiConstants.cohostConfirmJoined),
            headers: await _headers(),
            body: jsonEncode({'session_id': sessionId}),
          )
          .timeout(const Duration(seconds: 10));
      if (res.statusCode == 200) {
        final decoded = jsonDecode(res.body);
        if (decoded is Map && decoded['data'] is Map) {
          return CohostSessionModel.fromJson(Map<String, dynamic>.from(decoded['data']));
        }
      }
    } catch (_) {}
    return null;
  }

  static Future<void> updateConnectionStatus({
    required int sessionId,
    String? connectionStatus,
    bool? isMuted,
    bool? isCameraOff,
  }) async {
    try {
      await http
          .post(
            Uri.parse(ApiConstants.cohostConnectionStatus),
            headers: await _headers(),
            body: jsonEncode({
              'session_id': sessionId,
              if (connectionStatus != null) 'connection_status': connectionStatus,
              if (isMuted != null) 'is_muted': isMuted,
              if (isCameraOff != null) 'is_camera_off': isCameraOff,
            }),
          )
          .timeout(const Duration(seconds: 8));
    } catch (_) {}
  }

  static Future<CohostRtcCredentials?> getRtcToken(int sessionId) async {
    try {
      final res = await http
          .post(
            Uri.parse(ApiConstants.cohostRtcToken),
            headers: await _headers(),
            body: jsonEncode({'session_id': sessionId}),
          )
          .timeout(const Duration(seconds: 10));
      if (res.statusCode == 200) {
        final decoded = jsonDecode(res.body);
        if (decoded is Map && decoded['data'] is Map) {
          return CohostRtcCredentials.fromJson(Map<String, dynamic>.from(decoded['data']));
        }
      }
    } catch (_) {}
    return null;
  }

  static Future<bool> leaveSession(int sessionId) async {
    try {
      final res = await http
          .post(
            Uri.parse(ApiConstants.cohostLeave),
            headers: await _headers(),
            body: jsonEncode({'session_id': sessionId}),
          )
          .timeout(const Duration(seconds: 8));
      return res.statusCode == 200;
    } catch (_) {
      return false;
    }
  }

  static Future<bool> removeParticipant(int sessionId, int participantId) async {
    try {
      final res = await http
          .post(
            Uri.parse(ApiConstants.cohostRemoveParticipant),
            headers: await _headers(),
            body: jsonEncode({
              'session_id': sessionId,
              'participant_id': participantId,
            }),
          )
          .timeout(const Duration(seconds: 8));
      return res.statusCode == 200;
    } catch (_) {
      return false;
    }
  }

  static Future<bool> endSession(int sessionId) async {
    try {
      final res = await http
          .post(
            Uri.parse(ApiConstants.cohostEnd),
            headers: await _headers(),
            body: jsonEncode({'session_id': sessionId}),
          )
          .timeout(const Duration(seconds: 8));
      return res.statusCode == 200;
    } catch (_) {
      return false;
    }
  }
}
