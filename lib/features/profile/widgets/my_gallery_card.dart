import 'dart:async';
import 'package:flutter/material.dart';
import '../../../core/services/live_sync_service.dart';
import '../../../core/widgets/cached_image_loader.dart';
import '../../../core/widgets/gift_player_bridge.dart';
import '../../../core/widgets/animated_video_frame_mobile.dart'
    if (dart.library.html) '../../../core/widgets/animated_video_frame_web.dart';
import '../../rank/screens/svip_points_shop_screen.dart';
import '../../rank/services/rank_leaderboard_service.dart';
import 'folder_tab_card.dart';

/// User Profile "Gallery" Card (placed directly below Gifts Received on MeScreen).
/// Displays all purchased / gifted SVIP & Shop items with Use on Profile (Equip) & Gift to Friend actions,
/// synced in real time via LiveSyncService without reload.
class MyGalleryCard extends StatefulWidget {
  final String? bgImageUrl;
  const MyGalleryCard({super.key, this.bgImageUrl});

  @override
  State<MyGalleryCard> createState() => _MyGalleryCardState();
}

class _MyGalleryCardState extends State<MyGalleryCard> {
  List<Map<String, dynamic>> _items = [];
  bool _loading = true;
  String? _galleryBgUrl;
  String? _galleryIconUrl;
  StreamSubscription<LiveSyncEvent>? _syncSub;

  @override
  void initState() {
    super.initState();
    _loadGallery();
    _loadCardAssets();
    _syncSub = LiveSyncService.instance.onDomains(
      {'svip', 'gifts', 'vip_cards', 'bag_items', 'profile_ui', 'hosts', 'global'},
      () {
        if (mounted) {
          _loadGallery();
          _loadCardAssets();
        }
      },
      onUserChange: true,
    );
  }

  Future<void> _loadCardAssets() async {
    try {
      final bgs = await RankLeaderboardService.fetchHostProfileBackgrounds();
      if (!mounted) return;
      setState(() {
        _galleryBgUrl = bgs['gallery_bg'];
        _galleryIconUrl = bgs['gallery_icon'];
      });
    } catch (_) {}
  }

  @override
  void dispose() {
    _syncSub?.cancel();
    super.dispose();
  }

  Future<void> _loadGallery() async {
    final list = await RankLeaderboardService.fetchSvipGallery();
    if (!mounted) return;
    setState(() {
      _items = list;
      _loading = false;
    });
  }

  bool _isVideoUrl(String? url) {
    if (url == null || url.isEmpty) return false;
    final lower = url.toLowerCase();
    return lower.contains('.mp4') || lower.contains('.webm') || lower.contains('.mov') || lower.contains('.m4v');
  }

