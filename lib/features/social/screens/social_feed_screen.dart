import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import '../../../core/services/platform_engagement_api_service.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/cached_image_loader.dart';
import '../widgets/short_video_player_mobile.dart'
    if (dart.library.html) '../widgets/short_video_player_web.dart';
import 'user_social_posts_screen.dart';

class _FbReaction {
  final String key;
  final String emoji;
  final String label;
  final Color color;
  const _FbReaction(this.key, this.emoji, this.label, this.color);
}

const List<_FbReaction> _kFbReactions = [
  _FbReaction('like', '👍', 'Like', Color(0xFF3B82F6)),
  _FbReaction('love', '❤️', 'Love', Color(0xFFF43F5E)),
  _FbReaction('care', '🤗', 'Care', Color(0xFFF59E0B)),
  _FbReaction('haha', '😂', 'Haha', Color(0xFFFACC15)),
  _FbReaction('wow', '😮', 'Wow', Color(0xFFFBBF24)),
  _FbReaction('sad', '😢', 'Sad', Color(0xFF60A5FA)),
  _FbReaction('angry', '😡', 'Angry', Color(0xFFEF4444)),
];

class SocialFeedScreen extends StatefulWidget {
  final int initialTab; // 0 = Posts, 1 = Shorts (TikTok Reels)
  final bool autoOpenCreate;
  final bool embedded;

  const SocialFeedScreen({
    super.key,
    this.initialTab = 0,
    this.autoOpenCreate = false,
    this.embedded = false,
  });

  @override
  State<SocialFeedScreen> createState() => _SocialFeedScreenState();
}

class _SocialFeedScreenState extends State<SocialFeedScreen> with SingleTickerProviderStateMixin {
  static List<Map<String, dynamic>> _cachedPosts = [];
  static List<Map<String, dynamic>> _cachedShorts = [];

  late final TabController _tabController;
  List<Map<String, dynamic>> _posts = [];
  List<Map<String, dynamic>> _shorts = [];
  bool _loading = false;
  bool _uploading = false;
  int? _openReactionPickerPostId;
  final Set<int> _savedPostIds = {};

