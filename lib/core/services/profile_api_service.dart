import 'dart:convert';
import 'dart:async';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:image_picker/image_picker.dart';
import '../constants/api_constants.dart';
import '../models/model_profile.dart';
import 'fast_api_client.dart';
import 'hive_cache_service.dart';
import '../../features/auth/services/auth_api_service.dart';

class ProfileApiService {
  static List<ModelProfile> _inMemoryHomeCache = [];

  /// Safely parse JSON from raw HTTP body without throwing FormatException on HTML error pages
  static dynamic _safeJsonDecode(String body) {
    try {
      return jsonDecode(body);
    } catch (_) {
      return null;
    }
  }

  /// Get In-Memory / Hive Home Feed immediately (0.00ms synchronous)
  static List<ModelProfile> getCachedHomeFeed() {
    if (_inMemoryHomeCache.isNotEmpty) {
      return _inMemoryHomeCache;
    }
    // 1. Check Hive Storage (0.00ms)
    final hiveFeed = HiveCacheService.getCachedHomeFeed();
    if (hiveFeed.isNotEmpty) {
      final list = _parseUserList(hiveFeed);
      if (list.isNotEmpty) {
        _inMemoryHomeCache = list;
        return list;
      }
    }
    // 2. Check FastApiClient memory / disk cache
    final cached = FastApiClient.getCachedSync(ApiConstants.homeFeed);
    if (cached != null) {
      final list = _parseUserList(cached);
      if (list.isNotEmpty) {
        _inMemoryHomeCache = list;
        return list;
      }
    }
    return [];
  }

  /// Returns empty list — no fake dummy users in production.
  /// The UI will show LivUEmptyStateCard while real API data loads in background.
  static List<ModelProfile> getFallbackProfiles() {
    return [];
  }

  /// Fetch active Relationship Goals from backend (with built-in fallback)
  static Future<List<Map<String, dynamic>>> getRelationshipGoals() async {
    const fallback = <Map<String, dynamic>>[
      {'id': 1, 'icon': '🎯', 'title': 'Activity Partner', 'description': 'Want someone to share hobbies, adventures, and fun experiences with.'},
      {'id': 2, 'icon': '🔥', 'title': 'Friends with Benefits', 'description': 'Looking for a discreet connection with chemistry — no strings attached.'},
      {'id': 3, 'icon': '🤝', 'title': 'Friendship First', 'description': 'Want to start with a meaningful friendship and see what happens.'},
      {'id': 4, 'icon': '🧭', 'title': 'Open to Explore', 'description': 'Not sure yet — open to exploring and seeing where things go.'},
      {'id': 5, 'icon': '💍', 'title': 'Serious Relationship', 'description': 'Looking to build a deep, committed relationship that lasts long-term.'},
      {'id': 6, 'icon': '🎉', 'title': 'Casual Dating', 'description': 'Open to fun and lighthearted dates without serious expectations.'},
      {'id': 7, 'icon': '❤️', 'title': 'Life Partner', 'description': 'Searching for someone to grow old with — marriage and beyond.'},
    ];
    try {
      final token = await AuthApiService.getToken();
      final res = await http.get(
        Uri.parse('${ApiConstants.baseUrl}/relationship-goals'),
        headers: {
          'Accept': 'application/json',
          if (token != null && token.isNotEmpty) 'Authorization': 'Bearer $token',
        },
      ).timeout(const Duration(seconds: 6));
      if (res.statusCode == 200) {
        final decoded = _safeJsonDecode(res.body);
        final list = (decoded is Map) ? (decoded['data'] ?? decoded['goals']) : decoded;
        if (list is List && list.isNotEmpty) {
          return list.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
        }
      }
    } catch (_) {}
    return fallback;
  }

