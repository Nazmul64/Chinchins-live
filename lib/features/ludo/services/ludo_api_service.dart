import 'dart:convert';
import 'package:http/http.dart' as http;
import '../../../core/constants/api_constants.dart';
import '../../auth/services/auth_api_service.dart';
import '../models/ludo_models.dart';

class LudoApiService {
  static String get _base => '${ApiConstants.baseUrl}/ludo';

  static Future<Map<String, String>> _headers() async {
    final token = await AuthApiService.getToken();
    return {
      'Accept': 'application/json',
      'Content-Type': 'application/json',
      if (token != null && token.isNotEmpty) 'Authorization': 'Bearer $token',
    };
  }

  static String _idempotencyKey(String prefix) =>
      '${prefix}_${DateTime.now().microsecondsSinceEpoch}';

  static Future<List<Map<String, dynamic>>> listRooms({String? liveRoomId}) async {
    try {
      final uri = Uri.parse('$_base/rooms${liveRoomId != null ? '?live_room_id=${Uri.encodeComponent(liveRoomId)}' : ''}');
      final res = await http.get(uri, headers: await _headers()).timeout(const Duration(seconds: 10));
      if (res.statusCode == 200) {
        final body = jsonDecode(res.body);
        if (body is Map && body['data'] is List) {
          return List<Map<String, dynamic>>.from((body['data'] as List).map((e) => Map<String, dynamic>.from(e)));
        }
      }
    } catch (_) {}
    return [];
  }

  static Future<LudoRoomState?> createRoom({
    String roomType = 'public',
    String gameMode = '4p',
    int maxPlayers = 4,
    String? liveRoomId,
    bool hostParticipates = true,
  }) async {
    final res = await http.post(
      Uri.parse('$_base/rooms'),
      headers: await _headers(),
      body: jsonEncode({
        'room_type': roomType,
        'game_mode': gameMode,
        'max_players': maxPlayers,
        if (liveRoomId != null) 'live_room_id': liveRoomId,
        'host_participates': hostParticipates,
      }),
    ).timeout(const Duration(seconds: 10));

    final body = jsonDecode(res.body);
    if ((res.statusCode == 200 || res.statusCode == 201) && body is Map && body['data'] is Map) {
      return LudoRoomState.fromJson(Map<String, dynamic>.from(body['data']));
    }
    throw Exception(body is Map ? (body['message'] ?? 'Failed to create room') : 'Failed to create room');
  }

  static Future<Map<String, dynamic>> joinRoom(int roomId, {String? roomCode}) async {
    final res = await http.post(
      Uri.parse('$_base/rooms/$roomId/join'),
      headers: await _headers(),
      body: jsonEncode({if (roomCode != null) 'room_code': roomCode}),
    ).timeout(const Duration(seconds: 10));

    final body = jsonDecode(res.body);
    if (res.statusCode == 200 && body is Map && body['data'] is Map) {
      return Map<String, dynamic>.from(body['data']);
    }
    throw Exception(body is Map ? (body['message'] ?? 'Failed to join room') : 'Failed to join room');
  }

  static Future<Map<String, dynamic>> joinByCode(String roomCode) async {
    final res = await http.post(
      Uri.parse('$_base/rooms/join-by-code'),
      headers: await _headers(),
      body: jsonEncode({'room_code': roomCode.trim().toUpperCase()}),
    ).timeout(const Duration(seconds: 10));

    final body = jsonDecode(res.body);
    if (res.statusCode == 200 && body is Map && body['data'] is Map) {
      return Map<String, dynamic>.from(body['data']);
    }
    throw Exception(body is Map ? (body['message'] ?? 'Invalid room code') : 'Invalid room code');
  }

  static Future<LudoRoomState?> leaveRoom(int roomId) async {
    final res = await http.post(Uri.parse('$_base/rooms/$roomId/leave'), headers: await _headers());
    final body = jsonDecode(res.body);
    if (res.statusCode == 200 && body is Map && body['data'] is Map) {
      return LudoRoomState.fromJson(Map<String, dynamic>.from(body['data']));
    }
    return null;
  }

  static Future<LudoRoomState?> setReady(int roomId, bool isReady) async {
    final res = await http.post(
      Uri.parse('$_base/rooms/$roomId/ready'),
      headers: await _headers(),
      body: jsonEncode({'is_ready': isReady}),
    );
    final body = jsonDecode(res.body);
    if (res.statusCode == 200 && body is Map && body['data'] is Map) {
      return LudoRoomState.fromJson(Map<String, dynamic>.from(body['data']));
    }
    return null;
  }

  static Future<LudoRoomState?> startMatch(int roomId) async {
    final res = await http.post(Uri.parse('$_base/rooms/$roomId/start'), headers: await _headers());
    final body = jsonDecode(res.body);
    if (res.statusCode == 200 && body is Map && body['data'] is Map) {
      return LudoRoomState.fromJson(Map<String, dynamic>.from(body['data']));
    }
    throw Exception(body is Map ? (body['message'] ?? 'Cannot start match') : 'Cannot start match');
  }

  static Future<LudoRoomState?> fetchState(int roomId) async {
    try {
      final res = await http.get(Uri.parse('$_base/rooms/$roomId/state'), headers: await _headers()).timeout(const Duration(seconds: 8));
      if (res.statusCode == 200) {
        final body = jsonDecode(res.body);
        if (body is Map && body['data'] is Map) {
          return LudoRoomState.fromJson(Map<String, dynamic>.from(body['data']));
        }
      }
    } catch (_) {}
    return null;
  }

