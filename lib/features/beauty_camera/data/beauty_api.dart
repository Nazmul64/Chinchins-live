import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import '../../../core/constants/api_constants.dart';
import '../../auth/services/auth_api_service.dart';
import 'beauty_models.dart';

/// REST API client for /api/v1/beauty/* with local SharedPreferences persistence.
class BeautyApi {
  static const String _cacheKey = 'beauty_camera_user_settings_v1';

  static Future<Map<String, String>> _headers() async {
    final token = await AuthApiService.getToken();
    return {
      'Accept': 'application/json',
      'Content-Type': 'application/json',
      if (token != null && token.isNotEmpty) 'Authorization': 'Bearer $token',
    };
  }

  static Future<BeautySettingsModel> loadSettings() async {
    // 1. Fast local cache first
    BeautySettingsModel local = BeautySettingsModel.defaults();
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_cacheKey);
      if (raw != null && raw.isNotEmpty) {
        final decoded = jsonDecode(raw);
        if (decoded is Map<String, dynamic>) {
          local = BeautySettingsModel.fromJson(decoded);
        }
      }
    } catch (_) {}

    // 2. Sync authoritative settings from Laravel backend
    try {
      final res = await http
          .get(
            Uri.parse('${ApiConstants.baseUrl}/v1/beauty/settings'),
            headers: await _headers(),
          )
          .timeout(const Duration(seconds: 6));
      if (res.statusCode == 200) {
        final decoded = jsonDecode(res.body);
        if (decoded is Map && decoded['data'] is Map) {
          final model = BeautySettingsModel.fromJson(Map<String, dynamic>.from(decoded['data'] as Map));
          final prefs = await SharedPreferences.getInstance();
          await prefs.setString(_cacheKey, jsonEncode(model.toJson()));
          return model;
        }
      }
    } catch (_) {}

    return local;
  }

  static Future<bool> saveSettings(BeautySettingsModel settings) async {
    final payload = settings.toJson();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_cacheKey, jsonEncode(payload));
    } catch (_) {}

    try {
      final res = await http
          .put(
            Uri.parse('${ApiConstants.baseUrl}/v1/beauty/settings'),
            headers: await _headers(),
            body: jsonEncode({'settings': payload}),
          )
          .timeout(const Duration(seconds: 6));
      return res.statusCode == 200;
    } catch (_) {
      return false;
    }
  }

  static Future<BeautySettingsModel> resetSettings() async {
    final defaults = BeautySettingsModel.defaults();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_cacheKey, jsonEncode(defaults.toJson()));
    } catch (_) {}

    try {
      await http
          .post(
            Uri.parse('${ApiConstants.baseUrl}/v1/beauty/settings/reset'),
            headers: await _headers(),
          )
          .timeout(const Duration(seconds: 6));
    } catch (_) {}

    return defaults;
  }

  static Future<List<BeautyEffectItem>> fetchEffects({String? category}) async {
    try {
      final uri = Uri.parse('${ApiConstants.baseUrl}/v1/beauty/effects').replace(
        queryParameters: category != null && category.isNotEmpty ? {'category': category} : null,
      );
      final res = await http.get(uri, headers: await _headers()).timeout(const Duration(seconds: 6));
      if (res.statusCode == 200) {
        final decoded = jsonDecode(res.body);
        if (decoded is Map && decoded['data'] is List) {
          return (decoded['data'] as List)
              .whereType<Map>()
              .map((e) => BeautyEffectItem.fromJson(Map<String, dynamic>.from(e)))
              .toList();
        }
      }
    } catch (_) {}
    return [];
  }
}
