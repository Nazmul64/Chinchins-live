import 'dart:async';
import 'package:flutter/material.dart';
import '../../../core/services/live_sync_service.dart';
import '../../../core/widgets/cached_image_loader.dart';
import '../../../core/widgets/gift_player_bridge.dart';
import '../../../core/widgets/animated_video_frame_mobile.dart'
    if (dart.library.html) '../../../core/widgets/animated_video_frame_web.dart';
import '../../wallet/screens/wallet_screen.dart';
import '../../wallet/services/wallet_api_service.dart';
import '../services/rank_leaderboard_service.dart';

/// Dynamic Luxury Item Details Screen (matches dark golden spotlight pedestal design).
/// Supports Admin-configured Coin Prices, Video/Image previews, Buy with Coins -> Deposit redirect,
/// and instant Gallery unlock (Use on Profile / Gift to others).
class SvipShopItemDetailScreen extends StatefulWidget {
  final Map<String, dynamic> item;
  final int currentLevelNumber;
  final int initialUserCoins;

  const SvipShopItemDetailScreen({
    super.key,
    required this.item,
    this.currentLevelNumber = 0,
    this.initialUserCoins = 0,
  });

  @override
  State<SvipShopItemDetailScreen> createState() => _SvipShopItemDetailScreenState();
}

class _SvipShopItemDetailScreenState extends State<SvipShopItemDetailScreen> {
  bool _buying = false;
  bool _equipping = false;
  late int _userCoins;
  late bool _isOwned;
  late bool _isEquipped;
  int? _ownedRedemptionId;
  StreamSubscription<LiveSyncEvent>? _syncSub;

  @override
  void initState() {
    super.initState();
    _userCoins = widget.initialUserCoins > 0
        ? widget.initialUserCoins
        : WalletApiService.getCachedCoins();
    _isOwned = widget.item['is_owned'] == true;
    _isEquipped = widget.item['is_equipped'] == true;
    _ownedRedemptionId = int.tryParse('${widget.item['owned_redemption_id'] ?? ''}');
    _refreshCoins();
    _syncSub = LiveSyncService.instance.stream.listen((event) {
      if (!mounted) return;
      if (event.user != null) {
        final c = int.tryParse('${event.user!['coins'] ?? _userCoins}') ?? _userCoins;
        if (c != _userCoins) setState(() => _userCoins = c);
      }
    });
  }

  @override
  void dispose() {
    _syncSub?.cancel();
    super.dispose();
  }

  Future<void> _refreshCoins() async {
    try {
      final b = await WalletApiService.getWalletBalance(forceRefresh: true);
      if (mounted && b != null) {
        final c = int.tryParse('${b['coins'] ?? b['balance'] ?? _userCoins}') ?? _userCoins;
        setState(() => _userCoins = c);
      }
    } catch (_) {}
  }

  bool _isVideoUrl(String? url) {
    if (url == null || url.isEmpty) return false;
    final lower = url.toLowerCase();
    return lower.contains('.mp4') || lower.contains('.webm') || lower.contains('.mov') || lower.contains('.m4v');
  }

  String _formatNumber(int value) {
    final s = value.toString();
    final buf = StringBuffer();
    for (int i = 0; i < s.length; i++) {
      final revIdx = s.length - i;
      buf.write(s[i]);
      if (revIdx > 1 && revIdx % 3 == 1) buf.write(',');
    }
    return buf.toString();
  }

