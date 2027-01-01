import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../../core/models/model_profile.dart';
import '../../../core/models/chat_message.dart';
import '../../../core/models/gift_item.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/cached_image_loader.dart';
import '../../../core/widgets/avatar_with_frame.dart';
import '../../../core/widgets/safety_report_sheet.dart';
import '../widgets/folder_tab_card.dart';
import '../widgets/gifts_received_card.dart';
import 'intimate_space_screen.dart';
import 'level_progression_screen.dart';
import 'top_fans_screen.dart';
import '../../call/screens/live_room_screen.dart';
import '../../call/services/call_api_service.dart';
import '../../call/services/streaming_service.dart';
import '../../chat/screens/chat_detail_screen.dart';
import '../../../core/services/profile_api_service.dart';
import '../../../core/services/gifts_api_service.dart';
import '../../../core/services/live_sync_service.dart';
import '../../../core/widgets/gift_player_bridge.dart';
import '../../../core/widgets/animated_video_frame_mobile.dart'
    if (dart.library.html) '../../../core/widgets/animated_video_frame_web.dart';
import '../../rank/services/rank_leaderboard_service.dart';
import '../../wallet/screens/wallet_screen.dart';
import '../../wallet/widgets/recharge_gems_sheet.dart';
import '../../wallet/services/wallet_api_service.dart';
import '../../auth/services/auth_api_service.dart';

class HostProfileScreen extends StatefulWidget {
  final ModelProfile model;

  const HostProfileScreen({
    super.key,
    required this.model,
  });

  @override
  State<HostProfileScreen> createState() => _HostProfileScreenState();
}

