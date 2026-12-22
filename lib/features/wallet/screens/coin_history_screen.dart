import 'package:flutter/material.dart';
import '../../../core/services/platform_engagement_api_service.dart';
import '../../../core/theme/app_colors.dart';

class CoinHistoryScreen extends StatefulWidget {
  const CoinHistoryScreen({super.key});

  @override
  State<CoinHistoryScreen> createState() => _CoinHistoryScreenState();
}

class _CoinHistoryScreenState extends State<CoinHistoryScreen> with SingleTickerProviderStateMixin {
  static const _tabs = [
    ('plan_buy', 'Plan Buy'),
    ('admin_add', 'Admin Add'),
    ('admin_deduct', 'Admin Deduct'),
    ('spend_gift', 'Gift Spent'),
    ('earned_gift', 'Gift Earned'),
  ];

  late final TabController _tabController;
  final Map<String, List<Map<String, dynamic>>> _data = {};
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: _tabs.length, vsync: this);
    _loadAll();
  }

  Future<void> _loadAll() async {
    setState(() => _loading = true);
    final results = await Future.wait(_tabs.map((t) => PlatformEngagementApiService.getCoinHistory(t.$1)));
    if (!mounted) return;
    setState(() {
      for (int i = 0; i < _tabs.length; i++) {
        _data[_tabs[i].$1] = results[i];
      }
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
        title: const Text('Coin History', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
        iconTheme: const IconThemeData(color: Colors.white),
        bottom: TabBar(
          controller: _tabController,
          isScrollable: true,
          indicatorColor: AppColors.neonPink,
          labelColor: Colors.white,
          unselectedLabelColor: Colors.white54,
          tabs: _tabs.map((t) => Tab(text: t.$2)).toList(),
        ),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator(color: AppColors.neonPink))
          : TabBarView(
              controller: _tabController,
              children: _tabs.map((t) {
                final list = _data[t.$1] ?? [];
                if (list.isEmpty) {
                  return Center(child: Text('No ${t.$2} records yet', style: const TextStyle(color: Colors.white54)));
                }
                return RefreshIndicator(
                  onRefresh: _loadAll,
                  child: ListView.builder(
                    padding: const EdgeInsets.all(14),
                    itemCount: list.length,
                    itemBuilder: (_, idx) {
                      final r = list[idx];
                      final coins = (r['coins'] is int) ? r['coins'] as int : int.tryParse('${r['coins']}') ?? 0;
                      return Container(
                        margin: const EdgeInsets.only(bottom: 10),
                        decoration: BoxDecoration(
                          color: const Color(0xFF1B1633),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: Colors.white12),
                        ),
                        child: ListTile(
                          leading: CircleAvatar(
                            backgroundColor: (coins >= 0 ? Colors.green : Colors.redAccent).withValues(alpha: 0.2),
                            child: Icon(Icons.monetization_on_rounded, color: coins >= 0 ? Colors.greenAccent : Colors.redAccent),
                          ),
                          title: Text(r['title']?.toString() ?? 'Transaction', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                          subtitle: Text('${r['gateway'] ?? ''} • ${r['id'] ?? ''}', style: const TextStyle(color: Colors.white54, fontSize: 12)),
                          trailing: Text(
                            '${coins >= 0 ? '+' : ''}$coins',
                            style: TextStyle(color: coins >= 0 ? Colors.greenAccent : Colors.redAccent, fontWeight: FontWeight.bold, fontSize: 15),
                          ),
                        ),
                      );
                    },
                  ),
                );
              }).toList(),
            ),
    );
  }
}