  Widget _buildMedia(Map<String, dynamic> item, {double size = 56}) {
    final raw = item['media_url']?.toString() ?? '';
    final clean = raw.isNotEmpty ? CachedImageLoader.normalize(raw) : '';
    final isVideo = item['media_type'] == 'video' || _isVideoUrl(clean);

    if (clean.isNotEmpty && isVideo) {
      return SizedBox(
        width: size,
        height: size,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(12),
          child: buildAnimatedVideoFrameOverlay(clean, size: size, scale: 1.06),
        ),
      );
    }
    if (clean.isNotEmpty && isGiftPlayerFormat(clean)) {
      return SizedBox(
        width: size,
        height: size,
        child: buildGiftPlayerAssetView(clean, width: size, height: size, loops: 0),
      );
    }
    if (clean.isNotEmpty) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: CachedImageLoader(imageUrl: clean, width: size, height: size, fit: BoxFit.contain),
      );
    }
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: const Color(0xFF2D1B4E),
        borderRadius: BorderRadius.circular(12),
      ),
      child: const Icon(Icons.auto_awesome_rounded, color: Color(0xFFFFD54F), size: 28),
    );
  }

  Future<void> _handleEquip(Map<String, dynamic> item) async {
    final id = int.tryParse('${item['id']}') ?? 0;
    if (id <= 0) return;
    final res = await RankLeaderboardService.equipSvipGalleryItem(id);
    if (!mounted) return;
    final ok = res['status'] == true || res['success'] == true;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(res['message']?.toString() ?? (ok ? 'Profile updated!' : 'Failed to equip')),
        backgroundColor: ok ? const Color(0xFF10B981) : Colors.redAccent,
      ),
    );
    if (ok) _loadGallery();
  }

  Future<void> _handleGift(Map<String, dynamic> item) async {
    final id = int.tryParse('${item['id']}') ?? 0;
    if (id <= 0) return;
    final ctrl = TextEditingController();
    final recipient = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF1A0D3D),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: const BorderSide(color: Color(0xFFFFCA28)),
        ),
        title: Text(
          '🎁 Gift "${item['title']}"',
          style: const TextStyle(color: Color(0xFFFFD54F), fontSize: 16, fontWeight: FontWeight.w800),
        ),
        content: TextField(
          controller: ctrl,
          style: const TextStyle(color: Colors.white),
          decoration: InputDecoration(
            labelText: 'Recipient Account ID',
            labelStyle: const TextStyle(color: Colors.white70, fontSize: 13),
            hintText: 'e.g. 84150372',
            hintStyle: const TextStyle(color: Colors.white38),
            filled: true,
            fillColor: Colors.white.withValues(alpha: 0.08),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel', style: TextStyle(color: Colors.white60)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFFFFCA28), foregroundColor: Colors.black),
            onPressed: () => Navigator.pop(ctx, ctrl.text.trim()),
            child: const Text('Send Gift', style: TextStyle(fontWeight: FontWeight.w900)),
          ),
        ],
      ),
    );

    if (recipient == null || recipient.isEmpty || !mounted) return;
    final res = await RankLeaderboardService.giftSvipGalleryItem(id, recipient);
    if (!mounted) return;
    final ok = res['status'] == true || res['success'] == true;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(res['message']?.toString() ?? (ok ? 'Gifted!' : 'Could not gift item')),
        backgroundColor: ok ? const Color(0xFF10B981) : Colors.redAccent,
      ),
    );
    if (ok) _loadGallery();
  }

  void _openItemActions(Map<String, dynamic> item) {
    final bool isEquipped = item['is_equipped'] == true;
    final bool canGift = item['can_gift'] == true;
    final int id = int.tryParse('${item['id']}') ?? 0;

    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF170B33),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              _buildMedia(item, size: 84),
              const SizedBox(height: 12),
              Text(
                item['title']?.toString() ?? 'Gallery Item',
                style: const TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.w900),
              ),
              if (item['gifted_from_name'] != null)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(
                    'Gifted by ${item['gifted_from_name']}',
                    style: const TextStyle(color: Color(0xFFFFD54F), fontSize: 12),
                  ),
                ),
              const SizedBox(height: 18),
              if (id > 0)
                Row(
                  children: [
                    Expanded(
                      child: ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: isEquipped ? const Color(0xFF334155) : const Color(0xFF10B981),
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                        ),
                        onPressed: () {
                          Navigator.pop(ctx);
                          _handleEquip(item);
                        },
                        icon: Icon(isEquipped ? Icons.check_circle_outline : Icons.person_pin_rounded, size: 18),
                        label: Text(
                          isEquipped ? 'Unequip' : 'Use on Profile',
                          style: const TextStyle(fontWeight: FontWeight.w800),
                        ),
                      ),
                    ),
                    if (canGift) ...[
                      const SizedBox(width: 12),
                      Expanded(
                        child: ElevatedButton.icon(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFFFFCA28),
                            foregroundColor: Colors.black,
                            padding: const EdgeInsets.symmetric(vertical: 12),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                          ),
                          onPressed: () {
                            Navigator.pop(ctx);
                            _handleGift(item);
                          },
                          icon: const Icon(Icons.card_giftcard_rounded, size: 18),
                          label: const Text('Gift Friend', style: TextStyle(fontWeight: FontWeight.w900)),
                        ),
                      ),
                    ],
                  ],
                )
              else
                const Text(
                  'Active SVIP Membership Badge — Automatically displayed on your profile!',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Color(0xFF4ADE80), fontSize: 12.5, fontWeight: FontWeight.w600),
                ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final effectiveBgUrl = (_galleryBgUrl != null && _galleryBgUrl!.isNotEmpty)
        ? _galleryBgUrl
        : widget.bgImageUrl;

    return FolderTabShowcaseCard(
      gradientColors: const [Color(0xFF45276B), Color(0xFF2B1847)],
      innerTrayColor: const Color(0xFF1A1426).withValues(alpha: 0.90),
      bgImageUrl: effectiveBgUrl,
      topRightIconUrl: _galleryIconUrl,
      fallbackTopRightIcon: const Text('👑', style: TextStyle(fontSize: 42)),
      headerTitle: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Text(
            'Gallery',
            style: TextStyle(
              color: Color(0xFFE9D5FF),
              fontSize: 15,
              fontWeight: FontWeight.w900,
            ),
          ),
          const SizedBox(width: 6),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
            decoration: BoxDecoration(
              color: const Color(0xFFFFCA28).withValues(alpha: 0.22),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Text(
              '${_items.length}',
              style: const TextStyle(color: Color(0xFFFFD54F), fontSize: 11, fontWeight: FontWeight.w800),
            ),
          ),
          const SizedBox(width: 8),
          GestureDetector(
            onTap: () async {
              await Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const SvipPointsShopScreen()),
              );
              if (mounted) _loadGallery();
            },
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2.5),
              decoration: BoxDecoration(
                gradient: const LinearGradient(colors: [Color(0xFFFFCA28), Color(0xFFF59E0B)]),
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.collections_rounded, color: Colors.black, size: 11),
                  SizedBox(width: 3),
                  Text(
                    'Shop',
                    style: TextStyle(color: Colors.black, fontSize: 10, fontWeight: FontWeight.w900),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
      child: _loading
          ? const SizedBox(
              height: 82,
              child: Center(child: CircularProgressIndicator(color: Color(0xFFFFCA28), strokeWidth: 2)),
            )
          : _items.isEmpty
              ? GestureDetector(
                  onTap: () async {
                    await Navigator.push(
                      context,
                      MaterialPageRoute(builder: (_) => const SvipPointsShopScreen()),
                    );
                    if (mounted) _loadGallery();
                  },
                  child: const SizedBox(
                    width: double.infinity,
                    height: 84,
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.collections_bookmark_rounded, color: Colors.white38, size: 28),
                        SizedBox(height: 6),
                        Text(
                          'No gallery items yet',
                          style: TextStyle(color: Colors.white54, fontSize: 12.5, fontWeight: FontWeight.w600),
                        ),
                        SizedBox(height: 2),
                        Text(
                          'Tap to buy SVIP Props, Frames & Gifts',
                          style: TextStyle(color: Color(0xFFFFD54F), fontSize: 11),
                        ),
                      ],
                    ),
                  ),
                )
              : SizedBox(
                  height: 112,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    itemCount: _items.length,
                    separatorBuilder: (_, __) => const SizedBox(width: 10),
                    itemBuilder: (ctx, i) {
                      final item = _items[i];
                      final equipped = item['is_equipped'] == true;
                      return GestureDetector(
                        onTap: () => _openItemActions(item),
                        child: Container(
                          width: 96,
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color: Colors.black.withValues(alpha: 0.38),
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(
                              color: equipped ? const Color(0xFF10B981) : const Color(0xFFFFCA28).withValues(alpha: 0.3),
                              width: equipped ? 1.5 : 1,
                            ),
                          ),
                          child: Stack(
                            children: [
                              Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Center(child: _buildMedia(item, size: 54)),
                                  const SizedBox(height: 6),
                                  Text(
                                    item['title']?.toString() ?? 'Item',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    textAlign: TextAlign.center,
                                    style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w700),
                                  ),
                                  Text(
                                    equipped ? 'Active ✓' : 'Use / Gift',
                                    style: TextStyle(
                                      color: equipped ? const Color(0xFF4ADE80) : const Color(0xFFFFD54F),
                                      fontSize: 9.5,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ],
                              ),
                              if (equipped)
                                const Positioned(
                                  top: 0,
                                  right: 0,
                                  child: Icon(Icons.check_circle_rounded, color: Color(0xFF10B981), size: 15),
                                ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ),
    );
  }
}
