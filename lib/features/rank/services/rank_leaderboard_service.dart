import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import '../../../core/constants/api_constants.dart';
import '../../../core/services/fast_api_client.dart';
import '../../auth/services/auth_api_service.dart';

class RankLeaderboardService {
  static const String _cachePrefix = 'leaderboard_v2_';

  static Future<Map<String, String>> _getHeaders() async {
    final token = await AuthApiService.getToken();
    return {
      'Accept': 'application/json',
      'Content-Type': 'application/json',
      if (token != null && token.isNotEmpty) 'Authorization': 'Bearer $token',
    };
  }

  /// Synchronous RAM/Disk cache lookup for instant tab switching
  static Map<String, dynamic>? getCachedLeaderboardSync(String category, String period) {
    try {
      final cacheKey = '$_cachePrefix${category.toLowerCase()}_${period.toLowerCase()}_p1';
      final cached = FastApiClient.getCachedSync(cacheKey);
      if (cached is Map<String, dynamic>) {
        return cached;
      }
    } catch (_) {}
    return null;
  }

  /// GET /api/leaderboard?category=svip|rich|charm&period=daily|weekly|monthly&page=1
  static Future<Map<String, dynamic>> fetchLeaderboard({
    required String category,
    required String period,
    int page = 1,
    int limit = 50,
    String? userId,
  }) async {
    final cat = category.toLowerCase();
    final per = period.toLowerCase();
    final cacheKey = '$_cachePrefix${cat}_${per}_p$page';

    try {
      final headers = await _getHeaders();
      final uri = Uri.parse('${ApiConstants.baseUrl}/leaderboard').replace(queryParameters: {
        'category': cat,
        'period': per,
        'page': '$page',
        'limit': '$limit',
        if (userId != null && userId.isNotEmpty) 'user_id': userId,
      });

      final response = await http.get(uri, headers: headers).timeout(const Duration(seconds: 10));
      if (response.statusCode == 200) {
        final decoded = jsonDecode(response.body);
        if (decoded is Map<String, dynamic> && (decoded['status'] == true || decoded['success'] == true)) {
          if (page == 1) {
            await FastApiClient.putCache(cacheKey, decoded);
          }
          return decoded;
        }
      }
    } catch (e) {
      debugPrint('[RankLeaderboardService] fetchLeaderboard error: $e');
    }

    if (page == 1) {
      final cached = getCachedLeaderboardSync(cat, per);
      if (cached != null) return cached;
    }

    return {
      'status': true,
      'category': cat,
      'period': per,
      'score_unit': cat == 'svip' ? 'SVIP Points' : 'Diamonds',
      'countdown': 0,
      'meta': {
        'category': cat,
        'period': per,
        'period_label': per == 'weekly' ? 'This Week' : (per == 'monthly' ? 'This Month' : 'Today'),
        'countdown_seconds': 0,
        'has_more': false,
      },
      'my_rank': {
        'is_ranked': false,
        'is_rank_one': false,
        'rank': null,
        'score': 0,
        'distance': 0,
        'label': 'Distance from rank 1: 0 ${cat == 'svip' ? 'SVIP Points' : 'Diamonds'}',
      },
      'leaderboard': <dynamic>[],
      'rankings': <dynamic>[],
    };
  }

  /// GET /api/leaderboard/rewards
  static Future<Map<String, dynamic>> fetchRewards({String? category, String? period}) async {
    try {
      final headers = await _getHeaders();
      final qp = <String, String>{};
      if (category != null) qp['category'] = category.toLowerCase();
      if (period != null) qp['period'] = period.toLowerCase();
      final uri = Uri.parse('${ApiConstants.baseUrl}/leaderboard/rewards').replace(queryParameters: qp.isEmpty ? null : qp);
      final res = await http.get(uri, headers: headers).timeout(const Duration(seconds: 10));
      if (res.statusCode == 200) {
        final decoded = jsonDecode(res.body);
        if (decoded is Map<String, dynamic>) return decoded;
      }
    } catch (e) {
      debugPrint('[RankLeaderboardService] fetchRewards error: $e');
    }
    return {'status': false, 'rewards': [], 'claimable_results': [], 'claim_history': []};
  }