  /// Helper to parse user list from various backend JSON formats
  static List<ModelProfile> _parseUserList(dynamic data) {
    if (data == null) return [];
    List? userList;
    if (data is List) {
      userList = data;
    } else if (data is Map) {
      if (data['data'] is List) {
        userList = data['data'] as List;
      } else if (data['data'] is Map) {
        final d = data['data'] as Map;
        if (d['users'] is List && (d['users'] as List).isNotEmpty) {
          userList = d['users'] as List;
        } else if (d['streamers'] is List && (d['streamers'] as List).isNotEmpty) {
          userList = d['streamers'] as List;
        } else if (d['hosts'] is List && (d['hosts'] as List).isNotEmpty) {
          userList = d['hosts'] as List;
        } else if (d['data'] is List) {
          userList = d['data'] as List;
        }
      } else if (data['users'] is List) {
        userList = data['users'] as List;
      } else if (data['streamers'] is List) {
        userList = data['streamers'] as List;
      } else if (data['hosts'] is List) {
        userList = data['hosts'] as List;
      }
    }

    if (userList != null) {
      final parsed = <ModelProfile>[];
      for (final item in userList) {
        if (item is Map) {
          try {
            final map = Map<String, dynamic>.from(item);
            final profile = ModelProfile.fromJson(map);

            final name = profile.name.trim().toLowerCase();
            final firstName = (profile.firstName ?? '').trim().toLowerCase();
            final lastName = (profile.lastName ?? '').trim().toLowerCase();
            final email = (profile.email ?? '').trim().toLowerCase();
            final accountId = profile.accountId.trim();

            // Exclude only the system admin account
            if (name == 'admin' ||
                name.contains('administrator') ||
                firstName == 'admin' ||
                lastName == 'admin' ||
                accountId == '1000000001' ||
                email.startsWith('admin@') ||
                email.contains('admin@')) {
              continue;
            }
            parsed.add(profile);
          } catch (e) {
            debugPrint('Error parsing streamer profile: $e');
          }
        }
      }

      // Overwrite local memory and Hive box with fresh server data
      _inMemoryHomeCache = parsed;
      HiveCacheService.saveHomeFeed(parsed.map((p) => p.toJson()).toList());
      return parsed;
    }
    return [];
  }

  /// Preload home feed in background during startup
  static Future<void> preloadHomeFeedInBackground() async {
    try {
      await getHomeFeedSWR(
        perPage: 50,
        onResult: (users, isFromCache) {
          if (users.isNotEmpty) {
            _inMemoryHomeCache = users;
          }
        },
      );
    } catch (_) {}
  }

  /// Fetch streamers/users for Home Feed with SWR & Multi-Endpoint High Availability Failover
  static Future<void> getHomeFeedSWR({
    int page = 1,
    int perPage = 50,
    String? country,
    String? gender,
    String? search,
    bool? isActive,
    bool skipCache = false,
    required Function(List<ModelProfile> users, bool isFromCache) onResult,
  }) async {
    // 1. Instant 0.00ms Cache Dispatch (L1 RAM + L2 Hive) — skipped on manual pull-to-refresh
    final cachedUsers = skipCache ? <ModelProfile>[] : getCachedHomeFeed();
    if (cachedUsers.isNotEmpty) {
      onResult(cachedUsers, true);
    }

    // 2. Fetch fresh users from server with resilient failover endpoints
    final token = await AuthApiService.getToken();
    final queryParams = <String, String>{
      'page': page.toString(),
      'per_page': perPage.toString(),
    };
    if (country != null && country.isNotEmpty && country != 'All') {
      queryParams['country'] = country;
    }
    if (gender != null && gender.isNotEmpty && gender != 'All') {
      queryParams['gender'] = gender.toLowerCase();
    }
    if (search != null && search.isNotEmpty) {
      queryParams['search'] = search;
    }
    if (isActive != null) {
      queryParams['is_active'] = isActive ? '1' : '0';
    }

    final endpoints = [
      ApiConstants.allUsersFeed,
      ApiConstants.homeFeed,
      ApiConstants.usersFeed,
      ApiConstants.users,
    ];

    final headers = {
      'Accept': 'application/json',
      if (token != null && token.isNotEmpty) 'Authorization': 'Bearer $token',
    };

    bool fetched = false;
    for (final endpoint in endpoints) {
      try {
        final uri = Uri.parse(endpoint).replace(queryParameters: queryParams);
        final response = await http.get(uri, headers: headers).timeout(const Duration(seconds: 8));
        if (response.statusCode == 200) {
          final decoded = _safeJsonDecode(response.body);
          if (decoded != null) {
            final users = _parseUserList(decoded);
            if (users.isNotEmpty) {
              _inMemoryHomeCache = users;
              HiveCacheService.saveHomeFeed(users.map((p) => p.toJson()).toList());
              await FastApiClient.putCache(endpoint, decoded, queryParams);
              onResult(users, false);
              fetched = true;
              break;
            }
          }
        }
      } catch (e) {
        debugPrint('[ProfileApiService] Error fetching from $endpoint: $e');
      }
    }

    if (!fetched && cachedUsers.isEmpty) {
      onResult([], false);
    }
  }