class _HostProfileScreenState extends State<HostProfileScreen>
    with TickerProviderStateMixin {
  late int _selectedGalleryIndex;
  final List<_FloatingHeart> _hearts = [];
  Timer? _heartTimer;
  UserGiftsData? _giftsData;
  late ModelProfile _currentModel;
  late AnimationController _shakeController;
  bool _showMiniLivePreview = true;

  // Dynamic Close Friends (0/3) + Relationship Invite + Host Gallery (Live AJAX Sync)
  List<Map<String, dynamic>> _closeFriendSlots = [];
  List<Map<String, dynamic>> _relationshipTypes = [];
  List<Map<String, dynamic>> _hostGallery = [];
  Map<String, String?> _cardBgs = {};
  int _viewerCoins = 0;
  String _myUserName = 'You';
  String _myUserAvatar = '';
  StreamSubscription<LiveSyncEvent>? _liveSyncSub;

  @override
  void initState() {
    super.initState();
    _currentModel = widget.model;
    _selectedGalleryIndex = 0;
    _viewerCoins = WalletApiService.getCachedCoins();

    _shakeController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1400),
    )..repeat(reverse: true);

    // Fast instant cached gifts data
    _giftsData = GiftsApiService.getCachedReceivedGifts(widget.model.id);
    _loadHostGifts();
    _loadFullProfile();
    _loadCloseFriends();
    _loadHostGallery();
    _loadCardBackgrounds();
    _loadMyIdentity();

    _liveSyncSub = LiveSyncService.instance.onDomains(
      {'hosts', 'gifts', 'svip', 'wallet', 'profile_ui', 'global'},
      () {
        if (!mounted) return;
        _loadHostGifts(forceRefresh: true);
        _loadCloseFriends();
        _loadHostGallery();
        _loadCardBackgrounds();
      },
      onUserChange: true,
    );

    // Trigger RESTful profile view notification & auto-callback
    _triggerProfileViewAndAutoCallback();

    // Emit cute floating love reaction hearts periodically matching Screenshot 3
    _heartTimer = Timer.periodic(const Duration(milliseconds: 1400), (timer) {
      if (mounted) {
        _emitHeart();
      }
    });
  }

  Future<void> _loadMyIdentity() async {
    try {
      final u = await AuthApiService.getSavedUser();
      if (u != null && mounted) {
        setState(() {
          _myUserName = u['name']?.toString() ?? u['username']?.toString() ?? 'You';
          _myUserAvatar = u['avatar']?.toString() ?? u['profile_photo']?.toString() ?? '';
        });
      }
    } catch (_) {}
  }

  Future<void> _loadCloseFriends() async {
    final data = await RankLeaderboardService.fetchCloseFriends(widget.model.id);
    if (!mounted) return;
    final rawSlots = data['slots'] is List ? data['slots'] as List : [];
    final rawTypes = data['relationship_types'] is List ? data['relationship_types'] as List : [];
    setState(() {
      _closeFriendSlots = rawSlots.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
      _relationshipTypes = rawTypes.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
      if (data['viewer_coins'] != null) {
        _viewerCoins = int.tryParse('${data['viewer_coins']}') ?? _viewerCoins;
      }
    });
  }

  Future<void> _loadHostGallery() async {
    final items = await RankLeaderboardService.fetchUserGallery(widget.model.id);
    if (!mounted) return;
    setState(() => _hostGallery = items);
  }

  Future<void> _loadCardBackgrounds() async {
    final bgs = await RankLeaderboardService.fetchHostProfileBackgrounds();
    if (!mounted) return;
    setState(() => _cardBgs = bgs);
  }

  Widget _withCardBg(String? bgUrl, Widget child, {double radius = 16, double scrimAlpha = 0.45}) {
    if (bgUrl == null || bgUrl.isEmpty) return child;
    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: Stack(
        children: [
          Positioned.fill(
            child: CachedImageLoader(imageUrl: bgUrl, fit: BoxFit.cover),
          ),
          Positioned.fill(
            child: Container(color: Colors.black.withValues(alpha: scrimAlpha)),
          ),
          child,
        ],
      ),
    );
  }

  Future<void> _loadFullProfile() async {
    final fresh = await ProfileApiService.getProfile(widget.model.id);
    if (fresh != null && mounted) {
      setState(() {
        _currentModel = fresh;
        if (fresh.isLive) {
          _showMiniLivePreview = true;
        }
      });
    }

    // Also check active live streams list to ensure live state is caught immediately
    CallApiService.getLiveStreams().then((streams) {
      if (!mounted || streams.isEmpty) return;
      final match = streams.firstWhere(
        (s) =>
            s['host_id']?.toString() == widget.model.id ||
            s['user_id']?.toString() == widget.model.id ||
            s['account_id']?.toString() == widget.model.effectiveAccountId,
        orElse: () => <String, dynamic>{},
      );
      if (match.isNotEmpty && mounted) {
        setState(() {
          _currentModel = _currentModel.copyWith(
            isLive: true,
            activeLiveStreamId: match['id'] ?? match['stream_id'],
            liveChannelName: match['channel_name']?.toString(),
          );
          _showMiniLivePreview = true;
        });
      }
    }).catchError((_) {});
  }

  void _triggerProfileViewAndAutoCallback() {
    ProfileApiService.recordProfileView(widget.model.id);
  }

  Future<void> _loadHostGifts({bool forceRefresh = false}) async {
    final data = await GiftsApiService.getReceivedGifts(widget.model.id, forceRefresh: forceRefresh);
    if (mounted && data != null) {
      setState(() {
        _giftsData = data;
      });
    }
  }

  @override
  void dispose() {
    _liveSyncSub?.cancel();
    _shakeController.dispose();
    _heartTimer?.cancel();
    super.dispose();
  }

  void _emitHeart({bool isUserClick = false}) {
    if (isUserClick) {
      GiftsApiService.sendLike(userId: _currentModel.id, count: 1, context: 'profile').then((res) {
        if (mounted) {
          _loadHostGifts();
        }
      });
    }
    setState(() {
      _hearts.add(_FloatingHeart(
        key: UniqueKey(),
        onComplete: (key) {
          if (mounted) {
            setState(() {
              _hearts.removeWhere((h) => h.key == key);
            });
          }
        },
      ));
    });
  }

  Future<void> _startVideoCall() async {
    final int cachedCoins = WalletApiService.getCachedCoins();
    final int ratePerMin = _currentModel.pricePerMin > 0 ? _currentModel.pricePerMin : 100;

    // ⚡ ZERO-DELAY INSTANT SYNCHRONOUS CHECK (<0.001s):
    if (cachedCoins < ratePerMin) {
      _showRechargeSheet();
      return;
    }

    final savedUser = await AuthApiService.getSavedUser();
    final myId = savedUser?['id']?.toString() ?? savedUser?['user_id']?.toString();
    final myAccountId = savedUser?['account_id']?.toString();

    if (!mounted) return;
    if ((myId != null && (myId == _currentModel.id || myId == _currentModel.accountId)) ||
        (myAccountId != null && (myAccountId == _currentModel.accountId || myAccountId == _currentModel.id))) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('You cannot call your own profile! Please choose another user to call.'),
          backgroundColor: Colors.orangeAccent,
        ),
      );
      return;
    }

    // ⚡ 0.00ms INSTANT CALL SCREEN LAUNCH (Zero-Loader Rule)
    final String channelName = 'call_video_${myId ?? "user"}_${_currentModel.id}_${DateTime.now().millisecondsSinceEpoch}';

    StreamingService.startDynamicCall(
      context: context,
      model: _currentModel,
      callId: null, // Let backend assign real database call_id
      channelName: channelName,
      isFreeTrial: false,
      freeDurationSeconds: 16,
      ratePerMinute: ratePerMin,
      isIncoming: false,
    );
  }

  Future<void> _startAudioCall() async {
    final int cachedCoins = WalletApiService.getCachedCoins();
    final int ratePerMin = 60; // Standard audio rate

    // ⚡ ZERO-DELAY INSTANT SYNCHRONOUS CHECK (<0.001s):
    if (cachedCoins < ratePerMin) {
      _showRechargeSheet();
      return;
    }

    final savedUser = await AuthApiService.getSavedUser();
    final myId = savedUser?['id']?.toString() ?? savedUser?['user_id']?.toString();
    final myAccountId = savedUser?['account_id']?.toString();

    if (!mounted) return;
    if ((myId != null && (myId == _currentModel.id || myId == _currentModel.accountId)) ||
        (myAccountId != null && (myAccountId == _currentModel.accountId || myAccountId == _currentModel.id))) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('You cannot call your own profile! Please choose another user to call.'),
          backgroundColor: Colors.orangeAccent,
        ),
      );
      return;
    }

    // ⚡ 0.00ms INSTANT CALL SCREEN LAUNCH (Zero-Loader Rule)
    final String channelName = 'call_audio_${myId ?? "user"}_${_currentModel.id}_${DateTime.now().millisecondsSinceEpoch}';

    StreamingService.startDynamicCall(
      context: context,
      model: _currentModel,
      callId: null, // Let backend assign real database call_id
      channelName: channelName,
      callType: 'audio',
      isFreeTrial: false,
      freeDurationSeconds: 16,
      ratePerMinute: ratePerMin,
      isIncoming: false,
    );
  }

  void _showRechargeSheet({Map<String, dynamic>? modalData}) {
    RechargeGemsSheet.show(
      context,
      model: _currentModel,
      receiverId: _currentModel.id,
      receiverName: _currentModel.name,
      receiverAvatarUrl: _currentModel.avatarUrl,
      modalData: modalData,
      onRechargeSuccess: () {
        _startVideoCall();
      },
    );
  }

  void _showTopFansSheet(ModelProfile model) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.cardDarkElevated,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (context) => FutureBuilder<List<Map<String, dynamic>>>(
        future: GiftsApiService.getTopFans(model.id),
        builder: (context, snapshot) {
          final topFans = snapshot.data ?? [];
          return Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Row(
                      children: [
                        Text('👑', style: TextStyle(fontSize: 20)),
                        SizedBox(width: 8),
                        Text(
                          'Top Fans Leaderboard',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ],
                    ),
                    IconButton(
                      icon: const Icon(Icons.close_rounded, color: Colors.white70),
                      onPressed: () => Navigator.pop(context),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                if (snapshot.connectionState == ConnectionState.waiting && topFans.isEmpty)
                  const Center(
                    child: Padding(
                      padding: EdgeInsets.all(24.0),
                      child: CircularProgressIndicator(color: AppColors.gemYellow),
                    ),
                  )
                else if (topFans.isEmpty)
                  Padding(
                    padding: const EdgeInsets.all(24.0),
                    child: Center(
                      child: Text(
                        'Top fan: ${_giftsData?.topFan.name ?? model.topFan}',
                        style: const TextStyle(color: Colors.white70),
                      ),
                    ),
                  )
                else
                  ...topFans.map((fan) {
                    final rank = fan['rank'] ?? 1;
                    final crown = rank == 1 ? '🥇' : (rank == 2 ? '🥈' : (rank == 3 ? '🥉' : '#$rank'));
                    return ListTile(
                      leading: Container(
                        width: 44,
                        height: 44,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: rank == 1 ? Colors.amber : (rank == 2 ? Colors.grey : Colors.brown),
                            width: 2,
                          ),
                        ),
                        child: ClipOval(
                          child: CachedImageLoader(
                            imageUrl: fan['avatar_url']?.toString() ?? '',
                            fit: BoxFit.cover,
                          ),
                        ),
                      ),
                      title: Row(
                        children: [
                          Text(crown, style: const TextStyle(fontSize: 16)),
                          const SizedBox(width: 6),
                          Text(
                            fan['display_name']?.toString() ?? 'Fan',
                            style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
                          ),
                        ],
                      ),
                      subtitle: Text(
                        'Total: ${fan['formatted_coins'] ?? fan['total_coins'] ?? 0} coins',
                        style: const TextStyle(color: AppColors.gemYellow, fontSize: 12),
                      ),
                    );
                  }),
                const SizedBox(height: 12),
              ],
            ),
          );
        },
      ),
    );
  }

  void _sendHiGreeting() {
    ProfileApiService.sendHiGreeting(_currentModel.id);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Sent greeting to ${_currentModel.name}! 👋'),
        backgroundColor: const Color(0xFF8E24AA),
        duration: const Duration(seconds: 2),
      ),
    );

    final thread = ChatThread(
      id: 't_${_currentModel.id}',
      modelId: _currentModel.id,
      name: _currentModel.name,
      avatarUrl: _currentModel.avatarUrl,
      lastMessage: 'Hi! 👋',
      time: 'Just now',
      messages: [
        ChatMessage(
          id: 'hi_${DateTime.now().millisecondsSinceEpoch}',
          senderId: 'me',
          senderName: 'Me',
          senderAvatar: _currentModel.avatarUrl,
          text: 'Hi! 👋',
          type: MessageType.text,
          time: 'Just now',
          isFromMe: true,
        ),
      ],
    );

    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => ChatDetailScreen(thread: thread),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final model = _currentModel;
    final gallery = model.galleryUrls.isNotEmpty
        ? model.galleryUrls
        : [if (model.coverPhotoUrl != null) model.coverPhotoUrl!, model.avatarUrl];
    final activePhotoUrl = gallery.isNotEmpty
        ? gallery[_selectedGalleryIndex % gallery.length]
        : (model.coverPhotoUrl ?? model.avatarUrl);
    final displayName = model.fullName.isNotEmpty ? model.fullName : model.name;
    final isMale = model.gender?.toLowerCase() == 'male';

    return Scaffold(
      backgroundColor: AppColors.backgroundDark,
      body: Stack(
        children: [
          // Scrollable Profile Content
          SingleChildScrollView(
            physics: const BouncingScrollPhysics(),
            padding: const EdgeInsets.only(bottom: 100),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // 1. Cover Photo with Horizontal Gallery Thumbnails at bottom (matching Screenshot 3)
                Stack(
                  children: [
                    // Main Cover Image
                    SizedBox(
                      height: 380,
                      width: double.infinity,
                      child: CachedImageLoader(
                        imageUrl: activePhotoUrl,
                        fit: BoxFit.cover,
                      ),
                    ),

                    // Gradient overlay
                    Container(
                      height: 380,
                      decoration: const BoxDecoration(
                        gradient: LinearGradient(
                          colors: [
                            Color(0x88000000),
                            Colors.transparent,
                            Color(0xDD0F0E17),
                            AppColors.backgroundDark,
                          ],
                          stops: [0.0, 0.35, 0.8, 1.0],
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                        ),
                      ),
                    ),

                    // Horizontal Thumbnail Strip (previews at the bottom of cover photo - Screenshot 3)
                    Positioned(
                      bottom: 12,
                      left: 14,
                      right: 14,
                      child: SizedBox(
                        height: 64,
                        child: ListView.builder(
                          scrollDirection: Axis.horizontal,
                          itemCount: gallery.length,
                          itemBuilder: (context, index) {
                            final isSelected = _selectedGalleryIndex == index;
                            return GestureDetector(
                              onTap: () {
                                setState(() {
                                  _selectedGalleryIndex = index;
                                });
                              },
                              child: Container(
                                margin: const EdgeInsets.only(right: 8),
                                width: 54,
                                height: 64,
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(10),
                                  border: Border.all(
                                    color: isSelected ? Colors.white : Colors.white24,
                                    width: isSelected ? 2 : 1,
                                  ),
                                  boxShadow: isSelected
                                      ? [
                                          BoxShadow(
                                            color: Colors.white.withValues(alpha: 0.3),
                                            blurRadius: 6,
                                          ),
                                        ]
                                      : null,
                                ),
                                child: ClipRRect(
                                  borderRadius: BorderRadius.circular(8),
                                  child: CachedImageLoader(
                                    imageUrl: gallery[index],
                                    fit: BoxFit.cover,
                                  ),
                                ),
                              ),
                            );
                          },
                        ),
                      ),
                    ),
                  ],
                ),

                // 2. Profile Details Sheet Header (Avatar, Name, ID, Badges & Emitting Heart)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Stack(
                    clipBehavior: Clip.none,
                    children: [
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          // Host Avatar + Name + ID Row
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.center,
                            children: [
                              // Host Avatar with Profile Base Frame & Badge
                              AvatarWithFrame(
                                avatarUrl: model.avatarUrl,
                                frameUrl: model.avatarFrameUrl,
                                level: model.currentLevel > 0 ? model.currentLevel : model.level,
                                badgeColor: model.badgeColor,
                                glowColor: model.glowColor,
                                size: 62,
                                showLevelBadge: true,
                              ),
                              const SizedBox(width: 12),

                              // Name & ID
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        Flexible(
                                          child: Text(
                                            displayName,
                                            style: const TextStyle(
                                              color: Colors.white,
                                              fontSize: 20,
                                              fontWeight: FontWeight.bold,
                                            ),
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                        ),
                                        const SizedBox(width: 6),
                                        // Blue Verified Badge (v)
                                        Container(
                                          width: 18,
                                          height: 18,
                                          decoration: BoxDecoration(
                                            shape: BoxShape.circle,
                                            color: const Color(0xFF00E5FF),
                                            border: Border.all(color: Colors.white, width: 1),
                                          ),
                                          child: const Center(
                                            child: Text(
                                              'v',
                                              style: TextStyle(
                                                color: Colors.white,
                                                fontSize: 10,
                                                fontWeight: FontWeight.bold,
                                              ),
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 4),

                                    // ID Badge with copy
                                    GestureDetector(
                                      onTap: () {
                                        final copyId = model.effectiveAccountId;
                                        Clipboard.setData(ClipboardData(text: copyId));
                                        ScaffoldMessenger.of(context).showSnackBar(
                                          SnackBar(
                                            content: Text('ID $copyId copied to clipboard'),
                                            duration: const Duration(seconds: 1),
                                          ),
                                        );
                                      },
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                        decoration: BoxDecoration(
                                          color: AppColors.cardDarkElevated,
                                          borderRadius: BorderRadius.circular(8),
                                        ),
                                        child: Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Text(
                                              'ID ${model.effectiveAccountId}',
                                              style: const TextStyle(color: AppColors.textMuted, fontSize: 11),
                                            ),
                                            const SizedBox(width: 3),
                                            const Icon(Icons.copy_rounded, color: AppColors.textMuted, size: 11),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 8),

                              // Circular Glowing Heart / Like Button (Screenshot 1 & 2)
                              GestureDetector(
                                onTap: () {
                                  _emitHeart(isUserClick: true);
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(
                                      content: Text('You liked ${model.name}! ❤️'),
                                      duration: const Duration(seconds: 1),
                                      backgroundColor: AppColors.neonPink,
                                    ),
                                  );
                                },
                                child: Container(
                                  width: 46,
                                  height: 46,
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    gradient: const LinearGradient(
                                      colors: [Color(0xFFFF4081), Color(0xFFFF80AB), Color(0xFFFF5252)],
                                      begin: Alignment.topLeft,
                                      end: Alignment.bottomRight,
                                    ),
                                    boxShadow: [
                                      BoxShadow(
                                        color: const Color(0xFFFF4081).withValues(alpha: 0.5),
                                        blurRadius: 12,
                                        spreadRadius: 2,
                                      ),
                                    ],
                                  ),
                                  child: const Center(
                                    child: Icon(Icons.favorite_rounded, color: Colors.white, size: 24),
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),

                          // Status Badges Row: Active, Lv4, Location, Age (matching Screenshot 3)
                          Wrap(
                            spacing: 8,
                            runSpacing: 6,
                            children: [
                              // Active Pill
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                decoration: BoxDecoration(
                                  color: const Color(0xFF00E676).withValues(alpha: 0.2),
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(color: AppColors.onlineGreen),
                                ),
                                child: const Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(Icons.circle, color: AppColors.onlineGreen, size: 6),
                                    SizedBox(width: 4),
                                    Text('Active', style: TextStyle(color: AppColors.onlineGreen, fontSize: 11, fontWeight: FontWeight.bold)),
                                  ],
                                ),
                              ),

                              // Host Level Badge Pill (Tappable to view progression)
                              GestureDetector(
                                onTap: () {
                                  Navigator.push(
                                    context,
                                    MaterialPageRoute(
                                      builder: (context) => LevelProgressionScreen(
                                        accountId: model.effectiveAccountId,
                                        userId: model.id,
                                      ),
                                    ),
                                  );
                                },
                                child: Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                  decoration: BoxDecoration(
                                    color: HexColor.fromHex(model.badgeColor, defaultColor: const Color(0xFF7C4DFF)),
                                    borderRadius: BorderRadius.circular(12),
                                    boxShadow: [
                                      BoxShadow(
                                        color: HexColor.fromHex(model.badgeColor, defaultColor: const Color(0xFF7C4DFF)).withValues(alpha: 0.4),
                                        blurRadius: 4,
                                        offset: const Offset(0, 1),
                                      ),
                                    ],
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Text(
                                        'Lv.${model.currentLevel > 0 ? model.currentLevel : model.level}',
                                        style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.bold),
                                      ),
                                      const SizedBox(width: 2),
                                      const Icon(Icons.arrow_forward_ios_rounded, color: Colors.white70, size: 8),
                                    ],
                                  ),
                                ),
                              ),

                              // Location Pill (e.g. Pakistan / Bangladesh)
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                decoration: BoxDecoration(
                                  color: const Color(0xFF00B0FF),
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    const Icon(Icons.location_on, color: Colors.white, size: 11),
                                    const SizedBox(width: 2),
                                    Text(model.location, style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.bold)),
                                  ],
                                ),
                              ),

                              // Age Pill (e.g. ♀ 27 or ♂ 25)
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                decoration: BoxDecoration(
                                  color: isMale ? const Color(0xFF3B82F6) : const Color(0xFFE91E63),
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      isMale ? Icons.male_rounded : Icons.female_rounded,
                                      color: Colors.white,
                                      size: 12,
                                    ),
                                    const SizedBox(width: 2),
                                    Text('${model.age}', style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.bold)),
                                  ],
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 14),

                          // 🔴 Active Live Stream Banner
                          if (model.isLive || _currentModel.isLive) ...[
                            GestureDetector(
                              onTap: () {
                                Navigator.push(
                                  context,
                                  MaterialPageRoute(
                                    builder: (context) => LiveRoomScreen(
                                      host: _currentModel,
                                      isHost: false,
                                      liveId: _currentModel.activeLiveStreamId ?? model.id,
                                      channelName: _currentModel.liveChannelName ?? 'live_${model.id}',
                                    ),
                                  ),
                                );
                              },
                              child: Container(
                                margin: const EdgeInsets.only(bottom: 14),
                                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                                decoration: BoxDecoration(
                                  gradient: const LinearGradient(
                                    colors: [Color(0xFFFF1744), Color(0xFFFF007F), Color(0xFF7C4DFF)],
                                    begin: Alignment.topLeft,
                                    end: Alignment.bottomRight,
                                  ),
                                  borderRadius: BorderRadius.circular(16),
                                  boxShadow: [
                                    BoxShadow(
                                      color: const Color(0xFFFF1744).withValues(alpha: 0.4),
                                      blurRadius: 10,
                                      offset: const Offset(0, 4),
                                    ),
                                  ],
                                ),
                                child: Row(
                                  children: [
                                    Container(
                                      width: 36,
                                      height: 36,
                                      decoration: BoxDecoration(
                                        color: Colors.white.withValues(alpha: 0.2),
                                        shape: BoxShape.circle,
                                      ),
                                      child: const Icon(Icons.play_arrow_rounded, color: Colors.white, size: 24),
                                    ),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Row(
                                            children: [
                                              Container(
                                                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                                decoration: BoxDecoration(
                                                  color: Colors.white,
                                                  borderRadius: BorderRadius.circular(8),
                                                ),
                                                child: const Text(
                                                  'LIVE NOW',
                                                  style: TextStyle(
                                                    color: Color(0xFFFF1744),
                                                    fontSize: 10,
                                                    fontWeight: FontWeight.w900,
                                                  ),
                                                ),
                                              ),
                                              const SizedBox(width: 6),
                                              const Text(
                                                'Broadcasting Live',
                                                style: TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.bold),
                                              ),
                                            ],
                                          ),
                                          const SizedBox(height: 2),
                                          const Text(
                                            'Tap to join and chat in the live stream',
                                            style: TextStyle(color: Colors.white70, fontSize: 11),
                                          ),
                                        ],
                                      ),
                                    ),
                                    const Icon(Icons.arrow_forward_ios_rounded, color: Colors.white, size: 14),
                                  ],
                                ),
                              ),
                            ),
                          ],

                          // 1. Dynamic Close Friends (X/3) 3 Cards with Live Relationship Invite Popup
                          Container(
                            padding: const EdgeInsets.all(14),
                            decoration: BoxDecoration(
                              color: const Color(0xFF1B1828),
                              borderRadius: BorderRadius.circular(18),
                              border: Border.all(
                                color: Colors.white.withValues(alpha: 0.06),
                                width: 0.8,
                              ),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Text(
                                      'Close Friends (${_closeFriendSlots.length}/3)',
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 14,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                    const SizedBox(width: 5),
                                    Icon(
                                      Icons.help_outline_rounded,
                                      color: Colors.white.withValues(alpha: 0.4),
                                      size: 15,
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 12),
                                Row(
                                  children: List.generate(3, (index) {
                                    final Map<String, dynamic>? filled = _closeFriendSlots
                                        .cast<Map<String, dynamic>?>()
                                        .firstWhere(
                                          (s) => int.tryParse('${s?['slot_index']}') == index,
                                          orElse: () => null,
                                        );
                                    final bool isFilled = filled != null;
                                    final friendAvatar = filled?['friend_avatar']?.toString() ?? '';
                                    final friendName = filled?['friend_name']?.toString() ?? '';
                                    final relType = filled?['relationship_type']?.toString() ?? 'Friend';

                                    final int relId = int.tryParse('${filled?['id'] ?? 0}') ?? 0;

                                    return Expanded(
                                      child: GestureDetector(
                                        onTap: isFilled
                                            ? () {
                                                if (relId > 0) {
                                                  Navigator.push(
                                                    context,
                                                    MaterialPageRoute(
                                                      builder: (_) => IntimateSpaceScreen(
                                                        relationshipId: relId,
                                                        fallbackHostName: _currentModel.name,
                                                        fallbackHostAvatar: _currentModel.avatarUrl,
                                                        fallbackFriendName: friendName,
                                                        fallbackFriendAvatar: friendAvatar,
                                                        fallbackRelType: relType,
                                                      ),
                                                    ),
                                                  );
                                                }
                                              }
                                            : () => _openRelationshipInviteSheet(index),
                                        child: Container(
                                          margin: EdgeInsets.only(
                                            left: index == 0 ? 0 : 4,
                                            right: index == 2 ? 0 : 4,
                                          ),
                                          padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 4),
                                          decoration: BoxDecoration(
                                            color: isFilled ? const Color(0xFF2F2140) : const Color(0xFF272438),
                                            borderRadius: BorderRadius.circular(16),
                                            border: Border.all(
                                              color: isFilled
                                                  ? const Color(0xFFFFCA28).withValues(alpha: 0.55)
                                                  : Colors.white.withValues(alpha: 0.05),
                                            ),
                                          ),
                                          child: Column(
                                            mainAxisAlignment: MainAxisAlignment.center,
                                            children: [
                                              Container(
                                                width: 44,
                                                height: 44,
                                                decoration: BoxDecoration(
                                                  shape: BoxShape.circle,
                                                  color: const Color(0xFF3A354D),
                                                  border: isFilled
                                                      ? Border.all(color: const Color(0xFFFFCA28), width: 1.6)
                                                      : null,
                                                ),
                                                clipBehavior: Clip.antiAlias,
                                                child: isFilled
                                                    ? (friendAvatar.isNotEmpty
                                                        ? CachedImageLoader(imageUrl: friendAvatar, fit: BoxFit.cover)
                                                        : const Icon(Icons.person_rounded, color: Colors.white, size: 22))
                                                    : const Center(
                                                        child: Icon(
                                                          Icons.chair_rounded,
                                                          color: Colors.white70,
                                                          size: 22,
                                                        ),
                                                      ),
                                              ),
                                              const SizedBox(height: 8),
                                              if (isFilled) ...[
                                                Text(
                                                  friendName,
                                                  maxLines: 1,
                                                  overflow: TextOverflow.ellipsis,
                                                  textAlign: TextAlign.center,
                                                  style: const TextStyle(
                                                    color: Colors.white,
                                                    fontSize: 11,
                                                    fontWeight: FontWeight.w700,
                                                  ),
                                                ),
                                                const SizedBox(height: 3),
                                                Container(
                                                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                                  decoration: BoxDecoration(
                                                    color: const Color(0xFFFFCA28).withValues(alpha: 0.2),
                                                    borderRadius: BorderRadius.circular(8),
                                                  ),
                                                  child: Text(
                                                    relType,
                                                    style: const TextStyle(
                                                      color: Color(0xFFFFD54F),
                                                      fontSize: 9.5,
                                                      fontWeight: FontWeight.w800,
                                                    ),
                                                  ),
                                                ),
                                              ] else
                                                const Text(
                                                  'Waiting for\nsomeone',
                                                  textAlign: TextAlign.center,
                                                  style: TextStyle(
                                                    color: Colors.white54,
                                                    fontSize: 10.5,
                                                    height: 1.25,
                                                    fontWeight: FontWeight.w500,
                                                  ),
                                                ),
                                            ],
                                          ),
                                        ),
                                      ),
                                    );
                                  }),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 14),

                          // 2. Introduction (Screenshot 4)
                          Container(
                            width: double.infinity,
                            padding: const EdgeInsets.all(14),
                            decoration: BoxDecoration(
                              color: const Color(0xFF1B1828),
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(color: Colors.white.withValues(alpha: 0.06), width: 0.8),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text(
                                  'Introduction',
                                  style: TextStyle(color: AppColors.textMuted, fontSize: 12, fontWeight: FontWeight.bold),
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  model.intro.isNotEmpty ? model.intro : 'Suggest good friends',
                                  style: const TextStyle(color: Colors.white, fontSize: 14, height: 1.4),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 12),

                          // 3. Speaking Language (Screenshot 4)
                          Container(
                            width: double.infinity,
                            padding: const EdgeInsets.all(14),
                            decoration: BoxDecoration(
                              color: const Color(0xFF1B1828),
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(color: Colors.white.withValues(alpha: 0.06), width: 0.8),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text(
                                  'Speaking language',
                                  style: TextStyle(color: AppColors.textMuted, fontSize: 12, fontWeight: FontWeight.bold),
                                ),
                                const SizedBox(height: 8),
                                Wrap(
                                  spacing: 8,
                                  runSpacing: 8,
                                  children: (model.languages.isNotEmpty ? model.languages : ['Urdu', 'English'])
                                      .map(
                                        (lang) => Container(
                                          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 7),
                                          decoration: BoxDecoration(
                                            color: const Color(0xFF272438),
                                            borderRadius: BorderRadius.circular(20),
                                            border: Border.all(
                                              color: Colors.white.withValues(alpha: 0.08),
                                              width: 0.8,
                                            ),
                                          ),
                                          child: Text(
                                            lang,
                                            style: const TextStyle(
                                              color: Color(0xFFE2E8F0),
                                              fontSize: 12.5,
                                              fontWeight: FontWeight.w600,
                                            ),
                                          ),
                                        ),
                                      )
                                      .toList(),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 14),

                          // 4. Honor (Charm Level & Top Fans Badges - Screenshot 3)
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Padding(
                                padding: EdgeInsets.only(left: 4, bottom: 8),
                                child: Text(
                                  'Honor',
                                  style: TextStyle(color: Colors.white70, fontSize: 14, fontWeight: FontWeight.bold),
                                ),
                              ),
                              _buildCharmAndFansRow(model),
                            ],
                          ),
                          const SizedBox(height: 14),

                          // 5. Gifts Received > Card (Exact Folder-Tab Shape + Dynamic Admin Background & 3D Icon)
                          GiftsReceivedCard(
                            userId: model.id,
                            model: model,
                            bgImageUrl: _cardBgs['gifts_received_bg'],
                            topRightIconUrl: _cardBgs['gifts_received_icon'],
                          ),
                          const SizedBox(height: 14),

                          // 6. Gallery Card matching Screenshot 1 & 2
                          _buildGallerySection(),
                          const SizedBox(height: 14),
                        ],
                      ),

                      // Floating Emitting Love Hearts Stack
                      Positioned(
                        top: 24,
                        right: 24,
                        child: IgnorePointer(
                          ignoring: true,
                          child: Stack(
                            clipBehavior: Clip.none,
                            alignment: Alignment.center,
                            children: [
                              ..._hearts,
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),

          // Top Back Navigation Button & Options
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: SafeArea(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Container(
                      decoration: const BoxDecoration(
                        shape: BoxShape.circle,
                        color: Colors.black45,
                      ),
                      child: IconButton(
                        icon: const Icon(Icons.arrow_back_ios_new_rounded, color: Colors.white, size: 20),
                        onPressed: () => Navigator.pop(context),
                      ),
                    ),
                    Container(
                      decoration: const BoxDecoration(
                        shape: BoxShape.circle,
                        color: Colors.black45,
                      ),
                      child: IconButton(
                        icon: const Icon(Icons.more_vert_rounded, color: Colors.white, size: 22),
                        tooltip: 'More options',
                        onPressed: () {
                          showModalBottomSheet(
                            context: context,
                            backgroundColor: const Color(0xFF1B182C),
                            shape: const RoundedRectangleBorder(
                              borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
                            ),
                            builder: (sheetCtx) => SafeArea(
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  ListTile(
                                    leading: const Icon(Icons.flag_outlined, color: Color(0xFFFF5252)),
                                    title: Text(
                                      'Report ${model.name}',
                                      style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
                                    ),
                                    subtitle: const Text(
                                      'Child safety, abuse, or inappropriate content',
                                      style: TextStyle(color: Colors.white54, fontSize: 12),
                                    ),
                                    onTap: () {
                                      Navigator.pop(sheetCtx);
                                      SafetyReportSheet.show(
                                        context,
                                        targetType: 'user',
                                        reportedUserId: int.tryParse(model.id),
                                        targetId: int.tryParse(model.id),
                                        targetLabel: model.name,
                                      );
                                    },
                                  ),
                                  const Divider(color: Colors.white12, height: 1),
                                  ListTile(
                                    leading: const Icon(Icons.diamond_outlined, color: Colors.amber),
                                    title: const Text('Recharge Gems', style: TextStyle(color: Colors.white)),
                                    onTap: () {
                                      Navigator.pop(sheetCtx);
                                      _showRechargeSheet();
                                    },
                                  ),
                                  const Divider(color: Colors.white12, height: 1),
                                  ListTile(
                                    leading: const Icon(Icons.close_rounded, color: Colors.white60),
                                    title: const Text('Cancel', style: TextStyle(color: Colors.white70)),
                                    onTap: () => Navigator.pop(sheetCtx),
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
              ),
            ),
          ),

          // Sticky Bottom Bar matching Screenshot 1 & 2: (Circular Hi Button + Video Call Pill Button)
          Positioned(
            bottom: 0,
            left: 0,
            right: 0,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              decoration: BoxDecoration(
                color: const Color(0xFF0F0E18).withValues(alpha: 0.95),
                border: Border(
                  top: BorderSide(color: Colors.white.withValues(alpha: 0.08), width: 0.8),
                ),
              ),
              child: SafeArea(
                top: false,
                child: Row(
                  children: [
                    // Hi Button (Circular purple/lavender button on left matching Screenshot 1 & 2)
                    GestureDetector(
                      onTap: _sendHiGreeting,
                      child: Container(
                        width: 52,
                        height: 52,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          gradient: const LinearGradient(
                            colors: [Color(0xFFC084FC), Color(0xFF9333EA)],
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: const Color(0xFF9333EA).withValues(alpha: 0.45),
                              blurRadius: 10,
                              offset: const Offset(0, 3),
                            ),
                          ],
                        ),
                        child: Center(
                          child: Container(
                            width: 34,
                            height: 26,
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: const BorderRadius.only(
                                topLeft: Radius.circular(13),
                                topRight: Radius.circular(13),
                                bottomRight: Radius.circular(13),
                                bottomLeft: Radius.circular(4),
                              ),
                              boxShadow: [
                                BoxShadow(
                                  color: Colors.black.withValues(alpha: 0.12),
                                  blurRadius: 4,
                                  offset: const Offset(0, 1),
                                ),
                              ],
                            ),
                            child: const Center(
                              child: Text(
                                'Hi',
                                style: TextStyle(
                                  color: Color(0xFF9333EA),
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w900,
                                  fontStyle: FontStyle.italic,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),

                    // Video Call or Live Stream Action Bar
                    Expanded(
                      child: model.isLive
                          ? _buildLiveActionButton(model)
                          : GestureDetector(
                              onTap: _startVideoCall,
                              child: Container(
                                height: 52,
                                decoration: BoxDecoration(
                                  gradient: const LinearGradient(
                                    colors: [Color(0xFF8B2FC9), Color(0xFFC81E78), Color(0xFFE11D48)],
                                    begin: Alignment.centerLeft,
                                    end: Alignment.centerRight,
                                  ),
                                  borderRadius: BorderRadius.circular(26),
                                  boxShadow: [
                                    BoxShadow(
                                      color: const Color(0xFFE11D48).withValues(alpha: 0.45),
                                      blurRadius: 12,
                                      offset: const Offset(0, 4),
                                    ),
                                  ],
                                ),
                                child: Row(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    const Icon(Icons.call_rounded, color: Colors.white, size: 22),
                                    const SizedBox(width: 10),
                                    Column(
                                      mainAxisAlignment: MainAxisAlignment.center,
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        const Text(
                                          'Video Call!',
                                          style: TextStyle(
                                            color: Colors.white,
                                            fontSize: 15.5,
                                            fontWeight: FontWeight.w900,
                                            letterSpacing: 0.2,
                                          ),
                                        ),
                                        Row(
                                          children: [
                                            const Icon(Icons.diamond_rounded, color: Color(0xFFFFB74D), size: 12),
                                            const SizedBox(width: 3),
                                            Text(
                                              '${model.pricePerMin > 0 ? model.pricePerMin : 1800}/min',
                                              style: const TextStyle(
                                                color: Colors.white,
                                                fontSize: 11.5,
                                                fontWeight: FontWeight.w700,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                            ),
                    ),
                  ],
                ),
              ),
            ),
          ),

          // Floating Mini Live Stream Preview Corner Box (When host is currently Live)
          if (model.isLive && _showMiniLivePreview)
            _buildMiniLiveStreamFloatingPreview(model),
        ],
      ),
    );
  }

  Widget _buildLiveActionButton(ModelProfile model) {
    return AnimatedBuilder(
      animation: _shakeController,
      builder: (context, child) {
        final double shake = math.sin(_shakeController.value * 2 * math.pi) * 3.0;
        final double scale = 1.0 + (math.sin(_shakeController.value * math.pi) * 0.035);
        return Transform.translate(
          offset: Offset(shake, 0),
          child: Transform.scale(
            scale: scale,
            child: child,
          ),
        );
      },
      child: GestureDetector(
        onTap: () {
          Navigator.push(
            context,
            MaterialPageRoute(
              builder: (context) => LiveRoomScreen(
                host: model,
                liveId: model.activeLiveStreamId ?? model.id,
                channelName: model.liveChannelName ?? 'live_${model.id}',
                isHost: false,
              ),
            ),
          );
        },
        child: Container(
          height: 52,
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              colors: [Color(0xFFFF1744), Color(0xFFFF5252), Color(0xFFFF007F)],
              begin: Alignment.centerLeft,
              end: Alignment.centerRight,
            ),
            borderRadius: BorderRadius.circular(26),
            boxShadow: [
              BoxShadow(
                color: const Color(0xFFFF1744).withValues(alpha: 0.55),
                blurRadius: 14,
                spreadRadius: 1,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: const Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.videocam_rounded, color: Colors.white, size: 22),
              SizedBox(width: 8),
              Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'LIVE NOW 🔴',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 14,
                      fontWeight: FontWeight.w900,
                      letterSpacing: 0.3,
                    ),
                  ),
                  Text(
                    'Tap to Join Stream',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildMiniLiveStreamFloatingPreview(ModelProfile model) {
    return Positioned(
      top: 68,
      left: 14,
      child: Material(
        color: Colors.transparent,
        child: GestureDetector(
          onTap: () {
            Navigator.push(
              context,
              MaterialPageRoute(
                builder: (context) => LiveRoomScreen(
                  host: model,
                  liveId: model.activeLiveStreamId ?? model.id,
                  channelName: model.liveChannelName ?? 'live_${model.id}',
                  isHost: false,
                ),
              ),
            );
          },
          child: Container(
            width: 120,
            height: 160,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: const Color(0xFFFF1744),
                width: 2.2,
              ),
              boxShadow: [
                BoxShadow(
                  color: const Color(0xFFFF1744).withValues(alpha: 0.5),
                  blurRadius: 14,
                  spreadRadius: 1.5,
                ),
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.7),
                  blurRadius: 10,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(14),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  // Live Stream Thumbnail Image
                  CachedImageLoader(
                    imageUrl: model.coverPhotoUrl ?? model.avatarUrl,
                    fit: BoxFit.cover,
                  ),

                  // Subtle gradient
                  Container(
                    decoration: const BoxDecoration(
                      gradient: LinearGradient(
                        colors: [
                          Color(0x66000000),
                          Colors.transparent,
                          Color(0x88000000),
                        ],
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                      ),
                    ),
                  ),

                  // Top Left: Close Button (x) matching Screenshot 2
                  Positioned(
                    top: 6,
                    left: 6,
                    child: GestureDetector(
                      onTap: () {
                        setState(() {
                          _showMiniLivePreview = false;
                        });
                      },
                      child: Container(
                        padding: const EdgeInsets.all(3),
                        decoration: const BoxDecoration(
                          color: Colors.black54,
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(Icons.close_rounded, color: Colors.white, size: 14),
                      ),
                    ),
                  ),

                  // Center pulsating sound wave / live icon
                  const Center(
                    child: Icon(
                      Icons.play_circle_fill_rounded,
                      color: Colors.white,
                      size: 32,
                    ),
                  ),

                  // Bottom Right: Equalizer Waves + LIVE Badge matching Screenshot 2
                  Positioned(
                    bottom: 8,
                    right: 8,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                      decoration: BoxDecoration(
                        color: const Color(0xFFFF1744).withValues(alpha: 0.9),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.graphic_eq_rounded, color: Colors.white, size: 12),
                          SizedBox(width: 3),
                          Text(
                            'Live',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 10,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildCharmAndFansRow(ModelProfile model) {
    return Row(
      children: [
        // Left: Charm Level Badge (with Dynamic Admin Background Image)
        Expanded(
          child: Container(
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [Color(0xFF2C1935), Color(0xFF1B1325)],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: const Color(0xFFFFB300).withValues(alpha: 0.3),
                width: 0.8,
              ),
            ),
            child: _withCardBg(
              _cardBgs['charm_level_bg'],
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                child: Row(
              children: [
                // Diamond icon in gold rounded diamond box
                Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      colors: [Color(0xFFFFD54F), Color(0xFFFF8F00)],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                    borderRadius: BorderRadius.circular(10),
                    boxShadow: [
                      BoxShadow(
                        color: const Color(0xFFFF8F00).withValues(alpha: 0.4),
                        blurRadius: 6,
                      ),
                    ],
                  ),
                  child: const Center(
                    child: Text(
                      '💎',
                      style: TextStyle(fontSize: 18),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Text(
                        'Charm Level',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 13,
                          fontWeight: FontWeight.bold,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 4),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
                        decoration: BoxDecoration(
                          gradient: const LinearGradient(
                            colors: [Color(0xFFAB47BC), Color(0xFF7B1FA2)],
                          ),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(Icons.favorite, color: Color(0xFFFF80AB), size: 10),
                            const SizedBox(width: 3),
                            Text(
                              (_giftsData != null && _giftsData!.charmLevel.level > 0)
                                  ? _giftsData!.charmLevel.levelTag
                                  : (model.charmLevel > 0
                                      ? 'Lv.${model.charmLevel}'
                                      : (model.level > 0 ? 'Lv.${model.level}' : 'Lv.1')),
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 10,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
              ),
            ),
          ),
        ),
        const SizedBox(width: 10),

        // Right: Top Fans Badge (with Dynamic Admin Background Image -> opens full TopFansScreen!)
        Expanded(
          child: GestureDetector(
            onTap: () {
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => TopFansScreen(
                    hostUserId: model.id,
                    hostName: model.name,
                  ),
                ),
              );
            },
            child: Container(
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [Color(0xFF1E2248), Color(0xFF141732)],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: const Color(0xFF4F46E5).withValues(alpha: 0.35),
                  width: 0.8,
                ),
              ),
              child: _withCardBg(
                _cardBgs['top_fans_bg'],
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                  child: Row(
                children: [
                  Stack(
                    clipBehavior: Clip.none,
                    children: [
                      Container(
                        width: 36,
                        height: 36,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          border: Border.all(color: const Color(0xFFFFD700), width: 1.5),
                        ),
                        child: ClipOval(
                          child: (_giftsData?.topFan.avatarUrl.isNotEmpty == true)
                              ? CachedImageLoader(
                                  imageUrl: _giftsData!.topFan.avatarUrl,
                                  fit: BoxFit.cover,
                                )
                              : (model.avatarUrl.isNotEmpty
                                  ? CachedImageLoader(
                                      imageUrl: model.avatarUrl,
                                      fit: BoxFit.cover,
                                    )
                                  : const Icon(Icons.person, color: Colors.white70, size: 20)),
                        ),
                      ),
                      const Positioned(
                        top: -6,
                        left: -2,
                        child: Text('👑', style: TextStyle(fontSize: 12)),
                      ),
                    ],
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Text(
                          'Top Fans',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 13,
                            fontWeight: FontWeight.bold,
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                        const SizedBox(height: 3),
                        Text(
                          (_giftsData != null && _giftsData!.topFan.name.isNotEmpty && _giftsData!.topFan.name != 'No Top Fan yet')
                              ? _giftsData!.topFan.name
                              : (model.topFan.isNotEmpty && model.topFan != 'No Top Fan yet'
                                  ? model.topFan
                                  : 'No Top Fan'),
                          style: const TextStyle(
                            color: Color(0xFFFFD54F),
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    ),
      ],
    );
  }

  Future<void> _openRelationshipInviteSheet(int slotIndex) async {
    final types = _relationshipTypes.isNotEmpty
        ? _relationshipTypes
        : [
            {'id': 0, 'title': 'Couple', 'icon': '💑', 'gift_name': 'Love Ring', 'coin_cost': 5000, 'description': 'Present a Love Ring and invite to be your Couple.'},
            {'id': 0, 'title': 'Bestie', 'icon': '👯', 'gift_name': 'Star Crown', 'coin_cost': 3000, 'description': 'Present a Star Crown and invite to be your Bestie.'},
            {'id': 0, 'title': 'Soulmate', 'icon': '💖', 'gift_name': 'Flower Girl', 'coin_cost': 10000, 'description': 'Present a Flower Girl and invite to be your Soulmate.'},
          ];

    int selectedIdx = 0;
    bool sending = false;

    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => StatefulBuilder(
        builder: (sheetCtx, setSheetState) {
          final sel = types[selectedIdx];
          final title = sel['title']?.toString() ?? 'Soulmate';
          final icon = sel['icon']?.toString() ?? '💖';
          final giftName = sel['gift_name']?.toString() ?? '$title Gift';
          final cost = int.tryParse('${sel['coin_cost'] ?? 5000}') ?? 5000;
          final goalId = int.tryParse('${sel['id'] ?? 0}') ?? 0;
          final centerMediaUrl = sel['center_media_url']?.toString() ?? '';
          final isCenterVideo = sel['center_media_type'] == 'video' || _isVideoAsset(centerMediaUrl);
          final giftMediaUrl = sel['gift_media_url']?.toString() ?? '';
          final isGiftVideo = sel['gift_media_type'] == 'video' || _isVideoAsset(giftMediaUrl);

          return Container(
            padding: const EdgeInsets.fromLTRB(18, 16, 18, 26),
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [Color(0xFFFFF3D6), Color(0xFFFFE4B5)],
              ),
              borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
            ),
            child: SafeArea(
              top: false,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      const SizedBox(width: 28),
                      const Expanded(
                        child: Text(
                          'Relationship',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: Color(0xFF1F162B), fontSize: 18, fontWeight: FontWeight.w900),
                        ),
                      ),
                      GestureDetector(
                        onTap: () => Navigator.pop(sheetCtx),
                        child: const Icon(Icons.close_rounded, color: Color(0xFF3F354D), size: 24),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),

                  // Tabs: Couple | Bestie | Soulmate (Admin-configurable!)
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: List.generate(types.length, (i) {
                        final active = i == selectedIdx;
                        return GestureDetector(
                          onTap: () => setSheetState(() => selectedIdx = i),
                          child: Container(
                            margin: const EdgeInsets.symmetric(horizontal: 5),
                            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 9),
                            decoration: BoxDecoration(
                              color: active ? Colors.white : Colors.black.withValues(alpha: 0.14),
                              borderRadius: BorderRadius.circular(22),
                            ),
                            child: Text(
                              types[i]['title']?.toString() ?? 'Friend',
                              style: TextStyle(
                                color: active ? const Color(0xFF1F162B) : Colors.white,
                                fontSize: 13.5,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                        );
                      }),
                    ),
                  ),
                  const SizedBox(height: 16),

                  // Golden Gradient Couple Banner matching reference screenshot
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [Color(0xFFF5B727), Color(0xFFE58C45)],
                      ),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Column(
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: [
                            Column(
                              children: [
                                CircleAvatar(
                                  radius: 32,
                                  backgroundColor: Colors.white24,
                                  backgroundImage: _myUserAvatar.isNotEmpty
                                      ? NetworkImage(CachedImageLoader.normalize(_myUserAvatar))
                                      : null,
                                  child: _myUserAvatar.isEmpty
                                      ? const Icon(Icons.person, color: Colors.white, size: 28)
                                      : null,
                                ),
                                const SizedBox(height: 6),
                                SizedBox(
                                  width: 82,
                                  child: Text(
                                    _myUserName,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    textAlign: TextAlign.center,
                                    style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w700),
                                  ),
                                ),
                              ],
                            ),
                            // Center Animation Video / Image touching both avatars flush!
                            Transform.translate(
                              offset: const Offset(0, -10),
                              child: SizedBox(
                                width: 76,
                                height: 60,
                                child: Center(
                                  child: (centerMediaUrl.isNotEmpty && isCenterVideo)
                                      ? ClipRRect(
                                          borderRadius: BorderRadius.circular(14),
                                          child: buildAnimatedVideoFrameOverlay(
                                            CachedImageLoader.normalize(centerMediaUrl),
                                            size: 72,
                                            scale: 1.12,
                                          ),
                                        )
                                      : (centerMediaUrl.isNotEmpty && isGiftPlayerFormat(CachedImageLoader.normalize(centerMediaUrl)))
                                          ? buildGiftPlayerAssetView(
                                              CachedImageLoader.normalize(centerMediaUrl),
                                              width: 74,
                                              height: 58,
                                              loops: 0,
                                            )
                                          : centerMediaUrl.isNotEmpty
                                              ? CachedImageLoader(
                                                  imageUrl: CachedImageLoader.normalize(centerMediaUrl),
                                                  width: 74,
                                                  height: 58,
                                                  fit: BoxFit.contain,
                                                )
                                              : Text(icon, style: const TextStyle(fontSize: 34)),
                                ),
                              ),
                            ),
                            Column(
                              children: [
                                CircleAvatar(
                                  radius: 32,
                                  backgroundColor: Colors.white24,
                                  backgroundImage: _currentModel.avatarUrl.isNotEmpty
                                      ? NetworkImage(CachedImageLoader.normalize(_currentModel.avatarUrl))
                                      : null,
                                  child: _currentModel.avatarUrl.isEmpty
                                      ? const Icon(Icons.person, color: Colors.white, size: 28)
                                      : null,
                                ),
                                const SizedBox(height: 6),
                                SizedBox(
                                  width: 82,
                                  child: Text(
                                    _currentModel.name,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    textAlign: TextAlign.center,
                                    style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w700),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                        const SizedBox(height: 14),
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.90),
                            borderRadius: BorderRadius.circular(16),
                          ),
                          child: Row(
                            children: [
                              Container(
                                width: 54,
                                height: 54,
                                clipBehavior: Clip.antiAlias,
                                decoration: BoxDecoration(
                                  color: const Color(0xFFFFF3D6),
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: Center(
                                  child: (giftMediaUrl.isNotEmpty && isGiftVideo)
                                      ? buildAnimatedVideoFrameOverlay(
                                          CachedImageLoader.normalize(giftMediaUrl),
                                          size: 54,
                                          scale: 1.08,
                                        )
                                      : (giftMediaUrl.isNotEmpty && isGiftPlayerFormat(CachedImageLoader.normalize(giftMediaUrl)))
                                          ? buildGiftPlayerAssetView(
                                              CachedImageLoader.normalize(giftMediaUrl),
                                              width: 52,
                                              height: 52,
                                              loops: 0,
                                            )
                                          : giftMediaUrl.isNotEmpty
                                              ? CachedImageLoader(
                                                  imageUrl: CachedImageLoader.normalize(giftMediaUrl),
                                                  width: 52,
                                                  height: 52,
                                                  fit: BoxFit.contain,
                                                )
                                              : Text(icon, style: const TextStyle(fontSize: 26)),
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      giftName,
                                      style: const TextStyle(color: Color(0xFF1F162B), fontSize: 14.5, fontWeight: FontWeight.w900),
                                    ),
                                    const SizedBox(height: 3),
                                    Text(
                                      'Present $giftName and invite ${_currentModel.name} to be your $title.',
                                      style: const TextStyle(color: Color(0xFF5A4E69), fontSize: 12, height: 1.3),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),

                  SizedBox(
                    width: double.infinity,
                    height: 50,
                    child: ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFFE91E63),
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(26)),
                      ),
                      onPressed: sending
                          ? null
                          : () async {
                              setSheetState(() => sending = true);
                              final res = await RankLeaderboardService.inviteCloseFriend(
                                hostUserId: _currentModel.id,
                                relationshipGoalId: goalId,
                                relationshipType: title,
                                slotIndex: slotIndex,
                              );
                              if (!mounted) return;
                              setSheetState(() => sending = false);
                              final ok = res['status'] == true || res['success'] == true;
                              if (ok) {
                                final rem = int.tryParse('${res['remaining_coins'] ?? _viewerCoins}') ?? _viewerCoins;
                                WalletApiService.updateCachedCoins(rem);
                                Navigator.pop(sheetCtx);
                                _loadCloseFriends();
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    content: Text(res['message']?.toString() ?? 'Invited successfully!'),
                                    backgroundColor: const Color(0xFF10B981),
                                  ),
                                );
                              } else {
                                final msg = res['message']?.toString() ?? 'Failed to invite';
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(content: Text(msg), backgroundColor: Colors.redAccent),
                                );
                                if (msg.toLowerCase().contains('insufficient') || msg.toLowerCase().contains('coin')) {
                                  Navigator.pop(sheetCtx);
                                  await Navigator.push(
                                    context,
                                    MaterialPageRoute(builder: (_) => const WalletScreen(initialTabIndex: 0)),
                                  );
                                  if (mounted) _loadCloseFriends();
                                }
                              }
                            },
                      child: sending
                          ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                          : Text(
                              'Invite as $title  •  💎 $cost Coins',
                              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w900),
                            ),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  bool _isVideoAsset(String? url) {
    if (url == null || url.isEmpty) return false;
    final l = url.toLowerCase();
    return l.contains('.mp4') || l.contains('.webm') || l.contains('.mov') || l.contains('.m4v');
  }

  Widget _buildGallerySection() {
    return FolderTabShowcaseCard(
      gradientColors: const [
        Color(0xFF47255C), // Lavender-purple folder tab matching reference screenshot
        Color(0xFF241638),
      ],
      innerTrayColor: const Color(0xFF181229).withValues(alpha: 0.90),
      bgImageUrl: _cardBgs['gallery_bg'],
      topRightIconUrl: _cardBgs['gallery_icon'],
      fallbackTopRightIcon: const Text('👑', style: TextStyle(fontSize: 42)),
      headerTitle: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Text(
            'Gallery',
            style: TextStyle(color: Color(0xFFE9B8FF), fontSize: 15.5, fontWeight: FontWeight.w800),
          ),
          const SizedBox(width: 6),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 1.5),
            decoration: BoxDecoration(
              color: const Color(0xFFE9B8FF).withValues(alpha: 0.2),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Text(
              '${_hostGallery.length}',
              style: const TextStyle(color: Color(0xFFE9B8FF), fontSize: 11, fontWeight: FontWeight.bold),
            ),
          ),
        ],
      ),
      child: _hostGallery.isEmpty
          ? const Padding(
              padding: EdgeInsets.symmetric(vertical: 16),
              child: Center(
                child: Text(
                  'No gallery items yet',
                  style: TextStyle(color: Colors.white54, fontSize: 12.5),
                ),
              ),
            )
          : SizedBox(
              height: 92,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: _hostGallery.length,
                separatorBuilder: (_, __) => const SizedBox(width: 10),
                itemBuilder: (ctx, i) {
                  final item = _hostGallery[i];
                  final raw = item['media_url']?.toString() ?? '';
                  final clean = raw.isNotEmpty ? CachedImageLoader.normalize(raw) : '';
                  final isVid = item['media_type'] == 'video' || _isVideoAsset(clean);

                  Widget thumb;
                  if (clean.isNotEmpty && isVid) {
                    thumb = SizedBox(
                      width: 54,
                      height: 54,
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(12),
                        child: buildAnimatedVideoFrameOverlay(clean, size: 54, scale: 1.06),
                      ),
                    );
                  } else if (clean.isNotEmpty && isGiftPlayerFormat(clean)) {
                    thumb = SizedBox(
                      width: 54,
                      height: 54,
                      child: buildGiftPlayerAssetView(clean, width: 54, height: 54, loops: 0),
                    );
                  } else if (clean.isNotEmpty) {
                    thumb = ClipRRect(
                      borderRadius: BorderRadius.circular(12),
                      child: CachedImageLoader(imageUrl: clean, width: 54, height: 54, fit: BoxFit.contain),
                    );
                  } else {
                    thumb = const Icon(Icons.auto_awesome_rounded, color: Color(0xFFFFD54F), size: 32);
                  }

                  return Container(
                    width: 86,
                    padding: const EdgeInsets.all(6),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.3),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: const Color(0xFFF472B6).withValues(alpha: 0.35)),
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        thumb,
                        const SizedBox(height: 5),
                        Text(
                          item['title']?.toString() ?? 'Item',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.center,
                          style: const TextStyle(color: Colors.white70, fontSize: 10.5, fontWeight: FontWeight.w600),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
    );
  }

}

// Helper Widget for Floating Rising Love Reaction Particles matching Screenshot 3
class _FloatingHeart extends StatefulWidget {
  final ValueChanged<Key> onComplete;

  const _FloatingHeart({
    required super.key,
    required this.onComplete,
  });

  @override
  State<_FloatingHeart> createState() => _FloatingHeartState();
}

class _FloatingHeartState extends State<_FloatingHeart>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  late Animation<double> _opacity;
  late Animation<double> _translateY;
  late double _randomX;

  @override
  void initState() {
    super.initState();
    _randomX = (math.Random().nextDouble() - 0.5) * 40;

    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1800),
    )..forward().then((_) {
        widget.onComplete(widget.key!);
      });

    _opacity = Tween<double>(begin: 1.0, end: 0.0).animate(
      CurvedAnimation(
        parent: _controller,
        curve: const Interval(0.5, 1.0, curve: Curves.easeOut),
      ),
    );

    _translateY = Tween<double>(begin: 0.0, end: -120.0).animate(
      CurvedAnimation(parent: _controller, curve: Curves.easeOut),
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, child) {
        return Transform.translate(
          offset: Offset(_randomX, _translateY.value),
          child: Opacity(
            opacity: _opacity.value,
            child: const Icon(
              Icons.favorite_rounded,
              color: Color(0xFFFF4081),
              size: 22,
            ),
          ),
        );
      },
    );
  }
}
