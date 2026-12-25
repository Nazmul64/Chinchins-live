import 'dart:async';
import 'package:flutter/material.dart';
import 'package:gift_player_flutter/gift_player_flutter.dart';
import 'animated_video_frame_mobile.dart';
import 'cached_image_loader.dart';

bool _isVideoGiftUrl(String url) {
  final l = url.toLowerCase();
  return l.contains('.mp4') || l.contains('.webm') || l.contains('.mov') || l.contains('.m4v');
}

/// Native Android & iOS Live Stream Gift Queue powered by gift_player_flutter ^0.1.4
/// plus fullscreen native MP4/WebM video gift playback.
/// Supports Video (MP4/WebM), SVGA (1.x & 2.x), PAG (libpag), GIF, and Animated/Static WebP.
class ChinchinsGiftQueue {
  late final GiftQueueController _queueController;
  final ValueNotifier<int> activeCombo = ValueNotifier<int>(0);
  final ValueNotifier<String?> activeSenderLabel = ValueNotifier<String?>(null);
  final ValueNotifier<String?> activeVideoUrl = ValueNotifier<String?>(null);
  Timer? _videoTimer;
  final List<void Function()> _unsubs = [];

  ChinchinsGiftQueue() {
    _queueController = GiftQueueController(
      queueOptions: const GiftQueueOptions(
        maxLength: 50,
        preloadAhead: 2,
        coalesce: true,
      ),
    );

    _unsubs.add(
      _queueController.queue.onItemStart.listen((item) {
        activeCombo.value = item.count;
      }),
    );
    _unsubs.add(
      _queueController.queue.onItemEnd.listen((_) {
        activeCombo.value = 0;
        activeSenderLabel.value = null;
      }),
    );
    _unsubs.add(
      _queueController.queue.onItemError.listen((err) {
        debugPrint('[ChinchinsGiftQueue] Skipped broken gift ${err.item.src}: ${err.error.code}');
        activeCombo.value = 0;
        activeSenderLabel.value = null;
      }),
    );
  }

  void enqueue({
    required String url,
    int priority = 5,
    String? senderName,
    String? senderAvatarUrl,
    String? giftName,
  }) {
    final cleanUrl = CachedImageLoader.normalize(url);
    if (cleanUrl.isEmpty) return;

    if (_isVideoGiftUrl(cleanUrl)) {
      _videoTimer?.cancel();
      activeVideoUrl.value = cleanUrl;
      activeSenderLabel.value = '${senderName ?? 'User'} sent ${giftName ?? 'Gift'}';
      _videoTimer = Timer(const Duration(seconds: 6), () {
        activeVideoUrl.value = null;
        activeSenderLabel.value = null;
      });
      return;
    }

    final replacements = <String, Replacement>{};
    if (senderName != null && senderName.trim().isNotEmpty) {
      replacements['name'] = Replacement.text(
        senderName.trim(),
        style: const GiftTextStyle(size: 36, color: Colors.white),
      );
      activeSenderLabel.value = '$senderName${giftName != null ? ' · $giftName' : ''}';
    }
    if (senderAvatarUrl != null && senderAvatarUrl.trim().isNotEmpty) {
      final cleanAvatar = CachedImageLoader.normalize(senderAvatarUrl);
      if (cleanAvatar.startsWith('http')) {
        replacements['avatar'] = Replacement.image(cleanAvatar);
      }
    }

    _queueController.queue.add(
      cleanUrl,
      priority: priority,
      replacements: replacements.isEmpty ? null : replacements,
    );
  }

  /// Transparent full-screen gift animation overlay (never blocks live video touches).
  Widget buildOverlay({double? width, double? height}) {
    return IgnorePointer(
      child: Stack(
        alignment: Alignment.center,
        children: [
          SizedBox(
            width: width ?? double.infinity,
            height: height ?? double.infinity,
            child: GiftPlayerSurface(player: _queueController.player),
          ),
          // Fullscreen MP4/WebM video gift layer
          ValueListenableBuilder<String?>(
            valueListenable: activeVideoUrl,
            builder: (context, videoUrl, _) {
              if (videoUrl == null || videoUrl.isEmpty) return const SizedBox.shrink();
              final screen = MediaQuery.of(context).size;
              final side = screen.width < screen.height ? screen.width : screen.height;
              return Positioned.fill(
                child: Center(
                  child: buildAnimatedVideoFrameOverlay(videoUrl, size: side, scale: 1.0),
                ),
              );
            },
          ),
          // Combo xN floating pill when identical gifts coalesce
          ValueListenableBuilder<int>(
            valueListenable: activeCombo,
            builder: (_, combo, _) {
              if (combo <= 1) return const SizedBox.shrink();
              return Positioned(
                top: 90,
                right: 18,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(colors: [Color(0xFFFFD700), Color(0xFFFF2A6D)]),
                    borderRadius: BorderRadius.circular(24),
                    boxShadow: [BoxShadow(color: Colors.amber.withValues(alpha: 0.6), blurRadius: 12)],
                  ),
                  child: Text(
                    'x$combo COMBO!',
                    style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 16),
                  ),
                ),
              );
            },
          ),
        ],
      ),
    );
  }

  void dispose() {
    _videoTimer?.cancel();
    for (final unsub in _unsubs) {
      try {
        unsub();
      } catch (_) {}
    }
    _queueController.dispose();
    activeVideoUrl.dispose();
    activeCombo.dispose();
    activeSenderLabel.dispose();
  }
}

/// Declarative Video / SVGA / PAG / GIF / WebP player for Avatar Frames, Badges & Single Gifts.
Widget buildGiftPlayerAssetView(
  String url, {
  double width = 76,
  double height = 76,
  int loops = 0,
  VoidCallback? onEnd,
}) {
  final cleanUrl = CachedImageLoader.normalize(url);
  if (cleanUrl.isEmpty) return SizedBox(width: width, height: height);

  if (_isVideoGiftUrl(cleanUrl)) {
    return buildAnimatedVideoFrameOverlay(cleanUrl, size: width, scale: 1.0);
  }

  return IgnorePointer(
    child: SizedBox(
      width: width,
      height: height,
      child: GiftPlayerView(
        src: cleanUrl,
        loops: loops,
        onEnd: onEnd,
      ),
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