  Future<void> _handleBuy() async {
    if (_buying) return;
    final itemId = int.tryParse('${widget.item['id']}') ?? 0;
    final title = widget.item['title']?.toString() ?? 'Item';
    final cost = int.tryParse('${widget.item['coins_cost'] ?? widget.item['points_cost'] ?? 0}') ?? 0;

    // If user doesn't have enough coins, notify & redirect straight to Deposit page!
    if (_userCoins < cost) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Insufficient Coins! Need ${_formatNumber(cost)} Coins, Available: ${_formatNumber(_userCoins)}. Redirecting to Deposit...'),
          backgroundColor: Colors.redAccent,
          duration: const Duration(seconds: 3),
        ),
      );
      await Future.delayed(const Duration(milliseconds: 450));
      if (!mounted) return;
      await Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => const WalletScreen(initialTabIndex: 0)),
      );
      if (mounted) await _refreshCoins();
      return;
    }

    setState(() => _buying = true);
    final res = await RankLeaderboardService.redeemSvipShopItem(itemId, mode: 'coins');
    if (!mounted) return;
    setState(() => _buying = false);

    final ok = res['status'] == true || res['success'] == true;
    if (ok) {
      final rem = int.tryParse('${res['remaining_coins'] ?? (_userCoins - cost)}') ?? (_userCoins - cost);
      final newRedId = int.tryParse('${res['redemption']?['id'] ?? ''}');
      WalletApiService.updateCachedCoins(rem);
      setState(() {
        _userCoins = rem;
        _isOwned = true;
        if (newRedId != null) _ownedRedemptionId = newRedId;
      });
      await showDialog(
        context: context,
        builder: (ctx) => AlertDialog(
          backgroundColor: const Color(0xFF1A0D3D),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(22),
            side: const BorderSide(color: Color(0xFFFFD54F), width: 1.4),
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('🎉', style: TextStyle(fontSize: 48)),
              const SizedBox(height: 10),
              Text(
                '$title Purchased!',
                textAlign: TextAlign.center,
                style: const TextStyle(color: Color(0xFFFFD54F), fontSize: 18, fontWeight: FontWeight.w900),
              ),
              const SizedBox(height: 8),
              const Text(
                'This item is now in your Profile Gallery! You can equip it on your profile or gift it to any friend.',
                textAlign: TextAlign.center,
                style: TextStyle(color: Colors.white70, fontSize: 13, height: 1.4),
              ),
              const SizedBox(height: 16),
              ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFFFFCA28),
                  foregroundColor: Colors.black,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                ),
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Awesome!', style: TextStyle(fontWeight: FontWeight.w900)),
              ),
            ],
          ),
        ),
      );
      if (mounted) Navigator.pop(context, true);
    } else {
      final msg = res['message']?.toString() ?? 'Purchase failed';
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(msg), backgroundColor: Colors.redAccent),
      );
      if (msg.toLowerCase().contains('insufficient') || msg.toLowerCase().contains('coin')) {
        await Future.delayed(const Duration(milliseconds: 450));
        if (!mounted) return;
        await Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => const WalletScreen(initialTabIndex: 0)),
        );
        if (mounted) await _refreshCoins();
      }
    }
  }

  Future<void> _handleEquipOwned() async {
    if (_equipping || _ownedRedemptionId == null) return;
    setState(() => _equipping = true);
    final res = await RankLeaderboardService.equipSvipGalleryItem(_ownedRedemptionId!);
    if (!mounted) return;
    setState(() => _equipping = false);
    final ok = res['status'] == true || res['success'] == true;
    if (ok) {
      setState(() => _isEquipped = res['is_equipped'] == true);
      LiveSyncService.instance.pollNow();
    }
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(res['message']?.toString() ?? (ok ? 'Profile frame updated!' : 'Failed')),
        backgroundColor: ok ? const Color(0xFF10B981) : Colors.redAccent,
      ),
    );
  }

  Future<void> _handleGiftOwned() async {
    if (_ownedRedemptionId == null) return;
    final ctrl = TextEditingController();
    final recipient = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF1A0D3D),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20), side: const BorderSide(color: Color(0xFFFFCA28))),
        title: Text('🎁 Gift "${widget.item['title']}"', style: const TextStyle(color: Color(0xFFFFD54F), fontSize: 16, fontWeight: FontWeight.w800)),
        content: TextField(
          controller: ctrl,
          style: const TextStyle(color: Colors.white),
          decoration: const InputDecoration(
            labelText: 'Recipient Account ID',
            labelStyle: TextStyle(color: Colors.white70),
            hintText: 'e.g. 37631701',
            hintStyle: TextStyle(color: Colors.white38),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel', style: TextStyle(color: Colors.white60))),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFFFFCA28), foregroundColor: Colors.black),
            onPressed: () => Navigator.pop(ctx, ctrl.text.trim()),
            child: const Text('Send Gift', style: TextStyle(fontWeight: FontWeight.w900)),
          ),
        ],
      ),
    );
    if (recipient == null || recipient.isEmpty || !mounted) return;
    final res = await RankLeaderboardService.giftSvipGalleryItem(_ownedRedemptionId!, recipient);
    if (!mounted) return;
    final ok = res['status'] == true || res['success'] == true;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(res['message']?.toString() ?? (ok ? 'Gifted!' : 'Failed')),
        backgroundColor: ok ? const Color(0xFF10B981) : Colors.redAccent,
      ),
    );
    if (ok && mounted) Navigator.pop(context, true);
  }

  Widget _buildPedestalMedia() {
    final rawUrl = widget.item['media_url']?.toString() ?? '';
    final cleanUrl = rawUrl.isNotEmpty ? CachedImageLoader.normalize(rawUrl) : '';
    final isVideo = widget.item['media_type'] == 'video' || _isVideoUrl(cleanUrl);

    if (cleanUrl.isNotEmpty && isVideo) {
      return SizedBox(
        width: 170,
        height: 170,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(20),
          child: buildAnimatedVideoFrameOverlay(cleanUrl, size: 170, scale: 1.05),
        ),
      );
    }
    if (cleanUrl.isNotEmpty && isGiftPlayerFormat(cleanUrl)) {
      return SizedBox(
        width: 170,
        height: 170,
        child: buildGiftPlayerAssetView(cleanUrl, width: 170, height: 170, loops: 0),
      );
    }
    if (cleanUrl.isNotEmpty) {
      return CachedImageLoader(
        imageUrl: cleanUrl,
        width: 165,
        height: 165,
        fit: BoxFit.contain,
      );
    }
    return const Icon(Icons.auto_awesome_rounded, color: Color(0xFFFFD54F), size: 92);
  }

  @override
  Widget build(BuildContext context) {
    final title = widget.item['title']?.toString() ?? 'Item Details';
    final category = (widget.item['category']?.toString() ?? 'Privileges');
    final catLabel = category.isNotEmpty
        ? '${category[0].toUpperCase()}${category.substring(1)}'
        : 'Privileges';
    final description = widget.item['description']?.toString() ??
        widget.item['subtitle']?.toString() ??
        'Purchase this exclusive SVIP item to unlock it in your Gallery. Use it on your profile or gift it to any friend.';
    final cost = int.tryParse('${widget.item['coins_cost'] ?? widget.item['points_cost'] ?? 0}') ?? 0;
    final stock = widget.item['redemptions_left'] ?? widget.item['stock'];
    final usesLabel = stock != null ? '$stock uses' : 'Unlimited';

    return Scaffold(
      backgroundColor: const Color(0xFF06040D),
      body: Container(
        decoration: const BoxDecoration(
          gradient: RadialGradient(
            center: Alignment(0, -0.55),
            radius: 1.15,
            colors: [
              Color(0xFF3B280D),
              Color(0xFF140D1F),
              Color(0xFF05040A),
            ],
          ),
        ),
        child: SafeArea(
          child: Column(
            children: [
              // Top Bar
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                child: Row(
                  children: [
                    IconButton(
                      icon: const Icon(Icons.arrow_back_ios_new_rounded, color: Colors.white, size: 20),
                      onPressed: () => Navigator.pop(context),
                    ),
                    const Expanded(
                      child: Center(
                        child: Text(
                          'Item Details',
                          style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w800),
                        ),
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.08),
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: const Color(0xFFFFCA28).withValues(alpha: 0.4)),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.diamond_rounded, color: Color(0xFFFFCA28), size: 14),
                          const SizedBox(width: 4),
                          Text(
                            _formatNumber(_userCoins),
                            style: const TextStyle(color: Color(0xFFFFE066), fontSize: 12, fontWeight: FontWeight.w800),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),

              Expanded(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const SizedBox(height: 12),

                      // Glowing Golden Spotlight Stage + Pedestal (matching reference screenshots!)
                      SizedBox(
                        height: 230,
                        width: double.infinity,
                        child: Stack(
                          alignment: Alignment.center,
                          children: [
                            // Glowing golden pedestal oval at bottom
                            Positioned(
                              bottom: 14,
                              child: Container(
                                width: 250,
                                height: 34,
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(120),
                                  gradient: const RadialGradient(
                                    colors: [
                                      Color(0xCCFFE082),
                                      Color(0x66D97706),
                                      Color(0x00000000),
                                    ],
                                  ),
                                  boxShadow: [
                                    BoxShadow(
                                      color: const Color(0xFFFFCA28).withValues(alpha: 0.45),
                                      blurRadius: 34,
                                      spreadRadius: 6,
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            Positioned(
                              bottom: 24,
                              child: Container(
                                width: 190,
                                height: 14,
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(90),
                                  border: Border.all(
                                    color: const Color(0xFFFFE082).withValues(alpha: 0.75),
                                    width: 1.4,
                                  ),
                                ),
                              ),
                            ),
                            // Item Visual (Image / Video / SVGA)
                            Positioned(
                              top: 6,
                              child: _buildPedestalMedia(),
                            ),
                          ],
                        ),
                      ),

                      const SizedBox(height: 18),

                      // Title + Category Pill
                      Row(
                        children: [
                          Flexible(
                            child: Text(
                              title,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 22,
                                fontWeight: FontWeight.w900,
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                            decoration: BoxDecoration(
                              color: const Color(0xFF3E2D14),
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(color: const Color(0xFFFFCA28).withValues(alpha: 0.5)),
                            ),
                            child: Text(
                              catLabel,
                              style: const TextStyle(
                                color: Color(0xFFFFE082),
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ],
                      ),

                      const SizedBox(height: 14),

                      // Dark Glass Details Card
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.06),
                          borderRadius: BorderRadius.circular(18),
                          border: Border.all(color: Colors.white.withValues(alpha: 0.12)),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              description,
                              style: const TextStyle(
                                color: Colors.white70,
                                fontSize: 13.5,
                                height: 1.5,
                              ),
                            ),
                            const Divider(color: Colors.white12, height: 24),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                const Text(
                                  'Redemptions left this month',
                                  style: TextStyle(color: Colors.white60, fontSize: 13),
                                ),
                                Text(
                                  usesLabel,
                                  style: const TextStyle(color: Colors.white, fontSize: 13.5, fontWeight: FontWeight.w800),
                                ),
                              ],
                            ),
                            const SizedBox(height: 12),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                const Text(
                                  'Price (Admin Set)',
                                  style: TextStyle(color: Colors.white60, fontSize: 13),
                                ),
                                Row(
                                  children: [
                                    const Icon(Icons.diamond_rounded, color: Color(0xFFFFCA28), size: 16),
                                    const SizedBox(width: 5),
                                    Text(
                                      '${_formatNumber(cost)} Coins',
                                      style: const TextStyle(
                                        color: Color(0xFFFFE066),
                                        fontSize: 15,
                                        fontWeight: FontWeight.w900,
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                            const SizedBox(height: 12),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                const Text(
                                  'Usage',
                                  style: TextStyle(color: Colors.white60, fontSize: 13),
                                ),
                                const Text(
                                  'Use on Profile • Gift to Friend • Gallery',
                                  style: TextStyle(color: Color(0xFF4ADE80), fontSize: 11.5, fontWeight: FontWeight.w700),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),

              // Bottom CTA Bar: If already owned -> Use on Profile + Gift Friend (NO duplicate Buy button!)
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 10, 20, 18),
                child: _isOwned
                    ? Row(
                        children: [
                          Expanded(
                            flex: 2,
                            child: SizedBox(
                              height: 52,
                              child: ElevatedButton.icon(
                                onPressed: _equipping ? null : _handleEquipOwned,
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: _isEquipped ? const Color(0xFF334155) : const Color(0xFF10B981),
                                  foregroundColor: Colors.white,
                                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(26)),
                                ),
                                icon: _equipping
                                    ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                                    : Icon(_isEquipped ? Icons.check_circle_rounded : Icons.person_pin_rounded, size: 20),
                                label: Text(
                                  _isEquipped ? '✓ ACTIVE ON PROFILE' : 'USE ON PROFILE',
                                  style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 13.5),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: SizedBox(
                              height: 52,
                              child: ElevatedButton.icon(
                                onPressed: _handleGiftOwned,
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: const Color(0xFFFFCA28),
                                  foregroundColor: Colors.black,
                                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(26)),
                                ),
                                icon: const Icon(Icons.card_giftcard_rounded, size: 18),
                                label: const Text('GIFT', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 13.5)),
                              ),
                            ),
                          ),
                        ],
                      )
                    : SizedBox(
                        width: double.infinity,
                        height: 54,
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(28),
                            gradient: const LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              colors: [Color(0xFFFFF59D), Color(0xFFFFCA28), Color(0xFFF59E0B)],
                            ),
                            boxShadow: [
                              BoxShadow(color: const Color(0xFFFFCA28).withValues(alpha: 0.4), blurRadius: 16),
                            ],
                          ),
                          child: ElevatedButton.icon(
                            onPressed: _buying ? null : _handleBuy,
                            style: ElevatedButton.styleFrom(
                              backgroundColor: Colors.transparent,
                              shadowColor: Colors.transparent,
                              foregroundColor: const Color(0xFF1F0F00),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
                            ),
                            icon: _buying
                                ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.black))
                                : const Icon(Icons.shopping_bag_rounded, size: 20),
                            label: Text(
                              'BUY NOW  •  💎 ${_formatNumber(cost)} Coins',
                              style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 15.5, letterSpacing: 0.5),
                            ),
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