  /// Ultra-fast single-request Home Feed preloader called right upon Login/Register
  /// so users are ALREADY in RAM before MainNavigationScreen renders (<300ms!).
  static Future<List<ModelProfile>> prefetchHomeFeedNow() async {
    try {
      final token = await AuthApiService.getToken();
      final uri = Uri.parse(ApiConstants.allUsersFeed).replace(queryParameters: {
        'page': '1',
        'per_page': '50',
        '_t': '${DateTime.now().millisecondsSinceEpoch}',
      });
      final res = await http.get(
        uri,
        headers: {
          'Accept': 'application/json',
          if (token != null && token.isNotEmpty) 'Authorization': 'Bearer $token',
        },
      ).timeout(const Duration(seconds: 3));

      if (res.statusCode == 200) {
        final decoded = _safeJsonDecode(res.body);
        if (decoded != null) {
          final users = _parseUserList(decoded);
          if (users.isNotEmpty) {
            _inMemoryHomeCache = users;
            HiveCacheService.saveHomeFeed(users.map((p) => p.toJson()).toList());
            return users;
          }
        }
      }
    } catch (_) {}
    return _inMemoryHomeCache;
  }

  /// Fetch authenticated user profile
  static Future<ModelProfile?> getMyProfile() async {
    try {
      final token = await AuthApiService.getToken();
      if (token == null) return null;

      Uri url = Uri.parse(ApiConstants.profileMe);
      var response = await http.get(
        url,
        headers: {
          'Accept': 'application/json',
          'Authorization': 'Bearer $token',
        },
      ).timeout(const Duration(seconds: 8));

      if (response.statusCode == 404) {
        url = Uri.parse(ApiConstants.userProfile);
        response = await http.get(
          url,
          headers: {
            'Accept': 'application/json',
            'Authorization': 'Bearer $token',
          },
        ).timeout(const Duration(seconds: 8));
      }

      if (response.statusCode == 200) {
        final data = _safeJsonDecode(response.body);
        if (data != null) {
          final root = (data['data'] is Map)
              ? Map<String, dynamic>.from(data['data'] as Map)
              : (data is Map ? Map<String, dynamic>.from(data) : <String, dynamic>{});
          final userData = (root['user'] is Map)
              ? Map<String, dynamic>.from(root['user'] as Map)
              : Map<String, dynamic>.from(root);

          if (root['charm_level'] != null) userData['charm_level'] = root['charm_level'];
          if (root['interest_tags'] != null) userData['interest_tags'] = root['interest_tags'];
          if (root['speaking_languages'] != null) userData['speaking_languages'] = root['speaking_languages'];
          if (root['top_fan'] != null) userData['top_fan'] = root['top_fan'];
          if (root['video_call_rate'] != null) userData['video_call_rate'] = root['video_call_rate'];
          if (root['likes'] != null) userData['likes'] = root['likes'];
          if (root['i_like'] != null) userData['i_like'] = root['i_like'];
          if (root['like_me'] != null) userData['like_me'] = root['like_me'];
          if (root['my_gems'] != null) userData['my_gems'] = root['my_gems'];
          if (root['beans_central'] != null) userData['beans_central'] = root['beans_central'];
          if (root['gifts_received'] != null) userData['gifts_received'] = root['gifts_received'];

          await AuthApiService.saveUser(userData);
          return ModelProfile.fromJson(userData);
        }
      }
    } catch (_) {}
    return null;
  }

  /// Fetch list of users for 'i_like' (I Like) or 'like_me' (Like Me)
  static Future<List<ModelProfile>> getLikesUsers({required String type}) async {
    try {
      final token = await AuthApiService.getToken();
      final headers = {
        'Accept': 'application/json',
        if (token != null) 'Authorization': 'Bearer $token',
      };

      // 1. Try GET /api/profile/likes?type={type}
      Uri url = Uri.parse(ApiConstants.likesByType(type));
      var response = await http.get(url, headers: headers).timeout(const Duration(seconds: 8));

      if (response.statusCode != 200) {
        url = Uri.parse('${ApiConstants.baseUrl}/likes?type=$type');
        response = await http.get(url, headers: headers).timeout(const Duration(seconds: 8));
      }

      if (response.statusCode == 200) {
        final data = _safeJsonDecode(response.body);
        if (data != null) {
          return _parseUserList(data);
        }
      }
    } catch (e) {
      debugPrint('[ProfileApiService] getLikesUsers error: $e');
    }

    return [];
  }

