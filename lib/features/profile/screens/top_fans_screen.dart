import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import '../../../core/constants/api_constants.dart';
import '../../../core/models/model_profile.dart';
import '../../../core/services/live_sync_service.dart';
import '../../../core/widgets/cached_image_loader.dart';
import '../../auth/services/auth_api_service.dart';
import 'host_profile_screen.dart';

/// Pixel-matched Top Fans Screen (Cosmic Indigo Theme + Countdown + < This Week > Switcher + Top 3 Podium + Rank 4+ List).
/// 100% Real-DB driven via GET /api/v1/users/{userId}/top-fans with LiveSync AJAX updates.
class TopFansScreen extends StatefulWidget {
  final String hostUserId;
  final String hostName;

  const TopFansScreen({
    super.key,
    required this.hostUserId,
    required this.hostName,
  });

  @override
  State<TopFansScreen> createState() => _TopFansScreenState();
}

class _TopFansScreenState extends State<TopFansScreen> {
  static const List<Map<String, String>> _periods = [
    {'key': 'daily', 'label': 'Today'},
    {'key': 'weekly', 'label': 'This Week'},
    {'key': 'monthly', 'label': 'This Month'},
    {'key': 'all_time', 'label': 'All Time'},
  ];

  int _periodIdx = 1; // Default: This Week
  bool _loading = true;
  List<Map<String, dynamic>> _fans = [];
  int _countdownSeconds = 0;
  Timer? _ticker;
  StreamSubscription<LiveSyncEvent>? _syncSub;

