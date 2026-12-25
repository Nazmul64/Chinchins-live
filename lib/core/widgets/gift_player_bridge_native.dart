import 'package:flutter/material.dart';
import 'package:gift_player_flutter/gift_player_flutter.dart';
import 'cached_image_loader.dart';

/// Native Android & iOS Live Stream Gift Queue powered by gift_player_flutter ^0.1.4.
/// Supports SVGA (1.x & 2.x), PAG (libpag), GIF, and Animated/Static WebP with:
/// - Priority queue + combo coalescing (x10 badge)
/// - Preload ahead (2 gifts) + 100 MB disk cache + 64 MB LRU RAM cache
/// - Dynamic sender name & avatar replacement inside SVGA/PAG layers
class ChinchinsGiftQueue {
  late final GiftQueueController _queueController;
  final ValueNotifier<int> activeCombo = ValueNotifier<int>(0);
  final ValueNotifier<String?> activeSenderLabel = ValueNotifier<String?>(null);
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
    for (final unsub in _unsubs) {
      try {
        unsub();
      } catch (_) {}
    }
    _queueController.dispose();
    activeCombo.dispose();
    activeSenderLabel.dispose();
  }
}

/// Declarative SVGA / PAG / GIF / WebP player for Avatar Frames, Badges & Single Gifts.
Widget buildGiftPlayerAssetView(
  String url, {
  double width = 76,
  double height = 76,
  int loops = 0,
  VoidCallback? onEnd,
}) {
  final cleanUrl = CachedImageLoader.normalize(url);
  if (cleanUrl.isEmpty) return SizedBox(width: width, height: height);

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
  return l.contains('.svga') || l.contains('.pag') || l.contains('.gif') || l.contains('.webp');
}