  /// Fetch streamers/users for Home Feed
  static Future<List<ModelProfile>> getHomeFeed({
    int page = 1,
    int perPage = 20,
    String? country,
    String? gender,
    String? search,
    bool? isActive,
  }) async {
    try {
      final token = await AuthApiService.getToken();
      final queryParams = <String, String>{
        'page': page.toString(),
        'per_page': perPage.toString(),
      };
      if (country != null && country.isNotEmpty && country != 'All') {
        queryParams['country'] = country;
      }
      if (gender != null && gender.isNotEmpty && gender != 'All') {
        queryParams['gender'] = gender.toLowerCase();
      }
      if (search != null && search.isNotEmpty) {
        queryParams['search'] = search;
      }
      if (isActive != null) {
        queryParams['is_active'] = isActive ? '1' : '0';
      }

      final uri = Uri.parse(ApiConstants.homeFeed).replace(queryParameters: queryParams);
      var response = await http.get(
        uri,
        headers: {
          'Accept': 'application/json',
          if (token != null) 'Authorization': 'Bearer $token',
        },
      ).timeout(const Duration(seconds: 8));

      if (response.statusCode == 404) {
        // Fallback to /api/users
        final usersUri = Uri.parse(ApiConstants.users).replace(queryParameters: queryParams);
        response = await http.get(
          usersUri,
          headers: {
            'Accept': 'application/json',
            if (token != null) 'Authorization': 'Bearer $token',
          },
        ).timeout(const Duration(seconds: 8));
      }

      if (response.statusCode == 200) {
        final data = _safeJsonDecode(response.body);
        if (data != null) {
          await FastApiClient.putCache(ApiConstants.homeFeed, data, queryParams);
          return _parseUserList(data);
        }
      }
    } catch (_) {}

    // Fallback to cached list
    if (_inMemoryHomeCache.isNotEmpty) {
      return _inMemoryHomeCache;
    }
    final cached = await FastApiClient.getCached(ApiConstants.homeFeed);
    return _parseUserList(cached);
  }

  /// Search users by 8-digit Account ID or Name (GET /api/search?q={query})
  static Future<List<ModelProfile>> searchUsers({required String query}) async {
    final cleanQuery = query.trim();
    if (cleanQuery.isEmpty) return [];

    try {
      final token = await AuthApiService.getToken();
      final headers = {
        'Accept': 'application/json',
        if (token != null) 'Authorization': 'Bearer $token',
      };

      // 1. Try GET /api/search?q={query}
      Uri url = Uri.parse(ApiConstants.searchUsers(cleanQuery));
      var response = await http.get(url, headers: headers).timeout(const Duration(seconds: 8));

      // 2. Fallback to /api/users/search?search={query} or /api/users?search={query}
      if (response.statusCode != 200) {
        url = Uri.parse('${ApiConstants.usersSearch}?search=${Uri.encodeComponent(cleanQuery)}');
        response = await http.get(url, headers: headers).timeout(const Duration(seconds: 8));
      }
      if (response.statusCode != 200) {
        url = Uri.parse('${ApiConstants.users}?search=${Uri.encodeComponent(cleanQuery)}');
        response = await http.get(url, headers: headers).timeout(const Duration(seconds: 8));
      }

      if (response.statusCode == 200) {
        final data = _safeJsonDecode(response.body);
        if (data != null) {
          List? list;
          if (data is List) {
            list = data;
          } else if (data is Map) {
            if (data['data'] is List) {
              list = data['data'] as List;
            } else if (data['data'] is Map && data['data']['users'] is List) {
              list = data['data']['users'] as List;
            } else if (data['users'] is List) {
              list = data['users'] as List;
            } else if (data['data'] is Map && data['data']['data'] is List) {
              list = data['data']['data'] as List;
            }
          }

          if (list != null && list.isNotEmpty) {
            return list
                .whereType<Map<String, dynamic>>()
                .map((u) => ModelProfile.fromJson(u))
                .toList();
          }
        }
      }
    } catch (_) {}
    return [];
  }

  /// Fetch public profile by ID or Account ID
  static Future<ModelProfile?> getProfile(String id) async {
    try {
      final token = await AuthApiService.getToken();
      final headers = {
        'Accept': 'application/json',
        if (token != null) 'Authorization': 'Bearer $token',
        'X-User-Id': id,
      };

      final targetUrls = [
        ApiConstants.profileById(id),
        '${ApiConstants.baseUrl}/profile?user_id=$id',
      ];

      http.Response? response;
      for (final endpoint in targetUrls) {
        try {
          final res = await http.get(
            Uri.parse(endpoint),
            headers: headers,
          ).timeout(const Duration(seconds: 8));

          if (res.statusCode == 200) {
            response = res;
            break;
          }
        } catch (_) {
          continue;
        }
      }

      if (response != null && response.statusCode == 200) {
        final data = _safeJsonDecode(response.body);
        if (data != null) {
          final root = (data['data'] is Map)
              ? Map<String, dynamic>.from(data['data'] as Map)
              : (data is Map ? Map<String, dynamic>.from(data) : <String, dynamic>{});
          final userRaw = (root['user'] is Map)
              ? Map<String, dynamic>.from(root['user'] as Map)
              : Map<String, dynamic>.from(root);

          if (root['charm_level'] != null) userRaw['charm_level'] = root['charm_level'];
          if (root['interest_tags'] != null) userRaw['interest_tags'] = root['interest_tags'];
          if (root['speaking_languages'] != null) userRaw['speaking_languages'] = root['speaking_languages'];
          if (root['top_fan'] != null) userRaw['top_fan'] = root['top_fan'];
          if (root['video_call_rate'] != null) userRaw['video_call_rate'] = root['video_call_rate'];
          if (root['likes'] != null) userRaw['likes'] = root['likes'];
          if (root['gifts_received'] != null) userRaw['gifts_received'] = root['gifts_received'];
          if (root['is_live'] != null) userRaw['is_live'] = root['is_live'];
          if (root['live_stream_id'] != null) userRaw['live_stream_id'] = root['live_stream_id'];
          if (root['active_live_stream_id'] != null) userRaw['active_live_stream_id'] = root['active_live_stream_id'];
          if (root['channel_name'] != null) userRaw['channel_name'] = root['channel_name'];
          if (root['live_channel_name'] != null) userRaw['live_channel_name'] = root['live_channel_name'];
          if (root['live_stream'] is Map) {
            final ls = root['live_stream'] as Map;
            userRaw['is_live'] = true;
            userRaw['live_stream_id'] = ls['id'] ?? ls['stream_id'];
            userRaw['channel_name'] = ls['channel_name'];
          }

          return ModelProfile.fromJson(userRaw);
        }
      }
    } catch (_) {}
    return null;
  }

