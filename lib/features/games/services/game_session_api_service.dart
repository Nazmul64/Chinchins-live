import 'dart:convert';
import 'package:http/http.dart' as http;
import '../../../core/constants/api_constants.dart';
import '../../auth/services/auth_api_service.dart';

class GameSessionApiService {
  static Future<Map<String, String>> _headers() async {
    final token = await AuthApiService.getToken();
    return {
      'Accept': 'application/json',
      'Content-Type': 'application/json',
      if (token != null && token.isNotEmpty) 'Authorization': 'Bearer $token',
    };
  }

  static Future<List<Map<String, dynamic>>> fetchGames({
    bool inLive = false,
    String? category,
    String? search,
  }) async {
    final params = <String, String>{};
    if (inLive) params['in_live'] = '1';
    if (category != null && category.isNotEmpty && category != 'all') {
      params['category'] = category;
    }
    if (search != null && search.trim().isNotEmpty) {
      params['search'] = search.trim();
    }
    final uri = Uri.parse(ApiConstants.games).replace(
      queryParameters: params.isEmpty ? null : params,
    );
    final res = await http.get(uri, headers: await _headers()).timeout(const Duration(seconds: 10));
    if (res.statusCode == 200) {
      final decoded = jsonDecode(res.body);
      if (decoded is Map && decoded['data'] is List) {
        return List<Map<String, dynamic>>.from(
          decoded['data'].map((e) => Map<String, dynamic>.from(e)),
        );
      }
    }
    return [];
  }

  static Future<List<Map<String, dynamic>>> fetchFeaturedGames() async {
    final res = await http
        .get(Uri.parse(ApiConstants.gamesFeatured), headers: await _headers())
        .timeout(const Duration(seconds: 10));
    if (res.statusCode == 200) {
      final decoded = jsonDecode(res.body);
      if (decoded is Map && decoded['data'] is List) {
        return List<Map<String, dynamic>>.from(
          decoded['data'].map((e) => Map<String, dynamic>.from(e)),
        );
      }
    }
    return [];
  }

  static Future<List<Map<String, dynamic>>> fetchCategories() async {
    final res = await http
        .get(Uri.parse(ApiConstants.gamesCategories), headers: await _headers())
        .timeout(const Duration(seconds: 10));
    if (res.statusCode == 200) {
      final decoded = jsonDecode(res.body);
      if (decoded is Map && decoded['data'] is List) {
        return List<Map<String, dynamic>>.from(
          decoded['data'].map((e) => Map<String, dynamic>.from(e)),
        );
      }
    }
    return [];
  }

  static Future<List<Map<String, dynamic>>> fetchRecentGames() async {
    final res = await http
        .get(Uri.parse(ApiConstants.gamesRecent), headers: await _headers())
        .timeout(const Duration(seconds: 10));
    if (res.statusCode == 200) {
      final decoded = jsonDecode(res.body);
      if (decoded is Map && decoded['data'] is List) {
        return List<Map<String, dynamic>>.from(
          decoded['data'].map((e) => Map<String, dynamic>.from(e)),
        );
      }
    }
    return [];
  }

  static Future<Map<String, dynamic>?> fetchMyXp() async {
    try {
      final res = await http
          .get(Uri.parse(ApiConstants.gamesMyXp), headers: await _headers())
          .timeout(const Duration(seconds: 8));
      if (res.statusCode == 200) {
        final decoded = jsonDecode(res.body);
        if (decoded is Map && decoded['data'] is Map) {
          return Map<String, dynamic>.from(decoded['data']);
        }
      }
    } catch (_) {}
    return null;
  }

  static Future<List<Map<String, dynamic>>> fetchLeaderboard() async {
    try {
      final res = await http
          .get(Uri.parse(ApiConstants.gamesLeaderboard), headers: await _headers())
          .timeout(const Duration(seconds: 8));
      if (res.statusCode == 200) {
        final decoded = jsonDecode(res.body);
        if (decoded is Map && decoded['data'] is List) {
          return List<Map<String, dynamic>>.from(
            decoded['data'].map((e) => Map<String, dynamic>.from(e)),
          );
        }
      }
    } catch (_) {}
    return [];
  }

  static Future<Map<String, dynamic>?> launchGame(
    String gameIdOrSlug, {
    bool inLive = false,
    String? liveRoomId,
    String gameplayMode = 'solo',
  }) async {
    final res = await http
        .post(
          Uri.parse(ApiConstants.gameLaunch(gameIdOrSlug)),
          headers: await _headers(),
          body: jsonEncode({
            'in_live': inLive,
            if (liveRoomId != null) 'live_room_id': liveRoomId,
            'gameplay_mode': gameplayMode,
          }),
        )
        .timeout(const Duration(seconds: 10));
    final decoded = jsonDecode(res.body);
    if (decoded is Map<String, dynamic>) return decoded;
    return null;
  }

  static Future<Map<String, dynamic>?> fetchLiveRoomGames(String roomId) async {
    final res = await http
        .get(Uri.parse(ApiConstants.liveRoomGames(roomId)), headers: await _headers())
        .timeout(const Duration(seconds: 10));
    if (res.statusCode == 200) {
      final decoded = jsonDecode(res.body);
      if (decoded is Map<String, dynamic>) return decoded;
    }
    return null;
  }

  static Future<Map<String, dynamic>?> startLiveRoomSession({
    required String roomId,
    required int gameId,
    String gameplayMode = 'shared_session',
  }) async {
    final res = await http
        .post(
          Uri.parse(ApiConstants.liveRoomGameStart(roomId)),
          headers: await _headers(),
          body: jsonEncode({
            'game_id': gameId,
            'gameplay_mode': gameplayMode,
          }),
        )
        .timeout(const Duration(seconds: 10));
    final decoded = jsonDecode(res.body);
    if (decoded is Map<String, dynamic>) return decoded;
    return null;
  }

  static Future<Map<String, dynamic>?> joinSession(String sessionUid, {String role = 'player'}) async {
    final res = await http
        .post(
          Uri.parse(ApiConstants.gameSessionJoin(sessionUid)),
          headers: await _headers(),
          body: jsonEncode({'role': role}),
        )
        .timeout(const Duration(seconds: 10));
    final decoded = jsonDecode(res.body);
    if (decoded is Map<String, dynamic>) return decoded;
    return null;
  }

  static Future<void> leaveSession(String sessionUid) async {
    try {
      await http
          .post(Uri.parse(ApiConstants.gameSessionLeave(sessionUid)), headers: await _headers())
          .timeout(const Duration(seconds: 6));
    } catch (_) {}
  }

  static Future<Map<String, dynamic>?> completeSession(
    String sessionUid, {
    int? winnerUserId,
    String summary = 'Game completed!',
  }) async {
    final res = await http
        .post(
          Uri.parse(ApiConstants.gameSessionComplete(sessionUid)),
          headers: await _headers(),
          body: jsonEncode({
            if (winnerUserId != null) 'winner_user_id': winnerUserId,
            'summary': summary,
          }),
        )
        .timeout(const Duration(seconds: 10));
    final decoded = jsonDecode(res.body);
    if (decoded is Map<String, dynamic>) return decoded;
    return null;
  }

  static Future<void> pushSessionState(String sessionUid, Map<String, dynamic> state) async {
    try {
      await http
          .post(
            Uri.parse(ApiConstants.gameSessionState(sessionUid)),
            headers: await _headers(),
            body: jsonEncode({'state': state}),
          )
          .timeout(const Duration(seconds: 6));
    } catch (_) {}
  }
}
