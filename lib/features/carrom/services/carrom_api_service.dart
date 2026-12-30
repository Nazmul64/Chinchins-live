import 'dart:convert';
import 'package:http/http.dart' as http;
import '../../../core/constants/api_constants.dart';
import '../../auth/services/auth_api_service.dart';
import '../models/carrom_models.dart';

class CarromApiService {
  static String get _base => '${ApiConstants.baseUrl}/interactive-games';

  static Future<Map<String, String>> _headers() async {
    final token = await AuthApiService.getToken();
    return {
      'Accept': 'application/json',
      'Content-Type': 'application/json',
      if (token != null && token.isNotEmpty) 'Authorization': 'Bearer $token',
    };
  }

  static Future<List<Map<String, dynamic>>> listRooms({String? contextRoomId, String? contextType}) async {
    try {
      final params = <String, String>{};
      if (contextRoomId != null && contextRoomId.isNotEmpty) params['context_room_id'] = contextRoomId;
      if (contextType != null && contextType.isNotEmpty) params['context_type'] = contextType;
      final uri = Uri.parse('$_base/rooms').replace(queryParameters: params.isEmpty ? null : params);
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

  static Future<CarromRoomState> createRoom({
    String modeKey = '1v1',
    String contextType = 'video_live',
    String? contextRoomId,
  }) async {
    final res = await http.post(
      Uri.parse('$_base/rooms'),
      headers: await _headers(),
      body: jsonEncode({
        'game_slug': 'carrom',
        'mode_key': modeKey,
        'context_type': contextType,
        'context_room_id': ?contextRoomId,
      }),
    ).timeout(const Duration(seconds: 10));
    final body = jsonDecode(res.body);
    if ((res.statusCode == 200 || res.statusCode == 201) && body is Map && body['data'] is Map) {
      return CarromRoomState.fromJson(Map<String, dynamic>.from(body['data']));
    }
    throw Exception(body is Map ? (body['message'] ?? 'Failed to create room') : 'Failed to create room');
  }

  static Future<Map<String, dynamic>> joinRoom(int roomId, {bool asSpectator = false}) async {
    final res = await http.post(
      Uri.parse('$_base/rooms/$roomId/join'),
      headers: await _headers(),
      body: jsonEncode({'as_spectator': asSpectator}),
    ).timeout(const Duration(seconds: 10));
    final body = jsonDecode(res.body);
    if (res.statusCode == 200 && body is Map && body['data'] is Map) {
      return Map<String, dynamic>.from(body['data']);
    }
    throw Exception(body is Map ? (body['message'] ?? 'Join failed') : 'Join failed');
  }

  static Future<Map<String, dynamic>> joinByCode(String code) async {
    final res = await http.post(
      Uri.parse('$_base/rooms/join-by-code'),
      headers: await _headers(),
      body: jsonEncode({'room_code': code.trim().toUpperCase()}),
    ).timeout(const Duration(seconds: 10));
    final body = jsonDecode(res.body);
    if (res.statusCode == 200 && body is Map && body['data'] is Map) {
      return Map<String, dynamic>.from(body['data']);
    }
    throw Exception(body is Map ? (body['message'] ?? 'Invalid room code') : 'Invalid room code');
  }

  static Future<CarromRoomState?> fetchState(int roomId) async {
    try {
      final res = await http.get(Uri.parse('$_base/rooms/$roomId/state'), headers: await _headers()).timeout(const Duration(seconds: 8));
      if (res.statusCode == 200) {
        final body = jsonDecode(res.body);
        if (body is Map && body['data'] is Map) {
          return CarromRoomState.fromJson(Map<String, dynamic>.from(body['data']));
        }
      }
    } catch (_) {}
    return null;
  }

  static Future<CarromRoomState> startGame(int roomId) async {
    final res = await http.post(Uri.parse('$_base/rooms/$roomId/start'), headers: await _headers());
    final body = jsonDecode(res.body);
    if (res.statusCode == 200 && body is Map && body['data'] is Map) {
      return CarromRoomState.fromJson(Map<String, dynamic>.from(body['data']));
    }
    throw Exception(body is Map ? (body['message'] ?? 'Cannot start') : 'Cannot start');
  }

  static Future<CarromRoomState> submitShot({
    required int roomId,
    required double strikerX,
    required double aimX,
    required double aimY,
    required double power,
  }) async {
    final res = await http.post(
      Uri.parse('$_base/rooms/$roomId/shot'),
      headers: await _headers(),
      body: jsonEncode({
        'striker_x': strikerX,
        'aim_x': aimX,
        'aim_y': aimY,
        'power': power,
        'idempotency_key': 'shot_${DateTime.now().microsecondsSinceEpoch}',
      }),
    ).timeout(const Duration(seconds: 10));
    final body = jsonDecode(res.body);
    if (res.statusCode == 200 && body is Map && body['data'] is Map && body['data']['state'] is Map) {
      return CarromRoomState.fromJson(Map<String, dynamic>.from(body['data']['state']));
    }
    throw Exception(body is Map ? (body['message'] ?? 'Shot rejected') : 'Shot rejected');
  }

  static Future<CarromRoomState?> pauseOrResume(int roomId, {required bool pause}) async {
    final res = await http.post(Uri.parse('$_base/rooms/$roomId/${pause ? 'pause' : 'resume'}'), headers: await _headers());
    final body = jsonDecode(res.body);
    if (res.statusCode == 200 && body is Map && body['data'] is Map) {
      return CarromRoomState.fromJson(Map<String, dynamic>.from(body['data']));
    }
    return null;
  }

  static Future<CarromRoomState?> rematch(int roomId) async {
    final res = await http.post(Uri.parse('$_base/rooms/$roomId/rematch'), headers: await _headers());
    final body = jsonDecode(res.body);
    if (res.statusCode == 200 && body is Map && body['data'] is Map) {
      return CarromRoomState.fromJson(Map<String, dynamic>.from(body['data']));
    }
    return null;
  }

  static Future<void> closeRoom(int roomId) async {
    await http.post(Uri.parse('$_base/rooms/$roomId/close'), headers: await _headers());
  }
}
