import 'dart:convert';
import 'package:http/http.dart' as http;
import '../../../core/constants/api_constants.dart';
import '../../../core/utils/app_logger.dart';
import '../../auth/services/auth_api_service.dart';
import '../models/random_discovery_user.dart';

class RandomDiscoveryApiService {
  static Future<Map<String, String>> _authHeaders() async {
    final token = await AuthApiService.getToken();
    return {
      'Accept': 'application/json',
      'Content-Type': 'application/json',
      if (token != null && token.isNotEmpty) 'Authorization': 'Bearer $token',
    };
  }

  /// GET /api/random-users or GET /api/random-users/refresh
  static Future<RandomDiscoveryPageResult> fetchAvailableUsers({
    int page = 1,
    int? perPage,
    int? seed,
    String filter = 'all',
    String? country,
    String? gender,
    String? search,
    bool refresh = false,
  }) async {
    try {
      final headers = await _authHeaders();
      final params = <String, String>{
        'page': '$page',
        'filter': filter,
        if (perPage != null) 'per_page': '$perPage',
        if (seed != null && !refresh) 'seed': '$seed',
        if (country != null && country.isNotEmpty && country != 'All') 'country': country,
        if (gender != null && gender.isNotEmpty && gender != 'all') 'gender': gender,
        if (search != null && search.trim().isNotEmpty) 'search': search.trim(),
      };

      final base = refresh ? ApiConstants.randomUsersRefresh : ApiConstants.randomUsers;
      final uri = Uri.parse(base).replace(queryParameters: params);

      final response = await http.get(uri, headers: headers).timeout(const Duration(seconds: 12));
      final decoded = jsonDecode(response.body);

      if (response.statusCode == 200 && decoded is Map && decoded['status'] == true) {
        final data = decoded['data'] is Map ? Map<String, dynamic>.from(decoded['data']) : <String, dynamic>{};
        final rawUsers = data['users'] is List ? data['users'] as List : [];
        final users = rawUsers
            .whereType<Map>()
            .map((e) => RandomDiscoveryUser.fromJson(Map<String, dynamic>.from(e)))
            .toList();

        final pagination = data['pagination'] is Map
            ? Map<String, dynamic>.from(data['pagination'])
            : <String, dynamic>{};

        final countries = <String>[];
        if (data['available_countries'] is List) {
          for (final c in data['available_countries'] as List) {
            if (c != null && c.toString().trim().isNotEmpty) {
              countries.add(c.toString().trim());
            }
          }
        }

        return RandomDiscoveryPageResult(
          users: users,
          onlineCount: (data['online_count'] is int)
              ? data['online_count'] as int
              : int.tryParse('${data['online_count'] ?? users.length}') ?? users.length,
          availableCount: (data['available_count'] is int)
              ? data['available_count'] as int
              : int.tryParse('${data['available_count'] ?? users.length}') ?? users.length,
          seed: (data['seed'] is int) ? data['seed'] as int : int.tryParse('${data['seed'] ?? 0}') ?? 0,
          currentPage: (pagination['current_page'] is int) ? pagination['current_page'] as int : page,
          perPage: (pagination['per_page'] is int) ? pagination['per_page'] as int : (perPage ?? 20),
          total: (pagination['total'] is int) ? pagination['total'] as int : users.length,
          hasMore: pagination['has_more'] == true,
          availableCountries: countries,
          config: RandomDiscoveryConfig.fromJson(
            data['config'] is Map ? Map<String, dynamic>.from(data['config']) : null,
          ),
        );
      }

      return RandomDiscoveryPageResult(
        errorMessage: decoded is Map ? decoded['message']?.toString() : 'Failed to load available users.',
      );
    } catch (e, st) {
      AppLogger.error('RandomDiscoveryFetchError', e, st);
      return const RandomDiscoveryPageResult(
        errorMessage: 'Unable to connect. Pull down to retry.',
      );
    }
  }

  /// GET /api/random-users/profile/{id}
  static Future<RandomDiscoveryUser?> fetchUserProfile(dynamic userId) async {
    try {
      final headers = await _authHeaders();
      final uri = Uri.parse(ApiConstants.randomUserProfile(userId));
      final response = await http.get(uri, headers: headers).timeout(const Duration(seconds: 10));
      final decoded = jsonDecode(response.body);
      if (response.statusCode == 200 && decoded is Map && decoded['status'] == true && decoded['data'] is Map) {
        return RandomDiscoveryUser.fromJson(Map<String, dynamic>.from(decoded['data']));
      }
    } catch (e, st) {
      AppLogger.error('RandomUserProfileError', e, st);
    }
    return null;
  }

  /// GET /api/user/availability
  static Future<String> getMyAvailability() async {
    try {
      final headers = await _authHeaders();
      final response = await http
          .get(Uri.parse(ApiConstants.userAvailability), headers: headers)
          .timeout(const Duration(seconds: 8));
      final decoded = jsonDecode(response.body);
      if (response.statusCode == 200 && decoded is Map && decoded['data'] is Map) {
        return (decoded['data']['availability'] ?? 'available').toString();
      }
    } catch (_) {}
    return 'available';
  }

  /// POST /api/user/availability (available, busy, dnd, offline)
  static Future<bool> updateMyAvailability(String availability, {bool? isOnline}) async {
    try {
      final headers = await _authHeaders();
      final body = <String, dynamic>{
        'availability': availability,
        if (isOnline != null) 'is_online': isOnline,
      };
      final response = await http
          .post(Uri.parse(ApiConstants.userAvailability), headers: headers, body: jsonEncode(body))
          .timeout(const Duration(seconds: 8));
      final decoded = jsonDecode(response.body);
      return response.statusCode == 200 && decoded is Map && decoded['status'] == true;
    } catch (e, st) {
      AppLogger.error('UpdateAvailabilityError', e, st);
      return false;
    }
  }