  /// Update Profile Information in Laravel Database
  static Future<Map<String, dynamic>> updateProfile({
    String? firstName,
    String? lastName,
    String? nickname,
    String? gender,
    int? age,
    String? country,
    String? city,
    String? introduction,
    List<String>? languages,
    List<String>? tags,
    int? videoCallRate,
    String? level,
    bool? isActive,
    int? relationshipGoalId,
  }) async {
    try {
      final token = await AuthApiService.getToken();
      final url = Uri.parse(ApiConstants.profileUpdate);

      final Map<String, dynamic> body = {};
      if (firstName != null) body['first_name'] = firstName;
      if (lastName != null) body['last_name'] = lastName;
      if (nickname != null) body['nickname'] = nickname;
      if (gender != null) body['gender'] = gender;
      if (age != null) body['age'] = age;
      if (country != null) body['country'] = country;
      if (city != null) body['city'] = city;
      if (introduction != null) body['introduction'] = introduction;
      if (languages != null) body['languages'] = languages;
      if (tags != null) body['tags'] = tags;
      if (videoCallRate != null) body['video_call_rate'] = videoCallRate;
      if (level != null) body['level'] = level;
      if (isActive != null) body['is_active'] = isActive;
      if (relationshipGoalId != null) body['relationship_goal_id'] = relationshipGoalId;

      final response = await http
          .post(
            url,
            headers: {
              'Content-Type': 'application/json',
              'Accept': 'application/json',
              if (token != null) 'Authorization': 'Bearer $token',
            },
            body: jsonEncode(body),
          )
          .timeout(const Duration(seconds: 15));

      final data = _safeJsonDecode(response.body);
      if (response.statusCode == 200 && data != null && (data['status'] == true || data['success'] == true)) {
        return {
          'success': true,
          'message': data['message'] ?? 'Profile updated successfully',
          'user': data['data']?['user'] ?? data['user'] ?? data['data'],
        };
      } else {
        String msg = 'Failed to update profile';
        if (data != null && data is Map) {
          msg = data['message'] ?? data['error'] ?? msg;
        }
        return {
          'success': false,
          'message': msg,
        };
      }
    } catch (e) {
      return {
        'success': false,
        'message': 'Error updating profile: $e',
      };
    }
  }

  /// Upload real multiple gallery photos (multipart)
  static Future<Map<String, dynamic>> uploadPhotos(List<String> filePaths) async {
    try {
      final token = await AuthApiService.getToken();
      final url = Uri.parse(ApiConstants.uploadPhotos);

      final request = http.MultipartRequest('POST', url);
      request.headers.addAll({
        'Accept': 'application/json',
        if (token != null) 'Authorization': 'Bearer $token',
      });

      for (final path in filePaths) {
        if (kIsWeb) {
          final bytes = await XFile(path).readAsBytes();
          if (bytes.isNotEmpty) {
            request.files.add(http.MultipartFile.fromBytes(
              'photos[]',
              bytes,
              filename: 'photo_${DateTime.now().millisecondsSinceEpoch}.jpg',
            ));
          }
        } else if (File(path).existsSync()) {
          request.files.add(await http.MultipartFile.fromPath('photos[]', path));
        }
      }

      if (request.files.isEmpty) {
        return {'success': false, 'message': 'No valid files selected.'};
      }

      final streamedResponse = await request.send().timeout(const Duration(seconds: 40));
      final response = await http.Response.fromStream(streamedResponse);
      final data = _safeJsonDecode(response.body);

      if ((response.statusCode == 200 || response.statusCode == 201) && data != null) {
        final userData = data['data']?['user'] ?? data['user'] ?? (data['data'] is Map<String, dynamic> ? data['data'] : null);
        return {
          'success': true,
          'message': data['message'] ?? 'Photos uploaded successfully',
          'user': userData,
        };
      } else {
        String msg = 'Failed to upload photos';
        if (data != null && data is Map) {
          msg = data['message'] ?? data['error'] ?? msg;
        } else if (response.statusCode == 413) {
          msg = 'Photo file is too large (413)';
        } else if (response.statusCode >= 500) {
          msg = 'Server internal error (${response.statusCode})';
        }
        return {
          'success': false,
          'message': msg,
        };
      }
    } catch (e) {
      return {
        'success': false,
        'message': 'Error uploading photos: $e',
      };
    }
  }

