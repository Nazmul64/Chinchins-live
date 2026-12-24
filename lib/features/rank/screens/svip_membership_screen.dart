import 'package:flutter/material.dart';
import '../services/rank_leaderboard_service.dart';

class SvipMembershipScreen extends StatefulWidget {
  const SvipMembershipScreen({super.key});

  @override
  State<SvipMembershipScreen> createState() => _SvipMembershipScreenState();
}

class _SvipMembershipScreenState extends State<SvipMembershipScreen> {
  bool _loading = true;
  bool _purchasing = false;
  Map<String, dynamic>? _myMembership;
  List<Map<String, dynamic>> _packages = [];

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    setState(() => _loading = true);
    final results = await Future.wait([
      RankLeaderboardService.fetchMySvipMembership(),
      RankLeaderboardService.fetchSvipPackages(),
    ]);
    if (!mounted) return;
    setState(() {
      _myMembership = results[0] as Map<String, dynamic>;
      _packages = results[1] as List<Map<String, dynamic>>;
      _loading = false;
    });
  }

  Future<void> _buyPackage(Map<String, dynamic> pkg) async {
    final pkgId = int.tryParse('${pkg['id']}') ?? 0;
    if (pkgId <= 0 || _purchasing) return;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF1A1038),
        title: Text('Activate ${pkg['name']}?', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800)),
        content: Text(
          'Price: ${pkg['price']} Diamonds\nDuration: ${pkg['duration_days']} Days\nSVIP Points: +${pkg['svip_points']} pts',
          style: const TextStyle(color: Colors.white70),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel', style: TextStyle(color: Colors.white60))),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFFFFD700), foregroundColor: Colors.black),
            child: const Text('Confirm', style: TextStyle(fontWeight: FontWeight.w800)),
          ),
        ],
      ),
    );

    if (confirmed != true) return;
    setState(() => _purchasing = true);
    final res = await RankLeaderboardService.purchaseSvipPackage(pkgId);
    if (!mounted) return;
    setState(() => _purchasing = false);

    final ok = res['status'] == true || res['success'] == true;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(res['message']?.toString() ?? (ok ? 'SVIP Activated!' : 'Insufficient Diamonds or error')),
        backgroundColor: ok ? const Color(0xFF10B981) : const Color(0xFFEF4444),
      ),
    );
    if (ok) {
      await _loadData();
    }
  }

  @override
  Widget build(BuildContext context) {
    final isActive = _myMembership?['is_active'] == true;
    final svipLevel = _myMembership?['svip_level'] ?? 0;
    final daysRemaining = _myMembership?['days_remaining'] ?? 0;

    return Scaffold(
      backgroundColor: const Color(0xFF0E0824),
      appBar: AppBar(
        backgroundColor: const Color(0xFF0E0824),
        elevation: 0,
        iconTheme: const IconThemeData(color: Colors.white),
        title: const Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('👑 ', style: TextStyle(fontSize: 20)),
            Text('SVIP Membership', style: TextStyle(color: Color(0xFFFFD700), fontWeight: FontWeight.w800)),
          ],
        ),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator(color: Color(0xFFFFD700)))
          : RefreshIndicator(
              onRefresh: _loadData,
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  // Current SVIP Status Banner
                  Container(
                    padding: const EdgeInsets.all(18),
                    margin: const EdgeInsets.only(bottom: 18),
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        colors: [Color(0xFF5B21B6), Color(0xFF1E1042)],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      ),
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: const Color(0xFFFFD700).withValues(alpha: 0.7)),
                    ),
                    child: Row(
                      children: [
                        const Text('👑', style: TextStyle(fontSize: 40)),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                isActive ? 'Active: SVIP $svipLevel Member' : 'Not an SVIP Member Yet',
                                style: const TextStyle(color: Color(0xFFFFD700), fontWeight: FontWeight.w800, fontSize: 16),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                isActive
                                    ? '$daysRemaining days remaining · Historical SVIP ranking is permanently preserved.'
                                    : 'Unlock SVIP Crown Badge, Exclusive Entry Effects, Profile Frames & SVIP Ranking Points!',
                                style: const TextStyle(color: Colors.white70, fontSize: 12),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),

                  const Text('Choose Your SVIP Tier', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 16)),
                  const SizedBox(height: 12),

                  ..._packages.map((pkg) {
                    final benefits = pkg['benefits'] is List ? List<String>.from(pkg['benefits']) : <String>[];
                    final lvl = pkg['svip_level'] ?? 1;
                    final isCurrent = isActive && svipLevel == lvl;

                    return Container(
                      margin: const EdgeInsets.only(bottom: 14),
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          colors: lvl >= 4
                              ? [const Color(0xFF5C3A00), const Color(0xFF21133A)]
                              : [const Color(0xFF2A1659), const Color(0xFF160B32)],
                        ),
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(
                          color: isCurrent ? const Color(0xFF10B981) : const Color(0xFFFFD700).withValues(alpha: 0.45),
                          width: isCurrent ? 2 : 1,
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Row(
                                children: [
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                    decoration: BoxDecoration(
                                      color: const Color(0xFFFFD700),
                                      borderRadius: BorderRadius.circular(12),
                                    ),
                                    child: Text('SVIP $lvl', style: const TextStyle(color: Colors.black, fontWeight: FontWeight.w900, fontSize: 12)),
                                  ),
                                  const SizedBox(width: 10),
                                  Text('${pkg['name']}', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 15)),
                                ],
                              ),
                              Text('+${pkg['svip_points']} pts', style: const TextStyle(color: Color(0xFFFFD700), fontWeight: FontWeight.w700, fontSize: 13)),
                            ],
                          ),
                          const SizedBox(height: 10),
                          Wrap(
                            spacing: 6,
                            runSpacing: 6,
                            children: benefits
                                .map((b) => Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                      decoration: BoxDecoration(
                                        color: Colors.white.withValues(alpha: 0.08),
                                        borderRadius: BorderRadius.circular(8),
                                      ),
                                      child: Text('✦ $b', style: const TextStyle(color: Colors.white70, fontSize: 11)),
                                    ))
                                .toList(),
                          ),
                          const SizedBox(height: 14),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(
                                '💎 ${pkg['price']} / ${pkg['duration_days']} days',
                                style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 15),
                              ),
                              ElevatedButton(
                                onPressed: _purchasing ? null : () => _buyPackage(pkg),
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: isCurrent ? const Color(0xFF10B981) : const Color(0xFFFFD700),
                                  foregroundColor: Colors.black,
                                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
                                ),
                                child: Text(
                                  isCurrent ? 'Renew' : (isActive ? 'Upgrade' : 'Activate'),
                                  style: const TextStyle(fontWeight: FontWeight.w800),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    );
                  }),
                ],
              ),
            ),
    );
  }
}