  @override
  void initState() {
    super.initState();
    // Instant 0ms render from in-memory SWR cache (no 4-5s loading spinner!)
    _posts = List<Map<String, dynamic>>.from(_cachedPosts);
    _shorts = List<Map<String, dynamic>>.from(_cachedShorts);
    _loading = _posts.isEmpty && _shorts.isEmpty;

    _tabController = TabController(
      length: 2,
      vsync: this,
      initialIndex: widget.initialTab.clamp(0, 1),
    );
    _tabController.addListener(() {
      if (!_tabController.indexIsChanging && mounted) {
        setState(() {});
      }
    });
    _loadFeeds();
    if (widget.autoOpenCreate) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _openCreateDialog(forceShort: widget.initialTab == 1);
      });
    }
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  _FbReaction _reactionForKey(String? key) {
    return _kFbReactions.firstWhere(
      (r) => r.key == (key ?? ''),
      orElse: () => _kFbReactions.first,
    );
  }

  Future<void> _loadFeeds() async {
    if (_posts.isEmpty && _shorts.isEmpty && mounted) {
      setState(() => _loading = true);
    }
    final res = await Future.wait([
      PlatformEngagementApiService.getSocialFeed(type: 'post'),
      PlatformEngagementApiService.getSocialFeed(type: 'short'),
    ]);
    if (!mounted) return;
    _cachedPosts = res[0];
    _cachedShorts = res[1];
    setState(() {
      _posts = res[0];
      _shorts = res[1];
      _loading = false;
    });
  }

  Future<void> _openCreateDialog({bool? forceShort}) async {
    final isShort = forceShort ?? (_tabController.index == 1);
    final picker = ImagePicker();
    final XFile? picked = isShort
        ? await picker.pickVideo(source: ImageSource.gallery, maxDuration: const Duration(seconds: 60))
        : await picker.pickImage(source: ImageSource.gallery, imageQuality: 85);
    if (picked == null || !mounted) return;

    final captionCtrl = TextEditingController();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF1B1633),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: Text(
          isShort ? '🎬 Upload Short Video' : '🖼️ Create Photo Post',
          style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Selected: ${picked.name}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: Colors.white60, fontSize: 12),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: captionCtrl,
              style: const TextStyle(color: Colors.white),
              decoration: InputDecoration(
                hintText: 'Write a caption, #hashtags...',
                hintStyle: const TextStyle(color: Colors.white54),
                filled: true,
                fillColor: Colors.white.withValues(alpha: 0.06),
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
              ),
              maxLines: 3,
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel', style: TextStyle(color: Colors.white60))),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: AppColors.neonPink, foregroundColor: Colors.white),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Publish', style: TextStyle(fontWeight: FontWeight.w800)),
          ),
        ],
      ),
    );

    if (confirmed != true) return;
    setState(() => _uploading = true);
    final result = await PlatformEngagementApiService.createSocialPost(
      type: isShort ? 'short' : 'post',
      xFile: picked,
      caption: captionCtrl.text.trim(),
    );
    if (!mounted) return;
    setState(() => _uploading = false);
    final ok = result['status'] == true || result['success'] == true;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(result['message']?.toString() ?? (ok ? 'Published!' : 'Upload failed')),
        backgroundColor: ok ? const Color(0xFF10B981) : Colors.redAccent,
      ),
    );
    if (ok) {
      _tabController.animateTo(isShort ? 1 : 0);
      _loadFeeds();
    }
  }

  /// Owner-only Edit Caption dialog
  Future<void> _editOwnPost(Map<String, dynamic> post) async {
    if (post['is_owner'] != true) return;
    final postId = int.tryParse('${post['id']}') ?? 0;
    if (postId <= 0) return;

    final ctrl = TextEditingController(text: post['caption']?.toString() ?? '');
    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF1B1633),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: const Text('✏️ Edit Post Caption', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800)),
        content: TextField(
          controller: ctrl,
          style: const TextStyle(color: Colors.white),
          maxLines: 4,
          decoration: InputDecoration(
            hintText: 'Update your caption...',
            hintStyle: const TextStyle(color: Colors.white54),
            filled: true,
            fillColor: Colors.white.withValues(alpha: 0.06),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel', style: TextStyle(color: Colors.white60))),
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
      setState(() => post['caption'] = ctrl.text.trim());
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Post updated!'), backgroundColor: Color(0xFF10B981)),
      );
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not update post'), backgroundColor: Colors.redAccent),
      );
    }
  }

  /// Owner-only Delete Post dialog
  Future<void> _deleteOwnPost(Map<String, dynamic> post) async {
    if (post['is_owner'] != true) return;
    final postId = int.tryParse('${post['id']}') ?? 0;
    if (postId <= 0) return;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF1B1633),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: const Text('🗑️ Delete Post?', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800)),
        content: const Text('Are you sure you want to permanently delete this post?', style: TextStyle(color: Colors.white70)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel', style: TextStyle(color: Colors.white60))),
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
      });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Post deleted'), backgroundColor: Color(0xFF10B981)),
      );
    }
  }

  Future<void> _showReportReasonPicker({
    required String reportType,
    required int targetId,
    int? reportedUserId,
    String? preview,
  }) async {
    final reasons = await PlatformEngagementApiService.getReportReasons();
    if (!mounted) return;
    final list = reasons.isNotEmpty
        ? reasons
        : [
            {'id': null, 'title': 'Spam or Scam'},
            {'id': null, 'title': 'Abusive Language'},
            {'id': null, 'title': 'Sexual Content'},
            {'id': null, 'title': 'Other'},
          ];
    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF15112A),
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (ctx) => ListView(
        shrinkWrap: true,
        padding: const EdgeInsets.all(16),
        children: [
          const Text('Select Report Reason', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 16)),
          const SizedBox(height: 10),
          ...list.map((r) => ListTile(
                title: Text(r['title']?.toString() ?? 'Other', style: const TextStyle(color: Colors.white)),
                trailing: const Icon(Icons.chevron_right, color: Colors.white54),
                onTap: () async {
                  Navigator.pop(ctx);
                  final reasonText = r['title']?.toString() ?? 'Other';
                  await Future.wait([
                    PlatformEngagementApiService.submitContentReport(
                      reportType: reportType,
                      reasonText: reasonText,
                      reasonId: r['id'] is int ? r['id'] as int : null,
                      reportedUserId: reportedUserId,
                      targetId: targetId,
                      targetPreview: preview,
                    ),
                    PlatformEngagementApiService.flagContent(
                      contentType: reportType,
                      contentId: targetId,
                      targetUserId: reportedUserId,
                      reason: reasonText,
                    ),
                  ]);
                  if (mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Report submitted to admin')));
                  }
                },
              )),
        ],
      ),
    );
  }

  Future<void> _openCommentsSheet(Map<String, dynamic> post) async {
    final postId = int.tryParse('${post['id']}') ?? 0;
    if (postId <= 0) return;
    final ctrl = TextEditingController();
    List<Map<String, dynamic>> comments = await PlatformEngagementApiService.getComments(postId);
    if (!mounted) return;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF15112A),
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(22))),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) => Padding(
          padding: EdgeInsets.only(
            left: 16,
            right: 16,
            top: 14,
            bottom: MediaQuery.of(ctx).viewInsets.bottom + 14,
          ),
          child: SizedBox(
            height: 400,
            child: Column(
              children: [
                Text('Comments (${comments.length})', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 16)),
                const Divider(color: Colors.white12),
                Expanded(
                  child: comments.isEmpty
                      ? const Center(child: Text('No comments yet. Be the first!', style: TextStyle(color: Colors.white54)))
                      : ListView.builder(
                          itemCount: comments.length,
                          itemBuilder: (_, idx) {
                            final c = comments[idx];
                            final u = c['user'] is Map ? c['user'] as Map : {};
                            return ListTile(
                              contentPadding: EdgeInsets.zero,
                              leading: CircleAvatar(
                                backgroundColor: Colors.purple.shade900,
                                child: Text((u['name']?.toString() ?? 'U').substring(0, 1).toUpperCase(), style: const TextStyle(color: Colors.white)),
                              ),
                              title: Text(u['name']?.toString() ?? 'User', style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w700)),
                              subtitle: Text(c['comment']?.toString() ?? '', style: const TextStyle(color: Colors.white70, fontSize: 13)),
                              trailing: IconButton(
                                icon: const Icon(Icons.flag_outlined, color: Colors.white38, size: 18),
                                onPressed: () {
                                  Navigator.pop(ctx);
                                  _showReportReasonPicker(
                                    reportType: 'comment',
                                    targetId: int.tryParse('${c['id']}') ?? 0,
                                    reportedUserId: int.tryParse('${u['id']}'),
                                    preview: c['comment']?.toString(),
                                  );
                                },
                              ),
                            );
                          },
                        ),
                ),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: ctrl,
                        style: const TextStyle(color: Colors.white),
                        decoration: InputDecoration(
                          hintText: 'Write a comment...',
                          hintStyle: const TextStyle(color: Colors.white54),
                          filled: true,
                          fillColor: Colors.white.withValues(alpha: 0.08),
                          contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(24), borderSide: BorderSide.none),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    IconButton(
                      icon: const Icon(Icons.send_rounded, color: AppColors.neonPink),
                      onPressed: () async {
                        final text = ctrl.text.trim();
                        if (text.isEmpty) return;
                        ctrl.clear();
                        final ok = await PlatformEngagementApiService.addComment(postId, text);
                        if (ok) {
                          final refreshed = await PlatformEngagementApiService.getComments(postId);
                          setSheetState(() => comments = refreshed);
                          if (mounted) {
                            setState(() => post['comments_count'] = refreshed.length);
                          }
                        }
                      },
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _handleReaction(Map<String, dynamic> post, String reactionType, {bool forceSet = false}) async {
    final postId = int.tryParse('${post['id']}') ?? 0;
    if (postId <= 0) return;
    setState(() => _openReactionPickerPostId = null);
    final res = await PlatformEngagementApiService.toggleLike(
      postId,
      reactionType: reactionType,
      forceSet: forceSet,
    );
    if (res != null && mounted) {
      setState(() {
        post['is_liked'] = res['is_liked'] == true || res['liked'] == true;
        post['my_reaction'] = res['my_reaction'];
        post['likes_count'] = res['likes_count'] ?? post['likes_count'];
        if (res['reaction_counts'] is Map) {
          post['reaction_counts'] = res['reaction_counts'];
        }
      });
    }
  }

  Future<void> _openUserPostsProfile(Map user) async {
    final userId = int.tryParse('${user['id']}') ?? 0;
    if (userId <= 0) return;
    final userName = user['display_name']?.toString() ?? user['name']?.toString() ?? 'User';
    final avatarUrl = user['avatar_url']?.toString() ?? '';
    final country = user['country']?.toString() ?? 'Bangladesh';
    final flag = user['country_flag']?.toString() ?? '🇧🇩';

    final changed = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => UserSocialPostsScreen(
          userId: userId,
          userName: userName,
          avatarUrl: avatarUrl,
          country: country,
          countryFlag: flag,
        ),
      ),
    );
    if (changed == true && mounted) {
      _loadFeeds();
    }
  }

  Future<void> _handleShare(Map<String, dynamic> post) async {
    final postId = int.tryParse('${post['id']}') ?? 0;
    if (postId <= 0) return;
    final shares = await PlatformEngagementApiService.sharePost(postId);
    await Clipboard.setData(ClipboardData(text: 'https://chinchins.live/social/$postId'));
    if (mounted) {
      if (shares != null) setState(() => post['shares_count'] = shares);
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Link copied & share recorded!')));
    }
  }

  Widget _buildReactionPickerBar(Map<String, dynamic> post) {
    return Container(
      margin: const EdgeInsets.fromLTRB(12, 0, 12, 6),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: const Color(0xFF241945),
        borderRadius: BorderRadius.circular(30),
        border: Border.all(color: Colors.white24),
        boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.45), blurRadius: 12)],
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceAround,
        children: _kFbReactions.map((r) {
          final isCurrent = post['my_reaction'] == r.key;
          return GestureDetector(
            onTap: () => _handleReaction(post, r.key, forceSet: !isCurrent),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(r.emoji, style: TextStyle(fontSize: isCurrent ? 28 : 24)),
                Text(r.label, style: TextStyle(color: isCurrent ? r.color : Colors.white70, fontSize: 9, fontWeight: FontWeight.w700)),
              ],
            ),
          );
        }).toList(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final body = Column(
      children: [
        Container(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
          decoration: const BoxDecoration(
            color: Color(0xFF220F37),
            border: Border(bottom: BorderSide(color: Colors.white10, width: 0.6)),
          ),
          child: Row(
            children: [
              // Sleek "Video | Feed" Tabs (matching reference UI)
              SizedBox(
                width: 170,
                child: TabBar(
                  controller: _tabController,
                  indicatorColor: const Color(0xFFA855F7),
                  indicatorWeight: 3,
                  indicatorSize: TabBarIndicatorSize.label,
                  labelColor: Colors.white,
                  unselectedLabelColor: Colors.white54,
                  labelStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
                  unselectedLabelStyle: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w500),
                  dividerColor: Colors.transparent,
                  labelPadding: const EdgeInsets.symmetric(horizontal: 10),
                  tabs: const [
                    Tab(text: 'Feed'),
                    Tab(text: 'Video'),
                  ],
                ),
              ),
              const Spacer(),
              // Neon Purple Outlined "+" Upload Button
              InkWell(
                onTap: _uploading ? null : () => _openCreateDialog(),
                borderRadius: BorderRadius.circular(10),
                child: Container(
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: const Color(0xFFD946EF), width: 2),
                    color: const Color(0xFFD946EF).withValues(alpha: 0.12),
                  ),
                  child: _uploading
                      ? const Padding(
                          padding: EdgeInsets.all(7),
                          child: CircularProgressIndicator(strokeWidth: 2, color: Color(0xFFD946EF)),
                        )
                      : const Icon(Icons.add_rounded, color: Color(0xFFD946EF), size: 22),
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child: _loading
              ? const Center(child: CircularProgressIndicator(color: AppColors.neonPink))
              : TabBarView(
                  controller: _tabController,
                  children: [
                    _buildPostsFeed(),
                    _buildTikTokShortsFeed(),
                  ],
                ),
        ),
      ],
    );

    if (widget.embedded) {
      return Container(color: const Color(0xFF0B0816), child: body);
    }

    return Scaffold(
      backgroundColor: const Color(0xFF0B0816),
      appBar: AppBar(
        backgroundColor: const Color(0xFF0E0A1D),
        elevation: 0,
        iconTheme: const IconThemeData(color: Colors.white),
        title: const Text('Posts & Short Videos', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800)),
      ),
      body: body,
    );
  }

  Widget _buildPostsFeed() {
    if (_posts.isEmpty) {
      return _buildEmptyFeed(isShort: false);
    }
    return RefreshIndicator(
      color: AppColors.neonPink,
      backgroundColor: AppColors.cardDark,
      onRefresh: _loadFeeds,
      child: ListView.builder(
        physics: const AlwaysScrollableScrollPhysics(parent: BouncingScrollPhysics()),
        padding: const EdgeInsets.all(12),
        itemCount: _posts.length,
        itemBuilder: (context, idx) {
          final post = _posts[idx];
          final postId = int.tryParse('${post['id']}') ?? 0;
          final user = post['user'] is Map ? post['user'] as Map : {};
          final mediaUrl = post['media_url']?.toString() ?? '';
          final avatarUrl = user['avatar_url']?.toString() ?? '';
          final userName = user['display_name']?.toString() ?? user['name']?.toString() ?? 'User';
          final country = user['country']?.toString() ?? 'Bangladesh';
          final flag = user['country_flag']?.toString() ?? '🇧🇩';
          final isOwner = post['is_owner'] == true;
          final myReactionKey = post['my_reaction']?.toString();
          final activeReaction = myReactionKey != null ? _reactionForKey(myReactionKey) : null;
          final reactionCounts = post['reaction_counts'] is Map ? post['reaction_counts'] as Map : {};

          // Top distinct reaction emojis on this post
          final activeEmojis = _kFbReactions
              .where((r) => (int.tryParse('${reactionCounts[r.key] ?? 0}') ?? 0) > 0)
              .map((r) => r.emoji)
              .take(4)
              .join(' ');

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
                // Author Header: Profile Pic + Name + Flag + Full Country Name + Owner Edit/Delete OR Report
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 12, 6, 10),
                  child: Row(
                    children: [
                      Expanded(
                        child: GestureDetector(
                          onTap: () => _openUserPostsProfile(user),
                          behavior: HitTestBehavior.opaque,
                          child: Row(
                            children: [
                              Container(
                                width: 44,
                                height: 44,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  border: Border.all(color: AppColors.neonPink.withValues(alpha: 0.7), width: 1.5),
                                ),
                                child: ClipOval(
                                  child: CachedImageLoader(imageUrl: avatarUrl, width: 44, height: 44, fit: BoxFit.cover),
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(userName, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 15)),
                                    const SizedBox(height: 2),
                                    Row(
                                      children: [
                                        Text(flag, style: const TextStyle(fontSize: 13)),
                                        const SizedBox(width: 5),
                                        Text(country, style: const TextStyle(color: Colors.white70, fontSize: 12, fontWeight: FontWeight.w600)),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      if (isOwner)
                        PopupMenuButton<String>(
                          icon: const Icon(Icons.more_vert_rounded, color: Colors.white70),
                          color: const Color(0xFF1F163D),
                          onSelected: (val) {
                            if (val == 'edit') _editOwnPost(post);
                            if (val == 'delete') _deleteOwnPost(post);
                          },
                          itemBuilder: (_) => const [
                            PopupMenuItem(
                              value: 'edit',
                              child: Row(
                                children: [
                                  Icon(Icons.edit_rounded, color: Colors.amberAccent, size: 18),
                                  SizedBox(width: 8),
                                  Text('Edit Post', style: TextStyle(color: Colors.white)),
                                ],
                              ),
                            ),
                            PopupMenuItem(
                              value: 'delete',
                              child: Row(
                                children: [
                                  Icon(Icons.delete_outline_rounded, color: Colors.redAccent, size: 18),
                                  SizedBox(width: 8),
                                  Text('Delete Post', style: TextStyle(color: Colors.redAccent)),
                                ],
                              ),
                            ),
                          ],
                        )
                      else
                        IconButton(
                          tooltip: 'Report Post',
                          icon: const Icon(Icons.flag_outlined, color: Colors.white54, size: 20),
                          onPressed: () => _showReportReasonPicker(
                            reportType: 'post',
                            targetId: postId,
                            reportedUserId: int.tryParse('${user['id']}'),
                            preview: post['caption']?.toString(),
                          ),
                        ),
                    ],
                  ),
                ),

                // Post Image
                if (mediaUrl.isNotEmpty)
                  ClipRRect(
                    borderRadius: BorderRadius.circular(10),
                    child: CachedImageLoader(
                      imageUrl: mediaUrl,
                      width: double.infinity,
                      height: 300,
                      fit: BoxFit.cover,
                    ),
                  ),

                // Caption
                if ((post['caption']?.toString() ?? '').isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(14, 10, 14, 4),
                    child: Text(post['caption'].toString(), style: const TextStyle(color: Colors.white, fontSize: 14)),
                  ),

                // Reaction breakdown summary (like Facebook)
                if ((post['likes_count'] ?? 0) > 0 || activeEmojis.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(14, 6, 14, 2),
                    child: Row(
                      children: [
                        Text(activeEmojis.isNotEmpty ? activeEmojis : '👍', style: const TextStyle(fontSize: 15)),
                        const SizedBox(width: 6),
                        Text('${post['likes_count'] ?? 0}', style: const TextStyle(color: Colors.white70, fontSize: 12, fontWeight: FontWeight.w600)),
                      ],
                    ),
                  ),

                // Expandable Facebook 7-Reactions Picker Bar
                if (_openReactionPickerPostId == postId) _buildReactionPickerBar(post),

                // Action Row: React (tap or long-press for all 7 FB reactions) | Comment | Share
                const Divider(color: Colors.white10, height: 12),
                Padding(
                  padding: const EdgeInsets.fromLTRB(4, 0, 4, 6),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                    children: [
                      Flexible(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: GestureDetector(
                            onLongPress: () => setState(() {
                              _openReactionPickerPostId = _openReactionPickerPostId == postId ? null : postId;
                            }),
                            child: TextButton.icon(
                              style: TextButton.styleFrom(
                                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                                minimumSize: Size.zero,
                                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                              ),
                              onPressed: () {
                                if (_openReactionPickerPostId == postId) {
                                  setState(() => _openReactionPickerPostId = null);
                                } else {
                                  setState(() => _openReactionPickerPostId = postId);
                                }
                              },
                              icon: Text(activeReaction?.emoji ?? '👍', style: const TextStyle(fontSize: 16)),
                              label: Text(
                                activeReaction?.label ?? 'React',
                                style: TextStyle(
                                  color: activeReaction?.color ?? Colors.white70,
                                  fontWeight: FontWeight.w700,
                                  fontSize: 12,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                      Flexible(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: TextButton.icon(
                            style: TextButton.styleFrom(
                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                              minimumSize: Size.zero,
                              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            ),
                            onPressed: () => _openCommentsSheet(post),
                            icon: const Icon(Icons.chat_bubble_outline_rounded, color: Colors.white70, size: 17),
                            label: Text('Comment (${post['comments_count'] ?? 0})', style: const TextStyle(color: Colors.white70, fontSize: 12)),
                          ),
                        ),
                      ),
                      Flexible(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: TextButton.icon(
                            style: TextButton.styleFrom(
                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                              minimumSize: Size.zero,
                              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            ),
                            onPressed: () => _handleShare(post),
                            icon: const Icon(Icons.share_rounded, color: Colors.white70, size: 17),
                            label: Text('Share (${post['shares_count'] ?? 0})', style: const TextStyle(color: Colors.white70, fontSize: 12)),
                          ),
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

  /// TikTok-style Full-Screen Vertical Swipe Shorts Feed
  Widget _buildTikTokShortsFeed() {
    if (_shorts.isEmpty) {
      return _buildEmptyFeed(isShort: true);
    }
    return RefreshIndicator(
      color: AppColors.neonPink,
      backgroundColor: AppColors.cardDark,
      onRefresh: _loadFeeds,
      child: PageView.builder(
        physics: const AlwaysScrollableScrollPhysics(parent: BouncingScrollPhysics()),
        scrollDirection: Axis.vertical,
        itemCount: _shorts.length,
        itemBuilder: (context, idx) {
          final short = _shorts[idx];
          final postId = int.tryParse('${short['id']}') ?? 0;
          final user = short['user'] is Map ? short['user'] as Map : {};
          final rawVideoUrl = short['media_url']?.toString() ?? short['thumbnail_url']?.toString() ?? '';
          final videoUrl = CachedImageLoader.normalize(rawVideoUrl);
          final myReactionKey = short['my_reaction']?.toString();
          final activeReaction = myReactionKey != null ? _reactionForKey(myReactionKey) : null;
          final isOwner = short['is_owner'] == true;

          return Stack(
            fit: StackFit.expand,
            children: [
              Container(
                color: Colors.black,
                child: (videoUrl.isNotEmpty && _tabController.index == 1)
                    ? buildShortVideoPlayer(videoUrl)
                    : const Center(child: Icon(Icons.play_circle_fill_rounded, color: Colors.white30, size: 78)),
              ),
              IgnorePointer(
                child: Container(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [Colors.transparent, Colors.transparent, Colors.black.withValues(alpha: 0.72)],
                    ),
                  ),
                ),
              ),
              // Floating Facebook Reactions Bar on Shorts
              if (_openReactionPickerPostId == postId)
                Positioned(
                  left: 12,
                  right: 12,
                  bottom: 110,
                  child: _buildReactionPickerBar(short),
                ),
              // Right-side TikTok action bar (Avatar, Heart, Comment, Save, Share, More, Music Disc)
              Positioned(
                right: 12,
                bottom: 20,
                child: Column(
                  children: [
                    GestureDetector(
                      onTap: () => _openUserPostsProfile(user),
                      child: Container(
                        width: 46,
                        height: 46,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          border: Border.all(color: Colors.white, width: 1.5),
                        ),
                        child: ClipOval(
                          child: CachedImageLoader(
                            imageUrl: user['avatar_url']?.toString() ?? '',
                            width: 44,
                            height: 44,
                            fit: BoxFit.cover,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 18),
                    GestureDetector(
                      onTap: () => _handleReaction(short, 'love', forceSet: activeReaction == null),
                      onLongPress: () => setState(() {
                        _openReactionPickerPostId = _openReactionPickerPostId == postId ? null : postId;
                      }),
                      child: Column(
                        children: [
                          Icon(
                            activeReaction != null ? Icons.favorite_rounded : Icons.favorite_border_rounded,
                            color: activeReaction != null ? const Color(0xFFF43F5E) : Colors.white,
                            size: 32,
                          ),
                          const SizedBox(height: 2),
                          Text('${short['likes_count'] ?? 0}', style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w700)),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),
                    _tiktokAction(
                      icon: Icons.chat_bubble_outline_rounded,
                      color: Colors.white,
                      label: '${short['comments_count'] ?? 0}',
                      onTap: () => _openCommentsSheet(short),
                    ),
                    const SizedBox(height: 16),
                    _tiktokAction(
                      icon: _savedPostIds.contains(postId) ? Icons.bookmark_rounded : Icons.bookmark_border_rounded,
                      color: _savedPostIds.contains(postId) ? const Color(0xFFFACC15) : Colors.white,
                      label: 'Save',
                      onTap: () {
                        setState(() {
                          if (_savedPostIds.contains(postId)) {
                            _savedPostIds.remove(postId);
                          } else {
                            _savedPostIds.add(postId);
                          }
                        });
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(_savedPostIds.contains(postId) ? 'Saved to favorites!' : 'Removed from saved'),
                            duration: const Duration(seconds: 1),
                          ),
                        );
                      },
                    ),
                    const SizedBox(height: 16),
                    _tiktokAction(
                      icon: Icons.reply_rounded,
                      color: Colors.white,
                      label: 'Share',
                      onTap: () => _handleShare(short),
                    ),
                    const SizedBox(height: 14),
                    GestureDetector(
                      onTap: () {
                        showModalBottomSheet(
                          context: context,
                          backgroundColor: const Color(0xFF1A0F2E),
                          shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
                          builder: (ctx) => SafeArea(
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                if (isOwner) ...[
                                  ListTile(
                                    leading: const Icon(Icons.edit_rounded, color: Colors.amberAccent),
                                    title: const Text('Edit Caption', style: TextStyle(color: Colors.white)),
                                    onTap: () {
                                      Navigator.pop(ctx);
                                      _editOwnPost(short);
                                    },
                                  ),
                                  ListTile(
                                    leading: const Icon(Icons.delete_outline_rounded, color: Colors.redAccent),
                                    title: const Text('Delete Video', style: TextStyle(color: Colors.redAccent)),
                                    onTap: () {
                                      Navigator.pop(ctx);
                                      _deleteOwnPost(short);
                                    },
                                  ),
                                ] else
                                  ListTile(
                                    leading: const Icon(Icons.flag_outlined, color: Colors.white70),
                                    title: const Text('Report Video', style: TextStyle(color: Colors.white)),
                                    onTap: () {
                                      Navigator.pop(ctx);
                                      _showReportReasonPicker(
                                        reportType: 'short',
                                        targetId: postId,
                                        reportedUserId: int.tryParse('${user['id']}'),
                                        preview: short['caption']?.toString(),
                                      );
                                    },
                                  ),
                              ],
                            ),
                          ),
                        );
                      },
                      child: const Icon(Icons.more_horiz_rounded, color: Colors.white, size: 28),
                    ),
                    const SizedBox(height: 16),
                    // Music Disc Icon
                    Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: const Color(0xFF1F1635),
                        border: Border.all(color: Colors.white30, width: 2),
                      ),
                      child: const Icon(Icons.music_note_rounded, color: Colors.white, size: 20),
                    ),
                  ],
                ),
              ),
              // Bottom-left @Username, Caption & Purple #Hashtags
              Positioned(
                left: 16,
                right: 84,
                bottom: 22,
                child: Builder(
                  builder: (_) {
                    final rawCaption = short['caption']?.toString().trim() ?? '';
                    final words = rawCaption.split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();
                    final hashtags = words.where((w) => w.startsWith('#')).toList();
                    final plainWords = words.where((w) => !w.startsWith('#')).toList();
                    final captionBody = plainWords.join(' ');
                    final hashtagLine = hashtags.isNotEmpty ? hashtags.join(' ') : '#fyp';
                    final handle = '@${user['display_name'] ?? user['name'] ?? 'Creator'}';

                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        GestureDetector(
                          onTap: () => _openUserPostsProfile(user),
                          behavior: HitTestBehavior.opaque,
                          child: Text(
                            handle,
                            style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.w800,
                              fontSize: 15,
                              shadows: [Shadow(color: Colors.black54, blurRadius: 4)],
                            ),
                          ),
                        ),
                        if (captionBody.isNotEmpty) ...[
                          const SizedBox(height: 5),
                          Text(
                            captionBody,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(color: Colors.white, fontSize: 13.5),
                          ),
                        ],
                        const SizedBox(height: 4),
                        Text(
                          hashtagLine,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Color(0xFFA855F7),
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    );
                  },
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _tiktokAction({required IconData icon, required Color color, required String label, required VoidCallback onTap}) {
    return GestureDetector(
      onTap: onTap,
      child: Column(
        children: [
          Icon(icon, color: color, size: 30),
          const SizedBox(height: 3),
          Text(label, style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w700)),
        ],
      ),
    );
  }

  Widget _buildEmptyFeed({required bool isShort}) {
    return RefreshIndicator(
      color: AppColors.neonPink,
      backgroundColor: AppColors.cardDark,
      onRefresh: _loadFeeds,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(parent: BouncingScrollPhysics()),
        children: [
          SizedBox(height: MediaQuery.of(context).size.height * 0.2),
          Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(isShort ? Icons.video_library_rounded : Icons.photo_library_rounded, color: AppColors.neonPink, size: 56),
                const SizedBox(height: 12),
                Text(
                  isShort ? 'No Short Videos Yet' : 'No Photo Posts Yet',
                  style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 17),
                ),
                const SizedBox(height: 6),
                Text(
                  isShort
                      ? 'Upload the first TikTok-style Short Video so users can React, Comment & Share!'
                      : 'Share your first Photo Post so users can React, Comment & Share!',
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Colors.white60, fontSize: 13),
                ),
                const SizedBox(height: 18),
                ElevatedButton.icon(
                  onPressed: _uploading ? null : () => _openCreateDialog(forceShort: isShort),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.neonPink,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 12),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
                  ),
                  icon: Icon(isShort ? Icons.videocam_rounded : Icons.add_a_photo_rounded),
                  label: Text(isShort ? 'Upload Short Video' : 'Create Photo Post', style: const TextStyle(fontWeight: FontWeight.w800)),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
