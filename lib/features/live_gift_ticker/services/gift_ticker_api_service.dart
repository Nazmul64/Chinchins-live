import 'dart:convert';
import 'dart:math';
import 'package:http/http.dart' as http;
import '../../../core/constants/api_constants.dart';
import '../../auth/services/auth_api_service.dart';
import '../models/gift_ticker_models.dart';

class GiftTickerApiService {
  static String get _v1 => '${ApiConstants.baseUrl}/v1';

  static Future<Map<String, String>> _headers() async {
    final token = await AuthApiService.getToken();
    return {
      'Accept': 'application/json',
      'Content-Type': 'application/json',
      if (token != null && token.isNotEmpty) 'Authorization': 'Bearer $token',
    };
  }

  static Future<GiftTickerSettingsModel> getSettings(String roomId) async {
    try {
      final res = await http
          .get(Uri.parse('$_v1/live-rooms/$roomId/gift-ticker-settings'), headers: await _headers())
          .timeout(const Duration(seconds: 8));
      if (res.statusCode == 200) {
        final decoded = jsonDecode(res.body);
        if (decoded is Map) {
          final raw = decoded['settings'] ?? decoded['data'];
          if (raw is Map) {
            return GiftTickerSettingsModel.fromJson(Map<String, dynamic>.from(raw));
          }
        }
      }
    } catch (_) {}
    return const GiftTickerSettingsModel();
  }

  static Future<List<GiftTickerEventModel>> getRecentEvents(String roomId, {int limit = 10}) async {
    try {
      final res = await http
          .get(Uri.parse('$_v1/live-rooms/$roomId/gift-events?limit=$limit'), headers: await _headers())
          .timeout(const Duration(seconds: 8));
      if (res.statusCode == 200) {
        final decoded = jsonDecode(res.body);
        if (decoded is Map) {
          final raw = decoded['events'] ?? decoded['data'];
          if (raw is List) {
            return raw
                .whereType<Map>()
                .map((e) => GiftTickerEventModel.fromDynamic(Map<String, dynamic>.from(e), fallbackRoomId: roomId))
                .toList();
          }
        }
      }
    } catch (_) {}
    return const [];
  }

  static Future<Map<String, dynamic>?> sendGift({
    required String roomId,
    required int giftId,
    int? receiverId,
    int quantity = 1,
    String? requestId,
    String? targetRoomId,
  }) async {
    try {
      final rid = requestId ?? 'gt_${DateTime.now().millisecondsSinceEpoch}_${Random().nextInt(999999)}';
      final res = await http
          .post(
            Uri.parse('$_v1/live-rooms/$roomId/gifts/send'),
            headers: await _headers(),
            body: jsonEncode({
              'gift_id': giftId,
              'receiver_id': ?receiverId,
              'quantity': quantity,
              'request_id': rid,
              'target_room_id': ?targetRoomId,
            }),
          )
          .timeout(const Duration(seconds: 10));
      if (res.body.isNotEmpty) {
        return Map<String, dynamic>.from(jsonDecode(res.body));
      }
    } catch (_) {}
    return null;
  }
}
