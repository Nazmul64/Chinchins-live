import 'package:flutter/material.dart';
import 'cached_image_loader.dart';

/// Unified controller for queuing animated gifts (SVGA, PAG, GIF, WebP) in Live Rooms.
/// Web stub implementation (real native engine runs on Android/iOS via gift_player_bridge_native.dart).
class ChinchinsGiftQueue {
  final ValueNotifier<String?> activeBanner = ValueNotifier<String?>(null);
  final ValueNotifier<int> activeCombo = ValueNotifier<int>(0);

  void enqueue({
    required String url,
    int priority = 5,
    String? senderName,
    String? senderAvatarUrl,
    String? giftName,
  }) {
    if (url.trim().isEmpty) return;
    activeCombo.value = activeCombo.value + 1;
    activeBanner.value = '${senderName ?? 'User'} sent ${giftName ?? 'Gift'}';
    Future.delayed(const Duration(seconds: 3), () {
      activeBanner.value = null;
      activeCombo.value = 0;
    });
  }

  Widget buildOverlay({double? width, double? height}) {
    return IgnorePointer(
      child: ValueListenableBuilder<String?>(
        valueListenable: activeBanner,
        builder: (_, text, _) {
          if (text == null) return const SizedBox.shrink();
          return Align(
            alignment: Alignment.center,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
              decoration: BoxDecoration(
                color: Colors.black54,
                borderRadius: BorderRadius.circular(24),
                border: Border.all(color: Colors.amberAccent),
              ),
              child: Text(
                '🎁 $text',
                style: const TextStyle(color: Colors.amberAccent, fontWeight: FontWeight.w800, fontSize: 15),
              ),
            ),
          );
        },
      ),
    );
  }

  void dispose() {
    activeBanner.dispose();
    activeCombo.dispose();
  }
}

/// Looping SVGA / PAG / GIF / WebP avatar frame or badge player.
/// On Chrome Web, falls back to CachedImageLoader for image formats.
Widget buildGiftPlayerAssetView(
  String url, {
  double width = 76,
  double height = 76,
  int loops = 0,
  VoidCallback? onEnd,
}) {
  final lower = url.toLowerCase();
  if (lower.contains('.svga') || lower.contains('.pag')) {
    return SizedBox(width: width, height: height);
  }
  return IgnorePointer(
    child: CachedImageLoader(
      imageUrl: url,
      width: width,
      height: height,
      fit: BoxFit.contain,
    ),
  );
}

bool isGiftPlayerFormat(String? url) {
  if (url == null || url.isEmpty) return false;
  final l = url.toLowerCase();
  return l.contains('.svga') || l.contains('.pag') || l.contains('.gif') || l.contains('.webp');
}
