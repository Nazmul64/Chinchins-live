import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import '../../../core/constants/api_constants.dart';
import '../../../core/models/model_profile.dart';
import '../../../core/widgets/cached_image_loader.dart';
import '../../auth/services/auth_api_service.dart';

/// 1. Hourly Host Ranking Bottom Sheet (GET /api/live/hourly-rank)
class LiveHourlyRankSheet extends StatefulWidget {
  final void Function(Map<String, dynamic> hostItem)? onSelectLiveHost;

  const LiveHourlyRankSheet({super.key, this.onSelectLiveHost});

  static Future<void> show(
    BuildContext context, {
    void Function(Map<String, dynamic> hostItem)? onSelectLiveHost,
  }) {
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => LiveHourlyRankSheet(onSelectLiveHost: onSelectLiveHost),
    );
  }

  @override
  State<LiveHourlyRankSheet> createState() => _LiveHourlyRankSheetState();
}

class _LiveHourlyRankSheetState extends State<LiveHourlyRankSheet> {
  bool _loading = true;
  String _periodLabel = 'Current Hour (Asia/Dhaka)';
  List<Map<String, dynamic>> _rankings = [];

  @override
  void initState() {
    super.initState();
    _fetchRankings();
  }

  Future<void> _fetchRankings() async {
    try {
      final token = await AuthApiService.getToken();
      final res = await http.get(
        Uri.parse('${ApiConstants.baseUrl}/live/hourly-rank?limit=30'),
        headers: {
          'Accept': 'application/json',
          if (token != null && token.isNotEmpty) 'Authorization': 'Bearer $token',
        },
      ).timeout(const Duration(seconds: 8));
      if (res.statusCode == 200) {
        final decoded = jsonDecode(res.body);
        if (decoded is Map) {
          final list = decoded['data'] ?? decoded['rankings'] ?? [];
          if (mounted) {
            setState(() {
              _periodLabel = decoded['period_label']?.toString() ?? _periodLabel;
              _rankings = (list is List)
                  ? list.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList()
                  : [];
              _loading = false;
            });
            return;
          }
        }
      }
    } catch (_) {}
    if (mounted) setState(() => _loading = false);
  }

