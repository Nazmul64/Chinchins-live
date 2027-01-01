import 'dart:async';
import 'package:flutter/material.dart';
import '../../../core/models/gift_item.dart';
import '../../../core/models/model_profile.dart';
import '../../../core/services/gifts_api_service.dart';
import '../../../core/services/live_sync_service.dart';
import '../../../core/widgets/cached_image_loader.dart';
import '../../../core/widgets/gift_player_bridge.dart';
import '../../../core/widgets/animated_video_frame_mobile.dart'
    if (dart.library.html) '../../../core/widgets/animated_video_frame_web.dart';
import '../screens/gifts_received_screen.dart';
import 'folder_tab_card.dart';

class GiftsReceivedCard extends StatefulWidget {
  final String userId;
  final ModelProfile? model;
  final String? bgImageUrl;
  final String? topRightIconUrl;

  const GiftsReceivedCard({
    super.key,
    required this.userId,
    this.model,
    this.bgImageUrl,
    this.topRightIconUrl,
  });

  @override
  State<GiftsReceivedCard> createState() => _GiftsReceivedCardState();
}

class _GiftsReceivedCardState extends State<GiftsReceivedCard> {
  UserGiftsData? _giftsData;
  StreamSubscription<LiveSyncEvent>? _syncSub;

  @override
  void initState() {
    super.initState();
    _giftsData = GiftsApiService.getCachedReceivedGifts(widget.userId);
    _loadGifts();
    _syncSub = LiveSyncService.instance.onDomains(
      {'gifts', 'wallet'},
      () {
        if (mounted) _loadGifts();
      },
      onUserChange: true,
    );
  }

  @override
  void dispose() {
    _syncSub?.cancel();
    super.dispose();
  }

  @override
  void didUpdateWidget(covariant GiftsReceivedCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.userId != widget.userId) {
      _giftsData = GiftsApiService.getCachedReceivedGifts(widget.userId);
      _loadGifts();
    }
  }

  Future<void> _loadGifts() async {
    final data = await GiftsApiService.getReceivedGifts(widget.userId, forceRefresh: true);
    if (mounted) {
      setState(() {
        _giftsData = data;
      });
    }
  }

  void _openFullGiftsReceivedScreen() {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => GiftsReceivedScreen(
          userId: widget.userId,
          userName: widget.model?.name ?? 'Host',
          userAvatar: widget.model?.avatarUrl,
        ),
      ),
    ).then((_) {
      _loadGifts();
    });
  }

  @override
  Widget build(BuildContext context) {
    final actualGifts = _giftsData?.profilePreviewGifts ?? [];

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: FolderTabShowcaseCard(
        gradientColors: const [
          Color(0xFF4B3A26), // Warm champagne gold-bronze folder tab matching screenshot
          Color(0xFF281F1A),
        ],
        innerTrayColor: const Color(0xFF191528).withValues(alpha: 0.90),
        bgImageUrl: widget.bgImageUrl,
        topRightIconUrl: widget.topRightIconUrl,
        onHeaderTap: _openFullGiftsReceivedScreen,
        fallbackTopRightIcon: const Text('🎁', style: TextStyle(fontSize: 42)),
        headerTitle: const Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'Gifts Received',
              style: TextStyle(
                color: Color(0xFFFFD9A0),
                fontSize: 15,
                fontWeight: FontWeight.w800,
                letterSpacing: 0.2,
              ),
            ),
            SizedBox(width: 4),
            Icon(
              Icons.chevron_right_rounded,
              color: Color(0xFFFFD9A0),
              size: 18,
            ),
          ],
        ),
        child: actualGifts.isEmpty
            ? Padding(
                padding: const EdgeInsets.symmetric(vertical: 18),
                child: Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.card_giftcard_rounded,
                        color: Colors.white24,
                        size: 34,
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'No gifts received yet',
                        style: TextStyle(
                          color: Colors.white.withValues(alpha: 0.55),
                          fontSize: 13,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                  ),
                ),
              )
            : GridView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: actualGifts.length > 8 ? 8 : actualGifts.length,
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 4,
                  crossAxisSpacing: 8,
                  mainAxisSpacing: 10,
                  childAspectRatio: 0.72,
                ),
                itemBuilder: (context, index) {
                  final gift = actualGifts[index];
                  return GestureDetector(
                    onTap: _openFullGiftsReceivedScreen,
                    child: _buildGiftSlot(gift),
                  );
                },
              ),
      ),
    );
  }

  bool _isVideoUrl(String? url) {
    if (url == null || url.isEmpty) return false;
    final l = url.split('?').first.toLowerCase();
    return l.endsWith('.mp4') || l.endsWith('.webm') || l.endsWith('.mov') || l.endsWith('.m4v');
  }

  Widget _buildGiftMedia(GiftItem gift) {
    final anim = gift.animationUrl ?? '';
    final cleanAnim = anim.isNotEmpty ? CachedImageLoader.normalize(anim) : '';
    final cleanImg = gift.imageUrl.isNotEmpty ? CachedImageLoader.normalize(gift.imageUrl) : '';

    if (cleanAnim.isNotEmpty && _isVideoUrl(cleanAnim)) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(10),
        child: buildAnimatedVideoFrameOverlay(cleanAnim, size: 46, scale: 1.08),
      );
    }
    if (cleanImg.isNotEmpty && _isVideoUrl(cleanImg)) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(10),
        child: buildAnimatedVideoFrameOverlay(cleanImg, size: 46, scale: 1.08),
      );
    }
    if (cleanAnim.isNotEmpty && isGiftPlayerFormat(cleanAnim)) {
      return buildGiftPlayerAssetView(cleanAnim, width: 46, height: 46, loops: 0);
    }
    if (cleanImg.isNotEmpty) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(10),
        child: CachedImageLoader(imageUrl: cleanImg, fit: BoxFit.contain),
      );
    }
    return Center(
      child: Text(gift.emoji, style: const TextStyle(fontSize: 26)),
    );
  }

  Widget _buildGiftSlot(GiftItem gift) {
    return Container(
      decoration: BoxDecoration(
        color: const Color(0xFF282046).withValues(alpha: 0.75), // Dark purple glass slot
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: const Color(0xFF67E8F9).withValues(alpha: 0.15),
          width: 0.8,
        ),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          // Gift Video / Animation / Art
          Expanded(
            child: Padding(
              padding: const EdgeInsets.only(top: 6, left: 6, right: 6, bottom: 2),
              child: Center(child: _buildGiftMedia(gift)),
            ),
          ),

          // Diamond Coin Badge (e.g. 💎 18.88K, 💎 9.99K) matching Screenshot 1
          Container(
            margin: const EdgeInsets.symmetric(horizontal: 4),
            padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [Color(0xFF38BDF8), Color(0xFF6366F1)], // Cyan to Indigo
                begin: Alignment.centerLeft,
                end: Alignment.centerRight,
              ),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.diamond_rounded,
                  size: 8.5,
                  color: Color(0xFFE0F2FE),
                ),
                const SizedBox(width: 2),
                Text(
                  gift.displayCoins,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 8.5,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 2),

          // Multiplier Count (e.g. ×2, ×50, ×13) matching Screenshot 1
          Padding(
            padding: const EdgeInsets.only(bottom: 4),
            child: Text(
              '×${gift.receivedCount > 0 ? gift.receivedCount : 1}',
              style: TextStyle(
                color: Colors.white.withValues(alpha: 0.7),
                fontSize: 10,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

