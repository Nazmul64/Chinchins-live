import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:http/http.dart' as http;
import 'package:image_picker/image_picker.dart';
import '../constants/api_constants.dart';
import '../../features/auth/services/auth_api_service.dart';

class PlatformEngagementApiService {
  static Future<Map<String, String>> _headers() async {
    final token = await AuthApiService.getToken();
    final savedUser = await AuthApiService.getSavedUser();
    final userId = savedUser?['id']?.toString() ?? savedUser?['account_id']?.toString();
    return {
      'Accept': 'application/json',
      'Content-Type': 'application/json',
      if (token != null && token.isNotEmpty) 'Authorization': 'Bearer $token',
      if (userId != null) 'X-User-Id': userId,
    };
  }

  /* ==================== STORE (RIDE / THEME / FRAME) ==================== */

  static Future<List<Map<String, dynamic>>> getStoreItems(String type) async {
    try {
      final url = type == 'ride'
          ? ApiConstants.storeRides
          : (type == 'theme' ? ApiConstants.storeThemes : ApiConstants.storeFrames);
      final res = await http.get(Uri.parse(url), headers: await _headers()).timeout(const Duration(seconds: 10));
      if (res.statusCode == 200) {
        final decoded = jsonDecode(res.body);
        if (decoded is Map && decoded['data'] is List) {
          return List<Map<String, dynamic>>.from(decoded['data'].map((e) => Map<String, dynamic>.from(e)));
        }
      }
    } catch (_) {}
    return [];
  }

  static Future<Map<String, dynamic>> purchaseStoreItem(int storeItemId) async {
    try {
      final res = await http
          .post(
            Uri.parse(ApiConstants.storePurchase),
            headers: await _headers(),
            body: jsonEncode({'store_item_id': storeItemId}),
          )
          .timeout(const Duration(seconds: 10));
      final decoded = jsonDecode(res.body);
      if (decoded is Map<String, dynamic>) return decoded;
    } catch (e) {
      return {'status': false, 'message': e.toString()};
    }
    return {'status': false, 'message': 'Purchase failed'};
  }

  /* ==================== REACTIONS & SUGGESTED MESSAGES ==================== */

  static Future<List<Map<String, dynamic>>> getReactions() async {
    try {
      final res = await http.get(Uri.parse(ApiConstants.reactions), headers: await _headers()).timeout(const Duration(seconds: 8));
      if (res.statusCode == 200) {
        final decoded = jsonDecode(res.body);
        if (decoded is Map && decoded['data'] is List) {
          return List<Map<String, dynamic>>.from(decoded['data'].map((e) => Map<String, dynamic>.from(e)));
        }
      }
    } catch (_) {}
    return [];
  }

  static Future<List<String>> getSuggestedMessages() async {
    try {
      final res = await http.get(Uri.parse(ApiConstants.suggestedMessages), headers: await _headers()).timeout(const Duration(seconds: 8));
      if (res.statusCode == 200) {
        final decoded = jsonDecode(res.body);
        if (decoded is Map && decoded['data'] is List) {
          return (decoded['data'] as List)
              .map((e) => (e is Map ? e['message_text'] : e)?.toString() ?? '')
              .where((s) => s.isNotEmpty)
              .toList();
        }
      }
    } catch (_) {}
    return [];
  }

  /* ==================== SOCIAL MEDIA: POSTS & SHORTS ==================== */

  static Future<List<Map<String, dynamic>>> getSocialFeed({required String type, int? userId}) async {
    try {
      final base = type == 'short' ? ApiConstants.socialShorts : ApiConstants.socialPosts;
      final url = userId != null && userId > 0 ? '$base?user_id=$userId' : base;
      final res = await http.get(Uri.parse(url), headers: await _headers()).timeout(const Duration(seconds: 10));
      if (res.statusCode == 200) {
        final decoded = jsonDecode(res.body);
        if (decoded is Map && decoded['data'] is List) {
          return List<Map<String, dynamic>>.from(decoded['data'].map((e) => Map<String, dynamic>.from(e)));
        }
      }
    } catch (_) {}
    return [];
  }

