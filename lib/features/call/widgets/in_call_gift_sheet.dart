import 'dart:async';
import 'package:flutter/material.dart';
import '../../../core/models/gift_item.dart';
import '../../../core/services/app_cache_service.dart';
import '../../../core/services/gifts_api_service.dart';
import '../../../core/services/hive_cache_service.dart';
import '../../../core/services/live_sync_service.dart';
import '../../../core/widgets/cached_image_loader.dart';
import '../../../core/widgets/gift_player_bridge.dart';
import '../../../core/widgets/animated_video_frame_mobile.dart'
    if (dart.library.html) '../../../core/widgets/animated_video_frame_web.dart';
import '../../wallet/services/wallet_api_service.dart';
import '../../wallet/widgets/recharge_gems_sheet.dart';
import 'gift_animation_overlay.dart';

class InCallGiftSheet extends StatefulWidget {
  final dynamic receiverId;
  final String receiverName;
  final dynamic callSessionId;
  final dynamic streamId;
  final String contextType; // 'call' or 'live'
  final Function(ActiveGiftAnimation gift)? onGiftSent;

  const InCallGiftSheet({
    super.key,
    required this.receiverId,
    required this.receiverName,
    this.callSessionId,
    this.streamId,
    this.contextType = 'call',
    this.onGiftSent,
  });

  static void show(
    BuildContext context, {
    required dynamic receiverId,
    required String receiverName,
    dynamic callSessionId,
    dynamic streamId,
    String contextType = 'call',
    Function(ActiveGiftAnimation gift)? onGiftSent,
  }) {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (ctx) => InCallGiftSheet(
        receiverId: receiverId,
        receiverName: receiverName,
        callSessionId: callSessionId,
        streamId: streamId,
        contextType: contextType,
        onGiftSent: onGiftSent,
      ),
    );
  }

  @override
  State<InCallGiftSheet> createState() => _InCallGiftSheetState();
}

class _InCallGiftSheetState extends State<InCallGiftSheet> {
  List<GiftItem> _gifts = [];
  int _userCoins = 0;
  GiftItem? _selectedGift;
  int _selectedQuantity = 1;
  bool _isSending = false;
  StreamSubscription<LiveSyncEvent>? _syncSub;

  @override
  void initState() {
    super.initState();
    _userCoins = WalletApiService.getCachedCoins();

    // ⚡ Zero-Loading: Instant catalog from Hive Cache (0.00ms) or RAM
    final hiveGifts = HiveCacheService.getCachedGifts();
    if (hiveGifts.isNotEmpty) {
      _gifts = hiveGifts.map((e) => GiftItem.fromJson(e)).toList();
      _selectedGift = _gifts.first;
    } else if (AppCacheService.cachedGifts.isNotEmpty) {
      _gifts = List.from(AppCacheService.cachedGifts);
      _selectedGift = _gifts.first;
    } else {
      _gifts = GiftsApiService.getFallbackGifts();
      if (_gifts.isNotEmpty) {
        _selectedGift = _gifts.first;
      }
    }

    _refreshLiveBalance();
    _loadCatalog(forceRefresh: true);
    _syncSub = LiveSyncService.instance.onDomains(
      {'gifts', 'wallet'},
      () {
        if (!mounted) return;
        _refreshLiveBalance();
        _loadCatalog(forceRefresh: true);
      },
      onUserChange: true,
    );
  }

  @override
  void dispose() {
    _syncSub?.cancel();
    super.dispose();
  }

  Future<void> _refreshLiveBalance() async {
    try {
      final b = await WalletApiService.getWalletBalance(forceRefresh: true);
      if (mounted && b != null) {
        final live = int.tryParse('${b['coins'] ?? b['balance'] ?? _userCoins}') ?? _userCoins;
        WalletApiService.updateCachedCoins(live);
        setState(() => _userCoins = live);
      }
    } catch (_) {}
  }

  Future<void> _loadCatalog({bool forceRefresh = false}) async {
    final catalog = await GiftsApiService.getGiftsCatalog(forceRefresh: forceRefresh);
    if (catalog.isNotEmpty && mounted) {
      setState(() {
        _gifts = catalog;
        if (_selectedGift == null || !_gifts.any((g) => g.id == _selectedGift!.id)) {
          _selectedGift = _gifts.first;
        }
      });
    }
  }

