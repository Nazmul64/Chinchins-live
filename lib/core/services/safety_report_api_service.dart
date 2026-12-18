import 'dart:convert';
import 'package:http/http.dart' as http;
import '../constants/api_constants.dart';
import '../utils/app_logger.dart';
import '../../features/auth/services/auth_api_service.dart';

class SafetyReportResult {
  final bool success;
  final String message;

  const SafetyReportResult({
    required this.success,
    required this.message,
  });
}

class SafetyReportApiService {
  /// Submit an in-app safety report or general feedback to POST /api/reports
  static Future<SafetyReportResult> submitSafetyReport({
    required String targetType,
    int? reportedUserId,
    int? targetId,
    required String reason,
    String? description,
  }) async {
    try {
      final token = await AuthApiService.getToken();
      if (token == null || token.isEmpty) {
        return const SafetyReportResult(
          success: false,
          message: 'Please sign in to submit a report.',
        );
      }

      final payload = <String, dynamic>{
        'target_type': targetType,
        'reason': reason,
      };
      if (reportedUserId != null && reportedUserId > 0) {
        payload['reported_user_id'] = reportedUserId;
      }
      if (targetId != null && targetId > 0) {
        payload['target_id'] = targetId;
      }
      if (description != null && description.trim().isNotEmpty) {
        payload['description'] = description.trim();
      }

      final response = await http
          .post(
            Uri.parse(ApiConstants.safetyReports),
            headers: {
              'Accept': 'application/json',
              'Content-Type': 'application/json',
              'Authorization': 'Bearer $token',
            },
            body: jsonEncode(payload),
          )
          .timeout(const Duration(seconds: 15));

      Map<String, dynamic>? body;
      try {
        final decoded = jsonDecode(response.body);
        if (decoded is Map<String, dynamic>) {
          body = decoded;
        }
      } catch (_) {}

      if (response.statusCode == 201 || response.statusCode == 200) {
        return SafetyReportResult(
          success: true,
          message: body?['message']?.toString() ??
              'Thank you. Your report has been submitted and will be reviewed promptly.',
        );
      }

      final errorMsg = body?['message']?.toString() ??
          'Unable to submit report right now (HTTP ${response.statusCode}). Please try again.';
      return SafetyReportResult(success: false, message: errorMsg);
    } catch (e) {
      AppLogger.error('SafetyReportApiService.submitSafetyReport', e);
      return const SafetyReportResult(
        success: false,
        message: 'Network error while submitting report. Please check your connection and try again.',
      );
    }
  }
}