  /// GET /api/leaderboard/history
  static Future<Map<String, dynamic>> fetchHistory({String? category, String? period, bool mine = false}) async {
    try {
      final headers = await _getHeaders();
      final qp = <String, String>{if (mine) 'mine': '1'};
      if (category != null) qp['category'] = category.toLowerCase();
      if (period != null) qp['period'] = period.toLowerCase();
      final uri = Uri.parse('${ApiConstants.baseUrl}/leaderboard/history').replace(queryParameters: qp.isEmpty ? null : qp);
      final res = await http.get(uri, headers: headers).timeout(const Duration(seconds: 10));
      if (res.statusCode == 200) {
        final decoded = jsonDecode(res.body);
        if (decoded is Map<String, dynamic>) return decoded;
      }
    } catch (e) {
      debugPrint('[RankLeaderboardService] fetchHistory error: $e');
    }
    return {'status': false, 'history': []};
  }

  /// POST /api/leaderboard/claim
  static Future<Map<String, dynamic>> claimReward(int resultId) async {
    try {
      final headers = await _getHeaders();
      final res = await http
          .post(
            Uri.parse('${ApiConstants.baseUrl}/leaderboard/claim'),
            headers: headers,
            body: jsonEncode({'result_id': resultId}),
          )
          .timeout(const Duration(seconds: 10));
      final decoded = jsonDecode(res.body);
      if (decoded is Map<String, dynamic>) {
        return decoded;
      }
    } catch (e) {
      debugPrint('[RankLeaderboardService] claimReward error: $e');
    }
    return {'status': false, 'message': 'Failed to claim reward'};
  }

  /// GET /api/svip/packages
  static Future<List<Map<String, dynamic>>> fetchSvipPackages() async {
    try {
      final headers = await _getHeaders();
      final res = await http
          .get(Uri.parse('${ApiConstants.baseUrl}/svip/packages'), headers: headers)
          .timeout(const Duration(seconds: 10));
      if (res.statusCode == 200) {
        final decoded = jsonDecode(res.body);
        if (decoded is Map && decoded['packages'] is List) {
          return List<Map<String, dynamic>>.from(decoded['packages']);
        }
      }
    } catch (e) {
      debugPrint('[RankLeaderboardService] fetchSvipPackages error: $e');
    }
    return [];
  }

  /// GET /api/svip/my-membership
  static Future<Map<String, dynamic>> fetchMySvipMembership() async {
    try {
      final headers = await _getHeaders();
      final res = await http
          .get(Uri.parse('${ApiConstants.baseUrl}/svip/my-membership'), headers: headers)
          .timeout(const Duration(seconds: 10));
      if (res.statusCode == 200) {
        final decoded = jsonDecode(res.body);
        if (decoded is Map<String, dynamic>) return decoded;
      }
    } catch (e) {
      debugPrint('[RankLeaderboardService] fetchMySvipMembership error: $e');
    }
    return {'status': false, 'is_active': false, 'svip_level': 0};
  }

  /// POST /api/svip/purchase
  static Future<Map<String, dynamic>> purchaseSvipPackage(int packageId) async {
    try {
      final headers = await _getHeaders();
      final res = await http
          .post(
            Uri.parse('${ApiConstants.baseUrl}/svip/purchase'),
            headers: headers,
            body: jsonEncode({'package_id': packageId}),
          )
          .timeout(const Duration(seconds: 10));
      final decoded = jsonDecode(res.body);
      if (decoded is Map<String, dynamic>) return decoded;
    } catch (e) {
      debugPrint('[RankLeaderboardService] purchaseSvipPackage error: $e');
    }
    return {'status': false, 'message': 'Unable to complete SVIP purchase'};
  }

  /// GET /api/svip/overview — Current SVIP0-8 Membership, Monthly Points Progress & All Levels
  static Future<Map<String, dynamic>> fetchSvipOverview() async {
    try {
      final headers = await _getHeaders();
      final res = await http
          .get(Uri.parse('${ApiConstants.baseUrl}/svip/overview'), headers: headers)
          .timeout(const Duration(seconds: 10));
      if (res.statusCode == 200) {
        final decoded = jsonDecode(res.body);
        if (decoded is Map<String, dynamic>) return decoded;
      }
      // Fallback to public /svip/levels if unauthenticated
      final pubRes = await http
          .get(Uri.parse('${ApiConstants.baseUrl}/svip/levels'), headers: headers)
          .timeout(const Duration(seconds: 10));
      if (pubRes.statusCode == 200) {
        final decoded = jsonDecode(pubRes.body);
        if (decoded is Map<String, dynamic>) {
          return {
            'status': true,
            'current_level_number': 0,
            'current_level_name': 'SVIP0',
            'current_tier_label': 'Free Member',
            'is_active': false,
            'days_remaining': 0,
            'monthly_progress': {
              'current_points': 0,
              'target_points': 400,
              'remaining_points': 400,
              'progress_ratio': 0.0,
              'next_level_name': 'SVIP1',
              'earn_rule_text': 'Earn 1 Point per 1,000 Diamonds',
            },
            'levels': decoded['levels'] ?? [],
          };
        }
      }
    } catch (e) {
      debugPrint('[RankLeaderboardService] fetchSvipOverview error: $e');
    }
    return {'status': false, 'levels': []};
  }

