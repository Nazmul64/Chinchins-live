import 'dart:async';
import 'package:flutter/material.dart';
import '../../../core/widgets/cached_image_loader.dart';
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
  String _scoreUnit = 'Diamonds';

  int _countdownSeconds = 0;
  Timer? _countdownTimer;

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
  }

  @override
  void dispose() {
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
      _selectedPeriod = 'daily'; // Spec Rule: SVIP/Rich/Charm click opens Daily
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
    _scoreUnit = data['score_unit']?.toString() ?? (_selectedCategory == 'svip' ? 'SVIP Points' : 'Diamonds');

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
    // Prevent stale response from another tab overwriting current tab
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

  String get _columnScoreHeader {
    if (_selectedCategory == 'svip') return 'SVIP Pts';
    if (_selectedCategory == 'charm') return 'Received';
    return 'Consumed';
  }

  @override
  Widget build(BuildContext context) {
    final periodLabel = _metaData?['period_label']?.toString() ??
        (_selectedPeriod == 'weekly' ? 'This Week' : (_selectedPeriod == 'monthly' ? 'This Month' : 'Today'));

    return Scaffold(
      backgroundColor: const Color(0xFF0E0824),
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xFF140B36), Color(0xFF1A0D44), Color(0xFF0B061C)],
          ),
        ),
        child: SafeArea(
          child: Column(
            children: [
              _buildTopHeader(),
              const SizedBox(height: 10),
              _buildPeriodSelector(),
              const SizedBox(height: 10),
              _buildMetaBar(periodLabel),
              const SizedBox(height: 8),
              _buildColumnHeaders(),
              Expanded(
                child: _isLoading && _rankings.isEmpty
                    ? const Center(child: CircularProgressIndicator(color: Color(0xFFFFD700)))
                    : RefreshIndicator(
                        color: const Color(0xFFFFD700),
                        backgroundColor: const Color(0xFF1A0D44),
                        onRefresh: () => _loadLeaderboard(reset: true),
                        child: _rankings.isEmpty
                            ? _buildEmptyState()
                            : ListView.builder(
                                controller: _scrollController,
                                padding: const EdgeInsets.fromLTRB(14, 6, 14, 24),
                                itemCount: _rankings.length + (_isLoadingMore ? 1 : 0),
                                itemBuilder: (context, index) {
                                  if (index >= _rankings.length) {
                                    return const Padding(
                                      padding: EdgeInsets.all(16),
                                      child: Center(child: CircularProgressIndicator(color: Color(0xFFFFD700))),
                                    );
                                  }
                                  final item = _rankings[index] as Map<String, dynamic>;
                                  return _buildRankCard(item);
                                },
                              ),
                      ),
              ),
              _buildMyDistanceFooter(),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildTopHeader() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      child: Row(
        children: [
          IconButton(
            icon: const Icon(Icons.arrow_back_ios_new_rounded, color: Colors.white, size: 20),
            onPressed: () => Navigator.pop(context),
          ),
          Expanded(
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                _buildCategoryTab('SVIP', 'svip', showCrown: true),
                const SizedBox(width: 24),
                _buildCategoryTab('Rich', 'rich'),
                const SizedBox(width: 24),
                _buildCategoryTab('Charm', 'charm'),
              ],
            ),
          ),
          IconButton(
            tooltip: 'Rewards & Rules',
            icon: const Icon(Icons.help_outline_rounded, color: Colors.white, size: 24),
            onPressed: () {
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
        ],
      ),
    );
  }

  Widget _buildCategoryTab(String label, String key, {bool showCrown = false}) {
    final active = _selectedCategory == key;
    return GestureDetector(
      onTap: () => _switchCategory(key),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (showCrown) const Text('👑', style: TextStyle(fontSize: 13)),
              if (showCrown) const SizedBox(width: 3),
              Text(
                label,
                style: TextStyle(
                  color: active ? (key == 'svip' ? const Color(0xFFFFD700) : Colors.white) : Colors.white54,
                  fontSize: 17,
                  fontWeight: active ? FontWeight.w800 : FontWeight.w600,
                ),
              ),
            ],
          ),
          const SizedBox(height: 5),
          AnimatedContainer(
            duration: const Duration(milliseconds: 220),
            height: 3,
            width: active ? 28 : 0,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(4),
              gradient: const LinearGradient(colors: [Color(0xFFC084FC), Color(0xFF7C3AED)]),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPeriodSelector() {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16),
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: const Color(0xFF21124B),
        borderRadius: BorderRadius.circular(28),
        border: Border.all(color: Colors.white12),
      ),
      child: Row(
        children: [
          _buildPeriodPill('Daily', 'daily', Icons.diamond_rounded),
          _buildPeriodPill('Weekly', 'weekly', Icons.calendar_today_rounded),
          _buildPeriodPill('Monthly', 'monthly', Icons.bar_chart_rounded),
        ],
      ),
    );
  }

  Widget _buildPeriodPill(String label, String key, IconData icon) {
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
                ? const LinearGradient(colors: [Color(0xFFFFF099), Color(0xFFFFC107)])
                : null,
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 15, color: active ? const Color(0xFF1A0D44) : Colors.white70),
              const SizedBox(width: 5),
              Text(
                label,
                style: TextStyle(
                  color: active ? const Color(0xFF1A0D44) : Colors.white70,
                  fontWeight: active ? FontWeight.w800 : FontWeight.w600,
                  fontSize: 13,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildMetaBar(String periodLabel) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(
              color: const Color(0xFF241352),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: Colors.white12),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.access_time_rounded, color: Colors.white70, size: 14),
                const SizedBox(width: 6),
                Text(
                  _formatCountdown(_countdownSeconds),
                  style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w700),
                ),
              ],
            ),
          ),
          const Spacer(),
          if (_selectedCategory == 'svip')
            GestureDetector(
              onTap: () async {
                await Navigator.push(context, MaterialPageRoute(builder: (_) => const SvipMembershipScreen()));
                _loadLeaderboard(reset: true);
              },
              child: Container(
                margin: const EdgeInsets.only(right: 8),
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(colors: [Color(0xFFFFD700), Color(0xFFF59E0B)]),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: const Text('👑 Get SVIP', style: TextStyle(color: Colors.black, fontSize: 11, fontWeight: FontWeight.w900)),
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
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              decoration: BoxDecoration(
                color: const Color(0xFF2B1760),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: const Color(0xFFA855F7).withValues(alpha: 0.4)),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.emoji_events_rounded, color: Color(0xFFFFD700), size: 14),
                  const SizedBox(width: 5),
                  Text('$periodLabel · Rewards', style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w700)),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildColumnHeaders() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 4),
      child: Row(
        children: [
          const SizedBox(width: 44, child: Text('Rank', style: TextStyle(color: Colors.white70, fontSize: 12, fontWeight: FontWeight.w600))),
          const SizedBox(width: 10),
          const Expanded(child: Text('Name', style: TextStyle(color: Colors.white70, fontSize: 12, fontWeight: FontWeight.w600))),
          Text(_columnScoreHeader, style: const TextStyle(color: Colors.white70, fontSize: 12, fontWeight: FontWeight.w600)),
        ],
      ),
    );
  }

  Widget _buildRankCard(Map<String, dynamic> item) {
    final rank = int.tryParse('${item['rank']}') ?? 0;
    final name = item['display_name']?.toString() ?? item['name']?.toString() ?? 'User';
    final avatar = item['avatar_url']?.toString() ?? item['avatar']?.toString() ?? '';
    final level = item['display_level']?.toString() ?? 'Lv.${item['level_number'] ?? 1}';
    final flag = item['country_flag']?.toString() ?? '🇧🇩';
    final svipLevel = int.tryParse('${item['svip_level'] ?? 0}') ?? 0;
    final scoreFormatted = item['consume_formatted']?.toString() ?? '${item['score'] ?? 0}';

    // Glowing Top 3 styling matching Screenshot 5
    List<Color> cardGradient;
    Color borderColor;
    if (rank == 1) {
      cardGradient = [const Color(0xFF7C4D00), const Color(0xFF3E2600)];
      borderColor = const Color(0xFFFFD700);
    } else if (rank == 2) {
      cardGradient = [const Color(0xFF4C1D95), const Color(0xFF281259)];
      borderColor = const Color(0xFFA78BFA);
    } else if (rank == 3) {
      cardGradient = [const Color(0xFF7C2D12), const Color(0xFF3B150A)];
      borderColor = const Color(0xFFFB923C);
    } else {
      cardGradient = [const Color(0xFF1F1243), const Color(0xFF150B30)];
      borderColor = Colors.white12;
    }

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
      decoration: BoxDecoration(
        gradient: LinearGradient(colors: cardGradient),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: borderColor, width: rank <= 3 ? 1.6 : 1),
        boxShadow: rank == 1
            ? [BoxShadow(color: const Color(0xFFFFD700).withValues(alpha: 0.25), blurRadius: 14, spreadRadius: 1)]
            : null,
      ),
      child: Row(
        children: [
          _buildRankMedal(rank),
          const SizedBox(width: 10),
          Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(color: borderColor, width: 2),
            ),
            child: ClipOval(
              child: avatar.isNotEmpty
                  ? CachedImageLoader(imageUrl: avatar, width: 48, height: 48, fit: BoxFit.cover)
                  : Container(
                      color: const Color(0xFF4C1D95),
                      child: const Icon(Icons.person, color: Colors.white70),
                    ),
            ),
          ),
          const SizedBox(width: 12),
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
                        style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 15),
                      ),
                    ),
                    if (svipLevel > 0) ...[
                      const SizedBox(width: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                        decoration: BoxDecoration(
                          gradient: const LinearGradient(colors: [Color(0xFFFFD700), Color(0xFFF59E0B)]),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text('👑 SVIP$svipLevel', style: const TextStyle(color: Colors.black, fontSize: 9, fontWeight: FontWeight.w900)),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 5),
                Row(
                  children: [
                    Text(flag, style: const TextStyle(fontSize: 14)),
                    const SizedBox(width: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                      decoration: BoxDecoration(
                        color: const Color(0xFF2563EB),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(level, style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.w700)),
                    ),
                  ],
                ),
              ],
            ),
          ),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(_selectedCategory == 'svip' ? '👑' : '💎', style: const TextStyle(fontSize: 16)),
              const SizedBox(width: 5),
              Text(
                scoreFormatted,
                style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 16),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildRankMedal(int rank) {
    if (rank == 1) {
      return const SizedBox(width: 38, child: Center(child: Text('🥇', style: TextStyle(fontSize: 28))));
    }
    if (rank == 2) {
      return const SizedBox(width: 38, child: Center(child: Text('🥈', style: TextStyle(fontSize: 28))));
    }
    if (rank == 3) {
      return const SizedBox(width: 38, child: Center(child: Text('🥉', style: TextStyle(fontSize: 28))));
    }
    return SizedBox(
      width: 38,
      child: Center(
        child: Text(
          '$rank',
          style: const TextStyle(color: Colors.white70, fontWeight: FontWeight.w800, fontSize: 16),
        ),
      ),
    );
  }

  Widget _buildEmptyState() {
    return ListView(
      children: [
        const SizedBox(height: 60),
        Center(
          child: Column(
            children: [
              Text(_selectedCategory == 'svip' ? '👑' : '💎', style: const TextStyle(fontSize: 48)),
              const SizedBox(height: 12),
              Text(
                'No ${_selectedCategory.toUpperCase()} rankings yet for $_selectedPeriod',
                style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 15),
              ),
              const SizedBox(height: 6),
              Text(
                _selectedCategory == 'svip'
                    ? 'Activate an SVIP Package to earn SVIP Points and claim #1!'
                    : 'Send or receive Gifts during live streams to climb the leaderboard!',
                textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.white60, fontSize: 12),
              ),
              if (_selectedCategory == 'svip') ...[
                const SizedBox(height: 16),
                ElevatedButton(
                  onPressed: () async {
                    await Navigator.push(context, MaterialPageRoute(builder: (_) => const SvipMembershipScreen()));
                    _loadLeaderboard(reset: true);
                  },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFFFFD700),
                    foregroundColor: Colors.black,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
                  ),
                  child: const Text('Explore SVIP Packages', style: TextStyle(fontWeight: FontWeight.w800)),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildMyDistanceFooter() {
    final isRankOne = _myRankData?['is_rank_one'] == true;
    final myRank = _myRankData?['rank'];
    final label = _myRankData?['label']?.toString() ??
        (isRankOne ? 'You are Rank #1' : 'Distance from rank 1: 0 $_scoreUnit');
    final unitEmoji = _selectedCategory == 'svip' ? '👑' : '💎';

    return Container(
      margin: const EdgeInsets.fromLTRB(16, 6, 16, 12),
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
      decoration: BoxDecoration(
        gradient: const LinearGradient(colors: [Color(0xFF2E1065), Color(0xFF1E0B4B)]),
        borderRadius: BorderRadius.circular(30),
        border: Border.all(color: const Color(0xFFA855F7).withValues(alpha: 0.7), width: 1.5),
        boxShadow: [
          BoxShadow(color: const Color(0xFF9333EA).withValues(alpha: 0.35), blurRadius: 16),
        ],
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            isRankOne ? Icons.emoji_events_rounded : Icons.location_on_rounded,
            color: const Color(0xFFFFD700),
            size: 18,
          ),
          const SizedBox(width: 8),
          Flexible(
            child: Text(
              myRank != null && !isRankOne ? 'My Rank #$myRank · $label' : label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 13),
            ),
          ),
          const SizedBox(width: 6),
          Text(unitEmoji, style: const TextStyle(fontSize: 15)),
        ],
      ),
    );
  }
}