  bool _isVideoUrl(String url) {
    final l = url.split('?').first.toLowerCase();
    return l.endsWith('.mp4') || l.endsWith('.webm') || l.endsWith('.mov') || l.endsWith('.m4v');
  }

  Widget _buildGiftThumb(GiftItem gift) {
    final rawAnim = gift.animationUrl ?? '';
    final animUrl = rawAnim.isNotEmpty ? CachedImageLoader.normalize(rawAnim) : '';
    final iconUrl = gift.iconUrl.isNotEmpty ? CachedImageLoader.normalize(gift.iconUrl) : '';

    if (animUrl.isNotEmpty && _isVideoUrl(animUrl)) {
      return SizedBox(
        width: 44,
        height: 44,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(10),
          child: buildAnimatedVideoFrameOverlay(animUrl, size: 44, scale: 1.08),
        ),
      );
    }
    if (iconUrl.isNotEmpty && _isVideoUrl(iconUrl)) {
      return SizedBox(
        width: 44,
        height: 44,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(10),
          child: buildAnimatedVideoFrameOverlay(iconUrl, size: 44, scale: 1.08),
        ),
      );
    }
    if (iconUrl.isNotEmpty && isGiftPlayerFormat(iconUrl)) {
      return SizedBox(
        width: 44,
        height: 44,
        child: buildGiftPlayerAssetView(iconUrl, width: 44, height: 44, loops: 0),
      );
    }
    if (iconUrl.isNotEmpty) {
      return CachedImageLoader(
        imageUrl: iconUrl,
        width: 42,
        height: 42,
        fit: BoxFit.contain,
      );
    }
    return Text(gift.emoji, style: const TextStyle(fontSize: 30));
  }

  Future<void> _sendSelectedGift() async {
    if (_selectedGift == null) return;

    final totalRequired = _selectedGift!.coins * _selectedQuantity;
    if (_userCoins < totalRequired) {
      RechargeGemsSheet.show(context);
      return;
    }

    final previousCoins = _userCoins;

    // ⚡ 1. Optimistic UI: Deduct coins instantly & trigger animation immediately
    setState(() {
      _userCoins = (_userCoins - totalRequired).clamp(0, 999999999);
    });
    WalletApiService.updateCachedCoins(_userCoins);

    final rawAnim = _selectedGift!.animationUrl ?? '';
    final preferredVisual = rawAnim.isNotEmpty ? rawAnim : _selectedGift!.iconUrl;
    final anim = ActiveGiftAnimation(
      id: DateTime.now().millisecondsSinceEpoch.toString(),
      giftName: _selectedGift!.name,
      giftEmoji: _selectedGift!.emoji,
      giftIconUrl: preferredVisual,
      senderName: 'You',
      coins: totalRequired,
      combo: _selectedQuantity,
    );

    widget.onGiftSent?.call(anim);
    Navigator.pop(context); // 0-latency instant modal dismissal

    // ⚡ 2. Asynchronously dispatch gift API call in background worker
    GiftsApiService.sendGift(
      receiverId: widget.receiverId,
      giftId: _selectedGift!.giftId,
      quantity: _selectedQuantity,
      context: widget.contextType,
      streamId: widget.streamId?.toString() ?? (widget.contextType == 'live' ? widget.callSessionId?.toString() : null),
      callSessionId: widget.callSessionId,
    ).then((res) {
      if (res['status'] == false && (res['code'] == 422 || res['code'] == 'INSUFFICIENT_BALANCE' || (res['message']?.toString().toLowerCase().contains('recharge') ?? false))) {
        // Revert coins if server rejects
        WalletApiService.updateCachedCoins(previousCoins);
      }
    }).catchError((_) {});
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 440,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: BoxDecoration(
        color: const Color(0xFF0F0E17).withValues(alpha: 0.98),
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        border: Border(
          top: BorderSide(color: const Color(0xFFFF1744).withValues(alpha: 0.3), width: 1.2),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.9),
            blurRadius: 24,
            offset: const Offset(0, -6),
          ),
        ],
      ),
      child: Column(
        children: [
          // Drag Handle
          Center(
            child: Container(
              width: 36,
              height: 4,
              decoration: BoxDecoration(
                color: Colors.white24,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
          const SizedBox(height: 10),

          // Top Header: Send Gift Title & Coins Balance Badge
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const SizedBox(width: 32), // Placeholder for balance
              const Text(
                'Send Gift',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                  letterSpacing: 0.3,
                ),
              ),
              // Gold Coin Balance Pill
              GestureDetector(
                onTap: () => RechargeGemsSheet.show(context),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: const Color(0xFF1E1B2E),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: const Color(0xFFFFD54F).withValues(alpha: 0.4), width: 0.8),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.diamond_rounded, color: Color(0xFFFFD54F), size: 14),
                      const SizedBox(width: 4),
                      Text(
                        '$_userCoins',
                        style: const TextStyle(
                          color: Color(0xFFFFD54F),
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(width: 3),
                      const Icon(Icons.add_circle_rounded, color: Color(0xFFFF1744), size: 12),
                    ],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),

          // 3x3 Luxury Gift Grid (Rose, Love, Fire, Panda, Diamond, Castle, Rocket, Car, Yacht)
          Expanded(
            child: GridView.builder(
              physics: const BouncingScrollPhysics(),
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 3,
                childAspectRatio: 1.15,
                crossAxisSpacing: 10,
                mainAxisSpacing: 10,
              ),
              itemCount: _gifts.length,
              itemBuilder: (context, index) {
                final gift = _gifts[index];
                final isSelected = _selectedGift?.id == gift.id;
                return GestureDetector(
                  onTap: () {
                    setState(() => _selectedGift = gift);
                  },
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 180),
                    decoration: BoxDecoration(
                      color: isSelected ? const Color(0xFF281120) : const Color(0xFF1A1726),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                        color: isSelected ? const Color(0xFFFF1744) : Colors.white.withValues(alpha: 0.06),
                        width: isSelected ? 1.8 : 1,
                      ),
                      boxShadow: isSelected
                          ? [
                              BoxShadow(
                                color: const Color(0xFFFF1744).withValues(alpha: 0.35),
                                blurRadius: 10,
                                spreadRadius: 1,
                              ),
                            ]
                          : null,
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        _buildGiftThumb(gift),
                        const SizedBox(height: 4),
                        Text(
                          gift.name,
                          style: TextStyle(
                            color: isSelected ? Colors.white : Colors.white70,
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        const SizedBox(height: 2),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            const Icon(Icons.diamond_rounded, color: Color(0xFFFFD54F), size: 10),
                            const SizedBox(width: 2),
                            Text(
                              '${gift.coins}',
                              style: const TextStyle(
                                color: Color(0xFFFFD54F),
                                fontSize: 10,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
          const SizedBox(height: 10),

          // Bottom Action: Multiplier Chips & Wide Crimson/Red Send Button
          Row(
            children: [
              // Quantity chips (x1, x10, x99)
              Row(
                children: [1, 10, 99].map((qty) {
                  final isSelected = _selectedQuantity == qty;
                  return GestureDetector(
                    onTap: () => setState(() => _selectedQuantity = qty),
                    child: Container(
                      margin: const EdgeInsets.only(right: 6),
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                      decoration: BoxDecoration(
                        color: isSelected ? const Color(0xFFFF1744) : const Color(0xFF1E1B2E),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: isSelected ? const Color(0xFFFF1744) : Colors.white12,
                          width: 0.8,
                        ),
                      ),
                      child: Text(
                        'x$qty',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 11,
                          fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                        ),
                      ),
                    ),
                  );
                }).toList(),
              ),
              const SizedBox(width: 8),

              // Big Red Send Button
              Expanded(
                child: GestureDetector(
                  onTap: _isSending ? null : _sendSelectedGift,
                  child: Container(
                    height: 44,
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        colors: [Color(0xFFFF1744), Color(0xFFFF007F)],
                      ),
                      borderRadius: BorderRadius.circular(22),
                      boxShadow: [
                        BoxShadow(
                          color: const Color(0xFFFF1744).withValues(alpha: 0.45),
                          blurRadius: 12,
                          offset: const Offset(0, 3),
                        ),
                      ],
                    ),
                    child: Center(
                      child: _isSending
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                            )
                          : Text(
                              'Send${_selectedGift != null ? " (${_selectedGift!.coins * _selectedQuantity} 💎)" : ""}',
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 14,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
