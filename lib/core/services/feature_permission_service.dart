import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import '../constants/api_constants.dart';
import '../../features/auth/services/auth_api_service.dart';

/// Admin-controlled user feature permissions (default: all disabled).
/// Never trusts stale local cache to override a revoked permission.
class FeaturePermissionService {
  FeaturePermissionService._();
  static final FeaturePermissionService instance = FeaturePermissionService._();

  final ValueNotifier<bool> cameraFilterAccessNotifier = ValueNotifier<bool>(false);
  final ValueNotifier<bool> beautyEffectsAccessNotifier = ValueNotifier<bool>(false);
  final ValueNotifier<bool> arEffectsAccessNotifier = ValueNotifier<bool>(false);

  bool get hasCameraFilterAccess => cameraFilterAccessNotifier.value;
  bool get hasBeautyEffectsAccess => beautyEffectsAccessNotifier.value;
  bool get hasArEffectsAccess => arEffectsAccessNotifier.value;

  Map<String, dynamic>? _protectedCatalog;
  Map<String, dynamic>? get protectedCatalog => _protectedCatalog;

  /// Fetch latest permissions directly from Laravel backend (GET /api/user/features).
  Future<bool> refreshPermissions() async {
    try {
      final token = await AuthApiService.getToken();
      final savedUser = await AuthApiService.getSavedUser();
      final userId = savedUser?['id']?.toString() ?? savedUser?['account_id']?.toString();

      if ((token == null || token.isEmpty) && (userId == null || userId.isEmpty)) {
        reset();
        return false;
      }

      final headers = <String, String>{
        'Accept': 'application/json',
        if (token != null && token.isNotEmpty) 'Authorization': 'Bearer $token',
        if (userId != null && userId.isNotEmpty) 'X-User-Id': userId,
      };

      final response = await http
          .get(Uri.parse(ApiConstants.userFeatures), headers: headers)
          .timeout(const Duration(seconds: 6));

      if (response.statusCode == 200) {
        final decoded = jsonDecode(response.body);
        if (decoded is Map && decoded['features'] is Map) {
          final features = decoded['features'] as Map;
          final cam = features['camera_filters'] == true;
          final beauty = features['beauty_effects'] == true || cam;
          final ar = features['ar_effects'] == true;

          cameraFilterAccessNotifier.value = cam;
          beautyEffectsAccessNotifier.value = beauty;
          arEffectsAccessNotifier.value = ar;

          if (!cam) {
            _protectedCatalog = null;
          }
          return cam;
        }
      } else if (response.statusCode == 401 || response.statusCode == 403) {
        reset();
        return false;
      }
    } catch (e) {
      debugPrint('[FeaturePermissionService] refreshPermissions error: $e');
    }
    return cameraFilterAccessNotifier.value;
  }

  /// Fetch protected filter catalog (GET /api/camera-filters).
  /// Returns null and immediately revokes local state if backend responds 403.
  Future<Map<String, dynamic>?> fetchProtectedFilterCatalog() async {
    try {
      final token = await AuthApiService.getToken();
      final savedUser = await AuthApiService.getSavedUser();
      final userId = savedUser?['id']?.toString() ?? savedUser?['account_id']?.toString();

      final headers = <String, String>{
        'Accept': 'application/json',
        if (token != null && token.isNotEmpty) 'Authorization': 'Bearer $token',
        if (userId != null && userId.isNotEmpty) 'X-User-Id': userId,
      };

      final response = await http
          .get(Uri.parse(ApiConstants.cameraFiltersCatalog), headers: headers)
          .timeout(const Duration(seconds: 6));

      if (response.statusCode == 200) {
        final decoded = jsonDecode(response.body);
        if (decoded is Map && decoded['success'] == true && decoded['data'] is Map) {
          _protectedCatalog = Map<String, dynamic>.from(decoded['data'] as Map);
          return _protectedCatalog;
        }
      } else if (response.statusCode == 403) {
        cameraFilterAccessNotifier.value = false;
        beautyEffectsAccessNotifier.value = false;
        _protectedCatalog = null;
      }
    } catch (e) {
      debugPrint('[FeaturePermissionService] fetchProtectedFilterCatalog error: $e');
    }
    return null;
  }

  void reset() {
    cameraFilterAccessNotifier.value = false;
    beautyEffectsAccessNotifier.value = false;
    arEffectsAccessNotifier.value = false;
    _protectedCatalog = null;
  }
}