  String _formatDiamonds(int val) {
    if (val >= 1000000) return '${(val / 1000000).toStringAsFixed(2)}M';
    if (val >= 1000) return '${(val / 1000).toStringAsFixed(1)}K';
    return '$val';
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      height: MediaQuery.of(context).size.height * 0.65,
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          colors: [Color(0xFF1F1135), Color(0xFF120A21)],
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
        ),
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      child: Column(
        children: [
          Container(
            width: 40,
            height: 4,
            margin: const EdgeInsets.symmetric(vertical: 10),
            decoration: BoxDecoration(color: Colors.white24, borderRadius: BorderRadius.circular(2)),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
            child: Row(
              children: [
                const Icon(Icons.bar_chart_rounded, color: Color(0xFFFF9800), size: 22),
                const SizedBox(width: 8),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Hourly Rank',
                      style: TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.w800),
                    ),
                    Text(
                      _periodLabel,
                      style: const TextStyle(color: Colors.white54, fontSize: 11),
                    ),
                  ],
                ),
                const Spacer(),
                IconButton(
                  icon: const Icon(Icons.close_rounded, color: Colors.white70),
                  onPressed: () => Navigator.pop(context),
                ),
              ],
            ),
          ),
          const Divider(color: Colors.white12, height: 1),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator(color: Color(0xFFFF9800)))
                : _rankings.isEmpty
                    ? const Center(
                        child: Text(
                          'No hourly gift rankings yet for this hour.\nSend gifts to help your favorite host reach #1!',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: Colors.white60, fontSize: 13),
                        ),
                      )
                    : ListView.separated(
                        padding: const EdgeInsets.all(14),
                        itemCount: _rankings.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 8),
                        itemBuilder: (ctx, i) {
                          final item = _rankings[i];
                          final rank = int.tryParse('${item['rank']}') ?? (i + 1);
                          final diamonds = int.tryParse('${item['hourly_diamonds']}') ?? 0;
                          final isLive = item['is_live'] == true;
                          final isPremium = item['is_premium'] == true;
                          final rankColor = rank == 1
                              ? const Color(0xFFFFD700)
                              : rank == 2
                                  ? const Color(0xFFC0C0C0)
                                  : rank == 3
                                      ? const Color(0xFFCD7F32)
                                      : Colors.white54;

                          return InkWell(
                            onTap: isLive && widget.onSelectLiveHost != null
                                ? () {
                                    Navigator.pop(context);
                                    widget.onSelectLiveHost!(item);
                                  }
                                : null,
                            borderRadius: BorderRadius.circular(14),
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                              decoration: BoxDecoration(
                                color: Colors.white.withValues(alpha: rank <= 3 ? 0.09 : 0.04),
                                borderRadius: BorderRadius.circular(14),
                                border: Border.all(
                                  color: rank <= 3 ? rankColor.withValues(alpha: 0.45) : Colors.white10,
                                ),
                              ),
                              child: Row(
                                children: [
                                  SizedBox(
                                    width: 28,
                                    child: Text(
                                      rank <= 3 ? ['🥇', '🥈', '🥉'][rank - 1] : '$rank',
                                      textAlign: TextAlign.center,
                                      style: TextStyle(
                                        color: rankColor,
                                        fontSize: rank <= 3 ? 18 : 14,
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Stack(
                                    clipBehavior: Clip.none,
                                    children: [
                                      ClipOval(
                                        child: CachedImageLoader(
                                          imageUrl: item['avatar_url']?.toString() ?? '',
                                          width: 42,
                                          height: 42,
                                          fit: BoxFit.cover,
                                        ),
                                      ),
                                      if (isLive)
                                        Positioned(
                                          bottom: -2,
                                          left: 4,
                                          right: 4,
                                          child: Container(
                                            padding: const EdgeInsets.symmetric(vertical: 1),
                                            decoration: BoxDecoration(
                                              color: const Color(0xFFFF1744),
                                              borderRadius: BorderRadius.circular(6),
                                            ),
                                            child: const Text(
                                              'LIVE',
                                              textAlign: TextAlign.center,
                                              style: TextStyle(color: Colors.white, fontSize: 7.5, fontWeight: FontWeight.w900),
                                            ),
                                          ),
                                        ),
                                    ],
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Row(
                                          children: [
                                            Flexible(
                                              child: Text(
                                                item['name']?.toString() ?? 'Host',
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 13.5),
                                              ),
                                            ),
                                            if (isPremium) ...[
                                              const SizedBox(width: 6),
                                              Container(
                                                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                                                decoration: BoxDecoration(
                                                  gradient: const LinearGradient(colors: [Color(0xFFFFC107), Color(0xFFFF4081)]),
                                                  borderRadius: BorderRadius.circular(8),
                                                ),
                                                child: const Text(
                                                  '✓ Premium',
                                                  style: TextStyle(color: Colors.white, fontSize: 8.5, fontWeight: FontWeight.bold),
                                                ),
                                              ),
                                            ],
                                          ],
                                        ),
                                        const SizedBox(height: 2),
                                        Text(
                                          'LV${item['level'] ?? 1}',
                                          style: const TextStyle(color: Color(0xFFA78BFA), fontSize: 11, fontWeight: FontWeight.w600),
                                        ),
                                      ],
                                    ),
                                  ),
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                                    decoration: BoxDecoration(
                                      color: Colors.black38,
                                      borderRadius: BorderRadius.circular(14),
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        const Text('💎', style: TextStyle(fontSize: 12)),
                                        const SizedBox(width: 4),
                                        Text(
                                          _formatDiamonds(diamonds),
                                          style: const TextStyle(color: Color(0xFFFFD54F), fontWeight: FontWeight.w800, fontSize: 12.5),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
          ),
        ],
      ),
    );
  }
}

/// 2. Live Room Active Viewers Bottom Sheet (GET /api/live/{id}/viewers)
class LiveViewersSheet extends StatefulWidget {
  final dynamic liveId;
  final int viewerCount;

  const LiveViewersSheet({
    super.key,
    required this.liveId,
    required this.viewerCount,
  });

  static Future<void> show(
    BuildContext context, {
    required dynamic liveId,
    required int viewerCount,
  }) {
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => LiveViewersSheet(liveId: liveId, viewerCount: viewerCount),
    );
  }

  @override
  State<LiveViewersSheet> createState() => _LiveViewersSheetState();
}

class _LiveViewersSheetState extends State<LiveViewersSheet> {
  bool _loading = true;
  List<Map<String, dynamic>> _viewers = [];

  @override
  void initState() {
    super.initState();
    _loadViewers();
  }

