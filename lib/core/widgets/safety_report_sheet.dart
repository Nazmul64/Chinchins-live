import 'package:flutter/material.dart';
import '../services/safety_report_api_service.dart';
import '../theme/app_colors.dart';

class SafetyReportSheet extends StatefulWidget {
  final String targetType;
  final int? reportedUserId;
  final int? targetId;
  final String? targetLabel;

  const SafetyReportSheet({
    super.key,
    required this.targetType,
    this.reportedUserId,
    this.targetId,
    this.targetLabel,
  });

  static Future<void> show(
    BuildContext context, {
    required String targetType,
    int? reportedUserId,
    int? targetId,
    String? targetLabel,
  }) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => SafetyReportSheet(
        targetType: targetType,
        reportedUserId: reportedUserId,
        targetId: targetId,
        targetLabel: targetLabel,
      ),
    );
  }

  @override
  State<SafetyReportSheet> createState() => _SafetyReportSheetState();
}

class _SafetyReportSheetState extends State<SafetyReportSheet> {
  static const List<String> _reasons = [
    'Child Safety / CSAE',
    'Harassment or Abuse',
    'Inappropriate Content',
    'Spam or Scam',
    'General Feedback / Other',
  ];

  String _selectedReason = _reasons.first;
  final TextEditingController _descriptionController = TextEditingController();
  bool _isSubmitting = false;
  String? _errorText;

  @override
  void dispose() {
    _descriptionController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_isSubmitting) return;
    setState(() {
      _isSubmitting = true;
      _errorText = null;
    });

    final result = await SafetyReportApiService.submitSafetyReport(
      targetType: widget.targetType,
      reportedUserId: widget.reportedUserId,
      targetId: widget.targetId,
      reason: _selectedReason,
      description: _descriptionController.text.trim(),
    );

    if (!mounted) return;

    if (result.success) {
      final messenger = ScaffoldMessenger.maybeOf(context);
      Navigator.of(context).pop();
      messenger?.showSnackBar(
        const SnackBar(
          content: Text(
            'Thank you. Your report has been submitted and will be reviewed promptly.',
          ),
          backgroundColor: Color(0xFF00C853),
          duration: Duration(seconds: 4),
        ),
      );
    } else {
      setState(() {
        _isSubmitting = false;
        _errorText = result.message;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;

    return Container(
      decoration: const BoxDecoration(
        color: Color(0xFF1B182C),
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      padding: EdgeInsets.fromLTRB(20, 14, 20, 20 + bottomInset),
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: Colors.white24,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFF5252).withValues(alpha: 0.16),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Icon(
                      Icons.shield_outlined,
                      color: Color(0xFFFF5252),
                      size: 22,
                    ),
                  ),
                  const SizedBox(width: 12),
                  const Expanded(
                    child: Text(
                      'Report / Safety Feedback',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close_rounded, color: Colors.white70),
                    onPressed: _isSubmitting ? null : () => Navigator.of(context).pop(),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              const Text(
                'Your report stays inside the app and is reviewed by our moderation team.',
                style: TextStyle(
                  color: Colors.white70,
                  fontSize: 13,
                  height: 1.4,
                ),
              ),
              if (widget.targetLabel != null && widget.targetLabel!.trim().isNotEmpty) ...[
                const SizedBox(height: 8),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.06),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    'Reporting: ${widget.targetLabel}',
                    style: const TextStyle(color: Colors.white70, fontSize: 12),
                  ),
                ),
              ],
              const SizedBox(height: 14),
              const Text(
                'Select a Reason',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 13.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 6),
              ..._reasons.map((reason) {
                final isCsae = reason == 'Child Safety / CSAE';
                final isSelected = _selectedReason == reason;
                return Container(
                  margin: const EdgeInsets.only(bottom: 6),
                  decoration: BoxDecoration(
                    color: isSelected
                        ? (isCsae
                            ? const Color(0xFFFF5252).withValues(alpha: 0.16)
                            : AppColors.neonPink.withValues(alpha: 0.14))
                        : Colors.white.withValues(alpha: 0.04),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: isSelected
                          ? (isCsae ? const Color(0xFFFF5252) : AppColors.neonPink)
                          : Colors.white.withValues(alpha: 0.08),
                    ),
                  ),
                  child: RadioListTile<String>(
                    value: reason,
                    groupValue: _selectedReason,
                    dense: true,
                    contentPadding: const EdgeInsets.symmetric(horizontal: 8),
                    activeColor: isCsae ? const Color(0xFFFF5252) : AppColors.neonPink,
                    title: Row(
                      children: [
                        Expanded(
                          child: Text(
                            reason,
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 13.5,
                              fontWeight: isCsae || isSelected
                                  ? FontWeight.w600
                                  : FontWeight.normal,
                            ),
                          ),
                        ),
                        if (isCsae)
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                            decoration: BoxDecoration(
                              color: const Color(0xFFFF5252).withValues(alpha: 0.2),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: const Text(
                              'Priority',
                              style: TextStyle(
                                color: Color(0xFFFF8A80),
                                fontSize: 10.5,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                      ],
                    ),
                    onChanged: _isSubmitting
                        ? null
                        : (val) {
                            if (val != null) {
                              setState(() => _selectedReason = val);
                            }
                          },
                  ),
                );
              }),
              const SizedBox(height: 10),
              TextFormField(
                controller: _descriptionController,
                enabled: !_isSubmitting,
                maxLines: 3,
                maxLength: 2000,
                style: const TextStyle(color: Colors.white, fontSize: 13.5),
                decoration: InputDecoration(
                  hintText: 'Describe the issue or feedback...',
                  hintStyle: const TextStyle(color: Colors.white38, fontSize: 13),
                  counterStyle: const TextStyle(color: Colors.white38, fontSize: 11),
                  filled: true,
                  fillColor: Colors.white.withValues(alpha: 0.06),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide(color: Colors.white.withValues(alpha: 0.12)),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide(color: Colors.white.withValues(alpha: 0.12)),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: const BorderSide(color: AppColors.neonPink),
                  ),
                ),
              ),
              if (_errorText != null) ...[
                const SizedBox(height: 8),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFF5252).withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: const Color(0xFFFF5252).withValues(alpha: 0.5)),
                  ),
                  child: Text(
                    _errorText!,
                    style: const TextStyle(color: Color(0xFFFF8A80), fontSize: 12.5),
                  ),
                ),
              ],
              const SizedBox(height: 14),
              SizedBox(
                width: double.infinity,
                height: 48,
                child: ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFFFF5252),
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  onPressed: _isSubmitting ? null : _submit,
                  child: _isSubmitting
                      ? const SizedBox(
                          width: 22,
                          height: 22,
                          child: CircularProgressIndicator(
                            strokeWidth: 2.5,
                            color: Colors.white,
                          ),
                        )
                      : const Text(
                          'Submit Report',
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