  static Future<Map<String, dynamic>> rollDice(int roomId) async {
    final res = await http.post(
      Uri.parse('$_base/rooms/$roomId/roll-dice'),
      headers: await _headers(),
      body: jsonEncode({'idempotency_key': _idempotencyKey('roll')}),
    ).timeout(const Duration(seconds: 8));

    final body = jsonDecode(res.body);
    if (res.statusCode == 200 && body is Map && body['data'] is Map) {
      return Map<String, dynamic>.from(body['data']);
    }
    throw Exception(body is Map ? (body['message'] ?? 'Roll rejected') : 'Roll rejected');
  }

  static Future<Map<String, dynamic>> moveToken(int roomId, int tokenId) async {
    final res = await http.post(
      Uri.parse('$_base/rooms/$roomId/move-token'),
      headers: await _headers(),
      body: jsonEncode({
        'token_id': tokenId,
        'idempotency_key': _idempotencyKey('move_$tokenId'),
      }),
    ).timeout(const Duration(seconds: 8));

    final body = jsonDecode(res.body);
    if (res.statusCode == 200 && body is Map && body['data'] is Map) {
      return Map<String, dynamic>.from(body['data']);
    }
    throw Exception(body is Map ? (body['message'] ?? 'Invalid move') : 'Invalid move');
  }

  static Future<LudoRoomState?> reconnect(int roomId) async {
    final res = await http.post(Uri.parse('$_base/rooms/$roomId/reconnect'), headers: await _headers());
    final body = jsonDecode(res.body);
    if (res.statusCode == 200 && body is Map && body['data'] is Map) {
      return LudoRoomState.fromJson(Map<String, dynamic>.from(body['data']));
    }
    return null;
  }

  static Future<LudoRoomState?> rematch(int roomId) async {
    final res = await http.post(Uri.parse('$_base/rooms/$roomId/rematch'), headers: await _headers());
    final body = jsonDecode(res.body);
    if (res.statusCode == 200 && body is Map && body['data'] is Map) {
      return LudoRoomState.fromJson(Map<String, dynamic>.from(body['data']));
    }
    throw Exception(body is Map ? (body['message'] ?? 'Rematch failed') : 'Rematch failed');
  }

  static Future<LudoRoomState?> surrender(int roomId) async {
    final res = await http.post(Uri.parse('$_base/rooms/$roomId/surrender'), headers: await _headers());
    final body = jsonDecode(res.body);
    if (res.statusCode == 200 && body is Map && body['data'] is Map) {
      return LudoRoomState.fromJson(Map<String, dynamic>.from(body['data']));
    }
    throw Exception(body is Map ? (body['message'] ?? 'Surrender failed') : 'Surrender failed');
  }

  static Future<LudoRoomState?> updateMedia(int roomId, {bool? isMuted, bool? isCameraEnabled}) async {
    try {
      final res = await http.post(
        Uri.parse('$_base/rooms/$roomId/media'),
        headers: await _headers(),
        body: jsonEncode({
          if (isMuted != null) 'is_muted': isMuted,
          if (isCameraEnabled != null) 'is_camera_enabled': isCameraEnabled,
        }),
      );
      final body = jsonDecode(res.body);
      if (res.statusCode == 200 && body is Map && body['data'] is Map) {
        return LudoRoomState.fromJson(Map<String, dynamic>.from(body['data']));
      }
    } catch (_) {}
    return null;
  }

  static Future<Map<String, dynamic>?> sendChat(int roomId, String message, {String type = 'chat'}) async {
    final res = await http.post(
      Uri.parse('$_base/rooms/$roomId/chat'),
      headers: await _headers(),
      body: jsonEncode({'message': message, 'type': type}),
    );
    final body = jsonDecode(res.body);
    if (res.statusCode == 200 && body is Map && body['data'] is Map) {
      return Map<String, dynamic>.from(body['data']);
    }
    throw Exception(body is Map ? (body['message'] ?? 'Chat failed') : 'Chat failed');
  }

  static Future<Map<String, dynamic>> sendGift(
    int roomId, {
    required int giftId,
    int? receiverId,
    int quantity = 1,
    bool sendToAll = false,
  }) async {
    final res = await http.post(
      Uri.parse('$_base/rooms/$roomId/gift'),
      headers: await _headers(),
      body: jsonEncode({
        'gift_id': giftId,
        if (receiverId != null) 'receiver_id': receiverId,
        'quantity': quantity,
        'send_to_all': sendToAll,
      }),
    );
    final body = jsonDecode(res.body);
    if (res.statusCode == 200 && body is Map && body['data'] is Map) {
      return Map<String, dynamic>.from(body['data']);
    }
    throw Exception(body is Map ? (body['message'] ?? 'Gift failed') : 'Gift failed');
  }

  static Future<void> reportPlayer(int roomId, {required int reportedUserId, required String reason, String? details}) async {
    final res = await http.post(
      Uri.parse('$_base/rooms/$roomId/report'),
      headers: await _headers(),
      body: jsonEncode({
        'reported_user_id': reportedUserId,
        'reason': reason,
        if (details != null && details.isNotEmpty) 'details': details,
      }),
    );
    if (res.statusCode != 200 && res.statusCode != 201) {
      final body = jsonDecode(res.body);
      throw Exception(body is Map ? (body['message'] ?? 'Report failed') : 'Report failed');
    }
  }

  static Future<List<Map<String, dynamic>>> fetchLeaderboard() async {
    try {
      final res = await http.get(Uri.parse('$_base/leaderboard'), headers: await _headers());
      if (res.statusCode == 200) {
        final body = jsonDecode(res.body);
        if (body is Map && body['data'] is List) {
          return List<Map<String, dynamic>>.from((body['data'] as List).map((e) => Map<String, dynamic>.from(e)));
        }
      }
    } catch (_) {}
    return [];
  }
}