  /// POST /api/call/request
  static Future<Map<String, dynamic>> sendCallRequest({
    required dynamic receiverId,
    String callType = 'video',
  }) async {
    try {
      final headers = await _authHeaders();
      final response = await http
          .post(
            Uri.parse(ApiConstants.callRequest),
            headers: headers,
            body: jsonEncode({
              'receiver_id': receiverId,
              'call_type': callType,
            }),
          )
          .timeout(const Duration(seconds: 12));

      final decoded = jsonDecode(response.body);
      if (decoded is Map) {
        return Map<String, dynamic>.from(decoded);
      }
      return {'status': false, 'message': 'Invalid server response'};
    } catch (e, st) {
      AppLogger.error('SendCallRequestError', e, st);
      return {'status': false, 'message': 'Network error. Please try again.'};
    }
  }

  /// GET /api/call/request-status/{id}
  static Future<Map<String, dynamic>?> getCallRequestStatus(int requestId) async {
    try {
      final headers = await _authHeaders();
      final response = await http
          .get(Uri.parse(ApiConstants.callRequestStatus(requestId)), headers: headers)
          .timeout(const Duration(seconds: 8));
      final decoded = jsonDecode(response.body);
      if (response.statusCode == 200 && decoded is Map && decoded['data'] is Map) {
        return Map<String, dynamic>.from(decoded['data']);
      }
    } catch (_) {}
    return null;
  }

  /// POST /api/call/accept/{id}
  static Future<Map<String, dynamic>?> acceptCallRequest(int requestId) async {
    try {
      final headers = await _authHeaders();
      final response = await http
          .post(Uri.parse(ApiConstants.callRequestAccept(requestId)), headers: headers)
          .timeout(const Duration(seconds: 10));
      final decoded = jsonDecode(response.body);
      if (decoded is Map) {
        return Map<String, dynamic>.from(decoded);
      }
    } catch (e, st) {
      AppLogger.error('AcceptCallRequestError', e, st);
    }
    return null;
  }

  /// POST /api/call/reject/{id}
  static Future<bool> rejectCallRequest(int requestId) async {
    try {
      final headers = await _authHeaders();
      final response = await http
          .post(Uri.parse(ApiConstants.callRequestReject(requestId)), headers: headers)
          .timeout(const Duration(seconds: 8));
      return response.statusCode == 200;
    } catch (_) {
      return false;
    }
  }

  /// POST /api/call/cancel/{id}
  static Future<bool> cancelCallRequest(int requestId) async {
    try {
      final headers = await _authHeaders();
      final response = await http
          .post(Uri.parse(ApiConstants.callRequestCancel(requestId)), headers: headers)
          .timeout(const Duration(seconds: 8));
      return response.statusCode == 200;
    } catch (_) {
      return false;
    }
  }

  /// POST /api/call/end/{id}
  static Future<bool> endCallRequest(int requestId, {String reason = 'completed'}) async {
    try {
      final headers = await _authHeaders();
      final response = await http
          .post(
            Uri.parse(ApiConstants.callRequestEnd(requestId)),
            headers: headers,
            body: jsonEncode({'reason': reason}),
          )
          .timeout(const Duration(seconds: 8));
      return response.statusCode == 200;
    } catch (_) {
      return false;
    }
  }

  /// GET /api/call/requests/history
  static Future<List<Map<String, dynamic>>> fetchCallHistory({int page = 1}) async {
    try {
      final headers = await _authHeaders();
      final uri = Uri.parse(ApiConstants.callRequestHistory).replace(queryParameters: {'page': '$page'});
      final response = await http.get(uri, headers: headers).timeout(const Duration(seconds: 10));
      final decoded = jsonDecode(response.body);
      if (response.statusCode == 200 && decoded is Map && decoded['data'] is List) {
        return (decoded['data'] as List)
            .whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .toList();
      }
    } catch (e, st) {
      AppLogger.error('FetchCallRequestHistoryError', e, st);
    }
    return [];
  }

  /// POST /api/user/follow
  static Future<bool> followUser(int userId) async {
    try {
      final headers = await _authHeaders();
      final response = await http
          .post(
            Uri.parse(ApiConstants.userFollow),
            headers: headers,
            body: jsonEncode({'user_id': userId, 'following_id': userId}),
          )
          .timeout(const Duration(seconds: 8));
      return response.statusCode == 200 || response.statusCode == 201;
    } catch (_) {
      return false;
    }
  }

  /// POST /api/profile/{id}/like
  static Future<bool> likeUser(int userId) async {
    try {
      final headers = await _authHeaders();
      final response = await http
          .post(Uri.parse(ApiConstants.profileLike(userId)), headers: headers)
          .timeout(const Duration(seconds: 8));
      return response.statusCode == 200 || response.statusCode == 201;
    } catch (_) {
      return false;
    }
  }

  /// POST /api/user/unfollow
  static Future<bool> unfollowUser(int userId) async {
    try {
      final headers = await _authHeaders();
      final response = await http
          .post(
            Uri.parse(ApiConstants.userUnfollow),
            headers: headers,
            body: jsonEncode({'user_id': userId, 'following_id': userId}),
          )
          .timeout(const Duration(seconds: 8));
      return response.statusCode == 200;
    } catch (_) {
      return false;
    }
  }
}
