import 'package:flutter/material.dart';
import '../services/rank_leaderboard_service.dart';

class LeaderboardRewardScreen extends StatefulWidget {
  final String initialCategory;
  final String initialPeriod;

  const LeaderboardRewardScreen({
    super.key,
    this.initialCategory = 'charm',
    this.initialPeriod = 'daily',
  });

  @override
  State<LeaderboardRewardScreen> createState() => _LeaderboardRewardScreenState();
}

class _LeaderboardRewardScreenState extends State<LeaderboardRewardScreen> with SingleTickerProviderStateMixin {
  late TabController _tabController;
  bool _loading = true;
  bool _claiming = false;
  List<dynamic> _rewards = [];
  List<dynamic> _claimable = [];
  List<dynamic> _claims = [];
  List<dynamic> _history = [];

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);
    _loadAll();
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  Future<void> _loadAll() async {
    setState(() => _loading = true);
    final rewardRes = await RankLeaderboardService.fetchRewards(
      category: widget.initialCategory,
      period: widget.initialPeriod,
    );
    final histRes = await RankLeaderboardService.fetchHistory(mine: true);

    if (!mounted) return;
    setState(() {
      _rewards = rewardRes['rewards'] is List ? rewardRes['rewards'] as List : [];
      _claimable = rewardRes['claimable_results'] is List ? rewardRes['claimable_results'] as List : [];
      _claims = rewardRes['claim_history'] is List ? rewardRes['claim_history'] as List : [];
      _history = histRes['history'] is List ? histRes['history'] as List : [];
      _loading = false;
    });
  }

  Future<void> _handleClaim(int resultId) async {
    if (_claiming) return;
    setState(() => _claiming = true);
    final res = await RankLeaderboardService.claimReward(resultId);
    if (!mounted) return;
    setState(() => _claiming = false);

    final ok = res['status'] == true || res['success'] == true;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(res['message']?.toString() ?? (ok ? 'Reward claimed!' : 'Could not claim reward')),
        backgroundColor: ok ? const Color(0xFF10B981) : const Color(0xFFEF4444),
      ),
    );
    if (ok) {
      await _loadAll();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF0E0824),
      appBar: AppBar(
        backgroundColor: const Color(0xFF0E0824),
        elevation: 0,
        title: const Text('Ranking Rewards & History', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 17)),
        iconTheme: const IconThemeData(color: Colors.white),
        bottom: TabBar(
          controller: _tabController,
          indicatorColor: const Color(0xFFFFD700),
          labelColor: const Color(0xFFFFD700),
          unselectedLabelColor: Colors.white60,
          tabs: [
            Tab(text: 'Claim (${_claimable.length})'),
            const Tab(text: 'Reward Rules'),
            const Tab(text: 'My History'),
          ],
        ),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator(color: Color(0xFFFFD700)))
          : TabBarView(
              controller: _tabController,
              children: [
                _buildClaimTab(),
                _buildRulesTab(),
                _buildHistoryTab(),
              ],
            ),
    );
  }

  Widget _buildClaimTab() {
    return RefreshIndicator(
      onRefresh: _loadAll,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (_claimable.isEmpty)
            Container(
              padding: const EdgeInsets.all(24),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.06),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: Colors.white12),
              ),
              child: const Column(
                children: [
                  Icon(Icons.emoji_events_outlined, color: Color(0xFFFFD700), size: 42),
                  SizedBox(height: 10),
                  Text('No Pending Rewards to Claim', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700)),
                  SizedBox(height: 4),
                  Text(
                    'Finish in Top Ranks (Daily, Weekly, or Monthly) to unlock Diamonds & SVIP Points rewards!',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: Colors.white60, fontSize: 12),
                  ),
                ],
              ),
            )
          else
            ..._claimable.map((item) {
              final m = item as Map<String, dynamic>;
              final id = int.tryParse('${m['id']}') ?? 0;
              return Container(
                margin: const EdgeInsets.only(bottom: 12),
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(colors: [Color(0xFF3B1D73), Color(0xFF1F1147)]),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: const Color(0xFFFFD700).withValues(alpha: 0.6)),
                ),
                child: Row(
                  children: [
                    const Text('🏆', style: TextStyle(fontSize: 30)),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '#${m['final_rank']} · ${(m['period_type'] ?? '').toString().toUpperCase()} ${(m['category'] ?? '').toString().toUpperCase()}',
                            style: const TextStyle(color: Color(0xFFFFD700), fontWeight: FontWeight.w800, fontSize: 13),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            '+${m['reward_amount']} ${m['reward_type'] ?? 'diamonds'}',
                            style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 16),
                          ),
                          if (m['badge_name'] != null)
                            Text('${m['badge_name']}', style: const TextStyle(color: Colors.white70, fontSize: 11)),
                        ],
                      ),
                    ),
                    ElevatedButton(
                      onPressed: _claiming ? null : () => _handleClaim(id),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFFFFD700),
                        foregroundColor: Colors.black,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
                      ),
                      child: const Text('Claim', style: TextStyle(fontWeight: FontWeight.w800)),
                    ),
                  ],
                ),
              );
            }),
          if (_claims.isNotEmpty) ...[
            const SizedBox(height: 20),
            const Text('Claimed Rewards', style: TextStyle(color: Colors.white70, fontWeight: FontWeight.w700, fontSize: 14)),
            const SizedBox(height: 8),
            ..._claims.map((c) {
              final m = c as Map<String, dynamic>;
              return ListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                tileColor: Colors.white.withValues(alpha: 0.04),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                leading: const Icon(Icons.check_circle, color: Color(0xFF10B981)),
                title: Text('+${m['reward_amount']} ${m['reward_type']}', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700)),
                subtitle: Text('Claimed: ${m['claimed_at'] ?? ''}', style: const TextStyle(color: Colors.white54, fontSize: 11)),
              );
            }),
          ],
        ],
      ),
    );
  }

  Widget _buildRulesTab() {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Container(
          padding: const EdgeInsets.all(14),
          margin: const EdgeInsets.only(bottom: 14),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.06),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: Colors.white12),
          ),
          child: const Text(
            '• Rich Ranking: Based on Diamonds spent sending Gifts.\n'
            '• Charm Ranking: Based on Diamonds received from Gifts.\n'
            '• SVIP Ranking: Based on SVIP Membership Level & SVIP Points.\n'
            '• Reset Schedule (Asia/Dhaka): Daily 00:00, Weekly Monday 00:00, Monthly 1st 00:00.',
            style: TextStyle(color: Colors.white70, fontSize: 12, height: 1.5),
          ),
        ),
        ..._rewards.map((rw) {
          final m = rw as Map<String, dynamic>;
          final rFrom = m['rank_from'] ?? 1;
          final rTo = m['rank_to'] ?? rFrom;
          final rankLabel = rFrom == rTo ? 'Rank #$rFrom' : 'Rank #$rFrom - #$rTo';
          return Container(
            margin: const EdgeInsets.only(bottom: 10),
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.06),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: rFrom == 1 ? const Color(0xFFFFD700) : Colors.white12),
            ),
            child: Row(
              children: [
                Text(rFrom == 1 ? '🥇' : (rFrom == 2 ? '🥈' : (rFrom == 3 ? '🥉' : '🎖️')), style: const TextStyle(fontSize: 26)),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('$rankLabel · ${(m['period_type'] ?? '').toString().toUpperCase()} ${(m['category'] ?? '').toString().toUpperCase()}',
                          style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 13)),
                      if (m['badge_name'] != null)
                        Text('${m['badge_name']}', style: const TextStyle(color: Colors.white60, fontSize: 11)),
                    ],
                  ),
                ),
                Text(
                  '+${m['reward_value']} ${m['reward_type'] == 'svip_points' ? 'Pts' : '💎'}',
                  style: const TextStyle(color: Color(0xFFFFD700), fontWeight: FontWeight.w800, fontSize: 14),
                ),
              ],
            ),
          );
        }),
      ],
    );
  }

  Widget _buildHistoryTab() {
    if (_history.isEmpty) {
      return const Center(
        child: Text('No previous ranking history yet.', style: TextStyle(color: Colors.white60)),
      );
    }
    return ListView.builder(
      padding: const EdgeInsets.all(16),
      itemCount: _history.length,
      itemBuilder: (context, idx) {
        final m = _history[idx] as Map<String, dynamic>;
        return Container(
          margin: const EdgeInsets.only(bottom: 10),
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.06),
            borderRadius: BorderRadius.circular(14),
          ),
          child: Row(
            children: [
              CircleAvatar(
                backgroundColor: const Color(0xFF7C3AED),
                child: Text('#${m['final_rank']}', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800)),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${(m['period_type'] ?? '').toString().toUpperCase()} · ${(m['category'] ?? '').toString().toUpperCase()}',
                      style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700),
                    ),
                    Text(
                      'Score: ${m['final_score']} · Period: ${(m['period_start'] ?? '').toString().split('T').first}',
                      style: const TextStyle(color: Colors.white60, fontSize: 11),
                    ),
                  ],
                ),
              ),
              Text(
                '${m['reward_status'] ?? 'none'}'.toUpperCase(),
                style: const TextStyle(color: Color(0xFFFFD700), fontSize: 11, fontWeight: FontWeight.w700),
              ),
            ],
          ),
        );
      },
    );
  }
}