  static Future<Map<String, dynamic>> createSocialPost({
    required String type,
    File? mediaFile,
    XFile? xFile,
    String caption = '',
    String privacy = 'everyone',
  }) async {
    try {
      final headers = await _headers();
      headers.remove('Content-Type');
      final req = http.MultipartRequest('POST', Uri.parse(ApiConstants.socialPosts));
      req.headers.addAll(headers);
      req.fields['type'] = type;
      req.fields['caption'] = caption;
      req.fields['privacy'] = privacy;

      if (xFile != null) {
        if (kIsWeb) {
          final bytes = await xFile.readAsBytes();
          final fallbackName = type == 'short' ? 'short_${DateTime.now().millisecondsSinceEpoch}.mp4' : 'post_${DateTime.now().millisecondsSinceEpoch}.jpg';
          final filename = xFile.name.isNotEmpty ? xFile.name : fallbackName;
          req.files.add(http.MultipartFile.fromBytes('media_file', bytes, filename: filename));
        } else {
          req.files.add(await http.MultipartFile.fromPath('media_file', xFile.path));
        }
      } else if (mediaFile != null) {
        req.files.add(await http.MultipartFile.fromPath('media_file', mediaFile.path));
      } else {
        return {'status': false, 'message': 'No media file selected'};
      }

      final streamed = await req.send().timeout(const Duration(seconds: 60));
      final body = await streamed.stream.bytesToString();
      final decoded = jsonDecode(body);
      if (decoded is Map<String, dynamic>) return decoded;
    } catch (e) {
      return {'status': false, 'message': e.toString()};
    }
    return {'status': false, 'message': 'Upload failed'};
  }

  static Future<bool> updateSocialPost(int postId, String caption) async {
    try {
      final res = await http
          .put(
            Uri.parse(ApiConstants.socialPostById(postId)),
            headers: await _headers(),
            body: jsonEncode({'caption': caption}),
          )
          .timeout(const Duration(seconds: 10));
      return res.statusCode == 200;
    } catch (_) {
      return false;
    }
  }

  static Future<bool> deleteSocialPost(int postId) async {
    try {
      final res = await http
          .delete(Uri.parse(ApiConstants.socialPostById(postId)), headers: await _headers())
          .timeout(const Duration(seconds: 10));
      return res.statusCode == 200;
    } catch (_) {
      return false;
    }
  }

  static Future<Map<String, dynamic>?> toggleLike(int postId, {String reactionType = 'like', bool forceSet = false}) async {
    try {
      final res = await http
          .post(
            Uri.parse(ApiConstants.socialPostLike(postId)),
            headers: await _headers(),
            body: jsonEncode({'reaction_type': reactionType, if (forceSet) 'force_set': true}),
          )
          .timeout(const Duration(seconds: 8));
      if (res.statusCode == 200) {
        return Map<String, dynamic>.from(jsonDecode(res.body));
      }
    } catch (_) {}
    return null;
  }

  static Future<List<Map<String, dynamic>>> getComments(int postId) async {
    try {
      final res = await http
          .get(Uri.parse(ApiConstants.socialPostComments(postId)), headers: await _headers())
          .timeout(const Duration(seconds: 8));
      if (res.statusCode == 200) {
        final decoded = jsonDecode(res.body);
        if (decoded is Map && decoded['data'] is List) {
          return List<Map<String, dynamic>>.from(decoded['data'].map((e) => Map<String, dynamic>.from(e)));
        }
      }
    } catch (_) {}
    return [];
  }

  static Future<bool> addComment(int postId, String text) async {
    try {
      final res = await http
          .post(
            Uri.parse(ApiConstants.socialPostComments(postId)),
            headers: await _headers(),
            body: jsonEncode({'comment': text}),
          )
          .timeout(const Duration(seconds: 8));
      return res.statusCode == 200 || res.statusCode == 201;
    } catch (_) {
      return false;
    }
  }

