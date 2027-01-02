import 'dart:async';
import 'package:flutter/material.dart';
import '../theme/app_colors.dart';
import 'cached_image_loader.dart';

/// Transition screen shown to all joined users/viewers when the Host ends
/// a Party Room or Live Stream. Displays a brief message and automatically
/// returns the user to the Home Screen after ~1.5 seconds.
class HostEndedRoomScreen extends StatefulWidget {
  final String title;
  final String subtitle;
  final String hostName;
  final String hostAvatar;
  final Duration autoRedirectDelay;

  const HostEndedRoomScreen({
    super.key,
    required this.title,
    this.subtitle = 'Returning to Home...',
    required this.hostName,
    this.hostAvatar = '',
    this.autoRedirectDelay = const Duration(milliseconds: 1500),
  });

  static void showAndRedirectHome(
    BuildContext context, {
    required String title,
    required String hostName,
    String hostAvatar = '',
  }) {
    Navigator.of(context).pushReplacement(
      MaterialPageRoute(
        builder: (_) => HostEndedRoomScreen(
          title: title,
          hostName: hostName,
          hostAvatar: hostAvatar,
        ),
      ),
    );
  }

  @override
  State<HostEndedRoomScreen> createState() => _HostEndedRoomScreenState();
}

class _HostEndedRoomScreenState extends State<HostEndedRoomScreen> {
  Timer? _redirectTimer;

  @override
  void initState() {
    super.initState();
    _redirectTimer = Timer(widget.autoRedirectDelay, _goHome);
  }

  @override
  void dispose() {
    _redirectTimer?.cancel();
    super.dispose();
  }

  void _goHome() {
    _redirectTimer?.cancel();
    if (!mounted) return;
    Navigator.of(context).popUntil((route) => route.isFirst);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.backgroundDark,
      body: Container(
        width: double.infinity,
        height: double.infinity,
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            colors: [Color(0xFF1F1135), Color(0xFF0E0A18)],
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
          ),
        ),
        child: SafeArea(
          child: Center(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 28),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Container(
                    padding: const EdgeInsets.all(4),
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(color: AppColors.neonPink, width: 2),
                    ),
                    child: ClipOval(
                      child: CachedImageLoader(
                        imageUrl: widget.hostAvatar,
                        width: 84,
                        height: 84,
                        memCacheWidth: 200,
                      ),
                    ),
                  ),
                  const SizedBox(height: 18),
                  Text(
                    widget.title,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 20,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    '${widget.hostName} has ended this session.\n${widget.subtitle}',
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: Colors.white60, fontSize: 13.5, height: 1.4),
                  ),
                  const SizedBox(height: 24),
                  ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.neonPink,
                      padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 12),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
                    ),
                    onPressed: _goHome,
                    child: const Text(
                      'Go to Home',
                      style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