  @override
  void initState() {
    super.initState();
    _loadTopFans();
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted && _countdownSeconds > 0) {
        setState(() => _countdownSeconds--);
      }
    });
    _syncSub = LiveSyncService.instance.onDomains(
      {'gifts', 'leaderboard', 'hosts'},
      () {
        if (mounted) _loadTopFans();
      },
      onUserChange: true,
    );
  }

  @override
  void dispose() {
    _ticker?.cancel();
    _syncSub?.cancel();
    super.dispose();
  }

  Future<void> _loadTopFans() async {
    try {
      final token = await AuthApiService.getToken();
      final period = _periods[_periodIdx]['key']!;
      final uri = Uri.parse('${ApiConstants.baseUrl}/v1/users/${widget.hostUserId}/top-fans?period=$period&_t=${DateTime.now().millisecondsSinceEpoch}');
      final res = await http.get(
        uri,
        headers: {
          'Accept': 'application/json',
          if (token != null && token.isNotEmpty) 'Authorization': 'Bearer $token',
        },
      ).timeout(const Duration(seconds: 8));

      if (res.statusCode == 200 && mounted) {
        final decoded = jsonDecode(res.body);
        if (decoded is Map) {
          final raw = decoded['data'] is List ? decoded['data'] as List : [];
          setState(() {
            _fans = raw.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
            _countdownSeconds = int.tryParse('${decoded['countdown_seconds'] ?? 0}') ?? 0;
            _loading = false;
          });
          return;
        }
      }
    } catch (_) {}
    if (mounted) setState(() => _loading = false);
  }

  String _formatCountdown(int secs) {
    final d = secs ~/ 86400;
    final h = (secs % 86400) ~/ 3600;
    final m = (secs % 3600) ~/ 60;
    final s = secs % 60;
    return '${d}d ${h.toString().padLeft(2, '0')}:${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}';
  }

  void _cyclePeriod(int delta) {
    setState(() {
      _periodIdx = (_periodIdx + delta + _periods.length) % _periods.length;
      _loading = true;
    });
    _loadTopFans();
  }

  void _openFanProfile(Map<String, dynamic> fan) {
    final id = fan['user_id']?.toString() ?? '';
    if (id.isEmpty) return;
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => HostProfileScreen(
          model: ModelProfile(
            id: id,
            accountId: fan['account_id']?.toString() ?? id,
            name: fan['name']?.toString() ?? 'Fan',
            age: 22,
            location: fan['country']?.toString() ?? 'Bangladesh',
            intro: '',
            languages: const ['English'],
            avatarUrl: fan['avatar']?.toString() ?? '',
            galleryUrls: const [],
            level: int.tryParse('${fan['level'] ?? 1}') ?? 1,
            isOnline: true,
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final top1 = _fans.isNotEmpty ? _fans[0] : null;
    final top2 = _fans.length > 1 ? _fans[1] : null;
    final top3 = _fans.length > 2 ? _fans[2] : null;
    final rest = _fans.length > 3 ? _fans.sublist(3) : <Map<String, dynamic>>[];

    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xFF1D1A63), Color(0xFF3E3B9E), Color(0xFF4F4DB8)],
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
                      child: Text(
                        'Top Fans',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: Colors.white, fontSize: 19, fontWeight: FontWeight.w900),
                      ),
                    ),
                    const SizedBox(width: 44),
                  ],
                ),
              ),

              // Countdown + < This Week > Switcher
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 6),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    if (_periods[_periodIdx]['key'] != 'all_time')
                      Text(
                        _formatCountdown(_countdownSeconds),
                        style: const TextStyle(color: Colors.white70, fontSize: 13.5, fontWeight: FontWeight.w700),
                      ),
                    const SizedBox(width: 14),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(color: Colors.white24),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          GestureDetector(
                            onTap: () => _cyclePeriod(-1),
                            child: const Icon(Icons.chevron_left_rounded, color: Colors.white, size: 18),
                          ),
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 6),
                            child: Text(
                              _periods[_periodIdx]['label']!,
                              style: const TextStyle(color: Colors.white, fontSize: 12.5, fontWeight: FontWeight.w800),
                            ),
                          ),
                          GestureDetector(
                            onTap: () => _cyclePeriod(1),
                            child: const Icon(Icons.chevron_right_rounded, color: Colors.white, size: 18),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),

              Expanded(
                child: _loading
                    ? const Center(child: CircularProgressIndicator(color: Color(0xFFFFCA28)))
                    : _fans.isEmpty
                        ? const Center(
                            child: Text(
                              'No Top Fans yet for this period.\nSend gifts to become TOP 1 Fan!',
                              textAlign: TextAlign.center,
                              style: TextStyle(color: Colors.white70, fontSize: 14, height: 1.5),
                            ),
                          )
                        : RefreshIndicator(
                            onRefresh: _loadTopFans,
                            child: ListView(
                              padding: const EdgeInsets.fromLTRB(14, 18, 14, 24),
                              children: [
                                // TOP 3 PODIUM (Rank 2 Left, Rank 1 Center Tall, Rank 3 Right)
                                Row(
                                  crossAxisAlignment: CrossAxisAlignment.end,
                                  children: [
                                    Expanded(child: _podiumCard(top2, 2, 168)),
                                    const SizedBox(width: 8),
                                    Expanded(child: _podiumCard(top1, 1, 198)),
                                    const SizedBox(width: 8),
                                    Expanded(child: _podiumCard(top3, 3, 162)),
                                  ],
                                ),
                                const SizedBox(height: 18),

                                // RANK 4+ LIST
                                ...rest.map((fan) => _rankRow(fan)),
                              ],
                            ),
                          ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _podiumCard(Map<String, dynamic>? fan, int rank, double height) {
    final bgGradient = rank == 1
        ? const [Color(0xFFFFF3C4), Color(0xFFFDE68A)]
        : rank == 2
            ? const [Color(0xFFDCEEFF), Color(0xFFBFDBFE)]
            : const [Color(0xFFFDE2E4), Color(0xFFFECACA)];
    final pillColor = rank == 1
        ? const Color(0xFFF59E0B)
        : rank == 2
            ? const Color(0xFF3B82F6)
            : const Color(0xFFEF4444);

    if (fan == null) {
      return Container(
        height: height,
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(18),
        ),
        child: Center(
          child: Text('TOP $rank', style: const TextStyle(color: Colors.white38, fontWeight: FontWeight.w800)),
        ),
      );
    }

    final avatar = fan['avatar']?.toString() ?? '';
    final name = fan['name']?.toString() ?? 'Fan';
    final svip = int.tryParse('${fan['svip_level'] ?? 0}') ?? 0;
    final level = int.tryParse('${fan['level'] ?? 1}') ?? 1;
    final score = fan['total_contribution'] ?? 0;

    return GestureDetector(
      onTap: () => _openFanProfile(fan),
      child: Container(
        height: height,
        padding: const EdgeInsets.fromLTRB(8, 10, 8, 10),
        decoration: BoxDecoration(
          gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: bgGradient),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: Colors.white.withValues(alpha: 0.7), width: 1.2),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Stack(
              clipBehavior: Clip.none,
              alignment: Alignment.center,
              children: [
                Container(
                  width: rank == 1 ? 62 : 52,
                  height: rank == 1 ? 62 : 52,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(color: pillColor, width: 2.5),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: avatar.isNotEmpty
                      ? CachedImageLoader(imageUrl: avatar, fit: BoxFit.cover)
                      : const Icon(Icons.person, color: Color(0xFF374151)),
                ),
                if (rank == 1)
                  const Positioned(top: -14, child: Text('👑', style: TextStyle(fontSize: 18))),
              ],
            ),
            const SizedBox(height: 6),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              decoration: BoxDecoration(color: pillColor, borderRadius: BorderRadius.circular(10)),
              child: Text('TOP $rank Fan', style: const TextStyle(color: Colors.white, fontSize: 9.5, fontWeight: FontWeight.w900)),
            ),
            const SizedBox(height: 4),
            Text(
              name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: Color(0xFF1F2937), fontSize: 12, fontWeight: FontWeight.w900),
            ),
            const SizedBox(height: 3),
            Wrap(
              spacing: 4,
              alignment: WrapAlignment.center,
              children: [
                if (svip > 0)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                    decoration: BoxDecoration(color: const Color(0xFF14532D), borderRadius: BorderRadius.circular(6)),
                    child: Text('SVIP$svip', style: const TextStyle(color: Color(0xFFFEF08A), fontSize: 8.5, fontWeight: FontWeight.w900)),
                  ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                  decoration: BoxDecoration(color: const Color(0xFF6366F1), borderRadius: BorderRadius.circular(6)),
                  child: Text('Lv$level', style: const TextStyle(color: Colors.white, fontSize: 8.5, fontWeight: FontWeight.w800)),
                ),
              ],
            ),
            const SizedBox(height: 5),
            Text(
              '🔥 $score',
              style: const TextStyle(color: Color(0xFFB45309), fontSize: 12.5, fontWeight: FontWeight.w900),
            ),
          ],
        ),
      ),
    );
  }

  Widget _rankRow(Map<String, dynamic> fan) {
    final rank = fan['rank'] ?? 4;
    final avatar = fan['avatar']?.toString() ?? '';
    final name = fan['name']?.toString() ?? 'Fan';
    final svip = int.tryParse('${fan['svip_level'] ?? 0}') ?? 0;
    final level = int.tryParse('${fan['level'] ?? 1}') ?? 1;
    final score = fan['total_contribution'] ?? 0;

    return GestureDetector(
      onTap: () => _openFanProfile(fan),
      child: Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.14),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: Colors.white.withValues(alpha: 0.16)),
        ),
        child: Row(
          children: [
            SizedBox(
              width: 24,
              child: Text(
                '$rank',
                style: const TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.w900),
              ),
            ),
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(color: const Color(0xFFFFCA28), width: 1.5),
              ),
              clipBehavior: Clip.antiAlias,
              child: avatar.isNotEmpty
                  ? CachedImageLoader(imageUrl: avatar, fit: BoxFit.cover)
                  : const Icon(Icons.person, color: Colors.white70),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 4),
                  Wrap(
                    spacing: 5,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
                        decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.18), borderRadius: BorderRadius.circular(8)),
                        child: Text('TOP $rank Fan', style: const TextStyle(color: Colors.white, fontSize: 9.5, fontWeight: FontWeight.w700)),
                      ),
                      if (svip > 0)
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
                          decoration: BoxDecoration(color: const Color(0xFF14532D), borderRadius: BorderRadius.circular(8)),
                          child: Text('SVIP$svip', style: const TextStyle(color: Color(0xFFFEF08A), fontSize: 9.5, fontWeight: FontWeight.w900)),
                        ),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
                        decoration: BoxDecoration(color: const Color(0xFF6366F1), borderRadius: BorderRadius.circular(8)),
                        child: Text('Lv$level', style: const TextStyle(color: Colors.white, fontSize: 9.5, fontWeight: FontWeight.w800)),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            Text(
              '🔥 $score',
              style: const TextStyle(color: Color(0xFFFFE082), fontSize: 15, fontWeight: FontWeight.w900),
            ),
          ],
        ),
      ),
    );
  }
}