  Future<void> _loadViewers() async {
    if (widget.liveId == null) {
      setState(() => _loading = false);
      return;
    }
    try {
      final token = await AuthApiService.getToken();
      final res = await http.get(
        Uri.parse('${ApiConstants.baseUrl}/live/${widget.liveId}/viewers'),
        headers: {
          'Accept': 'application/json',
          if (token != null && token.isNotEmpty) 'Authorization': 'Bearer $token',
        },
      ).timeout(const Duration(seconds: 8));
      if (res.statusCode == 200) {
        final decoded = jsonDecode(res.body);
        final raw = decoded is Map
            ? (decoded['viewers'] ?? (decoded['data'] is Map ? decoded['data']['viewers'] : decoded['data']) ?? [])
            : [];
        if (mounted) {
          setState(() {
            _viewers = (raw is List)
                ? raw.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList()
                : [];
            _loading = false;
          });
          return;
        }
      }
    } catch (_) {}
    if (mounted) setState(() => _loading = false);
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      height: MediaQuery.of(context).size.height * 0.55,
      decoration: const BoxDecoration(
        color: Color(0xFF170E28),
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      child: Column(
        children: [
          Container(
            width: 40,
            height: 4,
            margin: const EdgeInsets.symmetric(vertical: 10),
            decoration: BoxDecoration(color: Colors.white24, borderRadius: BorderRadius.circular(2)),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
            child: Row(
              children: [
                Text(
                  'Viewers (${_viewers.isNotEmpty ? _viewers.length : widget.viewerCount})',
                  style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w800),
                ),
                const Spacer(),
                IconButton(
                  icon: const Icon(Icons.close_rounded, color: Colors.white70),
                  onPressed: () => Navigator.pop(context),
                ),
              ],
            ),
          ),
          const Divider(color: Colors.white12, height: 1),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator(color: Color(0xFFA855F7)))
                : _viewers.isEmpty
                    ? const Center(
                        child: Text('No active viewers listed yet.', style: TextStyle(color: Colors.white54)),
                      )
                    : ListView.separated(
                        padding: const EdgeInsets.all(14),
                        itemCount: _viewers.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 8),
                        itemBuilder: (ctx, idx) {
                          final v = _viewers[idx];
                          final name = v['name']?.toString() ?? v['display_name']?.toString() ?? 'Viewer';
                          final avatar = v['avatar_url']?.toString() ?? v['avatar']?.toString() ?? '';
                          final lvl = v['level'] ?? 1;
                          return ListTile(
                            contentPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                            tileColor: Colors.white.withValues(alpha: 0.05),
                            leading: ClipOval(
                              child: CachedImageLoader(imageUrl: avatar, width: 40, height: 40, fit: BoxFit.cover),
                            ),
                            title: Text(name, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 13.5)),
                            subtitle: Text('LV$lvl', style: const TextStyle(color: Color(0xFFA78BFA), fontSize: 11)),
                          );
                        },
                      ),
          ),
        ],
      ),
    );
  }
}

/// 3. More Live Discovery Sheet (GET /api/live/active-rooms)
class MoreLiveRoomsSheet extends StatefulWidget {
  final dynamic currentLiveId;
  final void Function(ModelProfile host, dynamic liveId, String? channelName, Map<String, dynamic> roomData) onSelectRoom;

  const MoreLiveRoomsSheet({
    super.key,
    required this.currentLiveId,
    required this.onSelectRoom,
  });

  static Future<void> show(
    BuildContext context, {
    required dynamic currentLiveId,
    required void Function(ModelProfile host, dynamic liveId, String? channelName, Map<String, dynamic> roomData) onSelectRoom,
  }) {
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => MoreLiveRoomsSheet(
        currentLiveId: currentLiveId,
        onSelectRoom: onSelectRoom,
      ),
    );
  }

  @override
  State<MoreLiveRoomsSheet> createState() => _MoreLiveRoomsSheetState();
}

class _MoreLiveRoomsSheetState extends State<MoreLiveRoomsSheet> {
  bool _loading = true;
  String _selectedTab = 'Recommended';
  List<Map<String, dynamic>> _rooms = [];

  @override
  void initState() {
    super.initState();
    _loadRooms();
  }

  Future<void> _loadRooms() async {
    try {
      final token = await AuthApiService.getToken();
      final res = await http.get(
        Uri.parse('${ApiConstants.baseUrl}/live/active-rooms?page=1&limit=20'),
        headers: {
          'Accept': 'application/json',
          if (token != null && token.isNotEmpty) 'Authorization': 'Bearer $token',
        },
      ).timeout(const Duration(seconds: 8));
      if (res.statusCode == 200) {
        final decoded = jsonDecode(res.body);
        final list = decoded is Map
            ? (decoded['streams'] ?? decoded['lives'] ?? (decoded['data'] is List ? decoded['data'] : (decoded['data'] is Map ? (decoded['data']['streams'] ?? decoded['data']['data']) : [])) ?? [])
            : [];
        if (mounted) {
          setState(() {
            _rooms = (list is List)
                ? list.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList()
                : [];
            _loading = false;
          });
          return;
        }
      }
    } catch (_) {}
    if (mounted) setState(() => _loading = false);
  }