  /// Upload Avatar Photo (multipart)
  static Future<Map<String, dynamic>> uploadAvatar(String filePath) async {
    try {
      final token = await AuthApiService.getToken();
      final url = Uri.parse(ApiConstants.uploadAvatar);

      final request = http.MultipartRequest('POST', url);
      request.headers['Accept'] = 'application/json';
      if (token != null && token.isNotEmpty) {
        request.headers['Authorization'] = 'Bearer $token';
      }

      if (kIsWeb) {
        final bytes = await XFile(filePath).readAsBytes();
        if (bytes.isNotEmpty) {
          request.files.add(http.MultipartFile.fromBytes(
            'avatar',
            bytes,
            filename: 'avatar_${DateTime.now().millisecondsSinceEpoch}.jpg',
          ));
        } else {
          return {'success': false, 'message': 'Selected avatar file is empty.'};
        }
      } else if (File(filePath).existsSync()) {
        request.files.add(await http.MultipartFile.fromPath('avatar', filePath));
      } else {
        return {'success': false, 'message': 'Selected file does not exist.'};
      }

      final streamedResponse = await request.send().timeout(const Duration(seconds: 40));
      final response = await http.Response.fromStream(streamedResponse);

      debugPrint("Upload Status: ${response.statusCode}");
      debugPrint("Response: ${response.body}");

      final data = _safeJsonDecode(response.body);

      if ((response.statusCode == 200 || response.statusCode == 201) && data != null) {
        final userData = data['data']?['user'] ?? data['user'] ?? (data['data'] is Map<String, dynamic> ? data['data'] : null);
        return {
          'success': true,
          'message': data['message'] ?? 'Avatar uploaded successfully',
          'user': userData,
        };
      } else {
        String msg = 'Failed to upload avatar';
        if (data != null && data is Map) {
          msg = data['message'] ?? data['error'] ?? msg;
        } else if (response.statusCode == 413) {
          msg = 'Avatar image file is too large (413)';
        } else if (response.statusCode >= 500) {
          msg = 'Server internal error (${response.statusCode})';
        }
        return {
          'success': false,
          'message': msg,
        };
      }
    } catch (e) {
      debugPrint("Upload Exception: $e");
      return {
        'success': false,
        'message': 'Error uploading avatar: $e',
      };
    }
  }

  /// Upload Cover Photo (multipart)
  static Future<Map<String, dynamic>> uploadCover(String filePath) async {
    try {
      final token = await AuthApiService.getToken();
      final url = Uri.parse(ApiConstants.uploadCover);

      final request = http.MultipartRequest('POST', url);
      request.headers.addAll({
        'Accept': 'application/json',
        if (token != null) 'Authorization': 'Bearer $token',
      });

      if (kIsWeb) {
        final bytes = await XFile(filePath).readAsBytes();
        if (bytes.isNotEmpty) {
          request.files.add(http.MultipartFile.fromBytes(
            'cover_photo',
            bytes,
            filename: 'cover_${DateTime.now().millisecondsSinceEpoch}.jpg',
          ));
        } else {
          return {'success': false, 'message': 'Selected cover file is empty.'};
        }
      } else if (File(filePath).existsSync()) {
        request.files.add(await http.MultipartFile.fromPath('cover_photo', filePath));
      } else {
        return {'success': false, 'message': 'Selected file does not exist.'};
      }

      final streamedResponse = await request.send().timeout(const Duration(seconds: 40));
      final response = await http.Response.fromStream(streamedResponse);
      final data = _safeJsonDecode(response.body);

      if ((response.statusCode == 200 || response.statusCode == 201) && data != null) {
        final userData = data['data']?['user'] ?? data['user'] ?? (data['data'] is Map<String, dynamic> ? data['data'] : null);
        return {
          'success': true,
          'message': data['message'] ?? 'Cover photo uploaded successfully',
          'user': userData,
        };
      } else {
        String msg = 'Failed to upload cover photo';
        if (data != null && data is Map) {
          msg = data['message'] ?? data['error'] ?? msg;
        } else if (response.statusCode == 413) {
          msg = 'Cover photo file is too large (413)';
        } else if (response.statusCode >= 500) {
          msg = 'Server internal error (${response.statusCode})';
        }
        return {
          'success': false,
          'message': msg,
        };
      }
    } catch (e) {
      return {
        'success': false,
        'message': 'Error uploading cover: $e',
      };
    }
  }

