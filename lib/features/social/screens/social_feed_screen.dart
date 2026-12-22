import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import '../../../core/services/platform_engagement_api_service.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/cached_image_loader.dart';

class SocialFeedScreen extends StatefulWidget {
  const SocialFeedScreen({super.key});

  @override
  State<SocialFeedScreen> createState() => _SocialFeedScreenState();
}

class _SocialFeedScreenState extends State<SocialFeedScreen> with SingleTickerProviderStateMixin {
  late final TabController _tabController;
  List<Map<String, dynamic>> _posts = [];
  List<Map<String, dynamic>> _shorts = [];
  bool _loading = true;
  bool _uploading = false;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    _loadFeeds();
  }

  Future<void> _loadFeeds() async {
    setState(() => _loading = true);
    final res = await Future.wait([
      PlatformEngagementApiService.getSocialFeed(type: 'post'),
      PlatformEngagementApiService.getSocialFeed(type: 'short'),
    ]);
    if (!mounted) return;
    setState(() {
      _posts = res[0];
      _shorts = res[1];
      _loading = false;
    });
  }

  Future<void> _openCreateDialog() async {
    final isShort = _tabController.index == 1;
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
        title: Text(isShort ? 'Upload Short Video' : 'Create Image Post', style: const TextStyle(color: Colors.white)),
        content: TextField(
          controller: captionCtrl,
          style: const TextStyle(color: Colors.white),
          decoration: const InputDecoration(
            hintText: 'Write a caption...',
            hintStyle: TextStyle(color: Colors.white54),
          ),
          maxLines: 3,
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: AppColors.neonPink, foregroundColor: Colors.white),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Publish'),
          ),
        ],
      ),
    );

    if (confirmed != true) return;
    setState(() => _uploading = true);
    final result = await PlatformEngagementApiService.createSocialPost(
      type: isShort ? 'short' : 'post',
      mediaFile: File(picked.path),
      caption: captionCtrl.text.trim(),
    );
    if (!mounted) return;
    setState(() => _uploading = false);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(result['message']?.toString() ?? 'Done')),
    );
    if (result['status'] == true) {
      _loadFeeds();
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
    final postId = post['id'] as int;
    final ctrl = TextEditingController();
    List<Map<String, dynamic>> comments = await PlatformEngagementApiService.getComments(postId);
    if (!mounted) return;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF15112A),
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => Padding(
          padding: EdgeInsets.only(bottom: MediaQuery.of(ctx).viewInsets.bottom, left: 16, right: 16, top: 16),
          child: SizedBox(
            height: 380,
            child: Column(
              children: [
                const Text('Comments', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 16)),
                const Divider(color: Colors.white12),
                Expanded(
                  child: comments.isEmpty
                      ? const Center(child: Text('No comments yet', style: TextStyle(color: Colors.white54)))
                      : ListView.builder(
                          itemCount: comments.length,
                          itemBuilder: (_, i) {
                            final c = comments[i];
                            return ListTile(
                              dense: true,
                              title: Text(c['user']?['name']?.toString() ?? 'User', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 13)),
                              subtitle: Text(c['comment']?.toString() ?? '', style: const TextStyle(color: Colors.white70)),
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
                        decoration: const InputDecoration(
                          hintText: 'Add a comment...',
                          hintStyle: TextStyle(color: Colors.white54),
                          border: InputBorder.none,
                        ),
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.send_rounded, color: AppColors.neonPink),
                      onPressed: () async {
                        final text = ctrl.text.trim();
                        if (text.isEmpty) return;
                        ctrl.clear();
                        await PlatformEngagementApiService.addComment(postId, text);
                        final updated = await PlatformEngagementApiService.getComments(postId);
                        setModalState(() => comments = updated);
                        _loadFeeds();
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
        title: const Text('Social Feed', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
        iconTheme: const IconThemeData(color: Colors.white),
        bottom: TabBar(
          controller: _tabController,
          indicatorColor: AppColors.neonPink,
          labelColor: Colors.white,
          unselectedLabelColor: Colors.white54,
          tabs: const [
            Tab(text: 'Posts'),
            Tab(text: 'Shorts'),
          ],
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: AppColors.neonPink,
        foregroundColor: Colors.white,
        onPressed: _uploading ? null : _openCreateDialog,
        icon: _uploading
            ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
            : const Icon(Icons.add_a_photo_rounded),
        label: const Text('Post / Short'),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator(color: AppColors.neonPink))
          : TabBarView(
              controller: _tabController,
              children: [
                _buildList(_posts, false),
                _buildList(_shorts, true),
              ],
            ),
    );
  }

  Widget _buildList(List<Map<String, dynamic>> list, bool isShort) {
    if (list.isEmpty) {
      return Center(
        child: Text(isShort ? 'No short videos yet' : 'No posts yet', style: const TextStyle(color: Colors.white54)),
      );
    }
    return RefreshIndicator(
      onRefresh: _loadFeeds,
      child: ListView.builder(
        padding: const EdgeInsets.all(14),
        itemCount: list.length,
        itemBuilder: (context, idx) {
          final item = list[idx];
          final user = item['user'] as Map? ?? {};
          final liked = item['is_liked'] == true;
          final isOwner = item['is_owner'] == true;
          return Container(
            margin: const EdgeInsets.only(bottom: 14),
            decoration: BoxDecoration(
              color: const Color(0xFF1B1633),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: Colors.white12),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ListTile(
                  leading: CircleAvatar(
                    backgroundImage: user['avatar_url'] != null ? NetworkImage(user['avatar_url'].toString()) : null,
                    child: user['avatar_url'] == null ? const Icon(Icons.person) : null,
                  ),
                  title: Text(user['name']?.toString() ?? 'User', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                  subtitle: Text(item['code']?.toString() ?? '', style: const TextStyle(color: Colors.white54, fontSize: 11)),
                  trailing: isOwner
                      ? IconButton(
                          icon: const Icon(Icons.delete_outline, color: Colors.redAccent),
                          onPressed: () async {
                            await PlatformEngagementApiService.deleteSocialPost(item['id'] as int);
                            _loadFeeds();
                          },
                        )
                      : IconButton(
                          icon: const Icon(Icons.flag_outlined, color: Colors.white54),
                          onPressed: () => _showReportReasonPicker(
                            reportType: isShort ? 'short' : 'post',
                            targetId: item['id'] as int,
                            reportedUserId: user['id'] as int?,
                            preview: item['caption']?.toString() ?? item['code']?.toString(),
                          ),
                        ),
                ),
                if ((item['thumbnail_url'] ?? item['media_url']) != null)
                  ClipRRect(
                    child: AspectRatio(
                      aspectRatio: isShort ? 9 / 12 : 4 / 3,
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          CachedImageLoader(imageUrl: (item['thumbnail_url'] ?? item['media_url']).toString(), fit: BoxFit.cover),
                          if (isShort)
                            const Center(
                              child: CircleAvatar(
                                radius: 26,
                                backgroundColor: Colors.black54,
                                child: Icon(Icons.play_arrow_rounded, color: Colors.white, size: 34),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                if ((item['caption'] ?? '').toString().isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(14, 10, 14, 4),
                    child: Text(item['caption'].toString(), style: const TextStyle(color: Colors.white)),
                  ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  child: Row(
                    children: [
                      TextButton.icon(
                        onPressed: () async {
                          final res = await PlatformEngagementApiService.toggleLike(item['id'] as int);
                          if (res != null && mounted) {
                            setState(() {
                              item['is_liked'] = res['is_liked'];
                              item['likes_count'] = res['likes_count'];
                            });
                          }
                        },
                        icon: Icon(liked ? Icons.favorite : Icons.favorite_border, color: liked ? AppColors.neonPink : Colors.white70, size: 20),
                        label: Text('${item['likes_count'] ?? 0}', style: const TextStyle(color: Colors.white70)),
                      ),
                      TextButton.icon(
                        onPressed: () => _openCommentsSheet(item),
                        icon: const Icon(Icons.comment_outlined, color: Colors.white70, size: 20),
                        label: Text('${item['comments_count'] ?? 0}', style: const TextStyle(color: Colors.white70)),
                      ),
                      TextButton.icon(
                        onPressed: () {
                          Clipboard.setData(ClipboardData(text: 'https://chinchins.live/social/${item['code'] ?? item['id']}'));
                          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Share link copied!')));
                        },
                        icon: const Icon(Icons.share_outlined, color: Colors.white70, size: 19),
                        label: const Text('Share', style: TextStyle(color: Colors.white70)),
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
