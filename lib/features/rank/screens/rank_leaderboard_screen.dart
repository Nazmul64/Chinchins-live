import 'dart:async';
import 'package:flutter/material.dart';
import '../../../core/services/live_sync_service.dart';
import '../../../core/widgets/cached_image_loader.dart';
import '../../../core/widgets/gift_player_bridge.dart';
import '../../../core/widgets/animated_video_frame_mobile.dart'
    if (dart.library.html) '../../../core/widgets/animated_video_frame_web.dart';
import '../services/rank_leaderboard_service.dart';
import 'leaderboard_reward_screen.dart';
import 'svip_membership_screen.dart';

class RankLeaderboardScreen extends StatefulWidget {
  final String initialCategory;
  final String initialPeriod;

  const RankLeaderboardScreen({
    super.key,
    this.initialCategory = 'charm',
    this.initialPeriod = 'daily',
  });

  @override
  State<RankLeaderboardScreen> createState() => _RankLeaderboardScreenState();
}

class _RankLeaderboardScreenState extends State<RankLeaderboardScreen> {
  late String _selectedCategory; // 'svip', 'rich', 'charm'
  late String _selectedPeriod; // 'daily', 'weekly', 'monthly'

  final ScrollController _scrollController = ScrollController();

  bool _isLoading = false;
  bool _isLoadingMore = false;
  bool _hasMore = false;
  int _page = 1;

  Map<String, dynamic>? _metaData;
  Map<String, dynamic>? _myRankData;
  List<dynamic> _rankings = [];

  int _countdownSeconds = 0;
  Timer? _countdownTimer;
  StreamSubscription<LiveSyncEvent>? _liveSyncSub;

  @override
  void initState() {
    super.initState();
    _selectedCategory = widget.initialCategory.toLowerCase();
    _selectedPeriod = widget.initialPeriod.toLowerCase();
    _scrollController.addListener(_onScroll);

    final cached = RankLeaderboardService.getCachedLeaderboardSync(_selectedCategory, _selectedPeriod);
    if (cached != null) {
      _applyData(cached, reset: true);
    }

    _loadLeaderboard(reset: true, silent: cached != null);
    _liveSyncSub = LiveSyncService.instance.onDomains(
      {'leaderboard', 'svip', 'badges', 'gifts', 'rewards'},
      () {
        if (mounted) _loadLeaderboard(reset: true, silent: true);
      },
      onUserChange: true,
    );
  }

  @override
  void dispose() {
    _liveSyncSub?.cancel();
    _countdownTimer?.cancel();
    _scrollController.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (_scrollController.position.pixels >= _scrollController.position.maxScrollExtent - 220 &&
        !_isLoadingMore &&
        !_isLoading &&
        _hasMore) {
      _loadLeaderboard(reset: false, silent: true);
    }
  }

  void _switchCategory(String category) {
    if (_selectedCategory == category) return;
    setState(() {
      _selectedCategory = category;
      _selectedPeriod = 'daily';
      _rankings = [];
      _page = 1;
      _hasMore = false;
    });
    final cached = RankLeaderboardService.getCachedLeaderboardSync(_selectedCategory, _selectedPeriod);
    if (cached != null) {
      setState(() => _applyData(cached, reset: true));
    }
    _loadLeaderboard(reset: true, silent: cached != null);
  }

  void _switchPeriod(String period) {
    if (_selectedPeriod == period) return;
    setState(() {
      _selectedPeriod = period;
      _rankings = [];
      _page = 1;
      _hasMore = false;
    });
    final cached = RankLeaderboardService.getCachedLeaderboardSync(_selectedCategory, _selectedPeriod);
    if (cached != null) {
      setState(() => _applyData(cached, reset: true));
    }
    _loadLeaderboard(reset: true, silent: cached != null);
  }

