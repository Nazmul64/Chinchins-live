import 'dart:async';
import 'package:flutter/material.dart';
import '../../../core/services/live_sync_service.dart';
import '../../../core/widgets/cached_image_loader.dart';
import '../../../core/widgets/gift_player_bridge.dart';
import '../../../core/widgets/animated_video_frame_mobile.dart'
    if (dart.library.html) '../../../core/widgets/animated_video_frame_web.dart';
import '../services/rank_leaderboard_service.dart';
import 'svip_shop_item_detail_screen.dart';

class SvipPointsShopScreen extends StatefulWidget {
  const SvipPointsShopScreen({super.key});

  @override
  State<SvipPointsShopScreen> createState() => _SvipPointsShopScreenState();
}

class _SvipPointsShopScreenState extends State<SvipPointsShopScreen> {
  bool _loading = true;
  bool _redeeming = false;
  int _userCoins = 0;
  int _availablePoints = 0;
  int _currentLevelNumber = 0;
  String _selectedCategory = 'all'; // all, props, gifts, privileges
  List<Map<String, dynamic>> _items = [];
  List<Map<String, dynamic>> _redemptions = [];
  StreamSubscription<LiveSyncEvent>? _liveSyncSub;

  @override
  void initState() {
    super.initState();
    _loadShop();
    _liveSyncSub = LiveSyncService.instance.onDomains(
      {'svip', 'rewards', 'wallet'},
      () {
        if (mounted) _loadShop();
      },
      onUserChange: true,
    );
  }

  @override
  void dispose() {
    _liveSyncSub?.cancel();
    super.dispose();
  }

