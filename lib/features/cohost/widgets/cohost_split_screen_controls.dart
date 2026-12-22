import 'package:flutter/material.dart';

/// Two-Person Split-Screen Co-Host Control Bar:
/// - Microphone mute/unmute
/// - Camera enable/disable
/// - Switch front/rear camera
/// - Remove Co-host (Host A) / Leave Co-host (Host B) / End Session
/// - Connection status indicator pill (Connected / Reconnecting)
class CohostSplitScreenControls extends StatelessWidget {
  final bool isPrimaryHost;
  final bool isMuted;
  final bool isCameraOff;
  final String connectionStatus; // connected | reconnecting | connecting
  final VoidCallback onToggleMute;
  final VoidCallback onToggleCamera;
  final VoidCallback onSwitchCamera;
  final VoidCallback? onRemoveCohost;
  final VoidCallback onLeaveOrEnd;

  const CohostSplitScreenControls({
    super.key,
    required this.isPrimaryHost,
    required this.isMuted,
    required this.isCameraOff,
    this.connectionStatus = 'connected',
    required this.onToggleMute,
    required this.onToggleCamera,
    required this.onSwitchCamera,
    this.onRemoveCohost,
    required this.onLeaveOrEnd,
  });

  @override
  Widget build(BuildContext context) {
    final isReconnecting = connectionStatus == 'reconnecting' || connectionStatus == 'connecting';

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.62),
        borderRadius: BorderRadius.circular(28),
        border: Border.all(color: Colors.white12),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Connection Status Pill
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            decoration: BoxDecoration(
              color: (isReconnecting ? Colors.amber : Colors.greenAccent).withValues(alpha: 0.18),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 7,
                  height: 7,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: isReconnecting ? Colors.amber : Colors.greenAccent,
                  ),
                ),
                const SizedBox(width: 5),
                Text(
                  isReconnecting ? 'Reconnecting' : 'VS Live',
                  style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.bold),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          _ctrlBtn(
            icon: isMuted ? Icons.mic_off_rounded : Icons.mic_rounded,
            active: !isMuted,
            onTap: onToggleMute,
          ),
          const SizedBox(width: 6),
          _ctrlBtn(
            icon: isCameraOff ? Icons.videocam_off_rounded : Icons.videocam_rounded,
            active: !isCameraOff,
            onTap: onToggleCamera,
          ),
          const SizedBox(width: 6),
          _ctrlBtn(
            icon: Icons.cameraswitch_rounded,
            active: true,
            onTap: onSwitchCamera,
          ),
          if (isPrimaryHost && onRemoveCohost != null) ...[
            const SizedBox(width: 6),
            _ctrlBtn(
              icon: Icons.person_remove_rounded,
              active: false,
              danger: true,
              onTap: onRemoveCohost!,
            ),
          ],
          const SizedBox(width: 6),
          InkWell(
            onTap: onLeaveOrEnd,
            borderRadius: BorderRadius.circular(18),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: Colors.redAccent,
                borderRadius: BorderRadius.circular(18),
              ),
              child: Text(
                isPrimaryHost ? 'End VS' : 'Leave',
                style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.bold),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _ctrlBtn({
    required IconData icon,
    required bool active,
    bool danger = false,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(18),
      child: Container(
        width: 32,
        height: 32,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: danger
              ? Colors.redAccent.withValues(alpha: 0.25)
              : (active ? Colors.white.withValues(alpha: 0.14) : Colors.redAccent.withValues(alpha: 0.35)),
        ),
        child: Icon(icon, color: Colors.white, size: 17),
      ),
    );
  }
}
