import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import '../../../core/constants/api_constants.dart';
import '../../../core/models/model_profile.dart';
import '../../../core/services/live_sync_service.dart';
import '../../../core/widgets/cached_image_loader.dart';
import '../../../core/widgets/animated_video_frame_mobile.dart'
    if (dart.library.html) '../../../core/widgets/animated_video_frame_web.dart';
import '../../auth/services/auth_api_service.dart';
import 'host_profile_screen.dart';

/// Pixel-matched Intimate Space Screen (Golden Palace Header + Days Ribbon + Gift Wall / Active Events / Contact Tabs).
/// Driven 100% by real DB API GET /api/v1/close-friends/{id}/intimate-space with LiveSync real-time updates.
class IntimateSpaceScreen extends StatefulWidget {
  final int relationshipId;
  final String? fallbackHostName;
  final String? fallbackHostAvatar;
  final String? fallbackFriendName;
  final String? fallbackFriendAvatar;
  final String? fallbackRelType;

  const IntimateSpaceScreen({
    super.key,
    required this.relationshipId,
    this.fallbackHostName,
    this.fallbackHostAvatar,
    this.fallbackFriendName,
    this.fallbackFriendAvatar,
    this.fallbackRelType,
  });

  @override
  State<IntimateSpaceScreen> createState() => _IntimateSpaceScreenState();
}

class _IntimateSpaceScreenState extends State<IntimateSpaceScreen> {
  bool _loading = true;
  int _selectedTab = 2; // 0: Gift Wall, 1: Active Events, 2: Contact
  Map<String, dynamic> _data = {};
  StreamSubscription<LiveSyncEvent>? _syncSub;

  @override
  void initState() {
    super.initState();
    _loadData();
    _syncSub = LiveSyncService.instance.onDomains(
      {'hosts', 'gifts', 'wallet', 'global'},
      () {
        if (mounted) _loadData();
      },
      onUserChange: true,
    );
  }

  @override
  void dispose() {
    _syncSub?.cancel();
    super.dispose();
  }

  Future<void> _loadData() async {
    try {
      final token = await AuthApiService.getToken();
      final uri = Uri.parse('${ApiConstants.baseUrl}/v1/close-friends/${widget.relationshipId}/intimate-space?_t=${DateTime.now().millisecondsSinceEpoch}');
      final res = await http.get(
        uri,
        headers: {
          'Accept': 'application/json',
          if (token != null && token.isNotEmpty) 'Authorization': 'Bearer $token',
        },
      ).timeout(const Duration(seconds: 8));

      if (res.statusCode == 200 && mounted) {
        final decoded = jsonDecode(res.body);
        if (decoded is Map && decoded['data'] is Map) {
          setState(() {
            _data = Map<String, dynamic>.from(decoded['data'] as Map);
            _loading = false;
          });
          return;
        }
      }
    } catch (_) {}
    if (mounted) setState(() => _loading = false);
  }