  /// Delete Photo from Gallery
  static Future<Map<String, dynamic>> deletePhoto(String photoUrl) async {
    try {
      final token = await AuthApiService.getToken();
      final url = Uri.parse(ApiConstants.deletePhoto);

      final response = await http.post(
        url,
        headers: {
          'Content-Type': 'application/json',
          'Accept': 'application/json',
          if (token != null) 'Authorization': 'Bearer $token',
        },
        body: jsonEncode({'photo': photoUrl}),
      ).timeout(const Duration(seconds: 10));

      final data = _safeJsonDecode(response.body);
      if (response.statusCode == 200 && data != null && (data['status'] == true || data['success'] == true)) {
        return {'success': true, 'message': data['message'] ?? 'Photo deleted'};
      } else {
        String msg = 'Failed to delete photo';
        if (data != null && data is Map) {
          msg = data['message'] ?? data['error'] ?? msg;
        }
        return {'success': false, 'message': msg};
      }
    } catch (e) {
      return {'success': false, 'message': 'Error deleting photo: $e'};
    }
  }

  /// Delete Avatar Photo
  static Future<Map<String, dynamic>> deleteAvatar() async {
    try {
      final token = await AuthApiService.getToken();
      final url = Uri.parse(ApiConstants.deleteAvatar);

      final response = await http.post(
        url,
        headers: {
          'Accept': 'application/json',
          if (token != null) 'Authorization': 'Bearer $token',
        },
      ).timeout(const Duration(seconds: 10));

      final data = _safeJsonDecode(response.body);
      if (response.statusCode == 200 && data != null && (data['status'] == true || data['success'] == true)) {
        return {
          'success': true,
          'message': data['message'] ?? 'Avatar deleted successfully',
          'user': data['data']?['user'] ?? data['user'],
        };
      } else {
        String msg = 'Failed to delete avatar';
        if (data != null && data is Map) {
          msg = data['message'] ?? data['error'] ?? msg;
        }
        return {'success': false, 'message': msg};
      }
    } catch (e) {
      return {'success': false, 'message': 'Error deleting avatar: $e'};
    }
  }

  /// Delete Cover Photo
  static Future<Map<String, dynamic>> deleteCover() async {
    try {
      final token = await AuthApiService.getToken();
      final url = Uri.parse(ApiConstants.deleteCover);

      final response = await http.post(
        url,
        headers: {
          'Accept': 'application/json',
          if (token != null) 'Authorization': 'Bearer $token',
        },
      ).timeout(const Duration(seconds: 10));

      final data = _safeJsonDecode(response.body);
      if (response.statusCode == 200 && data != null && (data['status'] == true || data['success'] == true)) {
        return {
          'success': true,
          'message': data['message'] ?? 'Cover photo deleted successfully',
          'user': data['data']?['user'] ?? data['user'],
        };
      } else {
        String msg = 'Failed to delete cover photo';
        if (data != null && data is Map) {
          msg = data['message'] ?? data['error'] ?? msg;
        }
        return {'success': false, 'message': msg};
      }
    } catch (e) {
      return {'success': false, 'message': 'Error deleting cover photo: $e'};
    }
  }

  /// Update / Reorder entire gallery photo list
  static Future<Map<String, dynamic>> updateGallery(List<String> photos) async {
    try {
      final token = await AuthApiService.getToken();
      final url = Uri.parse(ApiConstants.updateGallery);

      final response = await http.post(
        url,
        headers: {
          'Content-Type': 'application/json',
          'Accept': 'application/json',
          if (token != null) 'Authorization': 'Bearer $token',
        },
        body: jsonEncode({'photos': photos}),
      ).timeout(const Duration(seconds: 10));

      final data = _safeJsonDecode(response.body);
      if (response.statusCode == 200 && data != null && (data['status'] == true || data['success'] == true)) {
        return {
          'success': true,
          'message': data['message'] ?? 'Gallery updated successfully',
          'user': data['data']?['user'] ?? data['user'],
        };
      } else {
        String msg = 'Failed to update gallery';
        if (data != null && data is Map) {
          msg = data['message'] ?? data['error'] ?? msg;
        }
        return {'success': false, 'message': msg};
      }
    } catch (e) {
      return {'success': false, 'message': 'Error updating gallery: $e'};
    }
  }

