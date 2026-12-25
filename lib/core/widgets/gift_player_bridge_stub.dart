import 'dart:async';
import 'package:flutter/material.dart';
import 'animated_video_frame_web.dart';
import 'cached_image_loader.dart';

bool _isVideoGiftUrl(String url) {
  final l = url.toLowerCase();
  return l.contains('.mp4') || l.contains('.webm') || l.contains('.mov') || l.contains('.m4v');
}

/// Unified controller for queuing animated gifts (Video MP4/WebM, SVGA, PAG, GIF, WebP) in Live Rooms.
/// Web implementation (plays fullscreen HTML5 video gifts & GIF/WebP overlays; native SVGA/PAG runs on Android/iOS).
class ChinchinsGiftQueue {
  final ValueNotifier<String?> activeBanner = ValueNotifier<String?>(null);
  final ValueNotifier<String?> activeMediaUrl = ValueNotifier<String?>(null);
  final ValueNotifier<int> activeCombo = ValueNotifier<int>(0);
  Timer? _clearTimer;

  void enqueue({
    required String url,
    int priority = 5,
    String? senderName,
    String? senderAvatarUrl,
    String? giftName,
  }) {
    final cleanUrl = CachedImageLoader.normalize(url);
    if (cleanUrl.trim().isEmpty) return;

    _clearTimer?.cancel();
    activeCombo.value = activeCombo.value + 1;
    activeMediaUrl.value = cleanUrl;
    activeBanner.value = '${senderName ?? 'User'} sent ${giftName ?? 'Gift'}';

    final duration = _isVideoGiftUrl(cleanUrl)
        ? const Duration(seconds: 6)
        : const Duration(seconds: 4);

    _clearTimer = Timer(duration, () {
      activeMediaUrl.value = null;
      activeBanner.value = null;
      activeCombo.value = 0;
    });
  }

  Widget buildOverlay({double? width, double? height}) {
    return IgnorePointer(
      child: ValueListenableBuilder<String?>(
        valueListenable: activeMediaUrl,
        builder: (context, url, _) {
          if (url == null || url.isEmpty) return const SizedBox.shrink();
          final screen = MediaQuery.of(context).size;
          final w = width ?? screen.width;
          final h = height ?? screen.height;
          return SizedBox(
            width: w,
            height: h,
            child: Stack(
              alignment: Alignment.center,
              children: [
                if (_isVideoGiftUrl(url))
                  Positioned.fill(
                    child: Center(
                      child: buildAnimatedVideoFrameOverlay(
                        url,
                        size: w < h ? w : h,
                        scale: 1.0,
                      ),
                    ),
                  )
                else if (!url.toLowerCase().contains('.svga') && !url.toLowerCase().contains('.pag'))
                  Center(
                    child: CachedImageLoader(
                      imageUrl: url,
                      width: w * 0.72,
                      height: h * 0.55,
                      fit: BoxFit.contain,
                    ),
                  ),
                ValueListenableBuilder<String?>(
                  valueListenable: activeBanner,
                  builder: (_, text, _) {
                    if (text == null) return const SizedBox.shrink();
                    return Positioned(
                      bottom: 130,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 9),
                        decoration: BoxDecoration(
                          gradient: const LinearGradient(colors: [Color(0xDD1A0B2E), Color(0xDD4A148C)]),
                          borderRadius: BorderRadius.circular(24),
                          border: Border.all(color: Colors.amberAccent, width: 1.4),
                          boxShadow: [BoxShadow(color: Colors.amber.withValues(alpha: 0.35), blurRadius: 12)],
                        ),
                        child: Text(
                          '🎁 $text',
                          style: const TextStyle(color: Colors.amberAccent, fontWeight: FontWeight.w800, fontSize: 14),
                        ),
                      ),
                    );
                  },
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  void dispose() {
    _clearTimer?.cancel();
    activeMediaUrl.dispose();
    activeBanner.dispose();
    activeCombo.dispose();
  }
}

/// Looping Video / SVGA / PAG / GIF / WebP avatar frame or badge player.
Widget buildGiftPlayerAssetView(
  String url, {
  double width = 76,
  double height = 76,
  int loops = 0,
  VoidCallback? onEnd,
}) {
  final cleanUrl = CachedImageLoader.normalize(url);
  final lower = cleanUrl.toLowerCase();
  if (_isVideoGiftUrl(cleanUrl)) {
    return buildAnimatedVideoFrameOverlay(cleanUrl, size: width, scale: 1.0);
  }
  if (lower.contains('.svga') || lower.contains('.pag')) {
    return SizedBox(width: width, height: height);
  }
  return IgnorePointer(
    child: CachedImageLoader(
      imageUrl: cleanUrl,
      width: width,
      height: height,
      fit: BoxFit.contain,
    ),
  );
}

bool isGiftPlayerFormat(String? url) {
  if (url == null || url.isEmpty) return false;
  final l = url.toLowerCase();
  return l.contains('.svga') ||
      l.contains('.pag') ||
      l.contains('.gif') ||
      l.contains('.webp') ||
      l.contains('.mp4') ||
      l.contains('.webm') ||
      l.contains('.mov') ||
      l.contains('.m4v');
}