  @override
  Widget build(BuildContext context) {
    final filtered = _rooms.where((r) {
      if (_selectedTab == 'PK Live') {
        return r['is_pk'] == true || r['room_type'] == 'pk';
      }
      return true;
    }).toList();

    return Container(
      height: MediaQuery.of(context).size.height * 0.72,
      decoration: const BoxDecoration(
        color: Color(0xFF140B24),
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      child: Column(
        children: [
          Container(
            width: 40,
            height: 4,
            margin: const EdgeInsets.symmetric(vertical: 10),
            decoration: BoxDecoration(color: Colors.white24, borderRadius: BorderRadius.circular(2)),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
            child: Row(
              children: [
                const Text('More Live', style: TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.w800)),
                const Spacer(),
                IconButton(
                  icon: const Icon(Icons.close_rounded, color: Colors.white70),
                  onPressed: () => Navigator.pop(context),
                ),
              ],
            ),
          ),
          SizedBox(
            height: 36,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 14),
              children: ['Recommended', 'Popular', 'PK Live'].map((tab) {
                final active = _selectedTab == tab;
                return Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ChoiceChip(
                    label: Text(tab),
                    selected: active,
                    selectedColor: const Color(0xFFEC4899),
                    backgroundColor: Colors.white10,
                    labelStyle: TextStyle(
                      color: active ? Colors.white : Colors.white70,
                      fontWeight: FontWeight.w700,
                      fontSize: 12,
                    ),
                    onSelected: (_) => setState(() => _selectedTab = tab),
                  ),
                );
              }).toList(),
            ),
          ),
          const SizedBox(height: 10),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator(color: Color(0xFFEC4899)))
                : filtered.isEmpty
                    ? const Center(
                        child: Text('No other live rooms active right now.', style: TextStyle(color: Colors.white60)),
                      )
                    : GridView.builder(
                        padding: const EdgeInsets.fromLTRB(14, 4, 14, 18),
                        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: 2,
                          childAspectRatio: 0.78,
                          crossAxisSpacing: 10,
                          mainAxisSpacing: 10,
                        ),
                        itemCount: filtered.length,
                        itemBuilder: (ctx, idx) {
                          final room = filtered[idx];
                          final hostMap = room['host'] is Map
                              ? Map<String, dynamic>.from(room['host'] as Map)
                              : <String, dynamic>{
                                  'id': room['host_id'] ?? room['user_id'] ?? '0',
                                  'name': room['host_name'] ?? room['title'] ?? 'Live Host',
                                  'avatar_url': room['host_avatar'] ?? room['thumbnail'] ?? '',
                                  'level': room['host_level'] ?? 1,
                                  'video_call_rate': room['video_call_rate'] ?? 1800,
                                };
                          final hostProfile = ModelProfile.fromJson(hostMap);
                          final liveId = room['id'] ?? room['live_id'];
                          final channel = room['channel_name']?.toString();
                          final viewers = room['viewer_count'] ?? room['current_viewers'] ?? 1;
                          final thumb = room['thumbnail']?.toString() ?? hostProfile.avatarUrl;

                          return GestureDetector(
                            onTap: () {
                              Navigator.pop(context);
                              widget.onSelectRoom(hostProfile, liveId, channel, room);
                            },
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(16),
                              child: Stack(
                                fit: StackFit.expand,
                                children: [
                                  CachedImageLoader(imageUrl: thumb, fit: BoxFit.cover),
                                  Container(
                                    decoration: BoxDecoration(
                                      gradient: LinearGradient(
                                        begin: Alignment.topCenter,
                                        end: Alignment.bottomCenter,
                                        colors: [
                                          Colors.black.withValues(alpha: 0.2),
                                          Colors.transparent,
                                          Colors.black.withValues(alpha: 0.8),
                                        ],
                                      ),
                                    ),
                                  ),
                                  Positioned(
                                    top: 8,
                                    left: 8,
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                                      decoration: BoxDecoration(
                                        color: const Color(0xFFFF1744),
                                        borderRadius: BorderRadius.circular(10),
                                      ),
                                      child: const Text('LIVE', style: TextStyle(color: Colors.white, fontSize: 9, fontWeight: FontWeight.w900)),
                                    ),
                                  ),
                                  Positioned(
                                    top: 8,
                                    right: 8,
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                                      decoration: BoxDecoration(
                                        color: Colors.black54,
                                        borderRadius: BorderRadius.circular(10),
                                      ),
                                      child: Text('👁 $viewers', style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.bold)),
                                    ),
                                  ),
                                  Positioned(
                                    left: 10,
                                    right: 10,
                                    bottom: 10,
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          hostProfile.name,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 13),
                                        ),
                                        if ((room['title']?.toString() ?? '').isNotEmpty)
                                          Text(
                                            room['title'].toString(),
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: const TextStyle(color: Colors.white70, fontSize: 11),
                                          ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
          ),
        ],
      ),
    );
  }
}
