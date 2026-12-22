import 'package:flutter/material.dart';
import '../../../core/services/platform_engagement_api_service.dart';
import '../../../core/theme/app_colors.dart';

class HostCenterScreen extends StatefulWidget {
  const HostCenterScreen({super.key});

  @override
  State<HostCenterScreen> createState() => _HostCenterScreenState();
}

class _HostCenterScreenState extends State<HostCenterScreen> with SingleTickerProviderStateMixin {
  late final TabController _tabController;
  int _earnedCoins = 0;
  List<Map<String, dynamic>> _levels = [];
  List<Map<String, dynamic>> _documents = [];
  List<Map<String, dynamic>> _liveHistory = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);
    _loadData();
  }

  Future<void> _loadData() async {
    setState(() => _loading = true);
    final res = await Future.wait([
      PlatformEngagementApiService.getHostLevels(),
      PlatformEngagementApiService.getHostDocuments(),
      PlatformEngagementApiService.getLiveStreamHistory(mine: false),
    ]);
    if (!mounted) return;
    final lvlMap = res[0] as Map<String, dynamic>;
    setState(() {
      _earnedCoins = (lvlMap['earned_coins'] is int) ? lvlMap['earned_coins'] as int : 0;
      _levels = (lvlMap['data'] is List)
          ? List<Map<String, dynamic>>.from((lvlMap['data'] as List).map((e) => Map<String, dynamic>.from(e)))
          : [];
      _documents = res[1] as List<Map<String, dynamic>>;
      _liveHistory = res[2] as List<Map<String, dynamic>>;
      _loading = false;
    });
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF0E0B1E),
      appBar: AppBar(
        backgroundColor: const Color(0xFF15112A),
        title: const Text('Host Center', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
        iconTheme: const IconThemeData(color: Colors.white),
        bottom: TabBar(
          controller: _tabController,
          indicatorColor: AppColors.neonPink,
          labelColor: Colors.white,
          unselectedLabelColor: Colors.white54,
          tabs: const [
            Tab(text: 'Host Levels'),
            Tab(text: 'Documents'),
            Tab(text: 'Live History'),
          ],
        ),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator(color: AppColors.neonPink))
          : TabBarView(
              controller: _tabController,
              children: [
                _buildLevelsTab(),
                _buildDocumentsTab(),
                _buildHistoryTab(),
              ],
            ),
    );
  }

  Widget _buildLevelsTab() {
    return RefreshIndicator(
      onRefresh: _loadData,
      child: ListView(
        padding: const EdgeInsets.all(14),
        children: [
          Container(
            padding: const EdgeInsets.all(16),
            margin: const EdgeInsets.only(bottom: 14),
            decoration: BoxDecoration(
              gradient: const LinearGradient(colors: [Color(0xFF4C1D95), Color(0xFFBE185D)]),
              borderRadius: BorderRadius.circular(16),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('My Host Earnings', style: TextStyle(color: Colors.white70, fontSize: 12)),
                    const SizedBox(height: 4),
                    Text('$_earnedCoins Coins', style: const TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.bold)),
                  ],
                ),
                const Icon(Icons.military_tech_rounded, color: Color(0xFFFFD54F), size: 42),
              ],
            ),
          ),
          ..._levels.map((lvl) {
            final reqCoins = (lvl['required_coins'] is int) ? lvl['required_coins'] as int : int.tryParse('${lvl['required_coins']}') ?? 10000;
            final progress = reqCoins > 0 ? (_earnedCoins / reqCoins).clamp(0.0, 1.0) : 1.0;
            return Container(
              margin: const EdgeInsets.only(bottom: 12),
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: const Color(0xFF1B1633),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: Colors.white12),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(lvl['title']?.toString() ?? 'LEVEL', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 16)),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(color: AppColors.neonPink.withValues(alpha: 0.2), borderRadius: BorderRadius.circular(10)),
                        child: Text(lvl['formatted_duration']?.toString() ?? '${lvl['required_stream_minutes']}m', style: const TextStyle(color: AppColors.neonPink, fontSize: 11, fontWeight: FontWeight.bold)),
                      ),
                    ],
                  ),
                  if ((lvl['description'] ?? '').toString().isNotEmpty) ...[
                    const SizedBox(height: 6),
                    Text(lvl['description'].toString(), style: const TextStyle(color: Colors.white70, fontSize: 12)),
                  ],
                  const SizedBox(height: 10),
                  LinearProgressIndicator(value: progress, backgroundColor: Colors.white12, color: const Color(0xFFFFD54F)),
                  const SizedBox(height: 6),
                  Text('Required: $reqCoins Coins', style: const TextStyle(color: Color(0xFFFFD54F), fontSize: 12, fontWeight: FontWeight.w600)),
                ],
              ),
            );
          }),
        ],
      ),
    );
  }

  Widget _buildDocumentsTab() {
    if (_documents.isEmpty) {
      return const Center(child: Text('No required documents configured', style: TextStyle(color: Colors.white54)));
    }
    return ListView.builder(
      padding: const EdgeInsets.all(14),
      itemCount: _documents.length,
      itemBuilder: (_, idx) {
        final d = _documents[idx];
        return Container(
          margin: const EdgeInsets.only(bottom: 10),
          decoration: BoxDecoration(
            color: const Color(0xFF1B1633),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: Colors.white12),
          ),
          child: ListTile(
            leading: const CircleAvatar(backgroundColor: Color(0x33EC4899), child: Icon(Icons.badge_outlined, color: AppColors.neonPink)),
            title: Text(d['name']?.toString() ?? 'Document', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
            subtitle: const Text('Required for Host Verification', style: TextStyle(color: Colors.white54, fontSize: 12)),
            trailing: const Icon(Icons.check_circle_outline, color: Colors.greenAccent),
          ),
        );
      },
    );
  }

  Widget _buildHistoryTab() {
    if (_liveHistory.isEmpty) {
      return const Center(child: Text('No live stream history yet', style: TextStyle(color: Colors.white54)));
    }
    return RefreshIndicator(
      onRefresh: _loadData,
      child: ListView.builder(
        padding: const EdgeInsets.all(14),
        itemCount: _liveHistory.length,
        itemBuilder: (_, idx) {
          final s = _liveHistory[idx];
          return Container(
            margin: const EdgeInsets.only(bottom: 10),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: const Color(0xFF1B1633),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: Colors.white12),
            ),
            child: Row(
              children: [
                const CircleAvatar(backgroundColor: Color(0x33F43F5E), child: Icon(Icons.live_tv_rounded, color: AppColors.neonPink)),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(s['title']?.toString() ?? s['session']?.toString() ?? 'Live Session', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                      const SizedBox(height: 3),
                      Text('${s['stream_type']?.toString().toUpperCase() ?? 'VIDEO'} • ${s['viewer_count'] ?? 0} viewers', style: const TextStyle(color: Colors.white54, fontSize: 12)),
                    ],
                  ),
                ),
                Text('${s['coins'] ?? 0} Coins', style: const TextStyle(color: Color(0xFFFFD54F), fontWeight: FontWeight.bold)),
              ],
            ),
          );
        },
      ),
    );
  }
}