  void _openUserProfile(Map<String, dynamic>? userMap) {
    if (userMap == null) return;
    final id = userMap['id']?.toString() ?? '';
    if (id.isEmpty) return;
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => HostProfileScreen(
          model: ModelProfile(
            id: id,
            accountId: userMap['account_id']?.toString() ?? id,
            name: userMap['name']?.toString() ?? 'User',
            age: 22,
            location: 'Bangladesh',
            intro: '',
            languages: const ['English'],
            avatarUrl: userMap['avatar']?.toString() ?? '',
            galleryUrls: const [],
            isOnline: true,
          ),
        ),
      ),
    );
  }

  bool _isVideoUrl(String? url) {
    if (url == null || url.isEmpty) return false;
    final l = url.split('?').first.toLowerCase();
    return l.endsWith('.mp4') || l.endsWith('.webm') || l.endsWith('.mov') || l.endsWith('.m4v');
  }

  Widget _buildCenterBadge() {
    final mediaUrl = _data['center_media_url']?.toString() ?? '';
    final isVid = _data['center_media_type'] == 'video' || _isVideoUrl(mediaUrl);
    if (mediaUrl.isNotEmpty && isVid) {
      return SizedBox(
        width: 48,
        height: 48,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(24),
          child: buildAnimatedVideoFrameOverlay(CachedImageLoader.normalize(mediaUrl), size: 48, scale: 1.1),
        ),
      );
    }
    if (mediaUrl.isNotEmpty) {
      return CachedImageLoader(imageUrl: CachedImageLoader.normalize(mediaUrl), width: 46, height: 46, fit: BoxFit.contain);
    }
    return const Text('💖', style: TextStyle(fontSize: 30));
  }

  @override
  Widget build(BuildContext context) {
    final host = _data['host'] is Map ? Map<String, dynamic>.from(_data['host'] as Map) : <String, dynamic>{};
    final friend = _data['friend'] is Map ? Map<String, dynamic>.from(_data['friend'] as Map) : <String, dynamic>{};
    final contact = _data['contact'] is Map ? Map<String, dynamic>.from(_data['contact'] as Map) : <String, dynamic>{};
    final events = _data['active_events'] is List ? _data['active_events'] as List : [];
    final giftWall = _data['gift_wall'] is List ? _data['gift_wall'] as List : [];

    final hostName = host['name']?.toString() ?? widget.fallbackHostName ?? 'Host';
    final hostAvatar = host['avatar']?.toString() ?? widget.fallbackHostAvatar ?? '';
    final friendName = friend['name']?.toString() ?? widget.fallbackFriendName ?? 'Friend';
    final friendAvatar = friend['avatar']?.toString() ?? widget.fallbackFriendAvatar ?? '';
    final relType = _data['relationship_type']?.toString() ?? widget.fallbackRelType ?? 'Soulmate';
    final days = _data['days_together'] ?? 1;
    final intimacyIndex = _data['intimacy_index'] ?? 0;
    final intimacyLevel = _data['intimacy_level'] ?? 1;

    return Scaffold(
      backgroundColor: const Color(0xFFF6F7FB),
      body: Column(
        children: [
          // Top Luxury Golden Palace Header (matching Screenshots 2, 3, 4)
          Container(
            width: double.infinity,
            padding: EdgeInsets.only(top: MediaQuery.of(context).padding.top + 8, bottom: 26),
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [Color(0xFFC88228), Color(0xFFE7B669), Color(0xFFF6DFB0)],
              ),
            ),
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  child: Row(
                    children: [
                      IconButton(
                        icon: const Icon(Icons.arrow_back_ios_new_rounded, color: Colors.white, size: 20),
                        onPressed: () => Navigator.pop(context),
                      ),
                      const Expanded(
                        child: Text(
                          'Intimate Space',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w800),
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.help_outline_rounded, color: Colors.white, size: 22),
                        onPressed: () {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(content: Text('Send gifts, chat, and video call together to increase your Intimacy Index!')),
                          );
                        },
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),

                // Two Circular Avatars + Center Versus/Heart Media
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    GestureDetector(
                      onTap: () => _openUserProfile(host),
                      child: Column(
                        children: [
                          Container(
                            width: 74,
                            height: 74,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              border: Border.all(color: Colors.white, width: 2.5),
                              boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.25), blurRadius: 12)],
                            ),
                            clipBehavior: Clip.antiAlias,
                            child: hostAvatar.isNotEmpty
                                ? CachedImageLoader(imageUrl: hostAvatar, fit: BoxFit.cover)
                                : const Icon(Icons.person, color: Colors.white, size: 36),
                          ),
                          const SizedBox(height: 6),
                          Text(hostName, style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w800)),
                        ],
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 22),
                      child: _buildCenterBadge(),
                    ),
                    GestureDetector(
                      onTap: () => _openUserProfile(friend),
                      child: Column(
                        children: [
                          Container(
                            width: 74,
                            height: 74,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              border: Border.all(color: Colors.white, width: 2.5),
                              boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.25), blurRadius: 12)],
                            ),
                            clipBehavior: Clip.antiAlias,
                            child: friendAvatar.isNotEmpty
                                ? CachedImageLoader(imageUrl: friendAvatar, fit: BoxFit.cover)
                                : const Icon(Icons.person, color: Colors.white, size: 36),
                          ),
                          const SizedBox(height: 6),
                          Text(friendName, style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w800)),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),

                // Intimacy Index Golden Pill
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(colors: [Color(0xFFD97706), Color(0xFFF59E0B)]),
                    borderRadius: BorderRadius.circular(20),
                    boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.18), blurRadius: 8)],
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                        decoration: BoxDecoration(
                          color: const Color(0xFF6D28D9),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text('Lv.$intimacyLevel', style: const TextStyle(color: Colors.white, fontSize: 10.5, fontWeight: FontWeight.w900)),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        'Intimacy Index  $intimacyIndex',
                        style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w900),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),

          // Lower White Sheet with Floral Days Ribbon + 3 Tabs (Gift Wall | Active Events | Contact)
          Expanded(
            child: Transform.translate(
              offset: const Offset(0, -14),
              child: Container(
                width: double.infinity,
                decoration: const BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
                ),
                child: Column(
                  children: [
                    // Days Together Parchment Banner
                    Container(
                      margin: const EdgeInsets.fromLTRB(16, 14, 16, 12),
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(colors: [Color(0xFFFFF8E1), Color(0xFFFFECB3)]),
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: const Color(0xFFF59E0B).withValues(alpha: 0.45)),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const Text('💌', style: TextStyle(fontSize: 22)),
                          const SizedBox(width: 10),
                          Text(
                            'Be a $relType for ',
                            style: const TextStyle(color: Color(0xFF4B3B2B), fontSize: 14, fontWeight: FontWeight.w700),
                          ),
                          Text(
                            '$days',
                            style: const TextStyle(color: Color(0xFFEC4899), fontSize: 20, fontWeight: FontWeight.w900),
                          ),
                          const Text(
                            ' days',
                            style: TextStyle(color: Color(0xFF4B3B2B), fontSize: 14, fontWeight: FontWeight.w700),
                          ),
                        ],
                      ),
                    ),

                    // 3 Tabs: Gift Wall | Active Events | Contact
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                      children: [
                        _tabButton('Gift Wall', 0),
                        _tabButton('Active Events', 1),
                        _tabButton('Contact', 2),
                      ],
                    ),
                    const Divider(height: 1, color: Color(0xFFEEEEEE)),

                    Expanded(
                      child: _loading
                          ? const Center(child: CircularProgressIndicator(color: Color(0xFFF59E0B)))
                          : _selectedTab == 2
                              ? _buildContactTab(contact)
                              : _selectedTab == 1
                                  ? _buildActiveEventsTab(events)
                                  : _buildGiftWallTab(giftWall),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _tabButton(String label, int idx) {
    final active = _selectedTab == idx;
    return GestureDetector(
      onTap: () => setState(() => _selectedTab = idx),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 12),
        child: Column(
          children: [
            Text(
              label,
              style: TextStyle(
                color: active ? const Color(0xFF1F2937) : const Color(0xFF9CA3AF),
                fontSize: 14,
                fontWeight: active ? FontWeight.w900 : FontWeight.w600,
              ),
            ),
            const SizedBox(height: 4),
            Container(
              width: 24,
              height: 3,
              decoration: BoxDecoration(
                color: active ? const Color(0xFF4F46E5) : Colors.transparent,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildContactTab(Map<String, dynamic> contact) {
    final msgs = contact['message_count'] ?? 0;
    final mins = contact['video_minutes'] ?? 0;
    final gifts = contact['gift_count'] ?? 0;

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const Text('*Data updated in real time', style: TextStyle(color: Color(0xFF9CA3AF), fontSize: 11.5)),
        const SizedBox(height: 12),
        _contactRow(Icons.chat_bubble_rounded, const Color(0xFF3B82F6), 'Message Contact', '$msgs times'),
        const SizedBox(height: 10),
        _contactRow(Icons.videocam_rounded, const Color(0xFF8B5CF6), 'Video Contact', '$mins minute'),
        const SizedBox(height: 10),
        _contactRow(Icons.card_giftcard_rounded, const Color(0xFFF59E0B), 'Gift Time', '$gifts gifts'),
      ],
    );
  }

  Widget _contactRow(IconData icon, Color color, String title, String value) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
      decoration: BoxDecoration(
        color: const Color(0xFFF3F4F8),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(color: color.withValues(alpha: 0.15), shape: BoxShape.circle),
            child: Icon(icon, color: color, size: 20),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Text(title, style: const TextStyle(color: Color(0xFF1F2937), fontSize: 14.5, fontWeight: FontWeight.w700)),
          ),
          Text(value, style: TextStyle(color: color, fontSize: 14, fontWeight: FontWeight.w800)),
        ],
      ),
    );
  }

  Widget _buildActiveEventsTab(List events) {
    if (events.isEmpty) {
      return const Center(
        child: Text('No active events recorded yet', style: TextStyle(color: Color(0xFF9CA3AF), fontSize: 13)),
      );
    }
    return ListView.separated(
      padding: const EdgeInsets.all(16),
      itemCount: events.length,
      separatorBuilder: (_, __) => const SizedBox(height: 10),
      itemBuilder: (ctx, i) {
        final ev = events[i] as Map;
        return Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: const Color(0xFFF8F9FC),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: const Color(0xFFE5E7EB)),
          ),
          child: Row(
            children: [
              const Text('✨', style: TextStyle(fontSize: 22)),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(ev['title']?.toString() ?? 'Event', style: const TextStyle(color: Color(0xFF111827), fontWeight: FontWeight.w800, fontSize: 14)),
                    const SizedBox(height: 2),
                    Text(ev['subtitle']?.toString() ?? '', style: const TextStyle(color: Color(0xFF6B7280), fontSize: 12)),
                  ],
                ),
              ),
              Text(ev['created_at']?.toString() ?? '', style: const TextStyle(color: Color(0xFF9CA3AF), fontSize: 11)),
            ],
          ),
        );
      },
    );
  }

  Widget _buildGiftWallTab(List giftWall) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text(
          'Gifts Collected: ${giftWall.length}',
          style: const TextStyle(color: Color(0xFF374151), fontSize: 13.5, fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 12),
        if (giftWall.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 48),
            child: Center(
              child: Text('No gifts recorded yet', style: TextStyle(color: Color(0xFF9CA3AF), fontSize: 13)),
            ),
          )
        else
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 4,
              childAspectRatio: 0.78,
              crossAxisSpacing: 8,
              mainAxisSpacing: 8,
            ),
            itemCount: giftWall.length,
            itemBuilder: (ctx, i) {
              final g = giftWall[i] as Map;
              final icon = g['icon_url']?.toString() ?? '';
              return Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: const Color(0xFFF3F6FC),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: const Color(0xFFE2E8F0)),
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    if (icon.isNotEmpty)
                      CachedImageLoader(imageUrl: icon, width: 38, height: 38, fit: BoxFit.contain)
                    else
                      const Text('🎁', style: TextStyle(fontSize: 28)),
                    const SizedBox(height: 4),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
                      decoration: BoxDecoration(color: const Color(0xFF3B82F6), borderRadius: BorderRadius.circular(8)),
                      child: Text('💎 ${g['unit_coins']}', style: const TextStyle(color: Colors.white, fontSize: 9.5, fontWeight: FontWeight.bold)),
                    ),
                    const SizedBox(height: 2),
                    Text('×${g['total_qty']}', style: const TextStyle(color: Color(0xFF374151), fontSize: 11, fontWeight: FontWeight.w800)),
                  ],
                ),
              );
            },
          ),
      ],
    );
  }
}