  static Future<int?> sharePost(int postId) async {
    try {
      final res = await http
          .post(Uri.parse('${ApiConstants.socialPostById(postId)}/share'), headers: await _headers())
          .timeout(const Duration(seconds: 8));
      if (res.statusCode == 200) {
        final decoded = jsonDecode(res.body);
        if (decoded is Map && decoded['shares_count'] != null) {
          return int.tryParse('${decoded['shares_count']}');
        }
      }
    } catch (_) {}
    return null;
  }

  /* ==================== FAKE LIVE STREAMS & FLAGGING ==================== */

  static Future<List<Map<String, dynamic>>> getFakeLiveStreams({String? streamType}) async {
    try {
      final uri = Uri.parse(ApiConstants.fakeLiveStreams).replace(
        queryParameters: streamType != null ? {'stream_type': streamType} : null,
      );
      final res = await http.get(uri, headers: await _headers()).timeout(const Duration(seconds: 8));
      if (res.statusCode == 200) {
        final decoded = jsonDecode(res.body);
        if (decoded is Map && decoded['data'] is List) {
          return List<Map<String, dynamic>>.from(decoded['data'].map((e) => Map<String, dynamic>.from(e)));
        }
      }
    } catch (_) {}
    return [];
  }

  static Future<bool> flagContent({
    required String contentType,
    int? contentId,
    int? targetUserId,
    String reason = 'Inappropriate content',
  }) async {
    try {
      final res = await http
          .post(
            Uri.parse(ApiConstants.flaggedContentReport),
            headers: await _headers(),
            body: jsonEncode({
              'content_type': contentType,
              if (contentId != null) 'content_id': contentId,
              if (targetUserId != null) 'target_user_id': targetUserId,
              'reason': reason,
            }),
          )
          .timeout(const Duration(seconds: 8));
      return res.statusCode == 200 || res.statusCode == 201;
    } catch (_) {
      return false;
    }
  }

  /* ==================== HOST DOCUMENTS, HOST LEVELS, LIVE HISTORY, COIN HISTORY, COIN PLANS ==================== */

  static Future<List<Map<String, dynamic>>> getHostDocuments() async {
    try {
      final res = await http.get(Uri.parse(ApiConstants.hostDocuments), headers: await _headers()).timeout(const Duration(seconds: 8));
      if (res.statusCode == 200) {
        final decoded = jsonDecode(res.body);
        if (decoded is Map && decoded['data'] is List) {
          return List<Map<String, dynamic>>.from(decoded['data'].map((e) => Map<String, dynamic>.from(e)));
        }
      }
    } catch (_) {}
    return [];
  }

  static Future<Map<String, dynamic>> getHostLevels() async {
    try {
      final res = await http.get(Uri.parse(ApiConstants.hostLevels), headers: await _headers()).timeout(const Duration(seconds: 8));
      if (res.statusCode == 200) {
        final decoded = jsonDecode(res.body);
        if (decoded is Map<String, dynamic>) return decoded;
      }
    } catch (_) {}
    return {'earned_coins': 0, 'data': []};
  }

  static Future<List<Map<String, dynamic>>> getLiveStreamHistory({String type = 'all', bool mine = false}) async {
    try {
      final uri = Uri.parse(ApiConstants.liveHistory).replace(queryParameters: {
        'type': type,
        if (mine) 'mine': '1',
      });
      final res = await http.get(uri, headers: await _headers()).timeout(const Duration(seconds: 8));
      if (res.statusCode == 200) {
        final decoded = jsonDecode(res.body);
        if (decoded is Map && decoded['data'] is List) {
          return List<Map<String, dynamic>>.from(decoded['data'].map((e) => Map<String, dynamic>.from(e)));
        }
      }
    } catch (_) {}
    return [];
  }

  static Future<List<Map<String, dynamic>>> getCoinHistory(String tab) async {
    try {
      final uri = Uri.parse(ApiConstants.coinHistory).replace(queryParameters: {'tab': tab});
      final res = await http.get(uri, headers: await _headers()).timeout(const Duration(seconds: 8));
      if (res.statusCode == 200) {
        final decoded = jsonDecode(res.body);
        if (decoded is Map && decoded['data'] is List) {
          return List<Map<String, dynamic>>.from(decoded['data'].map((e) => Map<String, dynamic>.from(e)));
        }
      }
    } catch (_) {}
    return [];
  }