  void _applyData(Map<String, dynamic> data, {required bool reset}) {
    _metaData = data['meta'] is Map<String, dynamic> ? data['meta'] as Map<String, dynamic> : null;
    _myRankData = data['my_rank'] is Map<String, dynamic> ? data['my_rank'] as Map<String, dynamic> : null;

    final list = (data['leaderboard'] is List ? data['leaderboard'] : data['rankings']) as List? ?? [];
    if (reset) {
      _rankings = List<dynamic>.from(list);
    } else {
      _rankings.addAll(list);
    }

    _hasMore = _metaData?['has_more'] == true;
    final rawSeconds = data['countdown'] ?? _metaData?['countdown_seconds'];
    _countdownSeconds = rawSeconds is int ? rawSeconds : (int.tryParse('$rawSeconds') ?? 0);
    _startCountdown();
  }

  Future<void> _loadLeaderboard({required bool reset, bool silent = false}) async {
    if (reset) {
      _page = 1;
      if (!silent) setState(() => _isLoading = true);
    } else {
      _page++;
      setState(() => _isLoadingMore = true);
    }

    final reqCategory = _selectedCategory;
    final reqPeriod = _selectedPeriod;

    final res = await RankLeaderboardService.fetchLeaderboard(
      category: reqCategory,
      period: reqPeriod,
      page: _page,
      limit: 50,
    );

    if (!mounted) return;
    if (reqCategory != _selectedCategory || reqPeriod != _selectedPeriod) return;

    setState(() {
      _applyData(res, reset: reset);
      _isLoading = false;
      _isLoadingMore = false;
    });
  }