  Future<void> _loadShop() async {
    setState(() => _loading = true);
    final res = await RankLeaderboardService.fetchSvipShop();
    if (!mounted) return;
    final rawItems = res['items'] is List ? res['items'] as List : [];
    final rawRedemptions = res['redemptions'] is List ? res['redemptions'] as List : [];
    setState(() {
      _userCoins = int.tryParse('${res['user_coins'] ?? 0}') ?? 0;
      _availablePoints = int.tryParse('${res['available_points'] ?? 0}') ?? 0;
      _currentLevelNumber = int.tryParse('${res['current_level_number'] ?? 0}') ?? 0;
      _items = rawItems.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
      _redemptions = rawRedemptions.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
      _loading = false;
    });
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

  Widget _buildItemMedia(Map<String, dynamic> item, {double size = 78}) {
    final rawUrl = item['media_url']?.toString() ?? '';
    final cleanUrl = rawUrl.isNotEmpty ? CachedImageLoader.normalize(rawUrl) : '';
    final isVideo = item['media_type'] == 'video' || _isVideoUrl(cleanUrl);

    if (cleanUrl.isNotEmpty) {
      if (isVideo) {
        return SizedBox(
          width: size,
          height: size,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(14),
            child: buildAnimatedVideoFrameOverlay(cleanUrl, size: size, scale: 1.05),
          ),
        );
      }
      if (isGiftPlayerFormat(cleanUrl)) {
        return SizedBox(
          width: size,
          height: size,
          child: buildGiftPlayerAssetView(cleanUrl, width: size, height: size, loops: 0),
        );
      }
      return CachedImageLoader(
        imageUrl: cleanUrl,
        width: size,
        height: size,
        fit: BoxFit.contain,
      );
    }

    IconData fallbackIcon = Icons.card_giftcard_rounded;
    if (item['category'] == 'props') fallbackIcon = Icons.auto_awesome_rounded;
    if (item['category'] == 'privileges') fallbackIcon = Icons.workspace_premium_rounded;

    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: LinearGradient(
          colors: [
            const Color(0xFFFFCA28).withValues(alpha: 0.25),
            const Color(0xFF7C3AED).withValues(alpha: 0.2),
          ],
        ),
      ),
      child: Icon(fallbackIcon, color: const Color(0xFFFFD54F), size: size * 0.48),
    );
  }

  Future<void> _onTapItem(Map<String, dynamic> item) async {
    if (_redeeming) return;
    final itemId = int.tryParse('${item['id'] ?? 0}') ?? 0;
    final title = item['title']?.toString() ?? 'Item';
    final subtitle = item['subtitle']?.toString() ?? 'Manual service';
    final cost = int.tryParse('${item['points_cost'] ?? 0}') ?? 0;
    final minLvl = int.tryParse('${item['min_svip_level'] ?? 0}') ?? 0;
    final lockedByLevel = item['is_locked_by_level'] == true || (minLvl > 0 && _currentLevelNumber < minLvl);
    final outOfStock = item['is_out_of_stock'] == true;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF1A0D3D),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(22),
          side: const BorderSide(color: Color(0xFFFFCA28), width: 1.3),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _buildItemMedia(item, size: 110),
            const SizedBox(height: 12),
            Text(
              title,
              textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.w900),
            ),
            const SizedBox(height: 4),
            Text(subtitle, style: const TextStyle(color: Colors.white60, fontSize: 12)),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
              decoration: BoxDecoration(
                color: const Color(0xFFFFCA28).withValues(alpha: 0.16),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: const Color(0xFFFFCA28).withValues(alpha: 0.45)),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.monetization_on_rounded, color: Color(0xFFFFCA28), size: 18),
                  const SizedBox(width: 6),
                  Text(
                    '${_formatNumber(cost)} SVIP Points',
                    style: const TextStyle(color: Color(0xFFFFE066), fontWeight: FontWeight.w900, fontSize: 14),
                  ),
                ],
              ),
            ),
            if (lockedByLevel) ...[
              const SizedBox(height: 10),
              Text(
                '🔒 Requires SVIP$minLvl or higher (Current: SVIP$_currentLevelNumber)',
                textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.orangeAccent, fontSize: 12, fontWeight: FontWeight.w700),
              ),
            ] else if (outOfStock) ...[
              const SizedBox(height: 10),
              const Text(
                'Currently out of stock.',
                style: TextStyle(color: Colors.redAccent, fontSize: 12, fontWeight: FontWeight.w700),
              ),
            ] else if (_availablePoints < cost) ...[
              const SizedBox(height: 10),
              Text(
                'Need ${_formatNumber(cost - _availablePoints)} more SVIP Points to redeem.',
                textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.white70, fontSize: 12),
              ),
            ],
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Close', style: TextStyle(color: Colors.white60)),
          ),
          if (lockedByLevel)
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFFFFCA28),
                foregroundColor: Colors.black,
              ),
              onPressed: () {
                Navigator.pop(ctx, false);
                Navigator.pop(context); // Return to SVIP Membership screen to upgrade
              },
              child: Text('Upgrade to SVIP$minLvl', style: const TextStyle(fontWeight: FontWeight.w900)),
            )
          else if (!outOfStock)
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: _availablePoints >= cost ? const Color(0xFFFFCA28) : Colors.white24,
                foregroundColor: _availablePoints >= cost ? Colors.black : Colors.white60,
              ),
              onPressed: _availablePoints >= cost ? () => Navigator.pop(ctx, true) : null,
              child: const Text('Redeem Now', style: TextStyle(fontWeight: FontWeight.w900)),
            ),
        ],
      ),
    );

    if (confirmed != true) return;

    setState(() => _redeeming = true);
    final res = await RankLeaderboardService.redeemSvipShopItem(itemId);
    if (!mounted) return;
    setState(() => _redeeming = false);

    final ok = res['status'] == true || res['success'] == true;
    if (ok) {
      await _loadShop();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(res['message']?.toString() ?? 'Redeemed successfully!'),
          backgroundColor: const Color(0xFF16A34A),
        ),
      );
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(res['message']?.toString() ?? 'Redemption failed'),
          backgroundColor: Colors.redAccent,
        ),
      );
    }
  }

  void _showRedemptionHistory() {
    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF150B33),
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                '🧾 Redemption History',
                style: TextStyle(color: Color(0xFFFFD54F), fontSize: 17, fontWeight: FontWeight.w900),
              ),
              const SizedBox(height: 12),
              if (_redemptions.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 20),
                  child: Center(child: Text('No redemptions yet.', style: TextStyle(color: Colors.white54))),
                )
              else
                SizedBox(
                  height: 240,
                  child: ListView.separated(
                    itemCount: _redemptions.length,
                    separatorBuilder: (_, _) => const Divider(color: Colors.white12, height: 12),
                    itemBuilder: (_, i) {
                      final r = _redemptions[i];
                      final st = r['status']?.toString() ?? 'pending';
                      final badgeColor = st == 'fulfilled'
                          ? const Color(0xFF16A34A)
                          : (st == 'rejected' ? Colors.redAccent : const Color(0xFFF59E0B));
                      return Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  r['item_title']?.toString() ?? 'Item',
                                  style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 13.5),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  '${_formatNumber(int.tryParse('${r['points_spent'] ?? 0}') ?? 0)} Pts · ${r['created_at']?.toString().split('T').first ?? ''}',
                                  style: const TextStyle(color: Colors.white54, fontSize: 11),
                                ),
                              ],
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                            decoration: BoxDecoration(
                              color: badgeColor.withValues(alpha: 0.2),
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(color: badgeColor),
                            ),
                            child: Text(
                              st.toUpperCase(),
                              style: TextStyle(color: badgeColor, fontSize: 10, fontWeight: FontWeight.w900),
                            ),
                          ),
                        ],
                      );
                    },
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final filteredItems = _selectedCategory == 'all'
        ? _items
        : _items.where((it) => (it['category']?.toString() ?? '').toLowerCase() == _selectedCategory).toList();

    return Scaffold(
      backgroundColor: const Color(0xFF0A0618),
      body: Container(
        decoration: const BoxDecoration(
          gradient: RadialGradient(
            center: Alignment(0, -0.8),
            radius: 1.3,
            colors: [Color(0xFF2F1754), Color(0xFF14092B), Color(0xFF080412)],
          ),
        ),
        child: SafeArea(
          child: Column(
            children: [
              // Header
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
                          'SVIP Points Shop',
                          style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w900),
                        ),
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.receipt_long_rounded, color: Color(0xFFFFD54F), size: 22),
                      tooltip: 'Redemption History',
                      onPressed: _showRedemptionHistory,
                    ),
                  ],
                ),
              ),

              // Available Points Balance Card
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [Color(0xFF2D1B4E), Color(0xFF1B102E), Color(0xFF3A2008)],
                    ),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: const Color(0xFFFFCA28).withValues(alpha: 0.55), width: 1.3),
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 48,
                        height: 48,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          gradient: const LinearGradient(colors: [Color(0xFFFFF59D), Color(0xFFFFCA28), Color(0xFFD97706)]),
                          boxShadow: [BoxShadow(color: const Color(0xFFFFCA28).withValues(alpha: 0.4), blurRadius: 12)],
                        ),
                        child: const Icon(Icons.monetization_on_rounded, color: Color(0xFF3E1C00), size: 30),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text('Available Points', style: TextStyle(color: Colors.white60, fontSize: 12)),
                            const SizedBox(height: 2),
                            Text(
                              _formatNumber(_availablePoints),
                              style: const TextStyle(color: Colors.white, fontSize: 26, fontWeight: FontWeight.w900),
                            ),
                          ],
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                        decoration: BoxDecoration(
                          color: const Color(0xFFFFCA28).withValues(alpha: 0.16),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: const Color(0xFFFFCA28).withValues(alpha: 0.45)),
                        ),
                        child: Text(
                          'SVIP$_currentLevelNumber',
                          style: const TextStyle(color: Color(0xFFFFE066), fontWeight: FontWeight.w900, fontSize: 12),
                        ),
                      ),
                    ],
                  ),
                ),
              ),

              // Category Tabs (All, Props, Gifts, Privileges)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Row(
                  children: [
                    _buildCategoryTab('All', 'all'),
                    const SizedBox(width: 8),
                    _buildCategoryTab('Props', 'props'),
                    const SizedBox(width: 8),
                    _buildCategoryTab('Gifts', 'gifts'),
                    const SizedBox(width: 8),
                    _buildCategoryTab('Privileges', 'privileges'),
                  ],
                ),
              ),
              const SizedBox(height: 14),

              // 2-Column Items Grid
              Expanded(
                child: _loading
                    ? const Center(child: CircularProgressIndicator(color: Color(0xFFFFCA28)))
                    : RefreshIndicator(
                        color: const Color(0xFFFFCA28),
                        onRefresh: _loadShop,
                        child: filteredItems.isEmpty
                            ? ListView(
                                children: const [
                                  SizedBox(height: 90),
                                  Center(
                                    child: Text(
                                      'No items available in this category yet.',
                                      style: TextStyle(color: Colors.white54, fontSize: 14),
                                    ),
                                  ),
                                ],
                              )
                            : GridView.builder(
                                padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                                itemCount: filteredItems.length,
                                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                                  crossAxisCount: 2,
                                  mainAxisSpacing: 12,
                                  crossAxisSpacing: 12,
                                  childAspectRatio: 0.84,
                                ),
                                itemBuilder: (_, idx) => _buildShopCard(filteredItems[idx]),
                              ),
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildCategoryTab(String label, String key) {
    final active = _selectedCategory == key;
    return GestureDetector(
      onTap: () => setState(() => _selectedCategory = key),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
        decoration: BoxDecoration(
          gradient: active
              ? const LinearGradient(colors: [Color(0xFFFFE082), Color(0xFFD99A4E)])
              : null,
          color: active ? null : Colors.white.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(18),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: active ? const Color(0xFF1F1100) : Colors.white70,
            fontSize: 12.5,
            fontWeight: active ? FontWeight.w900 : FontWeight.w600,
          ),
        ),
      ),
    );
  }

  Widget _buildShopCard(Map<String, dynamic> item) {
    final title = item['title']?.toString() ?? 'Item';
    final subtitle = item['subtitle']?.toString() ?? 'Manual service';
    final cost = int.tryParse('${item['points_cost'] ?? 0}') ?? 0;
    final minLvl = int.tryParse('${item['min_svip_level'] ?? 0}') ?? 0;
    final lockedByLevel = item['is_locked_by_level'] == true || (minLvl > 0 && _currentLevelNumber < minLvl);
    final isOwned = item['is_owned'] == true;
    final hasPending = item['has_pending_order'] == true;

    return GestureDetector(
      onTap: () async {
        final bought = await Navigator.push<bool>(
          context,
          MaterialPageRoute(
            builder: (_) => SvipShopItemDetailScreen(
              item: item,
              currentLevelNumber: _currentLevelNumber,
              initialUserCoins: _userCoins,
            ),
          ),
        );
        if (bought == true && mounted) {
          _loadShop();
        }
      },
      child: Container(
        padding: const EdgeInsets.fromLTRB(10, 12, 10, 12),
        decoration: BoxDecoration(
          color: const Color(0xFF190E33),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: isOwned
                ? const Color(0xFF16A34A)
                : (lockedByLevel ? Colors.white12 : const Color(0xFFFFCA28).withValues(alpha: 0.25)),
          ),
        ),
        child: Stack(
          children: [
            Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const SizedBox(height: 6),
                Expanded(child: Center(child: _buildItemMedia(item, size: 94))),
                const SizedBox(height: 8),
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 13),
                ),
                const SizedBox(height: 3),
                Text(
                  subtitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: Colors.white54, fontSize: 11),
                ),
                const SizedBox(height: 8),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Icon(Icons.monetization_on_rounded, color: Color(0xFFFFCA28), size: 15),
                    const SizedBox(width: 4),
                    Text(
                      _formatNumber(cost),
                      style: const TextStyle(color: Color(0xFFFFE066), fontWeight: FontWeight.w900, fontSize: 13.5),
                    ),
                  ],
                ),
              ],
            ),
            if (isOwned)
              Positioned(
                top: 0,
                right: 0,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  decoration: BoxDecoration(
                    color: const Color(0xFF16A34A),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: const Text(
                    '✓ UNLOCKED',
                    style: TextStyle(color: Colors.white, fontSize: 9, fontWeight: FontWeight.w900),
                  ),
                ),
              )
            else if (hasPending)
              Positioned(
                top: 0,
                right: 0,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF59E0B),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: const Text(
                    '⏳ PENDING',
                    style: TextStyle(color: Colors.black, fontSize: 9, fontWeight: FontWeight.w900),
                  ),
                ),
              )
            else if (lockedByLevel)
              Positioned(
                top: 0,
                right: 0,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  decoration: BoxDecoration(
                    color: Colors.black54,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: Colors.white24),
                  ),
                  child: Text(
                    '🔒 SVIP$minLvl',
                    style: const TextStyle(color: Colors.white70, fontSize: 9, fontWeight: FontWeight.w800),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