  static Future<List<Map<String, dynamic>>> getCoinPlans() async {
    try {
      final res = await http.get(Uri.parse(ApiConstants.coinPlans), headers: await _headers()).timeout(const Duration(seconds: 8));
      if (res.statusCode == 200) {
        final decoded = jsonDecode(res.body);
        if (decoded is Map && decoded['data'] is List) {
          return List<Map<String, dynamic>>.from(decoded['data'].map((e) => Map<String, dynamic>.from(e)));
        }
      }
    } catch (_) {}
    return [];
  }

  /* ==================== APP LANGUAGES, REPORT REASONS, REPORTS & HELP CENTER ==================== */

  static Future<List<Map<String, dynamic>>> getAppLanguages() async {
    try {
      final res = await http.get(Uri.parse(ApiConstants.appLanguages), headers: await _headers()).timeout(const Duration(seconds: 8));
      if (res.statusCode == 200) {
        final decoded = jsonDecode(res.body);
        if (decoded is Map && decoded['data'] is List) {
          return List<Map<String, dynamic>>.from(decoded['data'].map((e) => Map<String, dynamic>.from(e)));
        }
      }
    } catch (_) {}
    return [];
  }

  static Future<List<Map<String, dynamic>>> getReportReasons() async {
    try {
      final res = await http.get(Uri.parse(ApiConstants.reportReasons), headers: await _headers()).timeout(const Duration(seconds: 8));
      if (res.statusCode == 200) {
        final decoded = jsonDecode(res.body);
        if (decoded is Map && decoded['data'] is List) {
          return List<Map<String, dynamic>>.from(decoded['data'].map((e) => Map<String, dynamic>.from(e)));
        }
      }
    } catch (_) {}
    return [];
  }

  static Future<bool> submitContentReport({
    required String reportType,
    required String reasonText,
    int? reasonId,
    int? reportedUserId,
    int? targetId,
    String? targetPreview,
  }) async {
    try {
      final res = await http
          .post(
            Uri.parse(ApiConstants.submitReport),
            headers: await _headers(),
            body: jsonEncode({
              'report_type': reportType,
              'reason_text': reasonText,
              if (reasonId != null) 'reason_id': reasonId,
              if (reportedUserId != null) 'reported_user_id': reportedUserId,
              if (targetId != null) 'target_id': targetId,
              if (targetPreview != null) 'target_preview': targetPreview,
            }),
          )
          .timeout(const Duration(seconds: 8));
      return res.statusCode == 200 || res.statusCode == 201;
    } catch (_) {
      return false;
    }
  }

  static Future<Map<String, dynamic>> submitHelpTicket({
    required String title,
    required String description,
    String contact = '',
    File? attachment,
  }) async {
    try {
      final headers = await _headers();
      headers.remove('Content-Type');
      final req = http.MultipartRequest('POST', Uri.parse(ApiConstants.helpSubmit));
      req.headers.addAll(headers);
      req.fields['title'] = title;
      req.fields['description'] = description;
      if (contact.isNotEmpty) req.fields['contact'] = contact;
      if (attachment != null) {
        req.files.add(await http.MultipartFile.fromPath('attachment', attachment.path));
      }
      final streamed = await req.send().timeout(const Duration(seconds: 25));
      final body = await streamed.stream.bytesToString();
      final decoded = jsonDecode(body);
      if (decoded is Map<String, dynamic>) return decoded;
    } catch (e) {
      return {'status': false, 'message': e.toString()};
    }
    return {'status': false, 'message': 'Failed to submit ticket'};
  }

  static Future<List<Map<String, dynamic>>> getMyHelpTickets() async {
    try {
      final res = await http.get(Uri.parse(ApiConstants.helpMyTickets), headers: await _headers()).timeout(const Duration(seconds: 8));
      if (res.statusCode == 200) {
        final decoded = jsonDecode(res.body);
        if (decoded is Map && decoded['data'] is List) {
          return List<Map<String, dynamic>>.from(decoded['data'].map((e) => Map<String, dynamic>.from(e)));
        }
      }
    } catch (_) {}
    return [];
  }

