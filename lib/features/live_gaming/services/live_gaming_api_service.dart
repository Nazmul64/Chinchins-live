import 'dart:convert';
import 'package:http/http.dart' as http;
import '../../../core/constants/api_constants.dart';
import '../../auth/services/auth_api_service.dart';

class LiveGamingApiService {
  static String get _base => '${ApiConstants.baseUrl}/v1/live-gaming';

  static Future<Map<String, String>> _headers() async {
    final token = await AuthApiService.getToken();
    return {
      'Accept': 'application/json',
      'Content-Type': 'application/json',
      if (token != null && token.isNotEmpty) 'Authorization': 'Bearer $token',
    };
  }

  static Future<Map<String, dynamic>?> getRoomGames(String roomId) async {
    try {
      final res = await http
          .get(Uri.parse('$_base/rooms/$roomId/games'), headers: await _headers())
          .timeout(const Duration(seconds: 10));
      if (res.statusCode == 200) {
        return Map<String, dynamic>.from(jsonDecode(res.body));
      }
    } catch (_) {}
    return null;
  }

  static Future<Map<String, dynamic>?> createSession({
    required String liveRoomId,
    int? gameId,
    required String gameType,
    String gameMode = 'multiplayer',
    int maxPlayers = 4,
    bool hostIsPlaying = true,
  }) async {
    try {
      final res = await http
          .post(
            Uri.parse('$_base/sessions'),
            headers: await _headers(),
            body: jsonEncode({
              'live_room_id': liveRoomId,
              'game_id': ?gameId,
              'game_type': gameType,
              'game_mode': gameMode,
              'max_players': maxPlayers,
              'host_is_playing': hostIsPlaying,
            }),
          )
          .timeout(const Duration(seconds: 10));
      return Map<String, dynamic>.from(jsonDecode(res.body));
    } catch (_) {}
    return null;
  }

  static Future<Map<String, dynamic>?> getSession(int sessionId) async {
    try {
      final res = await http
          .get(Uri.parse('$_base/sessions/$sessionId'), headers: await _headers())
          .timeout(const Duration(seconds: 8));
      if (res.statusCode == 200) {
        return Map<String, dynamic>.from(jsonDecode(res.body));
      }
    } catch (_) {}
    return null;
  }

  static Future<Map<String, dynamic>?> invitePlayer(int sessionId, int invitedUserId, {int? seatNumber}) async {
    try {
      final res = await http.post(
        Uri.parse('$_base/sessions/$sessionId/invite'),
        headers: await _headers(),
        body: jsonEncode({
          'invited_user_id': invitedUserId,
          'seat_number': ?seatNumber,
        }),
      );
      return Map<String, dynamic>.from(jsonDecode(res.body));
    } catch (_) {}
    return null;
  }

  static Future<Map<String, dynamic>?> acceptInvite(int sessionId) async {
    try {
      final res = await http.post(Uri.parse('$_base/sessions/$sessionId/accept'), headers: await _headers());
      return Map<String, dynamic>.from(jsonDecode(res.body));
    } catch (_) {}
    return null;
  }

  static Future<Map<String, dynamic>?> joinSession(int sessionId, {int? seatNumber}) async {
    try {
      final res = await http.post(
        Uri.parse('$_base/sessions/$sessionId/join'),
        headers: await _headers(),
        body: jsonEncode({'seat_number': ?seatNumber}),
      );
      return Map<String, dynamic>.from(jsonDecode(res.body));
    } catch (_) {}
    return null;
  }

  static Future<Map<String, dynamic>?> leaveSession(int sessionId) async {
    try {
      final res = await http.post(Uri.parse('$_base/sessions/$sessionId/leave'), headers: await _headers());
      return Map<String, dynamic>.from(jsonDecode(res.body));
    } catch (_) {}
    return null;
  }

  static Future<Map<String, dynamic>?> setReady(int sessionId, bool isReady) async {
    try {
      final res = await http.post(
        Uri.parse('$_base/sessions/$sessionId/ready'),
        headers: await _headers(),
        body: jsonEncode({'is_ready': isReady}),
      );
      return Map<String, dynamic>.from(jsonDecode(res.body));
    } catch (_) {}
    return null;
  }

  static Future<Map<String, dynamic>?> startSession(int sessionId) async {
    try {
      final res = await http.post(Uri.parse('$_base/sessions/$sessionId/start'), headers: await _headers());
      return Map<String, dynamic>.from(jsonDecode(res.body));
    } catch (_) {}
    return null;
  }

  static Future<Map<String, dynamic>?> endSession(int sessionId, {String? winnerName}) async {
    try {
      final res = await http.post(
        Uri.parse('$_base/sessions/$sessionId/end'),
        headers: await _headers(),
        body: jsonEncode({'winner_name': ?winnerName}),
      );
      return Map<String, dynamic>.from(jsonDecode(res.body));
    } catch (_) {}
    return null;
  }

  static Future<Map<String, dynamic>?> toggleMute(int sessionId, {int? userId, required bool isMuted}) async {
    try {
      final res = await http.post(
        Uri.parse('$_base/sessions/$sessionId/mute'),
        headers: await _headers(),
        body: jsonEncode({
          'user_id': ?userId,
          'is_muted': isMuted,
        }),
      );
      return Map<String, dynamic>.from(jsonDecode(res.body));
    } catch (_) {}
    return null;
  }

  static Future<Map<String, dynamic>?> fetchRtcToken(int sessionId) async {
    try {
      final res = await http.post(Uri.parse('$_base/sessions/$sessionId/rtc-token'), headers: await _headers());
      if (res.statusCode == 200) {
        return Map<String, dynamic>.from(jsonDecode(res.body));
      }
    } catch (_) {}
    return null;
  }
}
