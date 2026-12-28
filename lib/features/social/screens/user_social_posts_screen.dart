import 'package:flutter/material.dart';
import '../../../core/services/platform_engagement_api_service.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/cached_image_loader.dart';
import '../widgets/short_video_player_mobile.dart'
    if (dart.library.html) '../widgets/short_video_player_web.dart';

/// Shows a user's uploaded Photos & Videos in a 2-column side-by-side Grid
/// OR a Facebook-style List view. Owners can view, edit caption, and delete items.
class UserSocialPostsScreen extends StatefulWidget {
  final int userId;
  final String userName;
  final String avatarUrl;
  final String country;
  final String countryFlag;

  const UserSocialPostsScreen({
    super.key,
    required this.userId,
    required this.userName,
    this.avatarUrl = '',
    this.country = 'Bangladesh',
    this.countryFlag = '🇧🇩',
  });

  @override
  State<UserSocialPostsScreen> createState() => _UserSocialPostsScreenState();
}

class _UserSocialPostsScreenState extends State<UserSocialPostsScreen> {
  bool _loading = true;
  bool _isGridView = true; // Default: 2-column side-by-side Grid
  bool _didModify = false;
  String _filter = 'all'; // all | post | short
  List<Map<String, dynamic>> _posts = [];
  List<Map<String, dynamic>> _shorts = [];

  @override
  void initState() {
    super.initState();
    _loadUserMedia();
  }

  Future<void> _loadUserMedia() async {
    setState(() => _loading = true);
    final res = await Future.wait([
      PlatformEngagementApiService.getSocialFeed(type: 'post', userId: widget.userId),
      PlatformEngagementApiService.getSocialFeed(type: 'short', userId: widget.userId),
    ]);
    if (!mounted) return;
    setState(() {
      _posts = res[0];
      _shorts = res[1];
      _loading = false;
    });
  }

  List<Map<String, dynamic>> get _filteredItems {
    if (_filter == 'post') return _posts;
    if (_filter == 'short') return _shorts;
    final merged = <Map<String, dynamic>>[..._posts, ..._shorts];
    merged.sort((a, b) {
      final da = DateTime.tryParse('${a['created_at'] ?? ''}') ?? DateTime.fromMillisecondsSinceEpoch(0);
      final db = DateTime.tryParse('${b['created_at'] ?? ''}') ?? DateTime.fromMillisecondsSinceEpoch(0);
      return db.compareTo(da);
    });
    return merged;
  }

