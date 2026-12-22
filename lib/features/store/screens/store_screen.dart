import 'package:flutter/material.dart';
import '../../../core/services/platform_engagement_api_service.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/cached_image_loader.dart';

class StoreScreen extends StatefulWidget {
  const StoreScreen({super.key});

  @override
  State<StoreScreen> createState() => _StoreScreenState();
}

class _StoreScreenState extends State<StoreScreen> with SingleTickerProviderStateMixin {
  late final TabController _tabController;
  final Map<String, List<Map<String, dynamic>>> _items = {
    'ride': [],
    'theme': [],
    'frame': [],
  };
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);
    _loadAll();
  }

  Future<void> _loadAll() async {
    setState(() => _loading = true);
    final results = await Future.wait([
      PlatformEngagementApiService.getStoreItems('ride'),
      PlatformEngagementApiService.getStoreItems('theme'),
      PlatformEngagementApiService.getStoreItems('frame'),
    ]);
    if (!mounted) return;
    setState(() {
      _items['ride'] = results[0];
      _items['theme'] = results[1];
      _items['frame'] = results[2];
      _loading = false;
    });
  }

  Future<void> _buyItem(Map<String, dynamic> item) async {
    final id = item['id'] is int ? item['id'] as int : int.tryParse('${item['id']}');
    if (id == null) return;
    final res = await PlatformEngagementApiService.purchaseStoreItem(id);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(res['message']?.toString() ?? (res['status'] == true ? 'Purchased!' : 'Failed')),
        backgroundColor: res['status'] == true ? Colors.green : Colors.redAccent,
      ),
    );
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
        title: const Text('Store', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
        iconTheme: const IconThemeData(color: Colors.white),
        bottom: TabBar(
          controller: _tabController,
          indicatorColor: AppColors.neonPink,
          labelColor: Colors.white,
          unselectedLabelColor: Colors.white54,
          tabs: const [
            Tab(text: 'Rides'),
            Tab(text: 'Themes'),
            Tab(text: 'Frames'),
          ],
        ),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator(color: AppColors.neonPink))
          : TabBarView(
              controller: _tabController,
              children: [
                _buildGrid('ride'),
                _buildGrid('theme'),
                _buildGrid('frame'),
              ],
            ),
    );
  }

  Widget _buildGrid(String type) {
    final list = _items[type] ?? [];
    if (list.isEmpty) {
      return Center(
        child: Text('No ${type}s available yet', style: const TextStyle(color: Colors.white54)),
      );
    }
    return RefreshIndicator(
      onRefresh: _loadAll,
      child: GridView.builder(
        padding: const EdgeInsets.all(14),
        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: 2,
          crossAxisSpacing: 12,
          mainAxisSpacing: 12,
          childAspectRatio: 0.78,
        ),
        itemCount: list.length,
        itemBuilder: (context, idx) {
          final item = list[idx];
          final img = (item['full_thumbnail_url'] ?? item['full_asset_url'] ?? '').toString();
          final price = item['coin_price'] ?? 0;
          final days = item['validity_days'] ?? 7;
          final fmt = (item['format'] ?? '').toString().toUpperCase();
          return Container(
            decoration: BoxDecoration(
              color: const Color(0xFF1B1633),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: Colors.white12),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: ClipRRect(
                    borderRadius: const BorderRadius.vertical(top: Radius.circular(16)),
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        img.isNotEmpty
                            ? CachedImageLoader(imageUrl: img, fit: type == 'theme' ? BoxFit.cover : BoxFit.contain)
                            : const Center(child: Icon(Icons.auto_awesome, color: AppColors.neonPink, size: 42)),
                        if (fmt.isNotEmpty)
                          Positioned(
                            top: 8,
                            right: 8,
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                              decoration: BoxDecoration(color: Colors.black54, borderRadius: BorderRadius.circular(8)),
                              child: Text(fmt, style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.bold)),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.all(10),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        item['name']?.toString() ?? 'Item',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 14),
                      ),
                      const SizedBox(height: 4),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text('$price Coins', style: const TextStyle(color: Color(0xFFFFD54F), fontSize: 12, fontWeight: FontWeight.bold)),
                          Text('${days}d', style: const TextStyle(color: Colors.white54, fontSize: 11)),
                        ],
                      ),
                      const SizedBox(height: 8),
                      SizedBox(
                        width: double.infinity,
                        height: 32,
                        child: ElevatedButton(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppColors.neonPink,
                            foregroundColor: Colors.white,
                            padding: EdgeInsets.zero,
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                          ),
                          onPressed: () => _buyItem(item),
                          child: const Text('Buy & Equip', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}