  static Future<List<Map<String, dynamic>>> getActiveAgencies() async {
    try {
      final res = await http.get(Uri.parse(ApiConstants.activeAgencies), headers: await _headers()).timeout(const Duration(seconds: 8));
      if (res.statusCode == 200) {
        final decoded = jsonDecode(res.body);
        if (decoded is Map && decoded['data'] is List) {
          return List<Map<String, dynamic>>.from(decoded['data'].map((e) => Map<String, dynamic>.from(e)));
        }
      }
    } catch (_) {}
    return [];
  }

  static Future<List<Map<String, dynamic>>> getCurrencies() async {
    try {
      final res = await http.get(Uri.parse(ApiConstants.currencies), headers: await _headers()).timeout(const Duration(seconds: 8));
      if (res.statusCode == 200) {
        final decoded = jsonDecode(res.body);
        if (decoded is Map && decoded['data'] is List) {
          return List<Map<String, dynamic>>.from(decoded['data'].map((e) => Map<String, dynamic>.from(e)));
        }
      }
    } catch (_) {}
    return [];
  }

  static Future<Map<String, dynamic>?> getCreatorEarningsDashboard() async {
    try {
      final res = await http.get(Uri.parse(ApiConstants.earningsDashboard), headers: await _headers()).timeout(const Duration(seconds: 10));
      if (res.statusCode == 200) {
        final decoded = jsonDecode(res.body);
        if (decoded is Map && decoded['data'] is Map) {
          return Map<String, dynamic>.from(decoded['data']);
        }
      }
    } catch (_) {}
    return null;
  }

  static Future<Map<String, dynamic>> submitCreatorWithdrawal({
    required double rcoinsAmount,
    required String paymentMethod,
    required String accountHolderName,
    required String accountNumber,
  }) async {
    try {
      final res = await http
          .post(
            Uri.parse(ApiConstants.earningsWithdraw),
            headers: await _headers(),
            body: jsonEncode({
              'rcoins_amount': rcoinsAmount,
              'payment_method': paymentMethod,
              'account_holder_name': accountHolderName,
              'account_number': accountNumber,
            }),
          )
          .timeout(const Duration(seconds: 10));
      final decoded = jsonDecode(res.body);
      if (decoded is Map<String, dynamic>) return decoded;
    } catch (e) {
      return {'status': false, 'message': e.toString()};
    }
    return {'status': false, 'message': 'Failed to submit withdrawal'};
  }

  static Future<Map<String, dynamic>> submitHostApplication({
    required String fullName,
    int? agencyId,
    String? country,
    String? phone,
    String? documentType,
    String? note,
    File? idProofFile,
    File? videoProofFile,
  }) async {
    try {
      final headers = await _headers();
      headers.remove('Content-Type');
      final req = http.MultipartRequest('POST', Uri.parse(ApiConstants.hostApply));
      req.headers.addAll(headers);
      req.fields['full_name'] = fullName;
      if (agencyId != null) req.fields['agency_id'] = agencyId.toString();
      if (country != null && country.isNotEmpty) req.fields['country'] = country;
      if (phone != null && phone.isNotEmpty) req.fields['phone'] = phone;
      if (documentType != null && documentType.isNotEmpty) req.fields['document_type'] = documentType;
      if (note != null && note.isNotEmpty) req.fields['application_note'] = note;
      if (idProofFile != null) {
        req.files.add(await http.MultipartFile.fromPath('id_proof_file', idProofFile.path));
      }
      if (videoProofFile != null) {
        req.files.add(await http.MultipartFile.fromPath('video_proof_file', videoProofFile.path));
      }
      final streamed = await req.send().timeout(const Duration(seconds: 40));
      final body = await streamed.stream.bytesToString();
      final decoded = jsonDecode(body);
      if (decoded is Map<String, dynamic>) return decoded;
    } catch (e) {
      return {'status': false, 'message': e.toString()};
    }
    return {'status': false, 'message': 'Failed to submit host application'};
  }
}
