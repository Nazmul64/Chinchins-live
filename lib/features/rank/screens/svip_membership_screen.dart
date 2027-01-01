import 'dart:async';
import 'package:flutter/material.dart';
import '../../../core/services/live_sync_service.dart';
import '../../../core/widgets/cached_image_loader.dart';
import '../../../core/widgets/gift_player_bridge.dart';
import '../../../core/widgets/animated_video_frame_mobile.dart'
    if (dart.library.html) '../../../core/widgets/animated_video_frame_web.dart';
import '../services/rank_leaderboard_service.dart';
import '../../wallet/screens/wallet_screen.dart';
import 'svip_points_shop_screen.dart';

class SvipMembershipScreen extends StatefulWidget {
  const SvipMembershipScreen({super.key});

  @override
  State<SvipMembershipScreen> createState() => _SvipMembershipScreenState();
}

class _SvipMembershipScreenState extends State<SvipMembershipScreen> {
  bool _loading = true;
  bool _upgrading = false;
  Map<String, dynamic> _overview = {};
  List<Map<String, dynamic>> _levels = [];
  List<Map<String, dynamic>> _banners = [];
  int _selectedLevelNumber = 1;
  String _selectedCategory = 'all'; // all, honor_identity, functional, management, exclusive_service
  final PageController _bannerController = PageController();
  Timer? _bannerTimer;
  int _currentBannerPage = 0;
  StreamSubscription<LiveSyncEvent>? _liveSyncSub;

  @override
  void initState() {
    super.initState();
    _loadOverview();
    _liveSyncSub = LiveSyncService.instance.onDomains(
      {'svip', 'leaderboard', 'badges', 'wallet'},
      () {
        if (mounted) _loadOverview();
      },
      onUserChange: true,
    );
  }

  @override
  void dispose() {
    _liveSyncSub?.cancel();
    _bannerTimer?.cancel();
    _bannerController.dispose();
    super.dispose();
  }

  void _startBannerAutoSlide() {
    _bannerTimer?.cancel();
    if (_banners.length <= 1) return;
    _bannerTimer = Timer.periodic(const Duration(seconds: 4), (_) {
      if (!mounted || !_bannerController.hasClients || _banners.length <= 1) return;
      final next = (_currentBannerPage + 1) % _banners.length;
      _bannerController.animateToPage(
        next,
        duration: const Duration(milliseconds: 400),
        curve: Curves.easeInOut,
      );
    });
  }