  /// Clear all gallery photos
  static Future<Map<String, dynamic>> clearGallery() async {
    try {
      final token = await AuthApiService.getToken();
      final url = Uri.parse(ApiConstants.clearGallery);

      final response = await http.post(
        url,
        headers: {
          'Accept': 'application/json',
          if (token != null) 'Authorization': 'Bearer $token',
        },
      ).timeout(const Duration(seconds: 10));

      final data = _safeJsonDecode(response.body);
      if (response.statusCode == 200 && data != null && (data['status'] == true || data['success'] == true)) {
        return {
          'success': true,
          'message': data['message'] ?? 'Gallery cleared successfully',
          'user': data['data']?['user'] ?? data['user'],
        };
      } else {
        String msg = 'Failed to clear gallery';
        if (data != null && data is Map) {
          msg = data['message'] ?? data['error'] ?? msg;
        }
        return {'success': false, 'message': msg};
      }
    } catch (e) {
      return {'success': false, 'message': 'Error clearing gallery: $e'};
    }
  }

  /// Toggle Online Status
  static Future<bool> toggleOnlineStatus(bool isActive) async {
    try {
      final token = await AuthApiService.getToken();
      final url = Uri.parse(ApiConstants.profileStatus);

      final response = await http.post(
        url,
        headers: {
          'Content-Type': 'application/json',
          'Accept': 'application/json',
          if (token != null) 'Authorization': 'Bearer $token',
        },
        body: jsonEncode({'is_active': isActive}),
      ).timeout(const Duration(seconds: 10));

      if (response.statusCode == 200) {
        final data = _safeJsonDecode(response.body);
        return data != null && (data['status'] == true || data['success'] == true);
      }
    } catch (_) {}
    return false;
  }

  /// Record profile view and trigger automated host greeting / callback
  /// Hits POST /api/user/profile-visit & /api/profile-visit
  static Future<Map<String, dynamic>?> recordProfileView(dynamic hostId) async {
    try {
      final token = await AuthApiService.getToken();
      final savedUser = await AuthApiService.getSavedUser();
      final viewerId = savedUser?['id']?.toString() ?? savedUser?['account_id']?.toString();

      final headers = {
        'Content-Type': 'application/json',
        'Accept': 'application/json',
        if (token != null && token.isNotEmpty) 'Authorization': 'Bearer $token',
        if (viewerId != null) 'X-User-Id': viewerId,
      };

      final payload = jsonEncode({
        'host_id': hostId,
        if (viewerId != null) 'viewer_id': viewerId,
        if (viewerId != null) 'user_id': viewerId,
      });

      var uri = Uri.parse('${ApiConstants.baseUrl}/user/profile-visit');
      var response = await http.post(uri, headers: headers, body: payload).timeout(const Duration(seconds: 4));

      if (response.statusCode != 200) {
        uri = Uri.parse('${ApiConstants.baseUrl}/profile-visit');
        response = await http.post(uri, headers: headers, body: payload).timeout(const Duration(seconds: 4));
      }

      if (response.statusCode != 200) {
        uri = Uri.parse(ApiConstants.profileView(hostId));
        response = await http.post(uri, headers: headers, body: payload).timeout(const Duration(seconds: 4));
      }

      if (response.statusCode == 200) {
        final decoded = _safeJsonDecode(response.body);
        if (decoded is Map<String, dynamic>) {
          return decoded;
        }
      }
    } catch (e) {
      debugPrint('[ProfileApiService] recordProfileView error: $e');
    }
    return null;
  }

  /// Send instant Hi greeting to Host
  static Future<Map<String, dynamic>?> sendHiGreeting(dynamic receiverId) async {
    try {
      final token = await AuthApiService.getToken();
      final headers = {
        'Content-Type': 'application/json',
        'Accept': 'application/json',
        if (token != null) 'Authorization': 'Bearer $token',
      };

      final payload = {
        'receiver_id': receiverId,
        'message': 'Hi! 👋',
      };

      var uri = Uri.parse(ApiConstants.profileHi(receiverId));
      var response = await http.post(uri, headers: headers, body: jsonEncode(payload)).timeout(const Duration(seconds: 6));

      if (response.statusCode != 200) {
        uri = Uri.parse(ApiConstants.chatSendHi);
        response = await http.post(uri, headers: headers, body: jsonEncode(payload)).timeout(const Duration(seconds: 6));
      }

      if (response.statusCode == 200) {
        final data = _safeJsonDecode(response.body);
        if (data != null) {
          return data is Map<String, dynamic> ? data : {'status': true};
        }
      }
    } catch (e) {
      debugPrint('[ProfileApiService] sendHiGreeting error: $e');
    }
    return null;
  }
}