  Future<void> _editPost(Map<String, dynamic> item) async {
    if (item['is_owner'] != true) return;
    final postId = int.tryParse('${item['id']}') ?? 0;
    if (postId <= 0) return;

    final ctrl = TextEditingController(text: item['caption']?.toString() ?? '');
    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF1B1633),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: const Text('✏️ Edit Caption', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800)),
        content: TextField(
          controller: ctrl,
          style: const TextStyle(color: Colors.white),
          maxLines: 4,
          decoration: InputDecoration(
            hintText: 'Write a new caption...',
            hintStyle: const TextStyle(color: Colors.white54),
            filled: true,
            fillColor: Colors.white.withValues(alpha: 0.06),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel', style: TextStyle(color: Colors.white60)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: AppColors.neonPink, foregroundColor: Colors.white),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Save Changes', style: TextStyle(fontWeight: FontWeight.w800)),
          ),
        ],
      ),
    );

    if (saved != true) return;
    final ok = await PlatformEngagementApiService.updateSocialPost(postId, ctrl.text.trim());
    if (!mounted) return;
    if (ok) {
      setState(() {
        item['caption'] = ctrl.text.trim();
        _didModify = true;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Updated successfully!'), backgroundColor: Color(0xFF10B981)),
      );
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not update post'), backgroundColor: Colors.redAccent),
      );
    }
  }

  Future<void> _deletePost(Map<String, dynamic> item) async {
    if (item['is_owner'] != true) return;
    final postId = int.tryParse('${item['id']}') ?? 0;
    if (postId <= 0) return;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF1B1633),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: const Text('🗑️ Delete?', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800)),
        content: const Text(
          'Are you sure you want to permanently delete this item?',
          style: TextStyle(color: Colors.white70),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel', style: TextStyle(color: Colors.white60)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.redAccent, foregroundColor: Colors.white),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Delete', style: TextStyle(fontWeight: FontWeight.w800)),
          ),
        ],
      ),
    );

    if (confirmed != true) return;
    final ok = await PlatformEngagementApiService.deleteSocialPost(postId);
    if (!mounted) return;
    if (ok) {
      setState(() {
        _posts.removeWhere((p) => int.tryParse('${p['id']}') == postId);
        _shorts.removeWhere((p) => int.tryParse('${p['id']}') == postId);
        _didModify = true;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Deleted successfully'), backgroundColor: Color(0xFF10B981)),
      );
    }
  }

  void _openFullMediaViewer(Map<String, dynamic> item) {
    final isShort = item['type'] == 'short';
    final mediaUrl = CachedImageLoader.normalize(item['media_url']?.toString() ?? '');
    final isOwner = item['is_owner'] == true;
    final caption = item['caption']?.toString() ?? '';

    showDialog(
      context: context,
      builder: (ctx) => Dialog.fullscreen(
        backgroundColor: Colors.black,
        child: Stack(
          fit: StackFit.expand,
          children: [
            Center(
              child: isShort && mediaUrl.isNotEmpty
                  ? buildShortVideoPlayer(mediaUrl)
                  : (mediaUrl.isNotEmpty
                      ? InteractiveViewer(
                          child: CachedImageLoader(imageUrl: mediaUrl, fit: BoxFit.contain),
                        )
                      : const Icon(Icons.broken_image_outlined, color: Colors.white38, size: 64)),
            ),
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              child: SafeArea(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                  child: Row(
                    children: [
                      IconButton(
                        icon: const Icon(Icons.arrow_back_ios_new_rounded, color: Colors.white),
                        onPressed: () => Navigator.pop(ctx),
                      ),
                      Expanded(
                        child: Text(
                          widget.userName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 16),
                        ),
                      ),
                      if (isOwner) ...[
                        IconButton(
                          tooltip: 'Edit',
                          icon: const Icon(Icons.edit_rounded, color: Colors.amberAccent),
                          onPressed: () {
                            Navigator.pop(ctx);
                            _editPost(item);
                          },
                        ),
                        IconButton(
                          tooltip: 'Delete',
                          icon: const Icon(Icons.delete_outline_rounded, color: Colors.redAccent),
                          onPressed: () {
                            Navigator.pop(ctx);
                            _deletePost(item);
                          },
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
            if (caption.isNotEmpty)
              Positioned(
                left: 16,
                right: 16,
                bottom: 24,
                child: Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.62),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Text(caption, style: const TextStyle(color: Colors.white, fontSize: 14)),
                ),
              ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final items = _filteredItems;

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) Navigator.pop(context, _didModify);
      },
      child: Scaffold(
        backgroundColor: const Color(0xFF0B0816),
        appBar: AppBar(
          backgroundColor: const Color(0xFF170E28),
          elevation: 0,
          leading: IconButton(
            icon: const Icon(Icons.arrow_back_ios_new_rounded, color: Colors.white),
            onPressed: () => Navigator.pop(context, _didModify),
          ),
          title: Text(
            widget.userName,
            style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 17),
          ),
          actions: [
            IconButton(
              tooltip: _isGridView ? 'Facebook List View' : '2-Column Grid View',
              icon: Icon(
                _isGridView ? Icons.view_agenda_rounded : Icons.grid_view_rounded,
                color: Colors.white,
              ),
              onPressed: () => setState(() => _isGridView = !_isGridView),
            ),
          ],
        ),
        body: RefreshIndicator(
          onRefresh: _loadUserMedia,
          child: Column(
            children: [
              // Creator Profile Summary Header
              Container(
                width: double.infinity,
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 14),
                decoration: const BoxDecoration(
                  gradient: LinearGradient(
                    colors: [Color(0xFF1D1036), Color(0xFF0E091B)],
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                  ),
                  border: Border(bottom: BorderSide(color: Colors.white10)),
                ),
                child: Column(
                  children: [
                    Row(
                      children: [
                        Container(
                          width: 66,
                          height: 66,
                          padding: const EdgeInsets.all(2),
                          decoration: const BoxDecoration(
                            shape: BoxShape.circle,
                            gradient: LinearGradient(colors: [Color(0xFFEC4899), Color(0xFF8B5CF6)]),
                          ),
                          child: ClipOval(
                            child: CachedImageLoader(
                              imageUrl: widget.avatarUrl,
                              width: 62,
                              height: 62,
                              fit: BoxFit.cover,
                            ),
                          ),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                widget.userName,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w800),
                              ),
                              const SizedBox(height: 3),
                              Text(
                                '${widget.countryFlag} ${widget.country}',
                                style: const TextStyle(color: Colors.white70, fontSize: 12.5),
                              ),
                              const SizedBox(height: 8),
                              Row(
                                children: [
                                  _statPill('🖼️ ${_posts.length} Photos'),
                                  const SizedBox(width: 8),
                                  _statPill('🎬 ${_shorts.length} Videos'),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    // Filter Chips + Grid / List toggle pills
                    Row(
                      children: [
                        _filterChip('all', 'All (${_posts.length + _shorts.length})'),
                        const SizedBox(width: 8),
                        _filterChip('post', 'Photos'),
                        const SizedBox(width: 8),
                        _filterChip('short', 'Videos'),
                        const Spacer(),
                        Container(
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.07),
                            borderRadius: BorderRadius.circular(18),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              _viewToggleBtn(Icons.grid_view_rounded, _isGridView, () => setState(() => _isGridView = true)),
                              _viewToggleBtn(Icons.view_agenda_rounded, !_isGridView, () => setState(() => _isGridView = false)),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),

              // Posts / Videos Body
              Expanded(
                child: _loading
                    ? const Center(child: CircularProgressIndicator(color: AppColors.neonPink))
                    : items.isEmpty
                        ? Center(
                            child: Text(
                              'No ${_filter == 'post' ? 'photos' : _filter == 'short' ? 'videos' : 'uploads'} yet.',
                              style: const TextStyle(color: Colors.white54, fontSize: 14),
                            ),
                          )
                        : _isGridView
                            ? _buildTwoColumnGrid(items)
                            : _buildFacebookList(items),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _statPill(String text) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(text, style: const TextStyle(color: Colors.white, fontSize: 11.5, fontWeight: FontWeight.w600)),
    );
  }

  Widget _filterChip(String key, String label) {
    final active = _filter == key;
    return GestureDetector(
      onTap: () => setState(() => _filter = key),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: active ? AppColors.neonPink : Colors.white.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(18),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: active ? Colors.white : Colors.white70,
            fontSize: 12,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
    );
  }

  Widget _viewToggleBtn(IconData icon, bool active, VoidCallback onTap) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: active ? const Color(0xFF7C3AED) : Colors.transparent,
          borderRadius: BorderRadius.circular(18),
        ),
        child: Icon(icon, color: active ? Colors.white : Colors.white54, size: 17),
      ),
    );
  }

  /// 2-Column Side-by-Side Grid View ("দুইটা করে শো করবে, একটার পাশে একটা")
  Widget _buildTwoColumnGrid(List<Map<String, dynamic>> items) {
    return GridView.builder(
      padding: const EdgeInsets.all(10),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 2,
        crossAxisSpacing: 8,
        mainAxisSpacing: 8,
        childAspectRatio: 0.78,
      ),
      itemCount: items.length,
      itemBuilder: (context, idx) {
        final item = items[idx];
        final isShort = item['type'] == 'short';
        final mediaUrl = CachedImageLoader.normalize(item['media_url']?.toString() ?? '');
        final thumbUrl = CachedImageLoader.normalize(item['thumbnail_url']?.toString() ?? '');
        final displayThumb = thumbUrl.isNotEmpty ? thumbUrl : mediaUrl;
        final isOwner = item['is_owner'] == true;
        final caption = item['caption']?.toString() ?? '';

        return GestureDetector(
          onTap: () => _openFullMediaViewer(item),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(14),
            child: Stack(
              fit: StackFit.expand,
              children: [
                if (isShort && thumbUrl.isEmpty && mediaUrl.isNotEmpty)
                  Container(
                    color: const Color(0xFF1A102F),
                    child: const Center(
                      child: Icon(Icons.play_circle_fill_rounded, color: Colors.white70, size: 48),
                    ),
                  )
                else
                  CachedImageLoader(imageUrl: displayThumb, fit: BoxFit.cover),

                // Gradient overlay at bottom
                Container(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [Colors.transparent, Colors.transparent, Colors.black.withValues(alpha: 0.8)],
                    ),
                  ),
                ),

                // Video badge
                if (isShort)
                  Positioned(
                    top: 8,
                    left: 8,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.65),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.play_arrow_rounded, color: Colors.white, size: 14),
                          Text('Video', style: TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.bold)),
                        ],
                      ),
                    ),
                  ),

                // Owner Edit / Delete menu
                if (isOwner)
                  Positioned(
                    top: 4,
                    right: 4,
                    child: Container(
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.55),
                        shape: BoxShape.circle,
                      ),
                      child: PopupMenuButton<String>(
                        icon: const Icon(Icons.more_vert_rounded, color: Colors.white, size: 18),
                        color: const Color(0xFF1F163D),
                        padding: EdgeInsets.zero,
                        onSelected: (val) {
                          if (val == 'edit') _editPost(item);
                          if (val == 'delete') _deletePost(item);
                        },
                        itemBuilder: (_) => const [
                          PopupMenuItem(value: 'edit', child: Text('Edit', style: TextStyle(color: Colors.white))),
                          PopupMenuItem(value: 'delete', child: Text('Delete', style: TextStyle(color: Colors.redAccent))),
                        ],
                      ),
                    ),
                  ),

                // Bottom caption & likes
                Positioned(
                  left: 8,
                  right: 8,
                  bottom: 8,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (caption.isNotEmpty)
                        Text(
                          caption,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(color: Colors.white, fontSize: 11.5, fontWeight: FontWeight.w600),
                        ),
                      const SizedBox(height: 3),
                      Row(
                        children: [
                          const Icon(Icons.favorite_rounded, color: Color(0xFFF43F5E), size: 12),
                          const SizedBox(width: 3),
                          Text('${item['likes_count'] ?? 0}', style: const TextStyle(color: Colors.white70, fontSize: 11)),
                          const SizedBox(width: 10),
                          const Icon(Icons.chat_bubble_rounded, color: Colors.white70, size: 11),
                          const SizedBox(width: 3),
                          Text('${item['comments_count'] ?? 0}', style: const TextStyle(color: Colors.white70, fontSize: 11)),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  /// Facebook-style Full Card List View ("ফেসবুকের মতো")
  Widget _buildFacebookList(List<Map<String, dynamic>> items) {
    return ListView.builder(
      padding: const EdgeInsets.all(12),
      itemCount: items.length,
      itemBuilder: (context, idx) {
        final item = items[idx];
        final isShort = item['type'] == 'short';
        final mediaUrl = CachedImageLoader.normalize(item['media_url']?.toString() ?? '');
        final isOwner = item['is_owner'] == true;
        final caption = item['caption']?.toString() ?? '';

        return Container(
          margin: const EdgeInsets.only(bottom: 14),
          decoration: BoxDecoration(
            color: const Color(0xFF17112B),
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: Colors.white10),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Post Header
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 10, 6, 8),
                child: Row(
                  children: [
                    ClipOval(
                      child: CachedImageLoader(imageUrl: widget.avatarUrl, width: 40, height: 40, fit: BoxFit.cover),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(widget.userName, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 14.5)),
                          Text('${widget.countryFlag} ${widget.country}', style: const TextStyle(color: Colors.white60, fontSize: 11.5)),
                        ],
                      ),
                    ),
                    if (isOwner) ...[
                      IconButton(
                        tooltip: 'Edit',
                        icon: const Icon(Icons.edit_rounded, color: Colors.amberAccent, size: 20),
                        onPressed: () => _editPost(item),
                      ),
                      IconButton(
                        tooltip: 'Delete',
                        icon: const Icon(Icons.delete_outline_rounded, color: Colors.redAccent, size: 20),
                        onPressed: () => _deletePost(item),
                      ),
                    ],
                  ],
                ),
              ),
              if (caption.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.fromLTRB(14, 0, 14, 8),
                  child: Text(caption, style: const TextStyle(color: Colors.white, fontSize: 14)),
                ),
              if (mediaUrl.isNotEmpty)
                GestureDetector(
                  onTap: () => _openFullMediaViewer(item),
                  child: SizedBox(
                    width: double.infinity,
                    height: isShort ? 360 : 280,
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(10),
                      child: isShort
                          ? buildShortVideoPlayer(mediaUrl)
                          : CachedImageLoader(imageUrl: mediaUrl, fit: BoxFit.cover),
                    ),
                  ),
                ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                child: Row(
                  children: [
                    const Icon(Icons.favorite_rounded, color: Color(0xFFF43F5E), size: 17),
                    const SizedBox(width: 5),
                    Text('${item['likes_count'] ?? 0}', style: const TextStyle(color: Colors.white70, fontSize: 12.5)),
                    const SizedBox(width: 18),
                    const Icon(Icons.chat_bubble_outline_rounded, color: Colors.white70, size: 16),
                    const SizedBox(width: 5),
                    Text('${item['comments_count'] ?? 0}', style: const TextStyle(color: Colors.white70, fontSize: 12.5)),
                    const Spacer(),
                    Text(
                      isShort ? 'Video' : 'Photo',
                      style: const TextStyle(color: Color(0xFFA78BFA), fontSize: 11.5, fontWeight: FontWeight.w700),
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