  Future<void> _openPointsShop() async {
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const SvipPointsShopScreen()),
    );
    if (mounted) {
      _loadOverview();
    }
  }

  Future<void> _loadOverview() async {
    setState(() => _loading = true);
    final res = await RankLeaderboardService.fetchSvipOverview();
    if (!mounted) return;
    final rawLevels = res['levels'] is List ? res['levels'] as List : [];
    final parsedLevels = rawLevels.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
    final rawBanners = res['banners'] is List ? res['banners'] as List : [];
    final parsedBanners = rawBanners.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
    final curLvl = int.tryParse('${res['current_level_number'] ?? 0}') ?? 0;

    setState(() {
      _overview = res;
      _levels = parsedLevels;
      _banners = parsedBanners;
      _currentBannerPage = 0;
      if (_levels.isNotEmpty) {
        final target = curLvl > 0 ? curLvl : 1;
        _selectedLevelNumber = parsedLevels.any((l) => l['level_number'] == target) ? target : 1;
      }
      _loading = false;
    });
    _startBannerAutoSlide();
  }

  Map<String, dynamic>? get _selectedLevelData {
    for (final l in _levels) {
      if (l['level_number'] == _selectedLevelNumber) return l;
    }
    return _levels.isNotEmpty ? _levels.first : null;
  }

  Color _parseColor(String? hex, Color fallback) {
    if (hex == null || hex.isEmpty) return fallback;
    try {
      return Color(int.parse(hex.replaceFirst('#', '0xFF')));
    } catch (_) {
      return fallback;
    }
  }

  IconData _privilegeIcon(String? icon) {
    switch (icon) {
      case 'frame':
        return Icons.filter_frames_rounded;
      case 'sparkle':
        return Icons.auto_awesome_rounded;
      case 'crown':
        return Icons.workspace_premium_rounded;
      case 'card':
        return Icons.badge_rounded;
      case 'banner':
        return Icons.flag_rounded;
      case 'chat':
        return Icons.chat_bubble_rounded;
      case 'video':
        return Icons.videocam_rounded;
      case 'lock':
        return Icons.lock_rounded;
      case 'group':
        return Icons.groups_rounded;
      case 'phone':
        return Icons.call_rounded;
      case 'bolt':
        return Icons.bolt_rounded;
      case 'shield':
        return Icons.shield_rounded;
      case 'verified':
        return Icons.verified_user_rounded;
      case 'headset':
        return Icons.headset_mic_rounded;
      case 'gift':
        return Icons.card_giftcard_rounded;
      default:
        return Icons.diamond_rounded;
    }
  }

  Color _privilegeIconColor(String? icon) {
    switch (icon) {
      case 'frame':
      case 'crown':
      case 'lock':
        return const Color(0xFFFFCA28);
      case 'sparkle':
      case 'gift':
        return const Color(0xFFE879F9);
      case 'video':
      case 'group':
      case 'chat':
        return const Color(0xFF38BDF8);
      case 'headset':
      case 'verified':
        return const Color(0xFF4ADE80);
      default:
        return const Color(0xFFA78BFA);
    }
  }

  Future<void> _handleUpgrade() async {
    final target = _selectedLevelData;
    if (target == null || _upgrading) return;
    final levelId = int.tryParse('${target['id']}') ?? 0;
    final targetLvlNum = int.tryParse('${target['level_number'] ?? _selectedLevelNumber}') ?? _selectedLevelNumber;
    final curLvlNum = int.tryParse('${_overview['current_level_number'] ?? 0}') ?? 0;
    final isActiveNow = _overview['is_active'] == true;
    final daysLeft = int.tryParse('${_overview['days_remaining'] ?? 0}') ?? 0;
    final levelName = target['name']?.toString() ?? 'SVIP$_selectedLevelNumber';

    if (isActiveNow && targetLvlNum <= curLvlNum && daysLeft > 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('✓ $levelName is already active ($daysLeft days left). Select a higher SVIP level to upgrade!'),
          backgroundColor: const Color(0xFF10B981),
        ),
      );
      return;
    }

    final reqPts = target['required_points'] ?? 0;
    final price = target['price_diamonds'] ?? 0;
    final eligibleByPts = target['eligible_by_points'] == true;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF1A0D3D),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20), side: const BorderSide(color: Color(0xFFFFD700))),
        title: Text('👑 Buy $levelName', style: const TextStyle(color: Color(0xFFFFD700), fontWeight: FontWeight.w800)),
        content: Text(
          'Purchase $levelName for 💎 $price Coins (${target['duration_days'] ?? 30} days).\nAll unlocked badges, frames & privileges will appear in your Profile & Gallery!',
          style: const TextStyle(color: Colors.white70, height: 1.4),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel', style: TextStyle(color: Colors.white60))),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFFFFCA28), foregroundColor: Colors.black),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text('Buy Now (💎 $price)', style: const TextStyle(fontWeight: FontWeight.w800)),
          ),
        ],
      ),
    );

    if (confirmed != true) return;
    setState(() => _upgrading = true);
    final res = await RankLeaderboardService.upgradeSvipLevel(levelId, mode: 'diamonds');
    if (!mounted) return;
    setState(() => _upgrading = false);

    final ok = res['status'] == true || res['success'] == true;
    if (ok) {
      await _loadOverview();
      if (!mounted) return;
      showDialog(
        context: context,
        builder: (ctx) => AlertDialog(
          backgroundColor: const Color(0xFF1A0D3D),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22), side: const BorderSide(color: Color(0xFFFFD700), width: 1.5)),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('👑', style: TextStyle(fontSize: 54)),
              const SizedBox(height: 10),
              Text('Welcome to $levelName!', style: const TextStyle(color: Color(0xFFFFD700), fontSize: 20, fontWeight: FontWeight.w900)),
              const SizedBox(height: 8),
              const Text(
                'Your SVIP Badge, Profile Frame, Entry Effect & Exclusive Privileges are now active!',
                textAlign: TextAlign.center,
                style: TextStyle(color: Colors.white70, fontSize: 13),
              ),
              const SizedBox(height: 16),
              ElevatedButton(
                style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFFFFCA28), foregroundColor: Colors.black),
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Awesome!', style: TextStyle(fontWeight: FontWeight.w900)),
              ),
            ],
          ),
        ),
      );
    } else {
      final errMsg = res['message']?.toString() ?? 'Insufficient Diamonds or Points';
      final lower = errMsg.toLowerCase();
      final isInsufficientBalance = lower.contains('insufficient') ||
          lower.contains('diamond') ||
          lower.contains('balance') ||
          lower.contains('coin') ||
          lower.contains('gem') ||
          lower.contains('enough');

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            isInsufficientBalance
                ? '$errMsg — Redirecting to Deposit page...'
                : errMsg,
          ),
          backgroundColor: Colors.redAccent,
          duration: const Duration(seconds: 3),
        ),
      );

      if (isInsufficientBalance && mounted) {
        await Future.delayed(const Duration(milliseconds: 500));
        if (!mounted) return;
        await Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => const WalletScreen(initialTabIndex: 0),
          ),
        );
        if (mounted) {
          _loadOverview();
        }
      }
    }
  }

  Future<void> _showRulesAndHistorySheet() async {
    final history = await RankLeaderboardService.fetchSvipHistory();
    if (!mounted) return;
    final mp = _overview['monthly_progress'] is Map ? _overview['monthly_progress'] as Map : {};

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
              const Text('👑 SVIP Points & Rules', style: TextStyle(color: Color(0xFFFFD700), fontSize: 17, fontWeight: FontWeight.w800)),
              const SizedBox(height: 8),
              Text(
                '• ${mp['earn_rule_text'] ?? 'Earn 1 Point per 1,000 Diamonds'}\n'
                '• Monthly Points reset on the 1st of each month (Asia/Dhaka).\n'
                '• All SVIP privileges (HD Call, Private Room Lock, Priority Support) are validated on the backend.',
                style: const TextStyle(color: Colors.white70, fontSize: 12, height: 1.5),
              ),
              const SizedBox(height: 14),
              const Text('Upgrade & Renewal History', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700)),
              const SizedBox(height: 8),
              if (history.isEmpty)
                const Text('No upgrades yet.', style: TextStyle(color: Colors.white54, fontSize: 12))
              else
                SizedBox(
                  height: 140,
                  child: ListView.builder(
                    itemCount: history.length,
                    itemBuilder: (_, i) {
                      final h = history[i] as Map;
                      return ListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        leading: const Text('👑', style: TextStyle(fontSize: 18)),
                        title: Text('SVIP${h['from_level']} → SVIP${h['to_level']}', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700)),
                        subtitle: Text('${h['action_type']} · ${h['created_at'] ?? ''}', style: const TextStyle(color: Colors.white54, fontSize: 11)),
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
    final curLvlNum = int.tryParse('${_overview['current_level_number'] ?? 0}') ?? 0;
    final curLvlName = _overview['current_level_name']?.toString() ?? 'SVIP0';
    final curTierLabel = (_overview['current_tier_label']?.toString() ?? 'FREE MEMBER').toUpperCase();
    final isActive = _overview['is_active'] == true;
    final daysRemaining = int.tryParse('${_overview['days_remaining'] ?? 0}') ?? 0;
    final mp = _overview['monthly_progress'] is Map ? _overview['monthly_progress'] as Map : {};
    final curPts = int.tryParse('${mp['current_points'] ?? 0}') ?? 0;
    final targetPts = int.tryParse('${mp['target_points'] ?? 400}') ?? 400;
    final remPts = int.tryParse('${mp['remaining_points'] ?? 0}') ?? 0;
    final ratio = (double.tryParse('${mp['progress_ratio'] ?? 0}') ?? 0.0).clamp(0.0, 1.0);
    final nextLvlName = mp['next_level_name']?.toString() ?? 'SVIP1';

    final sel = _selectedLevelData;
    final bgs = _overview['backgrounds'] is Map ? _overview['backgrounds'] as Map : {};
    final heroCardBgUrl = bgs['hero_card_bg_url']?.toString();
    final pointsShopBgUrl = bgs['points_shop_card_bg_url']?.toString();
    final pageBgUrl = bgs['page_bg_url']?.toString();
    final rawPrivs = sel?['privileges'] is List ? (sel!['privileges'] as List).whereType<Map>().toList() : <Map>[];
    final filteredPrivs = _selectedCategory == 'all'
        ? rawPrivs
        : rawPrivs.where((p) => p['category'] == _selectedCategory).toList();

    return Scaffold(
      backgroundColor: const Color(0xFF070316),
      body: Stack(
        fit: StackFit.expand,
        children: [
          if (pageBgUrl != null && pageBgUrl.isNotEmpty)
            CachedImageLoader(imageUrl: pageBgUrl, width: double.infinity, height: double.infinity, fit: BoxFit.cover)
          else
            Container(
              decoration: const BoxDecoration(
                gradient: RadialGradient(
                  center: Alignment(0, -0.75),
                  radius: 1.35,
                  colors: [Color(0xFF3B1578), Color(0xFF18083A), Color(0xFF070316)],
                ),
              ),
            ),
          if (pageBgUrl != null && pageBgUrl.isNotEmpty)
            Container(color: Colors.black.withValues(alpha: 0.45)),
          SafeArea(
          child: Column(
            children: [
              // Top Bar
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                child: Row(
                  children: [
                    IconButton(
                      icon: const Icon(Icons.arrow_back_ios_new_rounded, color: Colors.white, size: 22),
                      onPressed: () => Navigator.pop(context),
                    ),
                    const Expanded(
                      child: Center(
                        child: Text(
                          'SVIP MEMBERSHIP',
                          style: TextStyle(color: Colors.white, fontSize: 19, fontWeight: FontWeight.w900, letterSpacing: 1.0),
                        ),
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.help_outline_rounded, color: Colors.white, size: 26),
                      onPressed: _showRulesAndHistorySheet,
                    ),
                  ],
                ),
              ),

              Expanded(
                child: _loading
                    ? const Center(child: CircularProgressIndicator(color: Color(0xFFFFCA28)))
                    : RefreshIndicator(
                        color: const Color(0xFFFFCA28),
                        onRefresh: _loadOverview,
                        child: ListView(
                          padding: const EdgeInsets.fromLTRB(14, 6, 14, 24),
                          children: [
                            // 0. Dynamic Top Event Banner Slider (Image or Video from Admin)
                            if (_banners.isNotEmpty) ...[
                              _buildBannerSlider(),
                              const SizedBox(height: 14),
                            ],

                            // 1. Hero Membership Progress Card
                            _buildHeroCard(
                              levelName: curLvlName,
                              tierLabel: curTierLabel,
                              badgeUrl: sel?['badge_icon_url']?.toString() ?? _overview['current_badge_icon_url']?.toString(),
                              frameUrl: sel?['frame_url']?.toString() ?? _overview['current_frame_url']?.toString(),
                              bgUrl: heroCardBgUrl,
                              curPts: curPts,
                              targetPts: targetPts,
                              remPts: remPts,
                              ratio: ratio,
                              nextLvlName: nextLvlName,
                            ),
                            const SizedBox(height: 14),

                            // 1.5. SVIP Points Shop Banner Card with Redeem Button
                            _buildPointsShopCard(
                              availablePoints: int.tryParse('${_overview['available_points'] ?? mp['available_points'] ?? curPts}') ?? 0,
                              bgUrl: pointsShopBgUrl,
                            ),
                            const SizedBox(height: 16),

                            // 2. SVIP1 – SVIP8 Shield Selector Row
                            _buildLevelShieldSelector(),
                            const SizedBox(height: 18),

                            // 3. Exclusive Privileges Header
                            Row(
                              children: [
                                Expanded(child: Container(height: 1, color: const Color(0xFFFFCA28).withValues(alpha: 0.35))),
                                Padding(
                                  padding: const EdgeInsets.symmetric(horizontal: 10),
                                  child: Text(
                                    '👑 ${sel?['name'] ?? 'SVIP'} PRIVILEGES',
                                    style: const TextStyle(color: Color(0xFFFFD54F), fontWeight: FontWeight.w900, fontSize: 14, letterSpacing: 0.8),
                                  ),
                                ),
                                Expanded(child: Container(height: 1, color: const Color(0xFFFFCA28).withValues(alpha: 0.35))),
                              ],
                            ),
                            const SizedBox(height: 10),

                            // Category filter chips
                            SingleChildScrollView(
                              scrollDirection: Axis.horizontal,
                              child: Row(
                                children: [
                                  _buildCatChip('All', 'all'),
                                  _buildCatChip('Honor Identity', 'honor_identity'),
                                  _buildCatChip('Functional', 'functional'),
                                  _buildCatChip('Management', 'management'),
                                  _buildCatChip('VIP Service', 'exclusive_service'),
                                ],
                              ),
                            ),
                            const SizedBox(height: 12),

                            // 4. 2-Column Exclusive Privileges Grid
                            GridView.builder(
                              shrinkWrap: true,
                              physics: const NeverScrollableScrollPhysics(),
                              itemCount: filteredPrivs.length,
                              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                                crossAxisCount: 2,
                                mainAxisSpacing: 10,
                                crossAxisSpacing: 10,
                                childAspectRatio: 1.95,
                              ),
                              itemBuilder: (_, i) => _buildPrivilegeCard(filteredPrivs[i]),
                            ),
                            const SizedBox(height: 16),

                            // 5. Membership Details Card
                            _buildMembershipDetailsCard(isActive, daysRemaining, curLvlNum),
                          ],
                        ),
                      ),
              ),

              // 6. Bottom Glossy Gold Buy / Active Status CTA Button
              Builder(
                builder: (_) {
                  final selLvlNum = int.tryParse('${sel?['level_number'] ?? _selectedLevelNumber}') ?? _selectedLevelNumber;
                  final alreadyOwnedActive = isActive && selLvlNum <= curLvlNum && daysRemaining > 0;
                  return Padding(
                    padding: const EdgeInsets.fromLTRB(14, 6, 14, 14),
                    child: SizedBox(
                      width: double.infinity,
                      height: 54,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(28),
                          gradient: alreadyOwnedActive
                              ? const LinearGradient(colors: [Color(0xFF10B981), Color(0xFF059669)])
                              : const LinearGradient(
                                  begin: Alignment.topCenter,
                                  end: Alignment.bottomCenter,
                                  colors: [Color(0xFFFFF59D), Color(0xFFFFCA28), Color(0xFFF59E0B)],
                                ),
                          boxShadow: [
                            BoxShadow(
                              color: (alreadyOwnedActive ? const Color(0xFF10B981) : const Color(0xFFFFCA28)).withValues(alpha: 0.4),
                              blurRadius: 14,
                            ),
                          ],
                        ),
                        child: ElevatedButton.icon(
                          onPressed: (_upgrading || alreadyOwnedActive) ? null : _handleUpgrade,
                          style: ElevatedButton.styleFrom(
                            backgroundColor: Colors.transparent,
                            disabledBackgroundColor: Colors.transparent,
                            shadowColor: Colors.transparent,
                            foregroundColor: alreadyOwnedActive ? Colors.white : const Color(0xFF1F0F00),
                            disabledForegroundColor: Colors.white,
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
                          ),
                          icon: _upgrading
                              ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.black))
                              : Icon(alreadyOwnedActive ? Icons.verified_rounded : Icons.workspace_premium_rounded, size: 20),
                          label: Text(
                            alreadyOwnedActive
                                ? '✓ ${sel?['name'] ?? 'SVIP'} ACTIVE  •  $daysRemaining Days Left'
                                : 'BUY ${sel?['name'] ?? 'SVIP'}  •  💎 ${sel?['price_diamonds'] ?? 0} Coins',
                            style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 15, letterSpacing: 0.4),
                          ),
                        ),
                      ),
                    ),
                  );
                },
              ),
            ],
          ),
        ),
        ],
      ),
    );
  }

  bool _isVideoAsset(String? url) {
    if (url == null || url.isEmpty) return false;
    final lower = url.toLowerCase();
    return lower.contains('.mp4') || lower.contains('.webm') || lower.contains('.mov') || lower.contains('.m4v');
  }

  Widget _buildDynamicMedia(String? rawUrl, {double size = 46, double videoScale = 1.08, BoxFit fit = BoxFit.contain, bool isVideoHint = false}) {
    final clean = (rawUrl != null && rawUrl.isNotEmpty) ? CachedImageLoader.normalize(rawUrl) : '';
    if (clean.isEmpty) return const SizedBox.shrink();
    if (isVideoHint || _isVideoAsset(clean)) {
      return SizedBox(
        width: size,
        height: size,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(10),
          child: buildAnimatedVideoFrameOverlay(clean, size: size, scale: videoScale),
        ),
      );
    }
    if (isGiftPlayerFormat(clean)) {
      return SizedBox(
        width: size,
        height: size,
        child: buildGiftPlayerAssetView(clean, width: size, height: size, loops: 0),
      );
    }
    return CachedImageLoader(imageUrl: clean, width: size, height: size, fit: fit);
  }

  Widget _buildBannerSlider() {
    return Column(
      children: [
        SizedBox(
          height: 112,
          child: PageView.builder(
            controller: _bannerController,
            itemCount: _banners.length,
            onPageChanged: (i) => setState(() => _currentBannerPage = i),
            itemBuilder: (_, idx) {
              final b = _banners[idx];
              final title = b['title']?.toString() ?? 'SVIP Exclusive Event';
              final subtitle = b['subtitle']?.toString() ?? 'Complete Tasks, Unlock Exclusive Rewards';
              final btnText = b['button_text']?.toString() ?? 'Go Complete';
              final mediaUrl = b['media_url']?.toString() ?? '';
              final cleanMedia = mediaUrl.isNotEmpty ? CachedImageLoader.normalize(mediaUrl) : '';
              final isVideo = b['media_type'] == 'video' || _isVideoAsset(cleanMedia);

              return GestureDetector(
                onTap: _openPointsShop,
                child: Container(
                  margin: const EdgeInsets.symmetric(horizontal: 2),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(18),
                    gradient: const LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [Color(0xFF3E1C00), Color(0xFF28104B), Color(0xFF5C2A06)],
                    ),
                    border: Border.all(color: const Color(0xFFFFCA28).withValues(alpha: 0.5), width: 1.2),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: cleanMedia.isNotEmpty
                      ? (isVideo
                          ? buildAnimatedVideoFrameOverlay(cleanMedia, size: 320, scale: 1.05)
                          : CachedImageLoader(imageUrl: cleanMedia, width: double.infinity, height: 112, fit: BoxFit.cover))
                      : Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Text(
                                title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: Color(0xFFFFE082),
                                  fontSize: 17,
                                  fontWeight: FontWeight.w900,
                                  letterSpacing: 0.3,
                                ),
                              ),
                              if (subtitle.isNotEmpty) ...[
                                const SizedBox(height: 3),
                                Text(
                                  subtitle,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(color: Colors.white70, fontSize: 11.5),
                                ),
                              ],
                              const SizedBox(height: 8),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 5),
                                decoration: BoxDecoration(
                                  gradient: const LinearGradient(colors: [Color(0xFFFFE082), Color(0xFFD99A4E)]),
                                  borderRadius: BorderRadius.circular(16),
                                ),
                                child: Text(
                                  '$btnText ›',
                                  style: const TextStyle(color: Color(0xFF231100), fontSize: 11, fontWeight: FontWeight.w900),
                                ),
                              ),
                            ],
                          ),
                        ),
                ),
              );
            },
          ),
        ),
        if (_banners.length > 1) ...[
          const SizedBox(height: 6),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: List.generate(
              _banners.length,
              (i) => AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                margin: const EdgeInsets.symmetric(horizontal: 3),
                width: _currentBannerPage == i ? 16 : 6,
                height: 5,
                decoration: BoxDecoration(
                  color: _currentBannerPage == i ? const Color(0xFFFFCA28) : Colors.white24,
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildPointsShopCard({required int availablePoints, String? bgUrl}) {
    final hasBg = bgUrl != null && bgUrl.isNotEmpty;
    return GestureDetector(
      onTap: _openPointsShop,
      child: Container(
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFF261348), Color(0xFF1A0D32), Color(0xFF331B06)],
          ),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: const Color(0xFFFFCA28).withValues(alpha: 0.45), width: 1.2),
        ),
        clipBehavior: Clip.antiAlias,
        child: Stack(
          children: [
            if (hasBg)
              Positioned.fill(
                child: CachedImageLoader(imageUrl: bgUrl, width: double.infinity, height: double.infinity, fit: BoxFit.cover),
              ),
            if (hasBg)
              Positioned.fill(
                child: Container(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: [Colors.black.withValues(alpha: 0.50), Colors.black.withValues(alpha: 0.30)],
                    ),
                  ),
                ),
              ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              child: Row(
                children: [
                  Container(
                    width: 46,
                    height: 46,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: LinearGradient(
                        colors: [
                          const Color(0xFFFFCA28).withValues(alpha: 0.28),
                          const Color(0xFFD97706).withValues(alpha: 0.16),
                        ],
                      ),
                      border: Border.all(color: const Color(0xFFFFD54F).withValues(alpha: 0.6)),
                    ),
                    child: const Icon(Icons.shopping_cart_rounded, color: Color(0xFFFFD54F), size: 24),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'SVIP Points Shop',
                          style: TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.w900),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          availablePoints > 0
                              ? 'Available: $availablePoints Pts · Redeem rare outfits & props'
                              : 'Redeem rare outfits and exclusive privileges',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(color: Colors.white70, fontSize: 11),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(colors: [Color(0xFFFFE082), Color(0xFFD99A4E)]),
                      borderRadius: BorderRadius.circular(20),
                      boxShadow: [BoxShadow(color: const Color(0xFFFFCA28).withValues(alpha: 0.35), blurRadius: 8)],
                    ),
                    child: const Text(
                      'Redeem',
                      style: TextStyle(color: Color(0xFF231100), fontWeight: FontWeight.w900, fontSize: 12.5),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildHeroCard({
    required String levelName,
    required String tierLabel,
    String? badgeUrl,
    String? frameUrl,
    String? bgUrl,
    required int curPts,
    required int targetPts,
    required int remPts,
    required double ratio,
    required String nextLvlName,
  }) {
    final cleanFrame = (frameUrl != null && frameUrl.isNotEmpty) ? CachedImageLoader.normalize(frameUrl) : '';
    final hasVideoFrame = _isVideoAsset(cleanFrame);
    final hasBg = bgUrl != null && bgUrl.isNotEmpty;

    return Container(
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF4C1D95), Color(0xFF1E0B4B), Color(0xFF451A03)],
        ),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: const Color(0xFFFFD54F).withValues(alpha: 0.88), width: 1.6),
        boxShadow: [
          BoxShadow(color: const Color(0xFFFFCA28).withValues(alpha: 0.22), blurRadius: 24, offset: const Offset(0, 6)),
          BoxShadow(color: const Color(0xFF9333EA).withValues(alpha: 0.35), blurRadius: 18),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        children: [
          if (hasBg)
            Positioned.fill(
              child: CachedImageLoader(imageUrl: bgUrl, width: double.infinity, height: double.infinity, fit: BoxFit.cover),
            ),
          if (hasBg)
            Positioned.fill(
              child: Container(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [Colors.black.withValues(alpha: 0.35), Colors.black.withValues(alpha: 0.55)],
                  ),
                ),
              ),
            ),
          Padding(
            padding: const EdgeInsets.all(18),
            child: Row(
        children: [
          // Dynamic SVIP Emblem wrapped with Animated Flaming Crown Video Frame AROUND Outside
          SizedBox(
            width: 112,
            height: 112,
            child: Stack(
              alignment: Alignment.center,
              clipBehavior: Clip.none,
              children: [
                SizedBox(
                  width: hasVideoFrame ? 64 : 84,
                  height: hasVideoFrame ? 64 : 84,
                  child: (badgeUrl != null && badgeUrl.isNotEmpty)
                      ? _buildDynamicMedia(badgeUrl, size: hasVideoFrame ? 64 : 84)
                      : Container(
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            gradient: const LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              colors: [Color(0xFFFFF59D), Color(0xFFFFB300), Color(0xFF9A3412)],
                            ),
                            border: Border.all(color: Colors.white70, width: 2),
                          ),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              const Text('👑', style: TextStyle(fontSize: 16)),
                              Text(levelName, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 13)),
                            ],
                          ),
                        ),
                ),
                if (hasVideoFrame)
                  buildAnimatedVideoFrameOverlay(cleanFrame, size: 116, scale: 1.35)
                else if (isGiftPlayerFormat(cleanFrame))
                  buildGiftPlayerAssetView(cleanFrame, width: 112, height: 112, loops: 0)
                else if (cleanFrame.isNotEmpty)
                  IgnorePointer(
                    child: CachedImageLoader(imageUrl: cleanFrame, width: 112, height: 112, fit: BoxFit.contain),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text(levelName, style: const TextStyle(color: Color(0xFFFFE066), fontSize: 26, fontWeight: FontWeight.w900)),
                    const SizedBox(width: 6),
                    const Text('👑', style: TextStyle(fontSize: 20)),
                  ],
                ),
                Container(
                  margin: const EdgeInsets.only(top: 2, bottom: 10),
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                  decoration: BoxDecoration(
                    color: const Color(0xFF6D28D9),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(tierLabel, style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.w800, letterSpacing: 0.5)),
                ),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text('Monthly Progress', style: TextStyle(color: Colors.white70, fontSize: 11)),
                    Text('$curPts / $targetPts Pts', style: const TextStyle(color: Color(0xFFFFE066), fontSize: 12, fontWeight: FontWeight.w800)),
                  ],
                ),
                const SizedBox(height: 6),
                ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: LinearProgressIndicator(
                    value: ratio,
                    minHeight: 8,
                    backgroundColor: Colors.white12,
                    valueColor: const AlwaysStoppedAnimation<Color>(Color(0xFFFFCA28)),
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  remPts > 0 ? '💎 $remPts points to $nextLvlName' : '🏆 Max monthly target reached!',
                  style: const TextStyle(color: Colors.white70, fontSize: 11, fontWeight: FontWeight.w600),
                ),
              ],
            ),
          ),
        ],
          ),
        ),
        ],
      ),
    );
  }

  Widget _buildLevelShieldSelector() {
    final tierLevels = _levels.where((l) => (int.tryParse('${l['level_number'] ?? 0}') ?? 0) > 0).toList();
    return SizedBox(
      height: 86,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: tierLevels.length,
        separatorBuilder: (_, _) => const SizedBox(width: 8),
        itemBuilder: (_, idx) {
          final lvl = tierLevels[idx];
          final num = int.tryParse('${lvl['level_number'] ?? 1}') ?? 1;
          final active = num == _selectedLevelNumber;
          final color = _parseColor(lvl['color_hex']?.toString(), const Color(0xFFFFCA28));
          final badgeUrl = lvl['badge_icon_url']?.toString() ?? '';

          return GestureDetector(
            onTap: () => setState(() => _selectedLevelNumber = num),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              width: 70,
              padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 4),
              decoration: BoxDecoration(
                color: active ? const Color(0xFF311466) : const Color(0xFF170B38),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: active ? const Color(0xFFFFD54F) : Colors.white12,
                  width: active ? 2 : 1,
                ),
                boxShadow: active
                    ? [BoxShadow(color: const Color(0xFFFFCA28).withValues(alpha: 0.45), blurRadius: 10)]
                    : null,
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  if (badgeUrl.isNotEmpty)
                    SizedBox(
                      width: 46,
                      height: 46,
                      child: _buildDynamicMedia(badgeUrl, size: 46, isVideoHint: lvl['badge_media_type'] == 'video'),
                    )
                  else
                    Container(
                      width: 38,
                      height: 38,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: LinearGradient(colors: [color, color.withValues(alpha: 0.6)]),
                        border: Border.all(color: Colors.white60, width: 1.2),
                      ),
                      child: Icon(num >= 6 ? Icons.workspace_premium_rounded : Icons.star_rounded, color: Colors.white, size: 19),
                    ),
                  const SizedBox(height: 4),
                  Text(
                    lvl['name']?.toString() ?? 'SVIP$num',
                    style: TextStyle(
                      color: active ? const Color(0xFFFFE066) : Colors.white70,
                      fontSize: 11,
                      fontWeight: active ? FontWeight.w900 : FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildCatChip(String label, String key) {
    final active = _selectedCategory == key;
    return GestureDetector(
      onTap: () => setState(() => _selectedCategory = key),
      child: Container(
        margin: const EdgeInsets.only(right: 8),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: active ? const Color(0xFFFFCA28) : Colors.white.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(16),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: active ? Colors.black : Colors.white70,
            fontSize: 11,
            fontWeight: FontWeight.w800,
          ),
        ),
      ),
    );
  }

  void _showPrivilegePreview(Map priv) {
    final enabled = priv['is_enabled'] == true;
    final name = priv['name']?.toString() ?? 'Privilege';
    final subtitle = priv['subtitle']?.toString() ?? '';
    final mediaUrl = priv['media_url']?.toString() ?? '';
    final isVideo = priv['media_type'] == 'video' || _isVideoAsset(mediaUrl);
    final reqLvl = int.tryParse('${priv['required_level'] ?? 1}') ?? 1;

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF1A0D3D),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(22),
          side: BorderSide(color: enabled ? const Color(0xFFFFCA28) : Colors.white24, width: 1.3),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (mediaUrl.isNotEmpty)
              _buildDynamicMedia(mediaUrl, size: 130, isVideoHint: isVideo)
            else
              Container(
                width: 72,
                height: 72,
                decoration: BoxDecoration(
                  color: _privilegeIconColor(priv['icon']?.toString()).withValues(alpha: 0.2),
                  borderRadius: BorderRadius.circular(18),
                ),
                child: Icon(
                  _privilegeIcon(priv['icon']?.toString()),
                  color: _privilegeIconColor(priv['icon']?.toString()),
                  size: 38,
                ),
              ),
            const SizedBox(height: 12),
            Text(name, textAlign: TextAlign.center, style: const TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.w900)),
            if (subtitle.isNotEmpty) ...[
              const SizedBox(height: 4),
              Text(subtitle, textAlign: TextAlign.center, style: const TextStyle(color: Colors.white70, fontSize: 12)),
            ],
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
              decoration: BoxDecoration(
                color: enabled ? const Color(0xFF16A34A).withValues(alpha: 0.2) : Colors.white12,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: enabled ? const Color(0xFF16A34A) : Colors.white24),
              ),
              child: Text(
                enabled ? '✓ Included in SVIP$_selectedLevelNumber' : '🔒 Unlocks at SVIP$reqLvl',
                style: TextStyle(
                  color: enabled ? const Color(0xFF4ADE80) : Colors.white70,
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Close', style: TextStyle(color: Color(0xFFFFCA28)))),
        ],
      ),
    );
  }

  Widget _buildPrivilegeCard(Map priv) {
    final enabled = priv['is_enabled'] == true;
    final name = priv['name']?.toString() ?? 'Privilege';
    final value = priv['privilege_value']?.toString();
    final subtitle = (value != null && value.isNotEmpty && value != 'Unlocked')
        ? value
        : (priv['subtitle']?.toString() ?? '');
    final iconKey = priv['icon']?.toString();
    final mediaUrl = priv['media_url']?.toString() ?? '';
    final isVideo = priv['media_type'] == 'video' || _isVideoAsset(mediaUrl);
    final reqLvl = int.tryParse('${priv['required_level'] ?? 1}') ?? 1;

    return GestureDetector(
      onTap: () => _showPrivilegePreview(priv),
      child: Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: enabled ? const Color(0xFF211048) : const Color(0xFF140A2C),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: enabled ? const Color(0xFF7C3AED).withValues(alpha: 0.55) : Colors.white10,
          ),
        ),
        child: Stack(
          children: [
            Row(
              children: [
                if (mediaUrl.isNotEmpty)
                  Opacity(
                    opacity: enabled ? 1.0 : 0.45,
                    child: Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        color: Colors.black26,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Center(
                        child: _buildDynamicMedia(mediaUrl, size: 42, isVideoHint: isVideo),
                      ),
                    ),
                  )
                else
                  Container(
                    width: 38,
                    height: 38,
                    decoration: BoxDecoration(
                      color: _privilegeIconColor(iconKey).withValues(alpha: enabled ? 0.2 : 0.08),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(
                      _privilegeIcon(iconKey),
                      color: enabled ? _privilegeIconColor(iconKey) : Colors.white30,
                      size: 22,
                    ),
                  ),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const SizedBox(height: 10),
                      Text(
                        name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: enabled ? Colors.white : Colors.white54,
                          fontWeight: FontWeight.w800,
                          fontSize: 12.5,
                        ),
                      ),
                      Text(
                        subtitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(color: enabled ? Colors.white60 : Colors.white38, fontSize: 10),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            // Top-right UNLOCKED / LOCKED SVIP# pill
            Positioned(
              top: 0,
              right: 0,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: enabled ? const Color(0xFF16A34A) : Colors.white12,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  enabled ? '✓ UNLOCKED' : '🔒 SVIP$reqLvl',
                  style: TextStyle(
                    color: enabled ? Colors.white : Colors.white60,
                    fontSize: 8.5,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMembershipDetailsCard(bool isActive, int daysRemaining, int curLvlNum) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        gradient: const LinearGradient(colors: [Color(0xFF2B1359), Color(0xFF1A0A3C)]),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFFFFD54F).withValues(alpha: 0.45)),
      ),
      child: Row(
        children: [
          const Text('👑', style: TextStyle(fontSize: 36)),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('MEMBERSHIP DETAILS', style: TextStyle(color: Color(0xFFFFD54F), fontWeight: FontWeight.w900, fontSize: 12, letterSpacing: 0.6)),
                const SizedBox(height: 6),
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                        color: isActive ? const Color(0xFF16A34A) : Colors.white12,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(isActive ? '✓ Active' : 'Free Tier', style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w800)),
                    ),
                    const SizedBox(width: 10),
                    Text(
                      isActive ? '📅 Renews: $daysRemaining days' : '📅 Upgrade to activate 30 days',
                      style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w700),
                    ),
                  ],
                ),
                const SizedBox(height: 5),
                Text(
                  isActive
                      ? 'Enjoy all SVIP$curLvlNum benefits until renewal.'
                      : 'Earn 1 Point per 1,000 Diamonds or upgrade directly.',
                  style: const TextStyle(color: Colors.white60, fontSize: 11),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
