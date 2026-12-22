import 'dart:async';
import 'package:flutter/material.dart';
import '../models/cohost_models.dart';

/// Host B Incoming Co-host Invitation Popup:
/// - Displays inviter profile picture, username, RTC provider badge
/// - Live expiration countdown timer (auto-closes on 0s)
/// - Accept & Reject buttons
class CohostIncomingDialog extends StatefulWidget {
  final CohostInvitationModel invitation;
  final VoidCallback onAccept;
  final VoidCallback onReject;

  const CohostIncomingDialog({
    super.key,
    required this.invitation,
    required this.onAccept,
    required this.onReject,
  });

  @override
  State<CohostIncomingDialog> createState() => _CohostIncomingDialogState();
}

class _CohostIncomingDialogState extends State<CohostIncomingDialog> {
  late int _secondsLeft;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _secondsLeft = widget.invitation.secondsLeft > 0 ? widget.invitation.secondsLeft : 45;
    _timer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) {
        t.cancel();
        return;
      }
      if (_secondsLeft <= 1) {
        t.cancel();
        Navigator.of(context).maybePop();
      } else {
        setState(() => _secondsLeft--);
      }
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final inviter = widget.invitation.inviter;
    return Dialog(
      backgroundColor: Colors.transparent,
      child: Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFF1D1338), Color(0xFF120C24)],
          ),
          borderRadius: BorderRadius.circular(24),
          border: Border.all(color: const Color(0xFFFF168B).withValues(alpha: 0.65), width: 1.5),
          boxShadow: [
            BoxShadow(color: const Color(0xFFD500F9).withValues(alpha: 0.35), blurRadius: 24),
          ],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
              decoration: BoxDecoration(
                color: const Color(0xFFFF168B).withValues(alpha: 0.2),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Text(
                '⚡ CO-HOST VS INVITATION • ${_secondsLeft}s',
                style: const TextStyle(
                  color: Color(0xFFFFD54F),
                  fontWeight: FontWeight.w800,
                  fontSize: 11,
                ),
              ),
            ),
            const SizedBox(height: 16),
            CircleAvatar(
              radius: 36,
              backgroundColor: const Color(0xFF7C3AED),
              backgroundImage: (inviter?.avatarUrl.isNotEmpty ?? false)
                  ? NetworkImage(inviter!.avatarUrl)
                  : null,
              child: (inviter?.avatarUrl.isEmpty ?? true)
                  ? const Icon(Icons.person, color: Colors.white, size: 34)
                  : null,
            ),
            const SizedBox(height: 12),
            Text(
              inviter?.name ?? 'Live Host',
              style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 6),
            const Text(
              'invited you to join their Live Stream as Co-Host!',
              textAlign: TextAlign.center,
              style: TextStyle(color: Colors.white70, fontSize: 13),
            ),
            const SizedBox(height: 20),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () {
                      Navigator.of(context).pop();
                      widget.onReject();
                    },
                    style: OutlinedButton.styleFrom(
                      foregroundColor: Colors.white70,
                      side: const BorderSide(color: Colors.white24),
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                    ),
                    child: const Text('Reject'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: ElevatedButton(
                    onPressed: () {
                      Navigator.of(context).pop();
                      widget.onAccept();
                    },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFFFF168B),
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                    ),
                    child: const Text('Accept VS', style: TextStyle(fontWeight: FontWeight.bold)),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
