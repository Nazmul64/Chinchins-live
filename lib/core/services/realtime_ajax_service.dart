import 'dart:convert';
import 'package:http/http.dart' as http;
import '../constants/api_constants.dart';
import '../../features/auth/services/auth_api_service.dart';
import '../../features/wallet/services/wallet_api_service.dart';

/// Unified Real-Time AJAX Sync Client for 1-to-1 Calls, Live Streams & Voice/Video Party Rooms.
/// Guarantees zero-reload instant gift animations, balance sync, seat updates, and hangup/end detection.
class RealtimeAjaxService {
  static Future<Map<String, String>> _headers() async {
    final token = await AuthApiService.getToken();
    return {
      'Accept': 'application/json',
      'Cache-Control': 'no-cache',
      if (token != null && token.isNotEmpty) 'Authorization': 'Bearer $token',
    };
  }

  /// Poll 1-to-1 Call state & incoming gifts via AJAX
  static Future<Map<String, dynamic>?> pollCallSync({
    String? callId,
    String? channelName,
    String? peerId,
    int afterGiftId = 0,
  }) async {
    try {
      final params = <String, String>{
        'after_gift_id': '$afterGiftId',
        '_t': '${DateTime.now().millisecondsSinceEpoch}',
        if (callId != null && callId.isNotEmpty) 'call_id': callId,
        if (channelName != null && channelName.isNotEmpty) 'channel_name': channelName,
        if (peerId != null && peerId.isNotEmpty) 'peer_id': peerId,
      };
      final uri = Uri.parse('${ApiConstants.baseUrl}/ajax/call-sync').replace(queryParameters: params);
      final res = await http.get(uri, headers: await _headers()).timeout(const Duration(seconds: 4));
      if (res.statusCode == 200) {
        final data = jsonDecode(res.body);
        if (data is Map<String, dynamic>) {
          final myCoins = data['my_coins'];
          if (myCoins != null) {
            final parsed = int.tryParse('$myCoins');
            if (parsed != null) WalletApiService.updateCachedCoins(parsed);
          }
          return data;
        }
      }
    } catch (_) {}
    return null;
  }

  /// Poll Live Stream state, viewer count & incoming gifts via AJAX
  static Future<Map<String, dynamic>?> pollLiveSync({
    String? liveId,
    String? channelName,
    String? hostId,
    int afterGiftId = 0,
  }) async {
    try {
      final params = <String, String>{
        'after_gift_id': '$afterGiftId',
        '_t': '${DateTime.now().millisecondsSinceEpoch}',
        if (liveId != null && liveId.isNotEmpty) 'live_id': liveId,
        if (channelName != null && channelName.isNotEmpty) 'channel_name': channelName,
        if (hostId != null && hostId.isNotEmpty) 'host_id': hostId,
      };
      final uri = Uri.parse('${ApiConstants.baseUrl}/ajax/live-sync').replace(queryParameters: params);
      final res = await http.get(uri, headers: await _headers()).timeout(const Duration(seconds: 4));
      if (res.statusCode == 200) {
        final data = jsonDecode(res.body);
        if (data is Map<String, dynamic>) {
          final myCoins = data['my_coins'];
          if (myCoins != null) {
            final parsed = int.tryParse('$myCoins');
            if (parsed != null) WalletApiService.updateCachedCoins(parsed);
          }
          return data;
        }
      }
    } catch (_) {}
    return null;
  }

  /// Poll Voice/Video Party Room state, seats, viewer count & incoming gifts via AJAX
  static Future<Map<String, dynamic>?> pollPartySync({
    required String roomId,
    String? hostId,
    int afterGiftId = 0,
  }) async {
    try {
      final params = <String, String>{
        'room_id': roomId,
        'after_gift_id': '$afterGiftId',
        '_t': '${DateTime.now().millisecondsSinceEpoch}',
        if (hostId != null && hostId.isNotEmpty) 'host_id': hostId,
      };
      final uri = Uri.parse('${ApiConstants.baseUrl}/ajax/party-sync').replace(queryParameters: params);
      final res = await http.get(uri, headers: await _headers()).timeout(const Duration(seconds: 4));
      if (res.statusCode == 200) {
        final data = jsonDecode(res.body);
        if (data is Map<String, dynamic>) {
          final myCoins = data['my_coins'];
          if (myCoins != null) {
            final parsed = int.tryParse('$myCoins');
            if (parsed != null) WalletApiService.updateCachedCoins(parsed);
          }
          return data;
        }
      }
    } catch (_) {}
    return null;
  }
}