  void _startCountdown() {
    _countdownTimer?.cancel();
    if (_countdownSeconds <= 0) return;
    _countdownTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      if (_countdownSeconds > 0) {
        setState(() => _countdownSeconds--);
      } else {
        timer.cancel();
      }
    });
  }

  String _formatCountdown(int totalSeconds) {
    if (totalSeconds <= 0) return '0d 00:00:00';
    final d = totalSeconds ~/ 86400;
    final h = (totalSeconds % 86400) ~/ 3600;
    final m = (totalSeconds % 3600) ~/ 60;
    final s = totalSeconds % 60;
    return '${d}d ${h.toString().padLeft(2, '0')}:${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}';
  }

  String get _rightHeaderLabel {
    if (_selectedCategory == 'svip') return 'SVIP Pts';
    if (_selectedCategory == 'charm') return 'Consumed';
    return 'Consumed';
  }

  void _openQuickMenu() {
    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF1A0D44),
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(width: 40, height: 4, decoration: BoxDecoration(color: Colors.white24, borderRadius: BorderRadius.circular(2))),
              const SizedBox(height: 16),
              ListTile(
                leading: const Icon(Icons.emoji_events_rounded, color: Color(0xFFFFD700)),
                title: const Text('Ranking Rewards & Claim', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700)),
                subtitle: const Text('View Daily/Weekly/Monthly prizes & claim rewards', style: TextStyle(color: Colors.white60, fontSize: 12)),
                onTap: () {
                  Navigator.pop(ctx);
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => LeaderboardRewardScreen(
                        initialCategory: _selectedCategory,
                        initialPeriod: _selectedPeriod,
                      ),
                    ),
                  );
                },
              ),
              ListTile(
                leading: const Text('👑', style: TextStyle(fontSize: 24)),
                title: const Text('SVIP Membership & Benefits', style: TextStyle(color: Color(0xFFFFD700), fontWeight: FontWeight.w700)),
                subtitle: const Text('Unlock Crown Badge, Frames, Entry Effects & SVIP Points', style: TextStyle(color: Colors.white60, fontSize: 12)),
                onTap: () async {
                  Navigator.pop(ctx);
                  await Navigator.push(context, MaterialPageRoute(builder: (_) => const SvipMembershipScreen()));
                  _loadLeaderboard(reset: true);
                },
              ),
              ListTile(
                leading: const Icon(Icons.refresh_rounded, color: Color(0xFFA855F7)),
                title: const Text('Refresh Live Standings', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700)),
                onTap: () {
                  Navigator.pop(ctx);
                  _loadLeaderboard(reset: true);
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final periodLabel = _metaData?['period_label']?.toString() ??
        (_selectedPeriod == 'weekly' ? 'This Week' : (_selectedPeriod == 'monthly' ? 'This Month' : 'Today'));

    return Scaffold(
      backgroundColor: const Color(0xFF0B0520),
      body: Container(
        decoration: const BoxDecoration(
          gradient: RadialGradient(
            center: Alignment(0, -0.55),
            radius: 1.15,
            colors: [
              Color(0xFF2B106B),
              Color(0xFF140836),
              Color(0xFF0A041C),
            ],
          ),
        ),
        child: SafeArea(
          child: Column(
            children: [
              _buildTopHeader(),
              const SizedBox(height: 10),
              _buildPeriodPillBar(),
              const SizedBox(height: 12),
              _buildCountdownAndTodayRow(periodLabel),
              const SizedBox(height: 6),
              Expanded(
                child: _isLoading && _rankings.isEmpty
                    ? const Center(child: CircularProgressIndicator(color: Color(0xFFFFD700)))
                    : RefreshIndicator(
                        color: const Color(0xFFFFD700),
                        backgroundColor: const Color(0xFF1A0D44),
                        onRefresh: () => _loadLeaderboard(reset: true),
                        child: ListView(
                          controller: _scrollController,
                          padding: const EdgeInsets.fromLTRB(12, 0, 12, 24),
                          children: [
                            _buildHeaderWithRoyalCrown(),
                            if (_rankings.isEmpty)
                              _buildEmptyCard()
                            else ...[
                              for (int i = 0; i < _rankings.length; i++)
                                _buildRankCard(_rankings[i] as Map<String, dynamic>),
                            ],
                            if (_isLoadingMore)
                              const Padding(
                                padding: EdgeInsets.all(16),
                                child: Center(child: CircularProgressIndicator(color: Color(0xFFFFD700))),
                              ),
                            if (_selectedCategory == 'svip') _buildSvipQuickBanner(),
                          ],
                        ),
                      ),
              ),
              _buildWingedDistanceFooter(),
            ],
          ),
        ),
      ),
    );
  }

  /// Top bar: < | SVIP (gold crown on P)  Rich  Charm | (?)
  Widget _buildTopHeader() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      child: Row(
        children: [
          IconButton(
            icon: const Icon(Icons.arrow_back_ios_new_rounded, color: Colors.white, size: 22),
            onPressed: () => Navigator.pop(context),
          ),
          Expanded(
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                _buildCategoryTab('SVIP', 'svip', isSvip: true),
                const SizedBox(width: 28),
                _buildCategoryTab('Rich', 'rich'),
                const SizedBox(width: 28),
                _buildCategoryTab('Charm', 'charm'),
              ],
            ),
          ),
          GestureDetector(
            onTap: () {
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => LeaderboardRewardScreen(
                    initialCategory: _selectedCategory,
                    initialPeriod: _selectedPeriod,
                  ),
                ),
              );
            },
            child: Container(
              width: 30,
              height: 30,
              margin: const EdgeInsets.only(right: 8),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(color: Colors.white70, width: 1.6),
              ),
              child: const Center(
                child: Text('?', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 16)),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCategoryTab(String label, String key, {bool isSvip = false}) {
    final active = _selectedCategory == key;
    return GestureDetector(
      onTap: () => _switchCategory(key),
      behavior: HitTestBehavior.opaque,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Stack(
            clipBehavior: Clip.none,
            children: [
              Text(
                label,
                style: TextStyle(
                  color: isSvip
                      ? (active ? const Color(0xFFFFE066) : const Color(0xFFE5B84B))
                      : (active ? Colors.white : Colors.white54),
                  fontSize: 19,
                  fontWeight: active || isSvip ? FontWeight.w800 : FontWeight.w600,
                  letterSpacing: 0.3,
                ),
              ),
              if (isSvip)
                const Positioned(
                  top: -9,
                  right: -6,
                  child: Text('👑', style: TextStyle(fontSize: 12)),
                ),
            ],
          ),
          const SizedBox(height: 5),
          AnimatedContainer(
            duration: const Duration(milliseconds: 220),
            height: 3.5,
            width: active ? 32 : 0,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(4),
              gradient: const LinearGradient(colors: [Color(0xFFE879F9), Color(0xFF9333EA)]),
              boxShadow: active
                  ? [BoxShadow(color: const Color(0xFFC084FC).withValues(alpha: 0.8), blurRadius: 8)]
                  : null,
            ),
          ),
        ],
      ),
    );
  }

  /// Rounded dark purple bar with glossy golden active Daily / Weekly / Monthly pill
  Widget _buildPeriodPillBar() {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 14),
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: const Color(0xFF231150),
        borderRadius: BorderRadius.circular(28),
        border: Border.all(color: const Color(0xFF4C2889), width: 1),
      ),
      child: Row(
        children: [
          _buildPeriodPill('Daily', 'daily', isDiamond: true),
          _buildPeriodPill('Weekly', 'weekly', icon: Icons.calendar_month_rounded),
          _buildPeriodPill('Monthly', 'monthly', icon: Icons.bar_chart_rounded),
        ],
      ),
    );
  }

  Widget _buildPeriodPill(String label, String key, {bool isDiamond = false, IconData? icon}) {
    final active = _selectedPeriod == key;
    return Expanded(
      child: GestureDetector(
        onTap: () => _switchPeriod(key),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          padding: const EdgeInsets.symmetric(vertical: 10),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(24),
            gradient: active
                ? const LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [Color(0xFFFFF59D), Color(0xFFFFCA28), Color(0xFFFFA000)],
                  )
                : null,
            boxShadow: active
                ? [BoxShadow(color: const Color(0xFFFFCA28).withValues(alpha: 0.45), blurRadius: 10)]
                : null,
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (isDiamond)
                const Text('💎', style: TextStyle(fontSize: 15))
              else if (icon != null)
                Icon(icon, size: 17, color: active ? const Color(0xFF261200) : const Color(0xFFC4B5FD)),
              const SizedBox(width: 6),
              Text(
                label,
                style: TextStyle(
                  color: active ? const Color(0xFF1F0F00) : Colors.white.withValues(alpha: 0.88),
                  fontWeight: active ? FontWeight.w800 : FontWeight.w600,
                  fontSize: 14,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Countdown chip on left, Today dropdown pill on right
  Widget _buildCountdownAndTodayRow(String periodLabel) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
            decoration: BoxDecoration(
              color: const Color(0xFF231150),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: const Color(0xFF4C2889)),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.schedule_rounded, color: Color(0xFFC4B5FD), size: 16),
                const SizedBox(width: 6),
                Text(
                  _formatCountdown(_countdownSeconds),
                  style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w700),
                ),
              ],
            ),
          ),
          const Spacer(),
          GestureDetector(
            onTap: _openQuickMenu,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
              decoration: BoxDecoration(
                color: const Color(0xFF2A145E),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: const Color(0xFF6D28D9)),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.sync_rounded, color: Color(0xFFE9D5FF), size: 16),
                  const SizedBox(width: 6),
                  Text(periodLabel, style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w700)),
                  const SizedBox(width: 4),
                  const Icon(Icons.arrow_drop_down_rounded, color: Colors.white70, size: 18),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// Column headers ("Rank", "Name", "Consumed") + glowing Royal Gold Winged Crown perched above Card #1
  Widget _buildHeaderWithRoyalCrown() {
    return SizedBox(
      height: 58,
      child: Stack(
        alignment: Alignment.bottomCenter,
        children: [
          // Glowing purple aura behind the crown
          Positioned(
            bottom: -4,
            child: Container(
              width: 140,
              height: 44,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                boxShadow: [
                  BoxShadow(
                    color: const Color(0xFFD946EF).withValues(alpha: 0.55),
                    blurRadius: 28,
                    spreadRadius: 6,
                  ),
                ],
              ),
            ),
          ),
          // Center winged gold crown icon
          Positioned(
            bottom: 0,
            child: CustomPaint(
              size: const Size(116, 48),
              painter: _RoyalCrownCrestPainter(),
            ),
          ),
          // Column Labels
          Positioned(
            left: 8,
            right: 8,
            bottom: 14,
            child: Row(
              children: [
                const SizedBox(
                  width: 56,
                  child: Text('Rank', style: TextStyle(color: Colors.white70, fontSize: 13, fontWeight: FontWeight.w600)),
                ),
                const SizedBox(width: 12),
                const Expanded(
                  child: Text('Name', style: TextStyle(color: Colors.white70, fontSize: 13, fontWeight: FontWeight.w600)),
                ),
                Text(_rightHeaderLabel, style: const TextStyle(color: Colors.white70, fontSize: 13, fontWeight: FontWeight.w600)),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildRankCard(Map<String, dynamic> item) {
    final rank = int.tryParse('${item['rank']}') ?? 0;
    final name = item['display_name']?.toString() ?? item['name']?.toString() ?? 'User';
    final avatar = item['avatar_url']?.toString() ?? item['avatar']?.toString() ?? '';
    final rawLevel = item['display_level']?.toString() ?? 'Lv${item['level_number'] ?? 1}';
    final level = rawLevel.replaceAll('Lv.', 'Lv');
    final flag = item['country_flag']?.toString() ?? '🇧🇩';
    final svipLevel = int.tryParse('${item['svip_level'] ?? 0}') ?? 0;
    final scoreFormatted = item['consume_formatted']?.toString() ?? '${item['score'] ?? 0}';
    final rankMedalUrl = item['rank_medal_url']?.toString() ?? item['badge_icon_url']?.toString();
    final rawFrameUrl = item['avatar_frame_url']?.toString() ?? '';
    final normalizedFrameUrl = rawFrameUrl.trim().isNotEmpty ? CachedImageLoader.normalize(rawFrameUrl.trim()) : '';
    final isVideoFrame = normalizedFrameUrl.toLowerCase().contains('.mp4') ||
        normalizedFrameUrl.toLowerCase().contains('.webm') ||
        normalizedFrameUrl.toLowerCase().contains('.mov');

    List<Color> bgGradient;
    Color borderColor;
    List<BoxShadow>? shadow;

    if (rank == 1) {
      bgGradient = const [Color(0xFFA06300), Color(0xFF6B3E00), Color(0xFF472700)];
      borderColor = const Color(0xFFFFE066);
      shadow = [
        BoxShadow(color: const Color(0xFFFFC107).withValues(alpha: 0.45), blurRadius: 16, spreadRadius: 1),
      ];
    } else if (rank == 2) {
      bgGradient = const [Color(0xFF5B1FD6), Color(0xFF3E1299), Color(0xFF280B66)];
      borderColor = const Color(0xFFC084FC);
      shadow = [
        BoxShadow(color: const Color(0xFF9333EA).withValues(alpha: 0.4), blurRadius: 14),
      ];
    } else if (rank == 3) {
      bgGradient = const [Color(0xFF8C3B18), Color(0xFF5E240E), Color(0xFF3D1608)];
      borderColor = const Color(0xFFFFA96B);
      shadow = [
        BoxShadow(color: const Color(0xFFEA580C).withValues(alpha: 0.35), blurRadius: 12),
      ];
    } else {
      bgGradient = const [Color(0xFF1F1147), Color(0xFF140A33)];
      borderColor = Colors.white12;
      shadow = null;
    }

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 13),
      decoration: BoxDecoration(
        gradient: LinearGradient(begin: Alignment.centerLeft, end: Alignment.centerRight, colors: bgGradient),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: borderColor, width: rank <= 3 ? 2.0 : 1.0),
        boxShadow: shadow,
      ),
      child: Row(
        children: [
          _buildShieldBadge(rank, rankMedalUrl),
          const SizedBox(width: 10),
          // Circular Avatar + Optional Animated Video / Image Frame Wrapping AROUND the Outside
          SizedBox(
            width: 72,
            height: 72,
            child: Stack(
              alignment: Alignment.center,
              clipBehavior: Clip.none,
              children: [
                Container(
                  width: isVideoFrame ? 42 : 52,
                  height: isVideoFrame ? 42 : 52,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: isVideoFrame
                        ? null
                        : Border.all(color: Colors.white.withValues(alpha: 0.9), width: 1.8),
                    color: const Color(0xFF5B21B6),
                  ),
                  child: ClipOval(
                    child: avatar.isNotEmpty
                        ? CachedImageLoader(
                            imageUrl: avatar,
                            width: isVideoFrame ? 42 : 52,
                            height: isVideoFrame ? 42 : 52,
                            fit: BoxFit.cover,
                          )
                        : const Icon(Icons.person_rounded, color: Color(0xFFD8B4FE), size: 28),
                  ),
                ),
                if (isVideoFrame)
                  buildAnimatedVideoFrameOverlay(normalizedFrameUrl, size: 78, scale: 1.35)
                else if (isGiftPlayerFormat(normalizedFrameUrl))
                  buildGiftPlayerAssetView(normalizedFrameUrl, width: 72, height: 72, loops: 0)
                else if (normalizedFrameUrl.isNotEmpty)
                  IgnorePointer(
                    child: CachedImageLoader(imageUrl: normalizedFrameUrl, width: 70, height: 70, fit: BoxFit.contain),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          // Name + SVIP badge + Flag + Blue Lv pill
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 16),
                      ),
                    ),
                    if (svipLevel > 0 || rank == 1) ...[
                      const SizedBox(width: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                        decoration: BoxDecoration(
                          gradient: const LinearGradient(colors: [Color(0xFFFFD54F), Color(0xFFF59E0B)]),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: const Color(0xFFFFF59D), width: 0.8),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Text('👑', style: TextStyle(fontSize: 10)),
                            const SizedBox(width: 2),
                            Text(
                              svipLevel > 0 ? 'SVIP' : 'TOP',
                              style: const TextStyle(color: Color(0xFF2E1500), fontSize: 10, fontWeight: FontWeight.w900),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    Text(flag, style: const TextStyle(fontSize: 16)),
                    const SizedBox(width: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(colors: [Color(0xFF3B82F6), Color(0xFF1D4ED8)]),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(level, style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w800)),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          // Right side: Golden Diamond + Score
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.diamond_rounded, color: Color(0xFFFFD54F), size: 22),
              const SizedBox(width: 5),
              Text(
                scoreFormatted,
                style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 17),
              ),
            ],
          ),
        ],
      ),
    );
  }

  /// Dynamic Rank Medal Image from Admin Panel (Ranks 1-25+), with fallback shield
  Widget _buildShieldBadge(int rank, [String? medalUrl]) {
    if (medalUrl != null && medalUrl.trim().isNotEmpty) {
      return SizedBox(
        width: 56,
        height: 56,
        child: CachedImageLoader(
          imageUrl: medalUrl.trim(),
          width: 56,
          height: 56,
          fit: BoxFit.contain,
          placeholder: _buildFallbackShield(rank),
        ),
      );
    }
    return _buildFallbackShield(rank);
  }

  Widget _buildFallbackShield(int rank) {
    if (rank > 3) {
      return SizedBox(
        width: 52,
        child: Center(
          child: Text('$rank', style: const TextStyle(color: Colors.white70, fontWeight: FontWeight.w800, fontSize: 18)),
        ),
      );
    }
    final List<Color> shieldColors = rank == 1
        ? [const Color(0xFFFFF176), const Color(0xFFFFB300), const Color(0xFFE65100)]
        : (rank == 2
            ? [const Color(0xFFF8FAFC), const Color(0xFFCBD5E1), const Color(0xFF64748B)]
            : [const Color(0xFFFFCC80), const Color(0xFFE67E22), const Color(0xFF8D3B0B)]);

    return SizedBox(
      width: 52,
      height: 54,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Positioned(
            top: 0,
            child: Icon(Icons.workspace_premium_rounded, color: shieldColors[0], size: 20),
          ),
          Positioned(
            bottom: 2,
            child: Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: shieldColors,
                ),
                border: Border.all(color: Colors.white.withValues(alpha: 0.75), width: 1.5),
                boxShadow: [
                  BoxShadow(color: shieldColors[1].withValues(alpha: 0.6), blurRadius: 8),
                ],
              ),
              child: Center(
                child: Text(
                  '$rank',
                  style: TextStyle(
                    color: rank == 2 ? const Color(0xFF1E293B) : Colors.white,
                    fontWeight: FontWeight.w900,
                    fontSize: 20,
                    shadows: const [Shadow(color: Colors.black45, blurRadius: 4)],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSvipQuickBanner() {
    return GestureDetector(
      onTap: () async {
        await Navigator.push(context, MaterialPageRoute(builder: (_) => const SvipMembershipScreen()));
        _loadLeaderboard(reset: true);
      },
      child: Container(
        margin: const EdgeInsets.only(top: 6),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        decoration: BoxDecoration(
          gradient: const LinearGradient(colors: [Color(0xFF4C1D95), Color(0xFF2E1065)]),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: const Color(0xFFFFD700).withValues(alpha: 0.6)),
        ),
        child: const Row(
          children: [
            Text('👑', style: TextStyle(fontSize: 26)),
            SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Activate SVIP Membership', style: TextStyle(color: Color(0xFFFFD700), fontWeight: FontWeight.w800, fontSize: 14)),
                  Text('Get Crown Badge, Profile Frame, Entry Effect & SVIP Points', style: TextStyle(color: Colors.white70, fontSize: 11)),
                ],
              ),
            ),
            Icon(Icons.arrow_forward_ios_rounded, color: Color(0xFFFFD700), size: 16),
          ],
        ),
      ),
    );
  }

  Widget _buildEmptyCard() {
    return Container(
      padding: const EdgeInsets.all(28),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.05),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: Colors.white12),
      ),
      child: const Center(
        child: Text('No users ranked yet for this period.', style: TextStyle(color: Colors.white70)),
      ),
    );
  }

  /// Bottom Fixed Winged Neon Capsule: "📍 Distance from rank 1: 7,561 💎"
  Widget _buildWingedDistanceFooter() {
    final isRankOne = _myRankData?['is_rank_one'] == true;
    final nextRank = _myRankData?['next_rank'] ?? 1;
    final distanceRaw = _myRankData?['distance'] ?? _myRankData?['distance_from_rank'] ?? 0;
    final distFormatted = _formatWithCommas(int.tryParse('$distanceRaw') ?? 0);

    final String prefixText = isRankOne ? 'You are Rank #1' : 'Distance from rank $nextRank: ';
    final String valueText = isRankOne ? '' : distFormatted;

    return Padding(
      padding: const EdgeInsets.fromLTRB(10, 6, 10, 14),
      child: SizedBox(
        height: 54,
        child: Stack(
          alignment: Alignment.center,
          children: [
            // Glowing Purple Wings on Left & Right
            CustomPaint(
              size: const Size(double.infinity, 54),
              painter: _NeonWingsPainter(),
            ),
            // Main Neon Capsule
            Container(
              margin: const EdgeInsets.symmetric(horizontal: 28),
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 11),
              decoration: BoxDecoration(
                gradient: const LinearGradient(colors: [Color(0xFF280D63), Color(0xFF1A0942)]),
                borderRadius: BorderRadius.circular(30),
                border: Border.all(color: const Color(0xFFD946EF).withValues(alpha: 0.85), width: 1.6),
                boxShadow: [
                  BoxShadow(color: const Color(0xFFA855F7).withValues(alpha: 0.45), blurRadius: 18),
                ],
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    isRankOne ? Icons.emoji_events_rounded : Icons.location_on_rounded,
                    color: const Color(0xFFFFD54F),
                    size: 20,
                  ),
                  const SizedBox(width: 8),
                  Flexible(
                    child: RichText(
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      text: TextSpan(
                        children: [
                          TextSpan(
                            text: prefixText,
                            style: const TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.w500),
                          ),
                          if (valueText.isNotEmpty)
                            TextSpan(
                              text: valueText,
                              style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w900),
                            ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Text(_selectedCategory == 'svip' ? '👑' : '💎', style: const TextStyle(fontSize: 16)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  String _formatWithCommas(int n) {
    final s = n.toString();
    final buf = StringBuffer();
    for (int i = 0; i < s.length; i++) {
      final revIdx = s.length - i;
      buf.write(s[i]);
      if (revIdx > 1 && revIdx % 3 == 1) buf.write(',');
    }
    return buf.toString();
  }
}

class _RoyalCrownCrestPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final cx = size.width / 2;
    final crownPaint = Paint()
      ..shader = const LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [Color(0xFFFFF59D), Color(0xFFFFCA28), Color(0xFFD97706)],
      ).createShader(Rect.fromLTWH(0, 0, size.width, size.height));

    // Crown body path
    final p = Path()
      ..moveTo(cx - 30, size.height - 4)
      ..lineTo(cx - 38, size.height - 28)
      ..lineTo(cx - 18, size.height - 18)
      ..lineTo(cx, 6)
      ..lineTo(cx + 18, size.height - 18)
      ..lineTo(cx + 38, size.height - 28)
      ..lineTo(cx + 30, size.height - 4)
      ..close();
    canvas.drawPath(p, crownPaint);

    // Side golden wings
    final wingPaint = Paint()
      ..shader = const LinearGradient(
        colors: [Color(0xFFFFF176), Color(0xFFF59E0B)],
      ).createShader(Rect.fromLTWH(0, 0, size.width, size.height));
    final leftWing = Path()
      ..moveTo(cx - 32, size.height - 6)
      ..quadraticBezierTo(cx - 56, size.height - 18, cx - 54, size.height - 32)
      ..quadraticBezierTo(cx - 42, size.height - 20, cx - 32, size.height - 18)
      ..close();
    final rightWing = Path()
      ..moveTo(cx + 32, size.height - 6)
      ..quadraticBezierTo(cx + 56, size.height - 18, cx + 54, size.height - 32)
      ..quadraticBezierTo(cx + 42, size.height - 20, cx + 32, size.height - 18)
      ..close();
    canvas.drawPath(leftWing, wingPaint);
    canvas.drawPath(rightWing, wingPaint);

    // Center ruby jewel
    canvas.drawCircle(Offset(cx, size.height - 14), 4, Paint()..color = const Color(0xFFEF4444));
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _NeonWingsPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final wingPaint = Paint()
      ..shader = const LinearGradient(
        colors: [Color(0xFFE879F9), Color(0xFF9333EA), Color(0xFF581C87)],
      ).createShader(Rect.fromLTWH(0, 0, size.width, size.height));

    // Left glowing wing
    final lw = Path()
      ..moveTo(36, size.height * 0.55)
      ..quadraticBezierTo(10, size.height * 0.12, 2, size.height * 0.08)
      ..quadraticBezierTo(12, size.height * 0.45, 22, size.height * 0.55)
      ..quadraticBezierTo(12, size.height * 0.72, 16, size.height * 0.85)
      ..quadraticBezierTo(28, size.height * 0.75, 38, size.height * 0.68)
      ..close();
    canvas.drawPath(lw, wingPaint);

    // Right glowing wing
    final rw = Path()
      ..moveTo(size.width - 36, size.height * 0.55)
      ..quadraticBezierTo(size.width - 10, size.height * 0.12, size.width - 2, size.height * 0.08)
      ..quadraticBezierTo(size.width - 12, size.height * 0.45, size.width - 22, size.height * 0.55)
      ..quadraticBezierTo(size.width - 12, size.height * 0.72, size.width - 16, size.height * 0.85)
      ..quadraticBezierTo(size.width - 28, size.height * 0.75, size.width - 38, size.height * 0.68)
      ..close();
    canvas.drawPath(rw, wingPaint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