  /// GET /api/svip/history
  static Future<List<dynamic>> fetchSvipHistory() async {
    try {
      final headers = await _getHeaders();
      final res = await http
          .get(Uri.parse('${ApiConstants.baseUrl}/svip/history'), headers: headers)
          .timeout(const Duration(seconds: 10));
      if (res.statusCode == 200) {
        final decoded = jsonDecode(res.body);
        if (decoded is Map && decoded['history'] is List) return decoded['history'] as List;
      }
    } catch (_) {}
    return [];
  }

  /// POST /api/svip/upgrade
  static Future<Map<String, dynamic>> upgradeSvipLevel(int levelId, {String mode = 'auto'}) async {
    try {
      final headers = await _getHeaders();
      final res = await http
          .post(
            Uri.parse('${ApiConstants.baseUrl}/svip/upgrade'),
            headers: headers,
            body: jsonEncode({'level_id': levelId, 'mode': mode}),
          )
          .timeout(const Duration(seconds: 10));
      final decoded = jsonDecode(res.body);
      if (decoded is Map<String, dynamic>) return decoded;
    } catch (e) {
      debugPrint('[RankLeaderboardService] upgradeSvipLevel error: $e');
    }
    return {'status': false, 'message': 'Upgrade failed'};
  }

  /// POST /api/svip/renew
  static Future<Map<String, dynamic>> renewSvipMembership() async {
    try {
      final headers = await _getHeaders();
      final res = await http
          .post(Uri.parse('${ApiConstants.baseUrl}/svip/renew'), headers: headers)
          .timeout(const Duration(seconds: 10));
      final decoded = jsonDecode(res.body);
      if (decoded is Map<String, dynamic>) return decoded;
    } catch (e) {
      debugPrint('[RankLeaderboardService] renewSvipMembership error: $e');
    }
    return {'status': false, 'message': 'Renewal failed'};
  }

  /// GET /api/svip/shop — SVIP Points Shop items, available points & redemption history
  static Future<Map<String, dynamic>> fetchSvipShop({String? category}) async {
    try {
      final headers = await _getHeaders();
      final qp = <String, String>{};
      if (category != null && category.isNotEmpty && category != 'all') {
        qp['category'] = category.toLowerCase();
      }
      final uri = Uri.parse('${ApiConstants.baseUrl}/svip/shop')
          .replace(queryParameters: qp.isEmpty ? null : qp);
      final res = await http.get(uri, headers: headers).timeout(const Duration(seconds: 10));
      if (res.statusCode == 200) {
        final decoded = jsonDecode(res.body);
        if (decoded is Map<String, dynamic>) return decoded;
      }
    } catch (e) {
      debugPrint('[RankLeaderboardService] fetchSvipShop error: $e');
    }
    return {
      'status': false,
      'available_points': 0,
      'current_level_number': 0,
      'items': <dynamic>[],
      'redemptions': <dynamic>[],
    };
  }

  /// POST /api/svip/shop/redeem — Redeem an SVIP Points Shop item
  static Future<Map<String, dynamic>> redeemSvipShopItem(int itemId) async {
    try {
      final headers = await _getHeaders();
      final res = await http
          .post(
            Uri.parse('${ApiConstants.baseUrl}/svip/shop/redeem'),
            headers: headers,
            body: jsonEncode({'item_id': itemId}),
          )
          .timeout(const Duration(seconds: 10));
      final decoded = jsonDecode(res.body);
      if (decoded is Map<String, dynamic>) return decoded;
    } catch (e) {
      debugPrint('[RankLeaderboardService] redeemSvipShopItem error: $e');
    }
    return {'status': false, 'message': 'Redemption failed'};
  }
}
