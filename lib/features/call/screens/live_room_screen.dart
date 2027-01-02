import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'package:agora_rtc_engine/agora_rtc_engine.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:livekit_client/livekit_client.dart' hide VideoDimensions;
import 'package:permission_handler/permission_handler.dart';
import 'package:wakelock_plus/wakelock_plus.dart';
import '../../../main.dart';
import '../../../core/constants/api_constants.dart';
import '../../../core/models/model_profile.dart';
import '../../../core/services/signaling_service.dart';
import '../../../core/services/feature_permission_service.dart';
import '../../../core/services/live_sync_service.dart';
import '../../../core/services/realtime_ajax_service.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/app_logger.dart';
import '../../../core/widgets/cached_image_loader.dart';
import '../../../core/widgets/host_ended_room_screen.dart';
import '../../../core/widgets/gift_player_bridge.dart';
import '../../../core/widgets/safety_report_sheet.dart';
import '../../auth/services/auth_api_service.dart';
import '../../wallet/services/wallet_api_service.dart';
import '../../wallet/widgets/recharge_gems_sheet.dart';
import '../services/beauty_filter_engine.dart';
import '../services/call_api_service.dart';
import '../services/live_streaming_api_service.dart';
import '../services/pip_call_overlay.dart';
import '../services/streaming_service.dart';
import '../widgets/camera_filter_tray.dart';
import '../widgets/in_call_profile_sheet.dart';
import '../widgets/in_call_gift_sheet.dart';
import '../widgets/gift_animation_overlay.dart';
import '../widgets/top_gift_alert_banner.dart';
import '../../live_gift_ticker/models/gift_ticker_models.dart';
import '../../live_gift_ticker/widgets/live_gift_ticker.dart';
import '../widgets/host_on_call_photo_carousel.dart';
import '../../../core/services/gifts_api_service.dart';
import '../../../core/services/hive_cache_service.dart';
import '../../games/widgets/live_room_game_sheet.dart';
import '../widgets/live_room_discovery_sheets.dart';
import '../widgets/live_follow_gift_popup.dart';
import 'video_call_screen.dart';

/// Auto-hiding Animated VS Overlay when Co-Host / PK connects (auto-hides after 2 seconds)
class CoHostVSBanner extends StatefulWidget {
  final String hostName;
  final String guestName;
  final String? hostAvatar;
  final String? guestAvatar;
  final String? pkMediaUrl;
  final Color leftColor;
  final Color rightColor;
  final bool showEmblem;
  final double pkWidthPercent;
  final double pkHeight;
  final double pkAvatarSize;

  const CoHostVSBanner({
    super.key,
    required this.hostName,
    required this.guestName,
    this.hostAvatar,
    this.guestAvatar,
    this.pkMediaUrl,
    this.leftColor = const Color(0xFFE11D48),
    this.rightColor = const Color(0xFF2563EB),
    this.showEmblem = true,
    this.pkWidthPercent = 92,
    this.pkHeight = 210,
    this.pkAvatarSize = 48,
  });

  @override
  State<CoHostVSBanner> createState() => _CoHostVSBannerState();
}

class _CoHostVSBannerState extends State<CoHostVSBanner> {
  bool _visible = true;
  Timer? _autoHideTimer;

  @override
  void initState() {
    super.initState();
    _autoHideTimer = Timer(const Duration(seconds: 2), () {
      if (mounted) setState(() => _visible = false);
    });
  }

  @override
  void dispose() {
    _autoHideTimer?.cancel();
    super.dispose();
  }

  bool _isRasterImage(String? url) {
    if (url == null || url.isEmpty) return false;
    final clean = url.split('?').first.toLowerCase();
    return clean.endsWith('.png') ||
        clean.endsWith('.jpg') ||
        clean.endsWith('.jpeg') ||
        clean.endsWith('.webp') ||
        clean.endsWith('.gif');
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.showEmblem || !_visible) return const SizedBox.shrink();
    return SizedBox.expand(
      child: IgnorePointer(
        child: AnimatedOpacity(
          opacity: _visible ? 1.0 : 0.0,
          duration: const Duration(milliseconds: 320),
          child: Container(
            color: const Color(0xEE0D071B),
            alignment: Alignment.center,
            child: Container(
              width: MediaQuery.of(context).size.width * (widget.pkWidthPercent / 100.0).clamp(0.5, 1.0),
              height: widget.pkHeight.clamp(120.0, 420.0),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(20),
                gradient: LinearGradient(
                  colors: [
                    widget.leftColor.withValues(alpha: 0.95),
                    const Color(0xFF1A0F2E).withValues(alpha: 0.95),
                    widget.rightColor.withValues(alpha: 0.95),
                  ],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                border: Border.all(color: const Color(0xFFFFE47A), width: 1.8),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.65),
                    blurRadius: 24,
                    spreadRadius: 4,
                  ),
                ],
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(18),
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    if (_isRasterImage(widget.pkMediaUrl))
                      Positioned.fill(
                        child: Image.network(
                          widget.pkMediaUrl!,
                          fit: BoxFit.cover,
                          errorBuilder: (_, _, _) => const SizedBox.shrink(),
                        ),
                      ),

                    // Top PK Wings Crest
                    Positioned(
                      top: 8,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                        decoration: BoxDecoration(
                          gradient: const LinearGradient(
                            colors: [Color(0xFFFFD54F), Color(0xFFFF6D00)],
                          ),
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(color: Colors.white, width: 1.2),
                        ),
                        child: const Text(
                          '⚡ PK BATTLE ⚡',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 12,
                            fontWeight: FontWeight.w900,
                            letterSpacing: 0.6,
                          ),
                        ),
                      ),
                    ),

                    // Both Joined Users' Profile Pictures & Names INSIDE the PK Frame right next to VS
                    Padding(
                      padding: const EdgeInsets.fromLTRB(22, 34, 22, 12),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Expanded(
                            child: _buildSideUser(widget.hostName, widget.hostAvatar, const Color(0xFFFFE47A)),
                          ),
                          const Padding(
                            padding: EdgeInsets.symmetric(horizontal: 10),
                            child: Text(
                              'VS',
                              style: TextStyle(
                                color: Color(0xFFFFD54F),
                                fontSize: 32,
                                fontWeight: FontWeight.w900,
                                fontStyle: FontStyle.italic,
                                shadows: [
                                  Shadow(color: Colors.black87, blurRadius: 8, offset: Offset(0, 2)),
                                ],
                              ),
                            ),
                          ),
                          Expanded(
                            child: _buildSideUser(widget.guestName, widget.guestAvatar, const Color(0xFF38BDF8)),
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
    );
  }

  Widget _buildSideUser(String name, String? avatar, Color ringColor) {
    final sz = widget.pkAvatarSize.clamp(28.0, 96.0);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: sz,
          height: sz,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(color: ringColor, width: 2),
          ),
          child: ClipOval(
            child: (avatar != null && avatar.isNotEmpty)
                ? CachedImageLoader(imageUrl: avatar, width: sz, height: sz, fit: BoxFit.cover)
                : CircleAvatar(
                    backgroundColor: Colors.black54,
                    child: Icon(Icons.person, color: Colors.white, size: sz * 0.48),
                  ),
          ),
        ),
        const SizedBox(height: 4),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
          decoration: BoxDecoration(
            color: Colors.black54,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Text(
            name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w800),
          ),
        ),
      ],
    );
  }
}

class ActiveLiveSession {
  final dynamic liveId;
  final String channelName;
  final RtcEngine? rtcEngine;
  final Room? liveKitRoom;
  final int? hostUid;
  final int? guestUid;
  final int myUid;
  final bool isGuestConnected;
  final int viewerCount;
  final int diamondsEarned;

  ActiveLiveSession({
    required this.liveId,
    required this.channelName,
    this.rtcEngine,
    this.liveKitRoom,
    this.hostUid,
    this.guestUid,
    required this.myUid,
    required this.isGuestConnected,
    required this.viewerCount,
    required this.diamondsEarned,
  });
}

class LiveHeart {
  final Key key;
  final double left;
  final Color color;

  LiveHeart({required this.key, required this.left, required this.color});
}

class LiveRoomScreen extends StatefulWidget {
  final ModelProfile host;
  final dynamic liveId;
  final String? channelName;
  final String? title;
  final bool isHost;
  final Map<String, dynamic>? initialSessionData;

  const LiveRoomScreen({
    super.key,
    required this.host,
    this.liveId,
    this.channelName,
    this.title,
    this.isHost = false,
    this.initialSessionData,
  });

  /// Pause active Live Stream microphone & audio engine while a 1-to-1 private call is active.
  static Future<void> pauseAudioForPrivateCall() =>
      _LiveRoomScreenState.pauseAudioForPrivateCall();

  /// Resume active Live Stream microphone & audio engine once the 1-to-1 private call ends.
  static Future<void> resumeAudioAfterPrivateCall() =>
      _LiveRoomScreenState.resumeAudioAfterPrivateCall();

  @override
  State<LiveRoomScreen> createState() => _LiveRoomScreenState();
}

class _LiveRoomScreenState extends State<LiveRoomScreen> with TickerProviderStateMixin {
  static ActiveLiveSession? _activeSession;

  final GlobalKey<GiftAnimationOverlayState> _giftAnimKey = GlobalKey<GiftAnimationOverlayState>();
  final GlobalKey<TopGiftBannerOverlayState> _topGiftBannerKey = GlobalKey<TopGiftBannerOverlayState>();
  final LiveGiftTickerController _giftTickerController = LiveGiftTickerController();
  final ChinchinsGiftQueue _giftQueue = ChinchinsGiftQueue();
  final List<Map<String, dynamic>> _liveComments = [];
  final TextEditingController _commentController = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  final List<LiveHeart> _hearts = [];
  final Random _rnd = Random();

  FilterPreset _currentFilter = BeautyFilterEngine.presets[0]; // Default Original (Admin-gated)
  bool _isFollowing = false;
  bool _showFollowGiftPopup = false;
  Timer? _followPopupDelayTimer;
  int _viewerCount = 0;
  int _likeCount = 0;
  int _diamondsEarned = 0;
  int _roseComboCount = 0;
  Timer? _roseComboTimer;
  dynamic _activeLiveId;
  String _activeChannelName = '';

  // Host Private Call State
  bool _isHostOnPrivateCall = false;
  List<String> _hostGalleryPhotos = [];
  String? _hostBackSoonText;
  StreamSubscription? _privateCallStatusSub;
  StreamSubscription? _incomingCallSub;
  StreamSubscription? _callAcceptedSub;
  StreamSubscription? _callEndedSub;
  StreamSubscription? _callCancelledSub;
  StreamSubscription? _callRejectedSub;

  // PK Battle State
  int _hostPkScore = 0;
  int _challengerPkScore = 0;
  int _pkSecondsRemaining = 180;
  Timer? _pkBattleTimer;

  // Live Session Elapsed Duration Timer (HH:MM:SS e.g. 00:45:26)
  int _liveElapsedSeconds = 0;
  Timer? _liveSessionTimer;
  List<String> _topViewerAvatars = [];
  
  // LiveKit RTC State
  Room? _liveKitRoom;
  LocalVideoTrack? _localVideoTrack;
  OverlayEntry? _incomingCallOverlayEntry;
  Timer? _incomingCallOverlayTimer;
  List<VideoTrack> _activeVideos = [];
  EventsListener<RoomEvent>? _liveKitListener;
  bool _isLiveKitConnected = false;

  // Agora RTC Fallback State
  RtcEngine? _rtcEngine;
  bool _isAgoraReady = false;
  int? _hostUid;
  int? _guestUid;
  int _myUid = 0;
  bool _isGuestConnected = false;
  bool _isGuestConnecting = false;
  bool _isAudioMuted = false;
  bool _isCameraOff = false;

  // Current Authenticated User Info for Comments
  Map<String, dynamic>? _mySavedUser;
  String _myDisplayName = 'You';
  String _myAvatarUrl = '';
  int _myLevel = 1;

  // Join Requests Queue for Host
  final List<Map<String, dynamic>> _pendingJoinRequests = [];
  final Set<String> _acceptedCoHostUserIds = {};

  // Real-time Stream Subscriptions
  StreamSubscription? _msgSub;
  StreamSubscription? _giftSub;
  StreamSubscription? _joinReqSub;
  StreamSubscription? _joinRespSub;
  StreamSubscription? _seatRequestSub;
  StreamSubscription? _coHostAcceptedSub;
  StreamSubscription? _guestKickedSub;
  StreamSubscription? _streamEndedSub;
  StreamSubscription? _streamStatusSub;
  StreamSubscription? _cohostStatusSub;
  StreamSubscription? _muteSub;
  StreamSubscription? _likeSub;
  StreamSubscription? _viewerSub;
  Timer? _streamHealthTimer;
  static Future<void> pauseAudioForPrivateCall() async {
    try {
      await _activeLiveInstance?._pauseForPrivateCall();
    } catch (_) {}
  }

  static Future<void> resumeAudioAfterPrivateCall() async {
    try {
      await _activeLiveInstance?._resumeAfterPrivateCall();
    } catch (_) {}
  }

  static _LiveRoomScreenState? _activeLiveInstance;

  bool _isExitingEndedStream = false;
  bool _pausedForPrivateCall = false;
  Timer? _liveAjaxSyncTimer;
  int _lastLiveAjaxGiftId = 0;
  bool _liveAjaxPrimed = false;
  final Set<int> _playedLiveAjaxGiftIds = {};

  void _startLiveRoomAjaxSync() {
    _liveAjaxSyncTimer?.cancel();
    _liveAjaxSyncTimer = Timer.periodic(const Duration(milliseconds: 1500), (_) async {
      if (!mounted || _isExitingEndedStream) return;
      final data = await RealtimeAjaxService.pollLiveSync(
        liveId: _activeLiveId?.toString(),
        channelName: _activeChannelName,
        hostId: widget.host.id,
        afterGiftId: _lastLiveAjaxGiftId,
      );
      if (!mounted || data == null || _isExitingEndedStream) return;

      final vCount = int.tryParse('${data['viewer_count'] ?? ''}');
      if (vCount != null && vCount > 0 && vCount != _viewerCount) {
        setState(() => _viewerCount = vCount);
      }

      final latestId = int.tryParse('${data['latest_gift_id'] ?? 0}') ?? _lastLiveAjaxGiftId;
      final gifts = (data['gifts'] is List) ? (data['gifts'] as List) : const [];

      if (!_liveAjaxPrimed) {
        _liveAjaxPrimed = true;
        _lastLiveAjaxGiftId = latestId;
        for (final g in gifts) {
          if (g is Map) {
            final gid = int.tryParse('${g['id'] ?? 0}') ?? 0;
            if (gid > 0) _playedLiveAjaxGiftIds.add(gid);
          }
        }
      } else if (gifts.isNotEmpty) {
        _lastLiveAjaxGiftId = latestId;
        final saved = HiveCacheService.getCachedUserProfile();
        final myId = int.tryParse('${saved?['id'] ?? saved?['user_id'] ?? 0}') ?? 0;

        for (final raw in gifts) {
          if (raw is! Map) continue;
          final gid = int.tryParse('${raw['id'] ?? 0}') ?? 0;
          if (gid <= 0 || !_playedLiveAjaxGiftIds.add(gid)) continue;

          final coins = int.tryParse('${raw['total_coins'] ?? 0}') ?? 0;
          if (coins > 0 && mounted) {
            setState(() => _diamondsEarned += coins);
          }

          final senderId = int.tryParse('${raw['sender_id'] ?? 0}') ?? 0;
          if (myId > 0 && senderId == myId) continue;

          final gName = raw['gift_name']?.toString() ?? 'Gift';
          final animUrl = (raw['animation_url']?.toString().isNotEmpty == true)
              ? raw['animation_url'].toString()
              : (raw['icon_url']?.toString() ?? '');
          final senderName = raw['sender_name']?.toString() ?? 'Viewer';

          _giftAnimKey.currentState?.playGiftAnimationDynamic(
            giftName: gName,
            animationUrl: animUrl,
            senderName: senderName,
            coins: coins > 0 ? coins : 10,
          );
        }
      }

      if (!widget.isHost && data['is_ended'] == true && !_isExitingEndedStream) {
        _isExitingEndedStream = true;
        _liveAjaxSyncTimer?.cancel();
        try {
          await _rtcEngine?.leaveChannel();
          await _rtcEngine?.release();
          _rtcEngine = null;
        } catch (_) {}
        try {
          await _liveKitRoom?.disconnect();
        } catch (_) {}
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Live broadcast has ended.'), duration: Duration(seconds: 2)),
          );
          Navigator.of(context).pop();
        }
      }
    });
  }

  Future<void> _pauseForPrivateCall() async {
    _pausedForPrivateCall = true;
    // Agora Flutter SDK uses a singleton native RtcEngine on Android/iOS.
    // Fully leave & release the live room engine so the 1-to-1 call gets clean mic & speaker audio!
    if (_rtcEngine != null) {
      try {
        await _rtcEngine!.leaveChannel();
        await _rtcEngine!.release();
      } catch (_) {}
      _rtcEngine = null;
      _isAgoraReady = false;
    }
    try {
      await _liveKitRoom?.localParticipant?.setMicrophoneEnabled(false);
    } catch (_) {}
  }

  Future<void> _resumeAfterPrivateCall() async {
    if (!_pausedForPrivateCall || !mounted) return;
    _pausedForPrivateCall = false;
    if (_rtcEngine == null && StreamingService.cachedIsAgora && !_isExitingEndedStream) {
      await _initLiveRoom();
      return;
    }
    try {
      await _liveKitRoom?.localParticipant?.setMicrophoneEnabled(!_isAudioMuted);
    } catch (_) {}
  }

  @override
  void initState() {
    super.initState();
    _activeLiveInstance = this;
    try {
      WakelockPlus.enable();
    } catch (_) {}
    _activeLiveId = widget.liveId;
    _activeChannelName = widget.channelName ?? 'live_${widget.host.id}_${DateTime.now().millisecondsSinceEpoch}';
    if (widget.initialSessionData != null) {
      final initViewers = widget.initialSessionData!['viewer_count'] ?? widget.initialSessionData!['current_viewers'];
      if (initViewers != null) {
        _viewerCount = int.tryParse('$initViewers') ?? 0;
      }
      final initLikes = widget.initialSessionData!['likes_count'];
      if (initLikes != null) {
        _likeCount = int.tryParse('$initLikes') ?? 0;
      }
      final initDiamonds = widget.initialSessionData!['total_diamonds_earned'] ?? widget.initialSessionData!['session_diamonds'];
      if (initDiamonds != null) {
        _diamondsEarned = int.tryParse('$initDiamonds') ?? 0;
      }
    }
    _startPkBattleTimer();
    _startLiveSessionTimer();
    _startLiveRoomAjaxSync();
    _fetchRealTopViewers();

    if (_activeSession != null &&
        (_activeSession!.liveId == widget.liveId || _activeSession!.channelName == _activeChannelName)) {
      _rtcEngine = _activeSession!.rtcEngine;
      _liveKitRoom = _activeSession!.liveKitRoom;
      _hostUid = _activeSession!.hostUid;
      _guestUid = _activeSession!.guestUid;
      _myUid = _activeSession!.myUid;
      _isGuestConnected = _activeSession!.isGuestConnected;
      _viewerCount = _activeSession!.viewerCount;
      _diamondsEarned = _activeSession!.diamondsEarned;
      _isAgoraReady = _rtcEngine != null;
      _isLiveKitConnected = _liveKitRoom != null;
      _activeSession = null;
    } else {
      _initLiveRoom();
    }

    _checkFollowStatus();
    _loadMyUserData();
    if (!widget.isHost) {
      _followPopupDelayTimer = Timer(const Duration(milliseconds: 3500), () {
        if (mounted && !_isFollowing) {
          setState(() => _showFollowGiftPopup = true);
        }
      });
    }
    FeaturePermissionService.instance.refreshPermissions().then((allowed) {
      if (!allowed && mounted) {
        setState(() => _currentFilter = BeautyFilterEngine.presets[0]);
        BeautyFilterEngine.resetAgoraEngine(_rtcEngine);
      }
    });
  }

  Future<void> _loadMyUserData() async {
    try {
      final saved = await AuthApiService.getSavedUser();
      if (saved != null && mounted) {
        setState(() {
          _mySavedUser = saved;
          _myDisplayName = saved['display_name'] ?? saved['name'] ?? 'You';
          _myAvatarUrl = saved['avatar_url'] ?? saved['avatar'] ?? '';
          final lvl = saved['level'] ?? saved['level_number'] ?? saved['current_level'];
          _myLevel = lvl is int ? lvl : (int.tryParse('$lvl') ?? 1);
          final uid = saved['id'] ?? saved['user_id'];
          if (uid != null) {
            _myUid = uid is int ? uid : (int.tryParse('$uid') ?? _myUid);
          }
        });
      }
    } catch (_) {}
  }

  void _removeIncomingCallOverlay() {
    _incomingCallOverlayTimer?.cancel();
    _incomingCallOverlayTimer = null;
    if (_incomingCallOverlayEntry != null) {
      try {
        _incomingCallOverlayEntry?.remove();
      } catch (_) {}
      _incomingCallOverlayEntry = null;
    }
  }

  @override
  void dispose() {
    if (_activeLiveInstance == this) {
      _activeLiveInstance = null;
    }
    _liveAjaxSyncTimer?.cancel();
    try {
      ScaffoldMessenger.of(context).clearSnackBars();
      ScaffoldMessenger.of(context).hideCurrentSnackBar();
    } catch (_) {}
    try {
      WakelockPlus.disable();
    } catch (_) {}
    _removeIncomingCallOverlay();
    _pkBattleTimer?.cancel();
    _liveSessionTimer?.cancel();
    _followPopupDelayTimer?.cancel();
    _privateCallStatusSub?.cancel();
    _incomingCallSub?.cancel();
    _callAcceptedSub?.cancel();
    _callEndedSub?.cancel();
    _callCancelledSub?.cancel();
    _callRejectedSub?.cancel();
    try {
      _localVideoTrack?.stop();
      _localVideoTrack = null;
    } catch (_) {}
    _roseComboTimer?.cancel();
    _msgSub?.cancel();
    _giftSub?.cancel();
    _joinReqSub?.cancel();
    _joinRespSub?.cancel();
    _seatRequestSub?.cancel();
    _coHostAcceptedSub?.cancel();
    _guestKickedSub?.cancel();
    _streamEndedSub?.cancel();
    _streamStatusSub?.cancel();
    _streamHealthTimer?.cancel();
    _cohostStatusSub?.cancel();
    _muteSub?.cancel();
    _likeSub?.cancel();
    _viewerSub?.cancel();
    _incomingCallOverlayTimer?.cancel();
    _pendingJoinRequests.clear();
    _liveComments.clear();
    _hearts.clear();

    if (PiPCallOverlay.isMinimized && _activeSession != null) {
      debugPrint('[LiveRoomScreen] Preserving RTC engines in background for PiP');
    } else {
      if (_activeLiveId != null) {
        SignalingService().leaveLiveRoom(_activeLiveId);
        LiveStreamingApiService.leaveLiveStream(roomId: _activeLiveId);
      }
      if (_activeChannelName.isNotEmpty) {
        SignalingService().leaveLiveRoom(_activeChannelName);
      }
      if (widget.host.id.toString().isNotEmpty) {
        SignalingService().leaveLiveRoom(widget.host.id);
      }
      _destroyEngines();
      _activeSession = null;
    }

    _giftTickerController.dispose();
    _giftQueue.dispose();
    _commentController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _fetchRealTopViewers() async {
    final liveId = _activeLiveId ?? widget.liveId;
    if (liveId == null) return;
    try {
      final token = await AuthApiService.getToken();
      final res = await http.get(
        Uri.parse('${ApiConstants.baseUrl}/live/$liveId/viewers'),
        headers: {
          'Accept': 'application/json',
          if (token != null && token.isNotEmpty) 'Authorization': 'Bearer $token',
        },
      ).timeout(const Duration(seconds: 6));
      if (res.statusCode == 200 && mounted) {
        final decoded = jsonDecode(res.body);
        final raw = decoded is Map
            ? (decoded['viewers'] ?? (decoded['data'] is Map ? decoded['data']['viewers'] : decoded['data']) ?? [])
            : [];
        if (raw is List) {
          final realViewers = raw.whereType<Map>().where((v) {
            final uid = (v['id'] ?? v['user_id'])?.toString() ?? '';
            return uid.isNotEmpty && uid != widget.host.id.toString();
          }).toList();
          final avatars = realViewers
              .map((v) => (v['avatar_url'] ?? v['avatar'] ?? '').toString())
              .take(3)
              .toList();
          setState(() {
            _topViewerAvatars = avatars;
            if (realViewers.isNotEmpty || _viewerCount == 0) {
              _viewerCount = realViewers.length;
            }
          });
        }
      }
    } catch (_) {}
  }

  void _startLiveSessionTimer() {
    _liveSessionTimer?.cancel();
    // Initialize from backend started_at if available so timer stays synced
    final startedRaw = widget.initialSessionData?['started_at']?.toString();
    if (startedRaw != null && startedRaw.isNotEmpty) {
      final parsed = DateTime.tryParse(startedRaw);
      if (parsed != null) {
        final diff = DateTime.now().difference(parsed).inSeconds;
        if (diff > 0) _liveElapsedSeconds = diff;
      }
    }
    _liveSessionTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) {
        setState(() => _liveElapsedSeconds++);
      }
    });
  }

  String _formatSessionDuration(int totalSeconds) {
    final h = (totalSeconds ~/ 3600).toString().padLeft(2, '0');
    final m = ((totalSeconds % 3600) ~/ 60).toString().padLeft(2, '0');
    final s = (totalSeconds % 60).toString().padLeft(2, '0');
    return '$h:$m:$s';
  }

  String _formatCompactMetric(int value) {
    if (value >= 1000000) return '${(value / 1000000).toStringAsFixed(2)}m';
    if (value >= 1000) return '${(value / 1000).toStringAsFixed(value >= 10000 ? 0 : 1)}k';
    return '$value';
  }

  void _startPkBattleTimer() {
    _pkBattleTimer?.cancel();
    _pkBattleTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      if (_pkSecondsRemaining > 0) {
        setState(() {
          _pkSecondsRemaining--;
        });
      } else {
        setState(() {
          _pkSecondsRemaining = 180; // reset for next round
        });
      }
    });
  }

  /// Instant Zero-Loading Video Call to Host (Isolates Live Stream)
  Future<void> _handleDirectVideoCallToHost() async {
    // 1. Instant local cached coin check (0ms loading!)
    final cachedCoins = WalletApiService.getCachedCoins();
    const callRate = 100; // 100 coins/min minimum

    if (cachedCoins < callRate) {
      RechargeGemsSheet.show(context);
      return;
    }

    // 2. Temporarily pause viewer/guest LiveKit media to avoid conflict with 1-on-1 call
    try {
      if (_liveKitRoom != null) {
        await _liveKitRoom!.localParticipant?.setCameraEnabled(false);
        await _liveKitRoom!.localParticipant?.setMicrophoneEnabled(false);
      }
      if (_rtcEngine != null) {
        await _rtcEngine!.muteLocalAudioStream(true);
        await _rtcEngine!.muteLocalVideoStream(true);
      }
    } catch (_) {}

    // 3. Sufficient balance: initiate private 1-on-1 dynamic call immediately
    StreamingService.startDynamicCall(
      context: context,
      model: widget.host,
      channelName: 'call_${widget.host.id}_${DateTime.now().millisecondsSinceEpoch}',
      callType: 'video',
    );

    // 4. On return from private call: restore guest audio/video state if connected
    if (mounted && _isGuestConnected) {
      try {
        if (_liveKitRoom != null) {
          await _liveKitRoom!.localParticipant?.setCameraEnabled(!_isCameraOff);
          await _liveKitRoom!.localParticipant?.setMicrophoneEnabled(!_isAudioMuted);
        }
        if (_rtcEngine != null) {
          await _rtcEngine!.muteLocalAudioStream(_isAudioMuted);
          await _rtcEngine!.muteLocalVideoStream(_isCameraOff);
        }
      } catch (_) {}
    }
  }

  /// Host Pause Live Stream for 1-on-1 Private Call (Live Room remains active!)
  Future<void> _pauseLiveStreamForPrivateCall() async {
    if (!widget.isHost) return;
    try {
      try {
        await _localVideoTrack?.stop();
      } catch (_) {}
      if (_liveKitRoom != null) {
        await _liveKitRoom!.localParticipant?.setCameraEnabled(false);
        await _liveKitRoom!.localParticipant?.setMicrophoneEnabled(false);
      }
      if (_rtcEngine != null) {
        await _rtcEngine!.muteLocalAudioStream(true);
        await _rtcEngine!.muteLocalVideoStream(true);
      }
      SignalingService().sendHostPrivateCallStatus(
        liveRoomId: _activeLiveId ?? widget.host.id,
        isOnPrivateCall: true,
      );
      if (mounted) {
        setState(() => _isHostOnPrivateCall = true);
      }
    } catch (e) {
      debugPrint('[LiveRoomScreen] Pause for private call error: $e');
    }
  }

  /// Host Resume Live Stream after Private Call Ends
  Future<void> _resumeLiveStreamFromPrivateCall() async {
    if (!widget.isHost) return;
    try {
      try {
        _localVideoTrack = await LocalVideoTrack.createCameraTrack(
          const CameraCaptureOptions(
            cameraPosition: CameraPosition.front,
            params: VideoParameters(
              dimensions: VideoDimensionsPresets.h720_169,
              encoding: VideoEncoding(
                maxBitrate: 2500 * 1000,
                maxFramerate: 30,
              ),
            ),
          ),
        );
        if (_liveKitRoom != null && _localVideoTrack != null) {
          await _liveKitRoom!.localParticipant?.publishVideoTrack(_localVideoTrack!);
        }
      } catch (_) {}

      if (_liveKitRoom != null) {
        await _liveKitRoom!.localParticipant?.setCameraEnabled(!_isCameraOff);
        await _liveKitRoom!.localParticipant?.setMicrophoneEnabled(!_isAudioMuted);
      }
      if (_rtcEngine != null) {
        await _rtcEngine!.muteLocalAudioStream(_isAudioMuted);
        await _rtcEngine!.muteLocalVideoStream(_isCameraOff);
      }
      SignalingService().sendHostPrivateCallStatus(
        liveRoomId: _activeLiveId ?? widget.host.id,
        isOnPrivateCall: false,
      );
      if (mounted) {
        setState(() {
          _isHostOnPrivateCall = false;
          if (_localVideoTrack != null) {
            _activeVideos = [_localVideoTrack!];
          }
        });
      }
    } catch (e) {
      debugPrint('[LiveRoomScreen] Resume from private call error: $e');
    }
  }


  void _updateActiveVideoTracks() {
    if (_liveKitRoom == null) {
      if (mounted) setState(() => _activeVideos = []);
      return;
    }

    final List<VideoTrack> tracks = [];

    // Local video track (if published & not muted)
    for (var pub in _liveKitRoom!.localParticipant?.videoTrackPublications ?? []) {
      if (pub.track != null && pub.track is VideoTrack && !pub.muted) {
        tracks.add(pub.track as VideoTrack);
      }
    }

    // Remote participants' video tracks (host + co-hosts)
    for (var participant in _liveKitRoom!.remoteParticipants.values) {
      for (var pub in participant.videoTrackPublications) {
        if (pub.track != null && pub.track is VideoTrack && !pub.muted) {
          tracks.add(pub.track as VideoTrack);
        }
      }
    }

    if (mounted) {
      setState(() {
        _activeVideos = tracks;
      });
    }
  }

  Future<void> _publishGuestCameraAndMic() async {
    try {
      await [Permission.camera, Permission.microphone].request();
      if (_liveKitRoom != null) {
        try {
          final localVideo = await LocalVideoTrack.createCameraTrack(
            const CameraCaptureOptions(
              cameraPosition: CameraPosition.front,
              params: VideoParameters(
                dimensions: VideoDimensionsPresets.h720_169, // Minimum 720p HD
                encoding: VideoEncoding(
                  maxBitrate: 2500 * 1000, // 2.5 Mbps High-Quality
                  maxFramerate: 30,
                ),
              ),
            ),
          );
          _localVideoTrack = localVideo;
          await _liveKitRoom!.localParticipant?.publishVideoTrack(
            localVideo,
            publishOptions: const VideoPublishOptions(
              simulcast: false, // Ensure full quality without network drops
              videoCodec: 'H264',
            ),
          );
          await _liveKitRoom!.localParticipant?.setMicrophoneEnabled(true);
          await _liveKitRoom!.localParticipant?.setCameraEnabled(true);
          if (mounted) {
            setState(() {
              _isGuestConnected = true;
              _isGuestConnecting = false;
              if (!_activeVideos.contains(localVideo)) {
                _activeVideos.add(localVideo);
              }
            });
          }
        } catch (e) {
          debugPrint('[LiveRoomScreen] Direct guest publish failed: $e');
        }
      }
      _updateActiveVideoTracks();
    } catch (e) {
      debugPrint('[LiveRoomScreen] _publishGuestCameraAndMic error: $e');
    }
  }

  Future<void> _destroyEngines() async {
    try {
      _liveKitListener?.dispose();
      await _liveKitRoom?.disconnect();
      await _liveKitRoom?.dispose();
      _liveKitRoom = null;
    } catch (_) {}

    try {
      if (_rtcEngine != null) {
        await _rtcEngine!.leaveChannel();
        await _rtcEngine!.release();
        _rtcEngine = null;
      }
    } catch (_) {}
  }

    Future<void> _initLiveRoom() async {
    try {
      final savedUser = await AuthApiService.getSavedUser();
      final myIdRaw = savedUser?['id'] ?? savedUser?['account_id'];
      _myUid = myIdRaw is int ? myIdRaw : (int.tryParse(myIdRaw?.toString() ?? '0') ?? _rnd.nextInt(999999));

      String liveKitToken = '';
      String liveKitUrl = 'wss://chinchins.live/livekit';
      String agoraAppId = StreamingService.cachedAgoraAppId;
      String agoraToken = '';

      if (widget.isHost) {
        // ⚡ 1. Sub-Second Camera Preview (0ms delay): Start local camera immediately before any server calls!
        try {
          await [Permission.camera, Permission.microphone].request();
          _localVideoTrack = await LocalVideoTrack.createCameraTrack(
            const CameraCaptureOptions(
              cameraPosition: CameraPosition.front,
              params: VideoParameters(
                dimensions: VideoDimensionsPresets.h720_169,
                encoding: VideoEncoding(
                  maxBitrate: 2500 * 1000,
                  maxFramerate: 30,
                ),
              ),
            ),
          );
          if (mounted && _localVideoTrack != null) {
            setState(() {
              _activeVideos = [_localVideoTrack!];
            });
          }
        } catch (e) {
          debugPrint('[LiveRoomScreen] Local camera preview init: $e');
        }

        // Subscribe to host's private user channel to receive calls
        try {
          await SignalingService().subscribeToUser(_myUid, accountId: widget.host.accountId);
        } catch (_) {}

        // 1b. Host starts live broadcast
        final session = widget.initialSessionData ??
            await LiveStreamingApiService.startLiveStream(
              title: widget.title ?? 'Welcome to my official live stream! 🌟',
              coverImageUrl: widget.host.avatarUrl,
            );

        if (session != null) {
          _activeLiveId = session['live_stream_id'] ?? session['id'] ?? _activeLiveId;
          _activeChannelName = session['channel_name']?.toString() ?? 
                               session['room_name']?.toString() ?? 
                               _activeChannelName;

          liveKitToken = session['livekit_token']?.toString() ??
              session['token']?.toString() ??
              session['session']?['livekit']?['token']?.toString() ??
              '';
          liveKitUrl = session['livekit_url']?.toString() ??
              session['session']?['livekit']?['url']?.toString() ??
              liveKitUrl;

          final agoraData = session['session']?['agora'] ?? session['agora'] ?? session['engine_credentials'];
          if (agoraData is Map) {
            final aId = (agoraData['agora_app_id'] ?? agoraData['app_id'])?.toString().trim() ?? '';
            if (aId.isNotEmpty) agoraAppId = aId;
            final aTok = (agoraData['agora_token'] ?? agoraData['rtc_token'] ?? agoraData['token'])?.toString().trim() ?? '';
            if (aTok.isNotEmpty) agoraToken = aTok;
            _myUid = agoraData['agora_uid'] is int
                ? agoraData['agora_uid']
                : (agoraData['uid'] is int
                    ? agoraData['uid']
                    : (int.tryParse('${agoraData['agora_uid'] ?? agoraData['uid'] ?? ''}') ?? _myUid));
          }
          final topAppId = (session['agora_app_id'] ?? session['app_id'])?.toString().trim() ?? '';
          if (topAppId.isNotEmpty) agoraAppId = topAppId;
          final topAgoraTok = (session['agora_token'] ?? session['rtc_token'])?.toString().trim() ?? '';
          if (topAgoraTok.isNotEmpty) agoraToken = topAgoraTok;
          final topUid = int.tryParse('${session['agora_uid'] ?? session['uid'] ?? ''}');
          if (topUid != null && topUid > 0) _myUid = topUid;
        }
      } else {
        // 2. Audience joins live broadcast: run joinLiveStream + RTC token fetch IN PARALLEL for instant AJAX join!
        final targetStreamId = _activeLiveId ?? widget.channelName ?? widget.host.id;
        final prefetchedRoomName = _activeChannelName.isNotEmpty
            ? _activeChannelName
            : (widget.channelName ?? widget.host.id.toString());

        final parallelResults = await Future.wait([
          LiveStreamingApiService.joinLiveStream(liveStreamId: targetStreamId),
          LiveStreamingApiService.generateLiveKitToken(
            roomName: prefetchedRoomName,
            role: 'viewer',
          ).catchError((_) => null),
        ]);
        final joinData = parallelResults[0];
        final prefetchedTokenRes = parallelResults[1];

        if (joinData == null || joinData['ended'] == true || joinData['status'] == false) {
          _autoExitEndedStream(
            message: joinData?['message']?.toString() ?? 'This live stream has already ended.',
          );
          return;
        }
        _activeLiveId = joinData['live_stream_id'] ?? joinData['id'] ?? _activeLiveId;
        _activeChannelName = joinData['channel_name']?.toString() ??
            joinData['room_name']?.toString() ??
            _activeChannelName;
        _viewerCount = joinData['viewer_count'] is int ? joinData['viewer_count'] as int : _viewerCount;

        liveKitToken = joinData['livekit_token']?.toString() ??
            joinData['token']?.toString() ??
            joinData['session']?['livekit']?['token']?.toString() ??
            prefetchedTokenRes?['token']?.toString() ??
            '';
        liveKitUrl = joinData['livekit_url']?.toString() ??
            joinData['session']?['livekit']?['url']?.toString() ??
            prefetchedTokenRes?['url']?.toString() ??
            liveKitUrl;

        final agoraData = joinData['session']?['agora'] ?? joinData['agora'] ?? joinData['engine_credentials'];
        if (agoraData is Map) {
          final aId = (agoraData['agora_app_id'] ?? agoraData['app_id'])?.toString().trim() ?? '';
          if (aId.isNotEmpty) agoraAppId = aId;
          final aTok = (agoraData['agora_token'] ?? agoraData['rtc_token'] ?? agoraData['token'])?.toString().trim() ?? '';
          if (aTok.isNotEmpty) agoraToken = aTok;
          _myUid = agoraData['agora_uid'] is int
              ? agoraData['agora_uid']
              : (agoraData['uid'] is int
                  ? agoraData['uid']
                  : (int.tryParse('${agoraData['agora_uid'] ?? agoraData['uid'] ?? ''}') ?? _myUid));
        }
        final topJoinAppId = (joinData['agora_app_id'] ?? joinData['app_id'] ?? prefetchedTokenRes?['agora_app_id'] ?? prefetchedTokenRes?['app_id'])?.toString().trim() ?? '';
        if (topJoinAppId.isNotEmpty && agoraAppId.isEmpty) agoraAppId = topJoinAppId;
        final topJoinAgoraTok = (joinData['agora_token'] ?? joinData['rtc_token'] ?? prefetchedTokenRes?['agora_token'] ?? prefetchedTokenRes?['rtc_token'])?.toString().trim() ?? '';
        if (topJoinAgoraTok.isNotEmpty && agoraToken.isEmpty) agoraToken = topJoinAgoraTok;
        final topJoinUid = int.tryParse('${joinData['agora_uid'] ?? joinData['uid'] ?? prefetchedTokenRes?['uid'] ?? ''}');
        if (topJoinUid != null && topJoinUid > 0) _myUid = topJoinUid;
      }

      // Fetch RTC token from POST /api/live/get-token (Agora is default when enabled)
      bool useAgoraEngine = StreamingService.cachedIsAgora;
      if ((useAgoraEngine && (agoraToken.isEmpty || agoraAppId.isEmpty)) || (!useAgoraEngine && liveKitToken.isEmpty)) {
        final queryRoom = _activeChannelName.isNotEmpty
            ? _activeChannelName
            : (widget.channelName ?? widget.host.id.toString());

        final tokenRes = await LiveStreamingApiService.generateLiveKitToken(
          roomName: queryRoom,
          role: widget.isHost ? 'host' : 'viewer',
        );
        if (tokenRes != null) {
          final bool respIsAgora = tokenRes['is_agora'] == true ||
              tokenRes['driver']?.toString().toLowerCase() == 'agora' ||
              (tokenRes['agora_token']?.toString().isNotEmpty ?? false);

          if (respIsAgora) {
            useAgoraEngine = true;
            agoraToken = tokenRes['agora_token']?.toString() ?? tokenRes['token']?.toString() ?? '';
            agoraAppId = tokenRes['agora_app_id']?.toString() ?? tokenRes['app_id']?.toString() ?? agoraAppId;
            _myUid = tokenRes['agora_uid'] is int
                ? tokenRes['agora_uid']
                : (int.tryParse(tokenRes['agora_uid']?.toString() ?? tokenRes['uid']?.toString() ?? '') ?? _myUid);
          } else {
            useAgoraEngine = false;
            liveKitToken = tokenRes['livekit_token']?.toString() ?? tokenRes['token']?.toString() ?? '';
            liveKitUrl = tokenRes['livekit_url']?.toString() ?? liveKitUrl;
          }

          if (tokenRes['channel_name'] != null && tokenRes['channel_name'].toString().isNotEmpty) {
            _activeChannelName = tokenRes['channel_name'].toString();
          } else if (tokenRes['room_name'] != null && tokenRes['room_name'].toString().isNotEmpty) {
            _activeChannelName = tokenRes['room_name'].toString();
          }
        }
      }

      // 3. Connect Agora RTC FIRST (default engine — VPS/LiveKit stays OFF)
      if (useAgoraEngine) {
        debugPrint('[LiveRoomScreen] Connecting Agora Cloud RTC for channel: $_activeChannelName (AppID: $agoraAppId)');
        await _setupAgoraRTC(
          appId: agoraAppId.isNotEmpty ? agoraAppId : StreamingService.cachedAgoraAppId,
          token: agoraToken,
          channelName: _activeChannelName,
          uid: _myUid,
          isBroadcaster: widget.isHost,
        );
      } else if (liveKitToken.isNotEmpty) {
        debugPrint('[LiveRoomScreen] Connecting LiveKit for room: $_activeChannelName');
        await _setupLiveKitRTC(
          token: liveKitToken,
          serverUrl: liveKitUrl,
          isHost: widget.isHost,
        );
      }

      // 5. Subscribe to Reverb WebSocket Channel
      final liveRoomKey = _activeLiveId?.toString() ?? widget.host.id;
      await SignalingService().subscribeToLiveRoom(liveRoomKey);
      if (_activeChannelName.isNotEmpty && _activeChannelName != liveRoomKey) {
        await SignalingService().subscribeToLiveRoom(_activeChannelName);
      }
      _subscribeWebSocketEvents();
      if (!widget.isHost) {
        _startViewerStreamHealthCheck();
      }
    } catch (e, st) {
      AppLogger.error('InitLiveRoomError', e, st);
    }
  }

  Future<void> _setupLiveKitRTC({
    required String token,
    required String serverUrl,
    required bool isHost,
  }) async {
    try {
      // 1. Force audio through loud speakerphone for live stream
      try {
        await AudioManager.instance.setSpeakerOutputPreferred(true);
      } catch (e) {
        debugPrint('[LiveRoomScreen] Speakerphone init error: $e');
      }

      if (isHost || _isGuestConnected) {
        await [Permission.camera, Permission.microphone].request();
      }

      _liveKitRoom = Room(
        roomOptions: const RoomOptions(
          adaptiveStream: true,
          dynacast: true,
          defaultCameraCaptureOptions: CameraCaptureOptions(
            cameraPosition: CameraPosition.front,
            params: VideoParameters(
              dimensions: VideoDimensionsPresets.h720_169, // Minimum 720p HD 16:9
              encoding: VideoEncoding(
                maxBitrate: 2500 * 1000, // 2.5 Mbps High-Quality Full HD
                maxFramerate: 30,
              ),
            ),
          ),
          defaultVideoPublishOptions: VideoPublishOptions(
            simulcast: false, // Ensure full quality without network drops
            videoCodec: 'H264', // TikTok / BIGO standard hardware codec
            videoEncoding: VideoEncoding(
              maxBitrate: 2500 * 1000,
              maxFramerate: 30,
            ),
          ),
          defaultAudioPublishOptions: AudioPublishOptions(
            name: 'microphone',
          ),
        ),
      );

      _liveKitListener = _liveKitRoom!.createListener();
      _liveKitListener!
        ..on<TrackSubscribedEvent>((event) => _updateActiveVideoTracks())
        ..on<TrackUnsubscribedEvent>((event) => _updateActiveVideoTracks())
        ..on<LocalTrackPublishedEvent>((event) => _updateActiveVideoTracks())
        ..on<LocalTrackUnpublishedEvent>((event) => _updateActiveVideoTracks())
        ..on<TrackMutedEvent>((event) => _updateActiveVideoTracks())
        ..on<TrackUnmutedEvent>((event) => _updateActiveVideoTracks())
        ..on<ParticipantConnectedEvent>((event) => _updateActiveVideoTracks())
        ..on<ParticipantDisconnectedEvent>((event) => _updateActiveVideoTracks());

      await _liveKitRoom!.connect(serverUrl, token);
      _isLiveKitConnected = true;

      // Ensure speakerphone is maintained after connect
      try {
        await AudioManager.instance.setSpeakerOutputPreferred(true);
      } catch (_) {}

      // Host or Co-Host publishes camera and microphone automatically
      if (isHost || _isGuestConnected) {
        try {
          final localVideo = (isHost && _localVideoTrack != null)
              ? _localVideoTrack!
              : await LocalVideoTrack.createCameraTrack(
                  const CameraCaptureOptions(
                    cameraPosition: CameraPosition.front,
                    params: VideoParameters(
                      dimensions: VideoDimensionsPresets.h720_169,
                      encoding: VideoEncoding(
                        maxBitrate: 2500 * 1000,
                        maxFramerate: 30,
                      ),
                    ),
                  ),
                );
          if (isHost && _localVideoTrack == null) {
            _localVideoTrack = localVideo;
          }
          await _liveKitRoom!.localParticipant?.publishVideoTrack(
            localVideo,
            publishOptions: const VideoPublishOptions(
              simulcast: false,
              videoCodec: 'H264',
            ),
          );
        } catch (_) {
          await _liveKitRoom!.localParticipant?.setCameraEnabled(true);
        }
        await _liveKitRoom!.localParticipant?.setMicrophoneEnabled(true);
      }

      _updateActiveVideoTracks();
    } catch (e) {
      debugPrint('[LiveRoomScreen] LiveKit connect error: $e');
    }
  }

  Future<void> _setupAgoraRTC({
    required String appId,
    required String token,
    required String channelName,
    required int uid,
    required bool isBroadcaster,
  }) async {
    try {
      await [Permission.camera, Permission.microphone].request();

      _rtcEngine = createAgoraRtcEngine();
      await _rtcEngine!.initialize(RtcEngineContext(
        appId: appId,
        channelProfile: ChannelProfileType.channelProfileLiveBroadcasting,
      ));

      _rtcEngine!.registerEventHandler(
        RtcEngineEventHandler(
          onJoinChannelSuccess: (RtcConnection connection, int elapsed) {
            debugPrint('[LiveRoomScreen] Joined Agora Channel: ${connection.channelId} as UID: ${connection.localUid}');
            if (mounted) {
              setState(() => _isAgoraReady = true);
            }
          },
          onUserJoined: (RtcConnection connection, int remoteUid, int elapsed) {
            debugPrint('[LiveRoomScreen] Remote User Joined UID: $remoteUid');
            if (mounted) {
              setState(() {
                if (widget.isHost) {
                  _guestUid = remoteUid;
                  _isGuestConnected = true;
                } else {
                  _hostUid = remoteUid;
                }
              });
            }
          },
          onUserOffline: (RtcConnection connection, int remoteUid, UserOfflineReasonType reason) {
            debugPrint('[LiveRoomScreen] Remote User Offline UID: $remoteUid ($reason)');
            if (mounted) {
              setState(() {
                if (_guestUid == remoteUid) {
                  _guestUid = null;
                  _isGuestConnected = false;
                }
                if (_hostUid == remoteUid && !widget.isHost) {
                  _hostUid = null;
                  if (!_isHostOnPrivateCall) {
                    Future.delayed(const Duration(milliseconds: 1500), () {
                      if (mounted && !_isHostOnPrivateCall && !_isExitingEndedStream) {
                        _verifyStreamStillActive();
                      }
                    });
                  }
                }
              });
            }
          },
          onTokenPrivilegeWillExpire: (RtcConnection connection, String token) async {
            final newToken = await StreamingService.refreshAgoraToken(
              channelName: channelName,
              uid: uid,
              role: isBroadcaster ? 'publisher' : 'subscriber',
            );
            if (newToken.isNotEmpty && _rtcEngine != null) {
              await _rtcEngine!.renewToken(newToken);
            }
          },
        ),
      );

      await _rtcEngine!.enableVideo();
      await _rtcEngine!.enableAudio();
      try {
        await _rtcEngine!.setDefaultAudioRouteToSpeakerphone(true);
      } catch (_) {}
      await _rtcEngine!.setClientRole(
        role: isBroadcaster ? ClientRoleType.clientRoleBroadcaster : ClientRoleType.clientRoleAudience,
      );

      bool cameraReady = false;
      if (isBroadcaster) {
        await _rtcEngine!.setVideoEncoderConfiguration(
          const VideoEncoderConfiguration(
            dimensions: VideoDimensions(width: 1280, height: 720),
            frameRate: 30,
            bitrate: 2000,
            orientationMode: OrientationMode.orientationModeAdaptive,
          ),
        );
        try {
          await _rtcEngine!.startPreview();
          cameraReady = true;
          if (mounted) {
            setState(() => _isAgoraReady = true);
          }
        } catch (camErr) {
          debugPrint('[LiveRoomScreen] Camera preview skipped (no camera available): $camErr');
        }
      }

      await _rtcEngine!.joinChannel(
        token: token,
        channelId: channelName,
        uid: uid,
        options: ChannelMediaOptions(
          publishCameraTrack: isBroadcaster && cameraReady,
          publishMicrophoneTrack: isBroadcaster,
          autoSubscribeAudio: true,
          autoSubscribeVideo: true,
          enableAudioRecordingOrPlayout: true,
          clientRoleType: isBroadcaster ? ClientRoleType.clientRoleBroadcaster : ClientRoleType.clientRoleAudience,
        ),
      );
    } catch (e) {
      debugPrint('[LiveRoomScreen] Agora setup error: $e');
    }
  }

  void _addJoinRequest(Map<String, dynamic> newReq) {
    final userId = (newReq['user_id'] ?? newReq['userId'] ?? newReq['guest_user_id'] ?? newReq['sender_id'])?.toString();
    if (userId == null || userId.isEmpty) return;
    if (_acceptedCoHostUserIds.contains(userId)) return;
    if (_isGuestConnected && _guestUid != null && _guestUid.toString() == userId) return;
    final status = (newReq['status'] ?? newReq['action'] ?? '').toString().toLowerCase();
    if (status == 'accepted' || status == 'rejected') return;
    final reqId = newReq['request_id'] ?? newReq['id'] ?? newReq['invitation_id'];

    if (!_pendingJoinRequests.any((item) =>
        (item['user_id'] ?? item['userId'] ?? item['guest_user_id'] ?? item['sender_id'])?.toString() == userId ||
        (reqId != null && (item['request_id'] ?? item['id'] ?? item['invitation_id'])?.toString() == reqId.toString()))) {
      setState(() {
        _pendingJoinRequests.add(newReq);
      });
    }
  }

  void _subscribeWebSocketEvents() {
    final signaling = SignalingService();

    // 0. Co-Host / Join Request Listener for Host (✋ Live Join System)
    _joinReqSub = signaling.onLiveJoinRequest.listen((data) {
      if (mounted && widget.isHost) {
        final targetUid = (data['user_id'] ?? data['userId'] ?? data['guest_user_id'] ?? data['sender_id'] ?? (data['user'] is Map ? data['user']['id'] : null))?.toString();
        if (targetUid != null && (_acceptedCoHostUserIds.contains(targetUid) || (_isGuestConnected && _guestUid?.toString() == targetUid))) {
          return;
        }

        final rawGuestName = data['user_name'] ?? data['name'] ?? (data['user'] is Map ? data['user']['name'] : null) ?? data['sender_name'] ?? data['guest_name'];
        final guestName = (rawGuestName != null && rawGuestName.toString().trim().isNotEmpty && rawGuestName.toString() != 'null')
            ? rawGuestName.toString().trim()
            : 'Viewer';

        _addJoinRequest(data);

        try {
          ScaffoldMessenger.of(context).hideCurrentSnackBar();
        } catch (_) {}

        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            backgroundColor: const Color(0xFF1E1E2E),
            behavior: SnackBarBehavior.floating,
            duration: const Duration(seconds: 4),
            content: Text(
              "✋ $guestName requested to join the live broadcast!",
              style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
            ),
            action: SnackBarAction(
              label: 'VIEW',
              textColor: const Color(0xFF00E5FF),
              onPressed: () { try { ScaffoldMessenger.of(context).hideCurrentSnackBar(); } catch (_) {} _showHostJoinRequestsSheet(); },
            ),
          ),
        );
      }
    });

    _seatRequestSub = signaling.onSeatRequest.listen((data) {
      if (mounted && widget.isHost) {
        final targetUid = (data['user_id'] ?? data['userId'] ?? data['guest_user_id'] ?? data['sender_id'] ?? (data['user'] is Map ? data['user']['id'] : null))?.toString();
        if (targetUid != null && (_acceptedCoHostUserIds.contains(targetUid) || (_isGuestConnected && _guestUid?.toString() == targetUid))) {
          return;
        }

        final rawGuestName = data['user_name'] ?? data['name'] ?? (data['user'] is Map ? data['user']['name'] : null) ?? data['sender_name'] ?? data['guest_name'];
        final guestName = (rawGuestName != null && rawGuestName.toString().trim().isNotEmpty && rawGuestName.toString() != 'null')
            ? rawGuestName.toString().trim()
            : 'Viewer';
        final seatIndex = data['seat_index'] ?? 1;

        _addJoinRequest(data);

        try {
          ScaffoldMessenger.of(context).hideCurrentSnackBar();
        } catch (_) {}

        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            backgroundColor: const Color(0xFF1E1E2E),
            behavior: SnackBarBehavior.floating,
            duration: const Duration(seconds: 4),
            content: Text(
              "✋ $guestName requested to join Seat #$seatIndex",
              style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
            ),
            action: SnackBarAction(
              label: 'VIEW',
              textColor: const Color(0xFF00E5FF),
              onPressed: () { try { ScaffoldMessenger.of(context).hideCurrentSnackBar(); } catch (_) {} _showHostJoinRequestsSheet(); },
            ),
          ),
        );
      }
    });

    // 1. Live Chat Comments (.chat.message, .message.sent)
    _msgSub = signaling.onLiveMessage.listen((data) {
      if (mounted) {
        final senderId = data['user_id'] ?? data['sender_id'] ?? (data['user'] is Map ? data['user']['id'] : null);
        if (senderId != null && senderId.toString() == _myUid.toString()) {
          return;
        }
        final userName = (data['user'] is Map ? (data['user']['display_name'] ?? data['user']['name']) : null) ??
            data['user_name'] ?? data['sender_name'] ?? 'Viewer';
        final userAvatar = (data['user'] is Map ? (data['user']['avatar_url'] ?? data['user']['avatar']) : null) ??
            data['user_avatar'] ?? data['sender_avatar'] ?? '';
        final userLevel = data['level'] ?? data['level_number'] ?? data['user_level'] ??
            (data['user'] is Map ? (data['user']['level'] ?? data['user']['level_number'] ?? data['user']['current_level']) : null) ?? 1;
        final message = data['message']?.toString() ?? '';
        if (message.isEmpty) return;

        setState(() {
          _liveComments.add({
            'user': userName,
            'avatar': userAvatar,
            'level': userLevel,
            'text': message,
            'color': const Color(0xFF00E5FF),
          });
        });
        _scrollToBottom();
      }
    });

    // 2. Live Gifts Broadcast (LiveGiftSentEvent)
    _giftSub = signaling.onLiveGift.listen((data) {
      if (mounted) {
        final giftData = data['gift_data'] ?? data['gift'];
        final giftName = (giftData is Map ? giftData['name'] : null) ?? data['gift_name'] ?? 'Super Gift';
        final senderName = (data['sender'] is Map ? data['sender']['name'] : null) ?? data['sender_name'] ?? data['user_name'] ?? 'Viewer';
        final senderAvatar = (data['sender'] is Map ? data['sender']['avatar_url'] : null) ?? data['sender_avatar']?.toString() ?? '';
        final receiverName = data['receiver_name'] ?? widget.host.name;
        final count = data['count'] ?? data['gift_count'] ?? 1;
        final coins = data['total_coins'] ?? (giftData is Map ? giftData['coin_price'] : null) ?? data['coins'] ?? 100;
        final animUrl = (giftData is Map ? (giftData['animation_asset_url'] ?? giftData['icon_url']) : null) ?? data['animation_url']?.toString() ?? data['animation_asset_url']?.toString() ?? data['image_url']?.toString();
        final giftIcon = (giftData is Map ? giftData['icon_url'] : null) ?? data['gift_icon']?.toString() ?? 'https://chinchins.live/uploads/app/logo.png';

        final parsedCoins = (coins is int ? coins : (int.tryParse('$coins') ?? 100));

        setState(() {
          _diamondsEarned += parsedCoins;
          _hostPkScore += parsedCoins;
          _liveComments.add({
            'user': 'System',
            'text': '🎁 $senderName sent a $giftName ($coins 💎)!',
            'color': const Color(0xFFFFD54F),
          });
        });
        _scrollToBottom();

        // 1. Trigger Fullscreen Animation (native SVGA/PAG/GIF/WebP queue + legacy overlay)
        if (isGiftPlayerFormat(animUrl)) {
          _giftQueue.enqueue(
            url: animUrl!,
            priority: parsedCoins >= 1000 ? 10 : 5,
            senderName: senderName.toString(),
            senderAvatarUrl: senderAvatar,
            giftName: giftName.toString(),
          );
        }
        _giftAnimKey.currentState?.playGiftAnimationDynamic(
          giftName: giftName,
          animationUrl: animUrl,
          senderName: senderName,
          coins: parsedCoins,
        );

        // 2. Trigger Floating Top Gift Alert Banner (Auto-dismisses in 4s)
        _topGiftBannerKey.currentState?.showGiftBanner(
          TopGiftAlertBannerData(
            senderName: senderName,
            senderAvatar: senderAvatar,
            receiverName: receiverName,
            giftIcon: giftIcon,
            count: '$count',
          ),
        );

        // 2.1. Feed Real-Time Dynamic Database-Driven Live Gift Ticker
        _giftTickerController.pushEvent(
          GiftTickerEventModel.fromDynamic(
            data,
            fallbackRoomId: (_activeLiveId ?? widget.liveId ?? widget.host.id).toString(),
          ),
        );
      }
    });

    // 3. CoHostAcceptedEvent (.cohost.accepted) -> CRITICAL: Auto-publish camera & mic for guest!
    _coHostAcceptedSub = signaling.onCoHostAccepted.listen((data) async {
      final guestUserId = data['guest_user_id'] ?? data['target_user_id'] ?? data['user_id'];
      if (guestUserId != null && guestUserId.toString() == _myUid.toString()) {
        await _publishGuestCameraAndMic();
        if (_rtcEngine != null) {
          await _rtcEngine!.setClientRole(role: ClientRoleType.clientRoleBroadcaster);
          await _rtcEngine!.startPreview();
          await _rtcEngine!.updateChannelMediaOptions(
            const ChannelMediaOptions(
              publishCameraTrack: true,
              publishMicrophoneTrack: true,
              clientRoleType: ClientRoleType.clientRoleBroadcaster,
            ),
          );
        }
        if (mounted) {
          setState(() {
            _isGuestConnected = true;
            _isGuestConnecting = false;
            _liveComments.add({
              'user': 'System',
              'text': '🎉 Connected as live co-host! 🎙️📹',
              'color': const Color(0xFF00E5FF),
            });
          });
          _scrollToBottom();
        }
      } else if (widget.isHost) {
        if (mounted) {
          setState(() {
            _pendingJoinRequests.removeWhere((item) =>
                (item['user_id'] ?? item['userId'] ?? item['guest_user_id'] ?? item['sender_id'] ?? item['target_user_id'])?.toString() == guestUserId?.toString() ||
                (item['request_id'] ?? item['id'] ?? item['invitation_id'])?.toString() == guestUserId?.toString());
            _guestUid = guestUserId is int ? guestUserId : int.tryParse('$guestUserId');
            _isGuestConnected = true;
          });
        }
      }
    });

    // 4. Co-Host Status Changed (.cohost.status.changed)
    _cohostStatusSub = signaling.onCoHostStatusChanged.listen((data) async {
      final action = data['action']?.toString();
      final targetUserId = data['target_user_id'] ?? data['target_user']?['id'] ?? data['user_id'];

      if (action == 'invited' && targetUserId != null && targetUserId.toString() == _myUid.toString()) {
        _showCoHostInviteReceivedDialog(data);
      } else if (action == 'invite' && widget.isHost) {
        final reqId = data['request_id'] ?? data['id'];
        final guestName = data['target_user']?['display_name'] ?? data['user_name'] ?? 'Viewer';
        _showCoHostRequestDialog(requestId: reqId, guestName: guestName, targetUserId: targetUserId);
      } else if (action == 'accepted' || action == 'accept') {
        if (targetUserId != null && targetUserId.toString() == _myUid.toString()) {
          if (_liveKitRoom != null) {
            await _liveKitRoom!.localParticipant?.setCameraEnabled(true);
            await _liveKitRoom!.localParticipant?.setMicrophoneEnabled(true);
          }
          if (_rtcEngine != null) {
            await _rtcEngine!.setClientRole(role: ClientRoleType.clientRoleBroadcaster);
            await _rtcEngine!.startPreview();
          }
          if (mounted) {
            setState(() {
              _isGuestConnected = true;
              _isGuestConnecting = false;
            });
          }
        } else if (widget.isHost) {
          if (mounted) {
            setState(() {
              _pendingJoinRequests.removeWhere((item) =>
                  (item['user_id'] ?? item['userId'] ?? item['guest_user_id'] ?? item['sender_id'] ?? item['target_user_id'])?.toString() == targetUserId?.toString() ||
                  (item['request_id'] ?? item['id'] ?? item['invitation_id'])?.toString() == targetUserId?.toString());
              _guestUid = targetUserId is int ? targetUserId : int.tryParse('$targetUserId');
              _isGuestConnected = true;
            });
          }
        }
      } else if (action == 'removed' || action == 'reject' || action == 'rejected') {
        if (targetUserId != null && targetUserId.toString() == _myUid.toString()) {
          if (_liveKitRoom != null) {
            await _liveKitRoom!.localParticipant?.setCameraEnabled(false);
            await _liveKitRoom!.localParticipant?.setMicrophoneEnabled(false);
          }
          if (_rtcEngine != null) {
            await _rtcEngine!.setClientRole(role: ClientRoleType.clientRoleAudience);
            await _rtcEngine!.stopPreview();
          }
          if (mounted) {
            setState(() {
              _isGuestConnected = false;
              _isGuestConnecting = false;
            });
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(content: Text('Co-host session ended.'), backgroundColor: Colors.orange),
            );
          }
        } else if (widget.isHost) {
          if (mounted) {
            setState(() {
              _guestUid = null;
              _isGuestConnected = false;
            });
          }
        }
      }
    });

    // 5. Audio Mute / Unmute (.audio.mute.toggled)
    _muteSub = signaling.onAudioMuteToggled.listen((data) async {
      final targetUserId = data['target_user_id'] ?? data['user_id'];
      final isMuted = data['is_muted'] == true;

      if (targetUserId != null && targetUserId.toString() == _myUid.toString()) {
        setState(() => _isAudioMuted = isMuted);
        if (_liveKitRoom != null) {
          await _liveKitRoom!.localParticipant?.setMicrophoneEnabled(!isMuted);
        }
        if (_rtcEngine != null) {
          await _rtcEngine!.muteLocalAudioStream(isMuted);
        }
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(isMuted ? 'Microphone muted.' : 'Microphone unmuted.'),
              backgroundColor: isMuted ? Colors.redAccent : const Color(0xFF00E5FF),
              duration: const Duration(seconds: 2),
            ),
          );
        }
      }
    });

    // 6. Live Stream Ended (Instant automatic exit for viewers)
    _streamEndedSub = signaling.onLiveStreamEnded.listen((data) {
      if (!_matchesCurrentStream(data)) return;
      final endedId = (data['live_stream_id'] ?? data['id'] ?? data['room_id'] ?? _activeLiveId ?? widget.host.id)?.toString();
      if (endedId != null) {
        HiveCacheService.removeLiveStream(endedId);
      }
      if (mounted && !widget.isHost) {
        _autoExitEndedStream(message: 'Host ended the live stream.');
      }
    });

    // 6b. Global Stream Status Changed -> catch ended broadcasts even if room channel missed it
    _streamStatusSub = signaling.onStreamStatusChanged.listen((data) {
      final status = (data['status'] ?? data['action'])?.toString().toLowerCase();
      if (status == 'ended' || status == 'closed' || status == 'stopped') {
        if (!_matchesCurrentStream(data)) return;
        if (mounted && !widget.isHost) {
          _autoExitEndedStream(message: 'Host ended the live stream.');
        }
      }
    });

    // 7. Real-Time Live Likes / Floating Hearts (.live.like)
    _likeSub = signaling.onLiveLike.listen((data) {
      if (mounted) {
        final totalLikes = data['likes_count'] ?? data['total_likes'];
        setState(() {
          if (totalLikes != null) {
            _likeCount = (totalLikes is int) ? totalLikes : (int.tryParse('$totalLikes') ?? _likeCount);
          } else {
            _likeCount++;
          }
          final heart = LiveHeart(
            key: UniqueKey(),
            left: 20.0 + _rnd.nextDouble() * 60.0,
            color: [
              Colors.pinkAccent,
              Colors.redAccent,
              Colors.purpleAccent,
              Colors.amber,
              Colors.cyanAccent,
            ][_rnd.nextInt(5)],
          );
          _hearts.add(heart);
          Future.delayed(const Duration(milliseconds: 1800), () {
            if (mounted) {
              setState(() => _hearts.removeWhere((h) => h.key == heart.key));
            }
          });
        });
      }
    });

    // 8. Real-Time Live Viewer Count Updated (.viewer.updated)
    _viewerSub = signaling.onViewerCountUpdated.listen((data) {
      if (mounted) {
        final count = data['viewer_count'] ?? data['count'];
        final action = data['action']?.toString();
        final userObj = data['user'];
        final userName = (userObj is Map ? (userObj['display_name'] ?? userObj['name']) : null) ?? data['user_name'];
        _fetchRealTopViewers();

        setState(() {
          if (count != null) {
            _viewerCount = (count is int) ? count : (int.tryParse('$count') ?? _viewerCount);
          }
          if (action == 'joined' && userName != null && userName.isNotEmpty) {
            final userAvatar = (userObj is Map ? (userObj['avatar_url'] ?? userObj['avatar']) : null)?.toString() ?? '';
            final userLevel = (userObj is Map ? (userObj['level'] ?? userObj['charm_level']) : null) ?? 1;
            _liveComments.add({
              'user': userName,
              'avatar': userAvatar,
              'level': userLevel,
              'text': 'joined the live room',
              'color': const Color(0xFF69F0AE),
            });
            _scrollToBottom();
          }
        });
      }
    });

    // 9. Real-Time Host 1-on-1 Private Call Status (.host.private_call / LiveHostOnCallEvent)
    _privateCallStatusSub = signaling.onHostPrivateCallStatus.listen((data) {
      if (mounted) {
        final isPaused = data['is_on_call'] == true ||
            data['is_on_private_call'] == true ||
            data['status'] == 'busy_on_call' ||
            data['isPaused'] == true;
        List<String> photos = [];
        if (data['gallery_photos'] is List) {
          photos = (data['gallery_photos'] as List).map((e) => e.toString()).toList();
        }
        final backSoon = data['back_soon_text']?.toString();
        setState(() {
          _isHostOnPrivateCall = isPaused;
          if (photos.isNotEmpty) {
            _hostGalleryPhotos = photos;
          }
          if (backSoon != null && backSoon.isNotEmpty) {
            _hostBackSoonText = backSoon;
          }
        });
      }
    });

    // 10. Auto pause/resume and incoming 1-on-1 calls for Host (socket channel private-user.{hostId})
    if (widget.isHost) {
      _incomingCallSub = signaling.onIncomingCall.listen((data) {
        if (mounted) {
          _showIncomingCallOverlay(data);
        }
      });
      _callAcceptedSub = signaling.onCallAccepted.listen((data) {
        _removeIncomingCallOverlay();
        _pauseLiveStreamForPrivateCall();
      });
      _callEndedSub = signaling.onCallEnded.listen((data) {
        _removeIncomingCallOverlay();
        _resumeLiveStreamFromPrivateCall();
      });
      _callCancelledSub = signaling.onCallCancelled.listen((data) {
        _removeIncomingCallOverlay();
      });
      _callRejectedSub = signaling.onCallRejected.listen((data) {
        _removeIncomingCallOverlay();
      });
    }
  }

  void _showIncomingCallOverlay(Map<String, dynamic> data) {
    _removeIncomingCallOverlay();

    final callerName = (data['caller'] is Map ? (data['caller']['name'] ?? data['caller']['display_name']) : null) ??
        data['caller_name'] ?? data['name'] ?? data['user_name'] ?? 'Viewer';
    final callerAvatar = (data['caller'] is Map ? (data['caller']['avatar_url'] ?? data['caller']['avatar']) : null) ??
        data['caller_avatar'] ?? data['avatar'] ?? data['avatar_url'] ?? '';
    final callerId = (data['caller'] is Map ? data['caller']['id'] : null) ??
        data['caller_id'] ?? data['user_id'];
    final callId = data['call_id'] ?? data['id'] ?? data['call_session_id'];
    final channelName = data['channel_name'] ?? 'call_${callerId}_${DateTime.now().millisecondsSinceEpoch}';

    final overlay = Overlay.of(context);
    _incomingCallOverlayEntry = OverlayEntry(
      builder: (context) => Positioned(
        top: MediaQuery.of(context).padding.top + 16,
        left: 14,
        right: 14,
        child: Dismissible(
          key: UniqueKey(),
          direction: DismissDirection.horizontal,
          onDismissed: (_) {
            _removeIncomingCallOverlay();
            if (callId != null) {
              CallApiService.rejectCall(callId: callId.toString());
            }
          },
          child: Material(
            color: Colors.transparent,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [Color(0xFF231838), Color(0xFF130E20)],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: const Color(0xFFFF2A6D).withValues(alpha: 0.6), width: 1.5),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.7),
                    blurRadius: 20,
                    offset: const Offset(0, 8),
                  ),
                  BoxShadow(
                    color: const Color(0xFFFF2A6D).withValues(alpha: 0.25),
                    blurRadius: 12,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: Row(
                children: [
                  // Caller Avatar with Cyan Ring
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(color: const Color(0xFF00E5FF), width: 2),
                    ),
                    child: ClipOval(
                      child: CachedImageLoader(imageUrl: callerAvatar, fit: BoxFit.cover),
                    ),
                  ),
                  const SizedBox(width: 12),

                  // Caller Info
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          callerName,
                          style: const TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.bold),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        const SizedBox(height: 2),
                        const Row(
                          children: [
                            Icon(Icons.videocam_rounded, color: Color(0xFF00E5FF), size: 13),
                            SizedBox(width: 4),
                            Text(
                              'Incoming Video Call...',
                              style: TextStyle(color: Color(0xFF00E5FF), fontSize: 11, fontWeight: FontWeight.w600),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),

                  // Decline Button
                  GestureDetector(
                    onTap: () {
                      _removeIncomingCallOverlay();
                      if (callId != null) {
                        CallApiService.rejectCall(callId: callId.toString());
                      }
                    },
                    child: Container(
                      width: 38,
                      height: 38,
                      decoration: const BoxDecoration(
                        shape: BoxShape.circle,
                        color: Color(0xFFFF1744),
                      ),
                      child: const Icon(Icons.call_end_rounded, color: Colors.white, size: 20),
                    ),
                  ),
                  const SizedBox(width: 10),

                  // Accept Button
                  GestureDetector(
                    onTap: () async {
                      _removeIncomingCallOverlay();

                      // 1. Pause live stream video track & show photo slider
                      await _pauseLiveStreamForPrivateCall();

                      // 2. Accept call on backend
                      if (callId != null) {
                        CallApiService.acceptCall(callId: callId.toString());
                      }

                      // 3. Open Video Call Screen
                      final callerCountry = (data['caller_country'] ?? data['country'] ?? '').toString().trim();
                      final callerModel = ModelProfile(
                        id: callerId?.toString() ?? '',
                        accountId: callerId?.toString() ?? '',
                        name: callerName,
                        avatarUrl: callerAvatar,
                        pricePerMin: 100,
                        age: 22,
                        country: callerCountry,
                        location: callerCountry,
                        intro: 'Incoming 1-on-1 Call',
                        languages: const ['English', 'Bengali'],
                        galleryUrls: [callerAvatar],
                      );

                      if (!mounted) return;
                      await Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => VideoCallScreen(
                            callId: int.tryParse(callId?.toString() ?? ''),
                            channelName: channelName,
                            model: callerModel,
                            isIncoming: true,
                          ),
                        ),
                      );

                      // 4. Call ended: Resume live camera broadcast
                      await _resumeLiveStreamFromPrivateCall();
                    },
                    child: Container(
                      width: 38,
                      height: 38,
                      decoration: const BoxDecoration(
                        shape: BoxShape.circle,
                        color: Color(0xFF10B981),
                      ),
                      child: const Icon(Icons.call_rounded, color: Colors.white, size: 20),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );

    overlay.insert(_incomingCallOverlayEntry!);

    // Auto dismiss after 12 seconds
    _incomingCallOverlayTimer = Timer(const Duration(seconds: 12), () {
      _removeIncomingCallOverlay();
    });
  }

  void _showCoHostInviteReceivedDialog(Map<String, dynamic> data) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF1E1435),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Row(
          children: [
            Icon(Icons.video_call_rounded, color: Color(0xFF00E5FF)),
            SizedBox(width: 8),
            Text('Co-Host Invitation', style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold)),
          ],
        ),
        content: const Text(
          'Host invited you to join the video broadcast grid as a co-host!',
          style: TextStyle(color: Colors.white70, fontSize: 13),
        ),
        actions: [
          TextButton(
            onPressed: () {
              Navigator.pop(ctx);
              LiveStreamingApiService.cohostAction(
                roomId: _activeLiveId ?? widget.host.id,
                targetUserId: _myUid,
                action: 'reject',
              );
            },
            child: const Text('Decline', style: TextStyle(color: Colors.white60)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF00E5FF),
              foregroundColor: Colors.black,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            ),
            onPressed: () async {
              Navigator.pop(ctx);
              await LiveStreamingApiService.cohostAction(
                roomId: _activeLiveId ?? widget.host.id,
                targetUserId: _myUid,
                action: 'accept',
              );
              if (_liveKitRoom != null) {
                await _liveKitRoom!.localParticipant?.setCameraEnabled(true);
                await _liveKitRoom!.localParticipant?.setMicrophoneEnabled(true);
              }
              setState(() => _isGuestConnected = true);
            },
            child: const Text('Accept & Join Grid', style: TextStyle(fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
  }

  void _showCoHostRequestDialog({required dynamic requestId, required String guestName, dynamic targetUserId}) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF1E1435),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Row(
          children: [
            Icon(Icons.video_call_rounded, color: Color(0xFF00E5FF)),
            SizedBox(width: 8),
            Text('Co-Host Request', style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold)),
          ],
        ),
        content: Text(
          '$guestName wants to join your live broadcast as a video co-host.',
          style: const TextStyle(color: Colors.white70, fontSize: 13),
        ),
        actions: [
          TextButton(
            onPressed: () {
              Navigator.pop(ctx);
              LiveStreamingApiService.respondJoinCoHost(
                requestId: requestId,
                action: 'reject',
                roomId: _activeLiveId ?? widget.host.id,
                targetUserId: targetUserId,
              );
            },
            child: const Text('Decline', style: TextStyle(color: Colors.white60)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF00E5FF),
              foregroundColor: Colors.black,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            ),
            onPressed: () {
              try {
                ScaffoldMessenger.of(context).clearSnackBars();
                ScaffoldMessenger.of(context).hideCurrentSnackBar();
              } catch (_) {}
              Navigator.pop(ctx);
              setState(() {
                _pendingJoinRequests.removeWhere((item) => (item['request_id'] ?? item['id'] ?? item['invitation_id']) == requestId || (item['user_id'] ?? item['guest_user_id']) == targetUserId);
                _guestUid = targetUserId is int ? targetUserId : int.tryParse('$targetUserId');
                _isGuestConnected = true;
              });
              LiveStreamingApiService.respondJoinCoHost(
                requestId: requestId,
                action: 'accept',
                roomId: _activeLiveId ?? widget.host.id,
                targetUserId: targetUserId,
              );
            },
            child: const Text('Accept & Connect', style: TextStyle(fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
  }

  bool _matchesCurrentStream(Map<String, dynamic> data) {
    final endedId = (data['live_stream_id'] ?? data['id'] ?? data['room_id'] ?? data['stream_id'])?.toString();
    final endedChannel = (data['channel_name'] ?? data['room_name'])?.toString();
    final endedHostId = (data['host_id'] ?? data['user_id'] ?? (data['host'] is Map ? data['host']['id'] : null))?.toString();

    if (endedId == null && endedChannel == null && endedHostId == null) {
      return true;
    }
    final myLiveId = (_activeLiveId ?? widget.liveId)?.toString();
    final myChannel = _activeChannelName;
    final myHostId = widget.host.id;

    return (endedId != null && myLiveId != null && endedId == myLiveId) ||
        (endedChannel != null && myChannel.isNotEmpty && endedChannel == myChannel) ||
        (endedHostId != null && endedHostId == myHostId);
  }

  void _startViewerStreamHealthCheck() {
    _streamHealthTimer?.cancel();
    _streamHealthTimer = Timer.periodic(const Duration(seconds: 6), (_) {
      if (!mounted || widget.isHost || _isExitingEndedStream) return;
      _verifyStreamStillActive();
    });
  }

  Future<void> _verifyStreamStillActive() async {
    if (!mounted || widget.isHost || _isExitingEndedStream) return;
    try {
      final activeList = await LiveStreamingApiService.getActiveLiveStreams(perPage: 50);
      if (!mounted || _isExitingEndedStream) return;
      final myLiveId = (_activeLiveId ?? widget.liveId)?.toString();
      final myChannel = _activeChannelName;
      final myHostId = widget.host.id;

      final stillLive = activeList.any((s) {
        final sId = (s['id'] ?? s['live_stream_id'] ?? s['room_id'])?.toString();
        final sCh = (s['channel_name'] ?? s['room_name'])?.toString();
        final sHost = (s['host'] is Map ? s['host']['id'] : s['host_id'])?.toString();
        return (myLiveId != null && myLiveId.isNotEmpty && sId == myLiveId) ||
            (myChannel.isNotEmpty && sCh == myChannel) ||
            (myHostId.isNotEmpty && sHost == myHostId);
      });

      if (!stillLive) {
        _autoExitEndedStream(message: 'Live stream has ended.');
      }
    } catch (_) {}
  }

  void _autoExitEndedStream({String message = 'Live stream has ended.'}) {
    if (_isExitingEndedStream || !mounted) return;
    _isExitingEndedStream = true;
    _streamHealthTimer?.cancel();

    final endedId = _activeLiveId ?? widget.liveId;
    final endedChannel = _activeChannelName;
    if (endedId != null) {
      HiveCacheService.removeLiveStream(endedId);
    }
    if (endedChannel.isNotEmpty) {
      HiveCacheService.removeLiveStream(endedChannel);
    }
    HiveCacheService.removeLiveStream(widget.host.id);

    PiPCallOverlay.hideMiniWindow();
    unawaited(_destroyEngines());

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      HostEndedRoomScreen.showAndRedirectHome(
        context,
        title: message.isNotEmpty ? message : 'Live Stream Ended',
        hostName: widget.host.name,
        hostAvatar: widget.host.avatarUrl,
      );
    });
  }

  void _showStreamEndedDialog(Map<String, dynamic> data) {
    _autoExitEndedStream(message: 'Host ended the live stream.');
  }

  Future<void> _checkFollowStatus() async {
    try {
      final status = await CallApiService.getFollowStatus(widget.host.id);
      if (mounted) {
        setState(() {
          _isFollowing = status['is_following'] == true;
        });
      }
    } catch (_) {}
  }

  Future<void> _toggleFollow() async {
    final prev = _isFollowing;
    setState(() => _isFollowing = !prev);
    try {
      if (!prev) {
        await CallApiService.followUser(widget.host.id, source: 'live');
      } else {
        await CallApiService.unfollowUser(widget.host.id);
      }
    } catch (_) {
      if (mounted) setState(() => _isFollowing = prev);
    }
  }

  Future<void> _handleFollowFromPopup({bool openGifts = false}) async {
    if (!_isFollowing) {
      setState(() => _isFollowing = true);
      try {
        await CallApiService.followUser(widget.host.id, source: 'live');
      } catch (_) {}
      if (mounted) {
        setState(() {
          _liveComments.add({
            'user': 'System',
            'text': '💕 You followed ${widget.host.name}!',
            'color': const Color(0xFFFF4DB8),
          });
        });
        _scrollToBottom();
      }
    }

    if (openGifts && mounted) {
      _addHeart();
      InCallGiftSheet.show(
        context,
        receiverId: widget.host.id,
        receiverName: widget.host.name,
        callSessionId: _activeLiveId,
        streamId: _activeLiveId,
        contextType: 'live',
        onGiftSent: (anim) => _giftAnimKey.currentState?.playGiftAnimation(anim),
      );
    }
  }

  void _addHeart() {
    final heart = LiveHeart(
      key: UniqueKey(),
      left: 20.0 + _rnd.nextDouble() * 60.0,
      color: [
        Colors.pinkAccent,
        Colors.redAccent,
        Colors.purpleAccent,
        Colors.amber,
        Colors.cyanAccent,
      ][_rnd.nextInt(5)],
    );

    setState(() {
      _likeCount++;
      _hearts.add(heart);
    });

    if (_activeLiveId != null) {
      LiveStreamingApiService.sendLiveLike(roomId: _activeLiveId, count: 1);
    }

    Future.delayed(const Duration(milliseconds: 1800), () {
      if (mounted) {
        setState(() {
          _hearts.removeWhere((h) => h.key == heart.key);
        });
      }
    });
  }

  void _sendComment() {
    final text = _commentController.text.trim();
    if (text.isEmpty) return;
    _commentController.clear();

    final now = DateTime.now();
    final timeStr = "${now.hour % 12 == 0 ? 12 : now.hour % 12}:${now.minute.toString().padLeft(2, '0')} ${now.hour >= 12 ? 'PM' : 'AM'}";

    setState(() {
      _liveComments.add({
        'user': _myDisplayName,
        'avatar': _myAvatarUrl,
        'level': _myLevel,
        'text': text,
        'time': timeStr,
        'color': AppColors.neonPink,
        'isMe': true,
      });
    });
    _scrollToBottom();

    if (_activeLiveId != null) {
      LiveStreamingApiService.sendLiveMessage(roomId: _activeLiveId, message: text);
    }
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollController.hasClients) {
        _scrollController.animateTo(
          _scrollController.position.maxScrollExtent,
          duration: const Duration(milliseconds: 200),
          curve: Curves.easeOut,
        );
      }
    });
  }

  void _toggleAudioMute() async {
    final nextMute = !_isAudioMuted;
    setState(() => _isAudioMuted = nextMute);
    if (_liveKitRoom != null) {
      await _liveKitRoom!.localParticipant?.setMicrophoneEnabled(!nextMute);
    }
    if (_rtcEngine != null) {
      await _rtcEngine!.muteLocalAudioStream(nextMute);
    }
    await LiveStreamingApiService.toggleMute(
      roomId: _activeLiveId ?? widget.host.id,
      targetUserId: _myUid,
      isMuted: nextMute,
      mutedByHost: widget.isHost,
    );
  }

  void _toggleCamera() async {
    final nextOff = !_isCameraOff;
    setState(() => _isCameraOff = nextOff);
    if (_liveKitRoom != null) {
      await _liveKitRoom!.localParticipant?.setCameraEnabled(!nextOff);
    }
    if (_rtcEngine != null) {
      await _rtcEngine!.muteLocalVideoStream(nextOff);
    }
  }

  void _handleCoHostAction() => _handleAudienceHandRaiseRequest();

  Future<void> _handleAudienceHandRaiseRequest() async {
    if (widget.isHost) {
      _showHostJoinRequestsSheet();
      return;
    }

    if (_isGuestConnecting) return;

    if (_isGuestConnected) {
      // Prompt to leave co-host
      bool leaveDialogHandled = false;
      final shouldLeave = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          backgroundColor: const Color(0xFF1E1435),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          title: const Text('Leave Co-Host?', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
          content: const Text(
            'Are you sure you want to disconnect your camera and return to viewer mode?',
            style: TextStyle(color: Colors.white70),
          ),
          actions: [
            TextButton(
              onPressed: () {
                if (leaveDialogHandled) return;
                leaveDialogHandled = true;
                if (Navigator.of(ctx).canPop()) Navigator.of(ctx).pop(false);
              },
              child: const Text('Cancel', style: TextStyle(color: Colors.white60)),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFFFF1744)),
              onPressed: () {
                if (leaveDialogHandled) return;
                leaveDialogHandled = true;
                if (Navigator.of(ctx).canPop()) Navigator.of(ctx).pop(true);
              },
              child: const Text('Leave', style: TextStyle(color: Colors.white)),
            ),
          ],
        ),
      );

      if (shouldLeave == true) {
        if (_liveKitRoom != null) {
          await _liveKitRoom!.localParticipant?.setCameraEnabled(false);
          await _liveKitRoom!.localParticipant?.setMicrophoneEnabled(false);
        }
        if (_rtcEngine != null) {
          await _rtcEngine!.setClientRole(role: ClientRoleType.clientRoleAudience);
          await _rtcEngine!.stopPreview();
        }
        await LiveStreamingApiService.leaveCohost(
          roomId: _activeLiveId ?? widget.host.id,
          guestUserId: _myUid,
        );
        if (mounted) {
          setState(() {
            _isGuestConnected = false;
            _isGuestConnecting = false;
          });
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Returned to viewer mode.'), backgroundColor: Colors.black87),
          );
        }
      }
      return;
    }

    setState(() => _isGuestConnecting = true);
    final res = await LiveStreamingApiService.requestJoinCoHost(
      roomId: _activeLiveId ?? widget.host.id,
      liveStreamId: _activeLiveId ?? widget.host.id,
      hostId: widget.host.id,
    );

    if (mounted) {
      if (res != null && res['code'] == 'REQUEST_ALREADY_PENDING') {
        setState(() => _isGuestConnecting = true);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Join request is already pending host approval. ✋'),
            backgroundColor: Color(0xFFFF9100),
            duration: Duration(seconds: 3),
          ),
        );
      } else if (res != null && (res['status'] == true || res['success'] == true || res['data'] != null)) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Join request sent to Host! ✋ Waiting for approval...'),
            backgroundColor: Color(0xFF00E5FF),
            duration: Duration(seconds: 3),
          ),
        );
      } else {
        setState(() => _isGuestConnecting = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(res?['message']?.toString() ?? 'Join request sent to Host! ✋'),
            backgroundColor: const Color(0xFFFF9100),
            duration: const Duration(seconds: 3),
          ),
        );
      }
    }
  }

  void _showHostJoinRequestsSheet() async {
    try {
      ScaffoldMessenger.of(context).hideCurrentSnackBar();
    } catch (_) {}
    // Fetch latest requests from server
    final serverRequests = await LiveStreamingApiService.getJoinRequests(_activeLiveId ?? widget.host.id);
    if (mounted && serverRequests.isNotEmpty) {
      setState(() {
        for (final req in serverRequests) {
          final status = (req['status'] ?? req['state'] ?? 'pending').toString().toLowerCase();
          final isAccepted = req['is_accepted'] == true || req['accepted'] == true;
          if (isAccepted || (status != 'pending' && status != '0' && status.isNotEmpty)) {
            continue;
          }
          final id = req['id'] ?? req['request_id'] ?? req['user_id'];
          if (!_pendingJoinRequests.any((p) => (p['id'] ?? p['request_id'] ?? p['user_id']) == id)) {
            _pendingJoinRequests.add(req);
          }
        }
      });
    }

    if (!mounted) return;

    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => Container(
          decoration: const BoxDecoration(
            color: Color(0xFF1E1435),
            borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
            boxShadow: [
              BoxShadow(color: Colors.black87, blurRadius: 20, spreadRadius: 5),
            ],
          ),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
          child: SafeArea(
            top: false,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: Colors.white24,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    const Icon(Icons.front_hand_rounded, color: Color(0xFFFFD54F), size: 22),
                    const SizedBox(width: 8),
                    const Text(
                      'Live Join Requests',
                      style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold),
                    ),
                    const Spacer(),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                      decoration: BoxDecoration(
                        color: const Color(0xFFFF1744).withValues(alpha: 0.2),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: const Color(0xFFFF1744), width: 1),
                      ),
                      child: Text(
                        '${_pendingJoinRequests.length} Pending',
                        style: const TextStyle(color: Color(0xFFFF5252), fontSize: 12, fontWeight: FontWeight.bold),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                if (_pendingJoinRequests.isEmpty)
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(vertical: 36),
                    child: const Column(
                      children: [
                        Icon(Icons.person_off_rounded, color: Colors.white30, size: 48),
                        SizedBox(height: 12),
                        Text(
                          'No pending join requests right now',
                          style: TextStyle(color: Colors.white54, fontSize: 14),
                        ),
                      ],
                    ),
                  )
                else
                  ConstrainedBox(
                    constraints: BoxConstraints(
                      maxHeight: MediaQuery.of(context).size.height * 0.45,
                    ),
                    child: ListView.separated(
                      shrinkWrap: true,
                      itemCount: _pendingJoinRequests.length,
                      separatorBuilder: (_, __) => const Divider(color: Colors.white12),
                      itemBuilder: (_, index) {
                        final req = _pendingJoinRequests[index];
                        final reqId = req['request_id'] ?? req['id'] ?? req['invitation_id'];
                        final targetUid = req['user_id'] ?? req['guest_user_id'] ?? req['sender_id'];
                        final userName = req['user_name'] ?? req['name'] ?? req['display_name'] ?? (req['user'] is Map ? req['user']['name'] : 'Viewer');
                        final userAvatar = req['user_avatar'] ?? req['avatar'] ?? req['avatar_url'] ?? (req['user'] is Map ? req['user']['avatar_url'] : '');

                        return Padding(
                          padding: const EdgeInsets.symmetric(vertical: 6),
                          child: Row(
                            children: [
                              CircleAvatar(
                                radius: 20,
                                backgroundColor: const Color(0xFF2A1E4D),
                                backgroundImage: (userAvatar != null && userAvatar.toString().isNotEmpty)
                                    ? CachedNetworkImageProvider(userAvatar.toString())
                                    : null,
                                child: (userAvatar == null || userAvatar.toString().isEmpty)
                                    ? const Icon(Icons.person, color: Colors.white54)
                                    : null,
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      userName.toString(),
                                      style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 14),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                    const Text(
                                      'Wants to join screen',
                                      style: TextStyle(color: Colors.white54, fontSize: 11),
                                    ),
                                  ],
                                ),
                              ),
                              // Reject Button
                              IconButton(
                                icon: const Icon(Icons.close_rounded, color: Colors.white54, size: 22),
                                onPressed: () async {
                                  setModalState(() {
                                    _pendingJoinRequests.removeWhere((item) => (item['request_id'] ?? item['id'] ?? item['invitation_id']) == reqId);
                                  });
                                  setState(() {
                                    _pendingJoinRequests.removeWhere((item) => (item['request_id'] ?? item['id'] ?? item['invitation_id']) == reqId);
                                  });
                                  await LiveStreamingApiService.respondJoinCoHost(
                                    requestId: reqId,
                                    action: 'reject',
                                    roomId: _activeLiveId ?? widget.host.id,
                                    targetUserId: targetUid,
                                  );
                                },
                              ),
                              const SizedBox(width: 4),
                              // Accept Button
                              ElevatedButton(
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: const Color(0xFF00E5FF),
                                  foregroundColor: Colors.black,
                                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
                                ),
                                onPressed: () async {
                                  // ১. তাৎক্ষণিক UI থেকে রিকোয়েস্ট সরানো
                                  setModalState(() {
                                    _pendingJoinRequests.removeWhere((item) =>
                                        (item['request_id'] ?? item['id'] ?? item['invitation_id'])?.toString() == reqId?.toString() ||
                                        (item['user_id'] ?? item['userId'] ?? item['guest_user_id'] ?? item['sender_id'] ?? item['target_user_id'])?.toString() == targetUid?.toString());
                                  });
                                  setState(() {
                                    _pendingJoinRequests.removeWhere((item) =>
                                        (item['request_id'] ?? item['id'] ?? item['invitation_id'])?.toString() == reqId?.toString() ||
                                        (item['user_id'] ?? item['userId'] ?? item['guest_user_id'] ?? item['sender_id'] ?? item['target_user_id'])?.toString() == targetUid?.toString());
                                    if (targetUid != null) {
                                      _acceptedCoHostUserIds.add(targetUid.toString());
                                    }
                                    _guestUid = targetUid is int ? targetUid : int.tryParse('$targetUid');
                                    _isGuestConnected = true;
                                  });
                                  try {
                                    ScaffoldMessenger.of(context).hideCurrentSnackBar();
                                  } catch (_) {}
                                  Navigator.pop(ctx);
                                  // ২. সার্ভারে স্ট্যাটাস 'accepted' পাঠানো
                                  await LiveStreamingApiService.respondJoinCoHost(
                                    requestId: reqId,
                                    action: 'accept',
                                    roomId: _activeLiveId ?? widget.host.id,
                                    targetUserId: targetUid,
                                  );
                                  if (mounted) {
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      SnackBar(
                                        content: Text('Accepted $userName as Co-Host! 🎉'),
                                        backgroundColor: const Color(0xFF00C853),
                                      ),
                                    );
                                  }
                                },
                                child: const Text('Accept', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                              ),
                            ],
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
    );
  }

  void _minimizeToPiP() {
    _activeSession = ActiveLiveSession(
      liveId: _activeLiveId,
      channelName: _activeChannelName,
      rtcEngine: _rtcEngine,
      liveKitRoom: _liveKitRoom,
      hostUid: _hostUid,
      guestUid: _guestUid,
      myUid: _myUid,
      isGuestConnected: _isGuestConnected,
      viewerCount: _viewerCount,
      diamondsEarned: _diamondsEarned,
    );

    PiPCallOverlay.showMiniWindow(
      context,
      remoteVideoView: RepaintBoundary(child: _buildVideoGrid(isMini: true)),
      peerName: widget.host.name,
      callDurationText: 'LIVE',
      callSessionId: _activeLiveId ?? 'live_${widget.host.id}',
      onTapRestore: () {
        final navState = ChinchinsLiveApp.navigatorKey.currentState ?? Navigator.of(context, rootNavigator: true);
        navState.push(
          MaterialPageRoute(
            builder: (_) => LiveRoomScreen(
              host: widget.host,
              liveId: _activeLiveId,
              channelName: _activeChannelName,
              title: widget.title,
              isHost: widget.isHost,
              initialSessionData: widget.initialSessionData,
            ),
          ),
        );
      },
      onEndCall: () {
        _endLiveSession();
      },
    );
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final nav = Navigator.of(context);
      if (nav.canPop()) {
        nav.pop();
      }
    });
  }

  Future<void> _endLiveSession() async {
    // ✅ Capture all state BEFORE clearing (critical for correctness)
    final session = _activeSession;
    final liveId = _activeLiveId ?? widget.liveId;
    final channelName = _activeChannelName;
    final liveKitRoomRef = _liveKitRoom;
    final rtcEngineRef = _rtcEngine;
    _activeSession = null;
    _liveKitRoom = null;
    _rtcEngine = null;

    // ⚡ 1. Instantly delete from local Hive memory (0.00ms screen cleanup)
    if (liveId != null) {
      HiveCacheService.removeLiveStream(liveId);
    }
    if (channelName.isNotEmpty) {
      HiveCacheService.removeLiveStream(channelName);
    }
    HiveCacheService.removeLiveStream(widget.host.id);

    // ⚡ 2. Notify backend FIRST (awaited with short timeout) so Live tab NEVER sees ended stream
    if (widget.isHost && liveId != null) {
      try {
        await LiveStreamingApiService.endLiveStream(liveStreamId: liveId).timeout(const Duration(seconds: 4));
      } catch (_) {}
      try {
        final token = await AuthApiService.getToken();
        if (token != null) {
          final headers = {
            'Content-Type': 'application/json',
            'Accept': 'application/json',
            'Authorization': 'Bearer $token',
          };
          await Future.any([
            http.post(Uri.parse('${ApiConstants.baseUrl}/live/stream/$liveId/end'), headers: headers).timeout(const Duration(seconds: 3)),
            http.post(Uri.parse('${ApiConstants.baseUrl}/live/$liveId/end'), headers: headers).timeout(const Duration(seconds: 3)),
          ]).catchError((_) => http.Response('', 200));
        }
      } catch (_) {}
    }

    // ⚡ 3. Disconnect RTC engines & signaling in background
    unawaited(Future.microtask(() async {
      try {
        liveKitRoomRef?.disconnect();
        liveKitRoomRef?.dispose();
      } catch (_) {}
      try {
        if (session?.liveKitRoom != null) {
          session!.liveKitRoom!.disconnect();
          session.liveKitRoom!.dispose();
        }
      } catch (_) {}
      try {
        if (rtcEngineRef != null) {
          await rtcEngineRef.leaveChannel();
          await rtcEngineRef.release();
        }
        if (session?.rtcEngine != null) {
          await session!.rtcEngine!.leaveChannel();
          await session.rtcEngine!.release();
        }
      } catch (_) {}

      if (liveId != null) {
        try { SignalingService().leaveLiveRoom(liveId); } catch (_) {}
      }
      if (channelName.isNotEmpty) {
        try { SignalingService().leaveLiveRoom(channelName); } catch (_) {}
      }
    }));
  }

  void _handleExitLive() async {
    if (_isExitingEndedStream) return;
    if (widget.isHost) {
      bool exitDialogHandled = false;
      final shouldEnd = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          backgroundColor: const Color(0xFF1E1435),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          title: const Text(
            'End Live Broadcast?',
            style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
          ),
          content: const Text(
            'Are you sure you want to end this live streaming session for all viewers?',
            style: TextStyle(color: Colors.white70),
          ),
          actions: [
            TextButton(
              onPressed: () {
                if (exitDialogHandled) return;
                exitDialogHandled = true;
                if (Navigator.of(ctx).canPop()) Navigator.of(ctx).pop(false);
              },
              child: const Text('Cancel', style: TextStyle(color: Colors.white60)),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.redAccent,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
              onPressed: () {
                if (exitDialogHandled) return;
                exitDialogHandled = true;
                if (Navigator.of(ctx).canPop()) Navigator.of(ctx).pop(true);
              },
              child: const Text('End Broadcast', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
            ),
          ],
        ),
      );
      if (shouldEnd != true || _isExitingEndedStream) return;
    }

    _isExitingEndedStream = true;
    // ✅ End session on backend BEFORE popping so Live tab immediately reflects ended state
    PiPCallOverlay.hideMiniWindow();
    final endedId = _activeLiveId ?? widget.liveId;
    final endedChannel = _activeChannelName;
    await _endLiveSession();
    if (!mounted) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final nav = Navigator.of(context);
      if (nav.canPop()) {
        nav.pop({
          'ended': true,
          'live_id': endedId,
          'channel_name': endedChannel,
          'host_id': widget.host.id,
        });
      }
    });
  }

  void _sendQuickRoseGift() async {
    setState(() {
      _roseComboCount++;
      _likeCount += 5;
    });

    _roseComboTimer?.cancel();
    _roseComboTimer = Timer(const Duration(seconds: 3), () {
      if (mounted) setState(() => _roseComboCount = 0);
    });

    _addHeart();

    final now = DateTime.now();
    final timeStr = "${now.hour % 12 == 0 ? 12 : now.hour % 12}:${now.minute.toString().padLeft(2, '0')} ${now.hour >= 12 ? 'PM' : 'AM'}";

    setState(() {
      _liveComments.add({
        'user': 'You',
        'avatar': '',
        'text': 'sent 1 Rose 🌹',
        'giftName': 'Rose',
        'isGift': true,
        'time': timeStr,
        'color': const Color(0xFFFF1744),
      });
    });
    _scrollToBottom();

    try {
      final res = await GiftsApiService.sendGift(
        receiverId: widget.host.id,
        giftId: 1,
        quantity: 1,
        context: 'live',
        streamId: _activeLiveId?.toString(),
        callSessionId: _activeLiveId,
      );

      final dynamic giftData = res['gift_data'] ?? res['data'];
      final animUrl = (giftData is Map ? (giftData['animation_asset_url'] ?? giftData['icon_url']) : null) ??
          res['animation_url']?.toString();

      _giftAnimKey.currentState?.playGiftAnimationDynamic(
        giftName: 'Rose',
        animationUrl: animUrl,
        senderName: 'You',
        coins: 10,
        combo: _roseComboCount > 0 ? _roseComboCount : 1,
      );

      _giftTickerController.pushEvent(
        GiftTickerEventModel(
          transactionUuid: 'local_rose_${DateTime.now().millisecondsSinceEpoch}',
          roomId: (_activeLiveId ?? widget.liveId ?? widget.host.id).toString(),
          senderId: _myUid.toString(),
          senderUsername: 'You',
          receiverUsername: widget.host.name,
          receiverAvatar: widget.host.avatarUrl,
          giftId: '1',
          giftName: 'Rose',
          giftImage: (giftData is Map ? giftData['icon_url']?.toString() : null),
          quantity: 1,
          totalCost: 10,
          createdAt: DateTime.now(),
        ),
      );
    } catch (_) {}
  }

  void _shareLiveStream() {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Live stream link for ${widget.host.name} copied to clipboard! 🔗'),
        backgroundColor: const Color(0xFFFF1744),
        duration: const Duration(seconds: 2),
      ),
    );
  }

  void _showMoreControlsSheet() {
    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF140F22),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (context, setModalState) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 36,
                  height: 4,
                  decoration: BoxDecoration(
                    color: Colors.white24,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                const SizedBox(height: 16),
                const Text(
                  'Live Controls & Settings',
                  style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 20),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceAround,
                  children: [
                    // Co-Host
                    _buildModalControlItem(
                      icon: (widget.isHost && _isGuestConnected) ? Icons.person_remove_rounded : Icons.video_call_rounded,
                      label: widget.isHost ? (_isGuestConnected ? 'Kick Co-Host' : 'Co-Host Live') : (_isGuestConnected ? 'Leave Co-Host' : 'Join Co-Host'),
                      color: _isGuestConnected ? Colors.redAccent : const Color(0xFF00E5FF),
                      onTap: () {
                        Navigator.pop(ctx);
                        _handleCoHostAction();
                      },
                    ),

                    // Mic
                    if (widget.isHost || _isGuestConnected)
                      _buildModalControlItem(
                        icon: _isAudioMuted ? Icons.mic_off_rounded : Icons.mic_rounded,
                        label: _isAudioMuted ? 'Unmute' : 'Mute Mic',
                        color: _isAudioMuted ? Colors.redAccent : const Color(0xFF00E676),
                        onTap: () {
                          _toggleAudioMute();
                          setModalState(() {});
                        },
                      ),

                    // Camera
                    if (widget.isHost || _isGuestConnected)
                      _buildModalControlItem(
                        icon: _isCameraOff ? Icons.videocam_off_rounded : Icons.videocam_rounded,
                        label: _isCameraOff ? 'Turn Cam On' : 'Turn Cam Off',
                        color: _isCameraOff ? Colors.redAccent : const Color(0xFF00E5FF),
                        onTap: () {
                          _toggleCamera();
                          setModalState(() {});
                        },
                      ),

                    // Admin-Controlled Beauty Filter
                    if (FeaturePermissionService.instance.hasCameraFilterAccess)
                      _buildModalControlItem(
                        icon: Icons.auto_fix_high_rounded,
                        label: 'Beauty Glow',
                        color: const Color(0xFFFF1744),
                        onTap: () {
                          Navigator.pop(ctx);
                          CameraFilterTray.show(
                            context,
                            currentFilter: _currentFilter,
                            onFilterSelected: (p) {
                              setState(() => _currentFilter = p);
                              BeautyFilterEngine.applyToAgoraEngine(_rtcEngine, p);
                            },
                          );
                        },
                      ),

                    // PiP Mini
                    _buildModalControlItem(
                      icon: Icons.picture_in_picture_alt_rounded,
                      label: 'Mini Window',
                      color: Colors.amberAccent,
                      onTap: () {
                        Navigator.pop(ctx);
                        _minimizeToPiP();
                      },
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceAround,
                  children: [
                    _buildModalControlItem(
                      icon: Icons.sports_esports_rounded,
                      label: 'Games',
                      color: const Color(0xFFEC4899),
                      onTap: () {
                        Navigator.pop(ctx);
                        LiveRoomGameSheet.show(
                          context: context,
                          roomId: (_activeLiveId ?? widget.host.id).toString(),
                          isHost: widget.isHost,
                        );
                      },
                    ),
                    _buildModalControlItem(
                      icon: Icons.sentiment_satisfied_alt_rounded,
                      label: 'Reactions',
                      color: const Color(0xFFFFD54F),
                      onTap: () {
                        Navigator.pop(ctx);
                        _showLiveReactionsSheet();
                      },
                    ),
                    _buildModalControlItem(
                      icon: Icons.share_rounded,
                      label: 'Share Live',
                      color: const Color(0xFF38BDF8),
                      onTap: () {
                        Navigator.pop(ctx);
                        _shareLiveStream();
                      },
                    ),
                    _buildModalControlItem(
                      icon: Icons.flag_outlined,
                      label: 'Report',
                      color: const Color(0xFFFF5252),
                      onTap: () {
                        Navigator.pop(ctx);
                        SafetyReportSheet.show(
                          context,
                          targetType: 'live_room',
                          targetId: int.tryParse(widget.liveId?.toString() ?? ''),
                          reportedUserId: int.tryParse(widget.host.id),
                          targetLabel: widget.host.name,
                        );
                      },
                    ),
                  ],
                ),
                const SizedBox(height: 12),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildModalControlItem({
    required IconData icon,
    required String label,
    required Color color,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.15),
              shape: BoxShape.circle,
              border: Border.all(color: color.withValues(alpha: 0.4), width: 1.2),
            ),
            child: Icon(icon, color: color, size: 24),
          ),
          const SizedBox(height: 6),
          Text(
            label,
            style: const TextStyle(color: Colors.white70, fontSize: 10.5),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) {
          _minimizeToPiP();
        }
      },
      child: GiftAnimationOverlay(
        key: _giftAnimKey,
        child: Scaffold(
          backgroundColor: Colors.black,
          body: Stack(
            fit: StackFit.expand,
            children: [
              // 🎁 Native SVGA / PAG / GIF / WebP Transparent Gift Queue Overlay
              Positioned.fill(child: _giftQueue.buildOverlay()),
              // 1. Fullscreen Raw Crystal-Clear Live Video Stream (0 Dark Overlays)
              _buildVideoGrid(),

              // 3. Top Floating Header: Host Capsule, Viewer Count, LIVE Badge, Follow, Top 1 Fan, Avatar Stack, Options, Close
              _buildTopFloatingHeader(),

              // 3.1. Floating Top Gift Alert Banner (Auto-dismisses in 4s)
              Positioned(
                top: 76,
                left: 12,
                child: TopGiftBannerOverlay(key: _topGiftBannerKey),
              ),

              // 3.2. Dynamic Database-Driven Live Gift Ticker (Directly below Top Header)
              Positioned(
                top: MediaQuery.of(context).padding.top + 60,
                left: 0,
                right: 0,
                child: LiveGiftTicker(
                  roomId: (_activeLiveId ?? widget.liveId ?? widget.host.id).toString(),
                  controller: _giftTickerController,
                  onGoTap: (targetRoomId) {
                    if (!mounted) return;
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text('⚡ Joining PK Battle Room #$targetRoomId...'),
                        backgroundColor: const Color(0xFF7C3AED),
                        duration: const Duration(seconds: 2),
                      ),
                    );
                  },
                ),
              ),

              // 4. Live Chat Floating Stream (Bottom-Left)
              _buildFloatingChatStream(),

              // 5. Floating Rising Love Hearts Overlay (Right side)
              _buildFloatingHeartsOverlay(),

              // 6. Rose Combo Multiplier Badge
              if (_roseComboCount > 0) _buildRoseComboBadge(),

              // 6.1. Quick Comment Chips (matching screenshot)
              _buildQuickCommentChips(),

              // 6.2. Bottom-Right Floating Live Session Timer Card (00:45:26)
              _buildFloatingSessionTimerCard(),

              // 7. Bottom Floating Action Bar: Chat + Grid/NEW + Gift + Heart Follow + Red Video Call
              _buildBottomBar(),

              // 8. Auto-Popup Follow & Free Gift Overlay (appears ~3.5s after entering, auto-hides ~2s later)
              if (_showFollowGiftPopup)
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 0,
                  child: LiveFollowGiftPopup(
                    host: widget.host,
                    visibleDuration: const Duration(milliseconds: 2200),
                    onFollowTap: () => _handleFollowFromPopup(openGifts: false),
                    onFollowAndSendGiftTap: () => _handleFollowFromPopup(openGifts: true),
                    onDismiss: () {
                      if (mounted) {
                        setState(() => _showFollowGiftPopup = false);
                      }
                    },
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  /// Top Floating Header & Sub-Header matching Screenshots 1-5 pixel-for-pixel
  Widget _buildTopFloatingHeader() {
    final isPremiumHost = widget.host.isVerified || widget.host.level >= 5;
    final metricValue = _diamondsEarned > 0 ? _diamondsEarned : _likeCount;
    final viewerAvatarList = _topViewerAvatars;

    return Positioned(
      top: 4,
      left: 10,
      right: 10,
      child: SafeArea(
        bottom: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            // ROW 1: Host Profile Pill (Avatar + Name + Premium/LV + Heart Button) | Viewer Avatars + Count + X
            Row(
              children: [
                // 1. Host Profile Pill
                Flexible(
                  child: Container(
                    padding: const EdgeInsets.fromLTRB(4, 3, 5, 3),
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: [
                          Colors.black.withValues(alpha: 0.52),
                          const Color(0xFF2D1645).withValues(alpha: 0.62),
                        ],
                      ),
                      borderRadius: BorderRadius.circular(28),
                      border: Border.all(
                        color: isPremiumHost
                            ? const Color(0xFFD946EF).withValues(alpha: 0.55)
                            : Colors.white24,
                        width: 1.0,
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        // Host Avatar (tapping opens profile sheet)
                        GestureDetector(
                          onTap: () => InCallProfileSheet.show(context, model: widget.host),
                          child: Container(
                            width: 36,
                            height: 36,
                            padding: const EdgeInsets.all(1.5),
                            decoration: const BoxDecoration(
                              shape: BoxShape.circle,
                              gradient: LinearGradient(
                                colors: [Color(0xFFFF6EC7), Color(0xFFFFD54F)],
                              ),
                            ),
                            child: ClipOval(
                              child: CachedImageLoader(
                                imageUrl: widget.host.avatarUrl,
                                fit: BoxFit.cover,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 7),
                        // Username + Premium / LV Badge
                        Flexible(
                          child: GestureDetector(
                            onTap: () => InCallProfileSheet.show(context, model: widget.host),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                ConstrainedBox(
                                  constraints: const BoxConstraints(maxWidth: 105),
                                  child: Text(
                                    widget.host.name,
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 13,
                                      fontWeight: FontWeight.w800,
                                    ),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                if (isPremiumHost)
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
                                    decoration: BoxDecoration(
                                      gradient: const LinearGradient(
                                        colors: [Color(0xFFF59E0B), Color(0xFFEC4899)],
                                      ),
                                      borderRadius: BorderRadius.circular(10),
                                    ),
                                    child: const Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Icon(Icons.check_circle_rounded, color: Colors.white, size: 10),
                                        SizedBox(width: 3),
                                        Text(
                                          'Premium',
                                          style: TextStyle(
                                            color: Colors.white,
                                            fontSize: 9.5,
                                            fontWeight: FontWeight.w800,
                                          ),
                                        ),
                                      ],
                                    ),
                                  )
                                else
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
                                    decoration: BoxDecoration(
                                      gradient: const LinearGradient(
                                        colors: [Color(0xFFA855F7), Color(0xFF7C3AED)],
                                      ),
                                      borderRadius: BorderRadius.circular(10),
                                    ),
                                    child: Text(
                                      '💎 LV${widget.host.level > 0 ? widget.host.level : 1}',
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 9.5,
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        // Circular Pink-to-Orange Heart/Favorite Button (Separate from Follow)
                        GestureDetector(
                          onTap: _addHeart,
                          child: Container(
                            width: 34,
                            height: 34,
                            decoration: const BoxDecoration(
                              shape: BoxShape.circle,
                              gradient: LinearGradient(
                                colors: [Color(0xFF9333EA), Color(0xFFEC4899), Color(0xFFFF7043)],
                                begin: Alignment.topLeft,
                                end: Alignment.bottomRight,
                              ),
                            ),
                            child: const Icon(Icons.favorite_rounded, color: Colors.white, size: 18),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),

                const SizedBox(width: 8),

                // 2. Top-Right: Viewer Avatars (up to 2-3 with crowns) + Viewer Count Pill + Close X
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (viewerAvatarList.isNotEmpty) ...[
                      ...viewerAvatarList.take(2).toList().asMap().entries.map((entry) {
                        final idx = entry.key;
                        final avatar = entry.value;
                        final ringColor = idx == 0 ? const Color(0xFFFFB300) : const Color(0xFF38BDF8);
                        return Padding(
                          padding: const EdgeInsets.only(right: 4),
                          child: GestureDetector(
                            onTap: () => LiveViewersSheet.show(
                              context,
                              liveId: _activeLiveId,
                              viewerCount: _viewerCount,
                            ),
                            child: Stack(
                              clipBehavior: Clip.none,
                              children: [
                                Container(
                                  width: 32,
                                  height: 32,
                                  padding: const EdgeInsets.all(1.5),
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    border: Border.all(color: ringColor, width: 1.6),
                                  ),
                                  child: ClipOval(
                                    child: CachedImageLoader(imageUrl: avatar, fit: BoxFit.cover),
                                  ),
                                ),
                                Positioned(
                                  top: -5,
                                  right: -2,
                                  child: Icon(Icons.workspace_premium_rounded, color: ringColor, size: 13),
                                ),
                              ],
                            ),
                          ),
                        );
                      }),
                      const SizedBox(width: 2),
                    ],

                    // Viewer Count Circle Pill (tapping opens Viewer List Sheet)
                    GestureDetector(
                      onTap: () => LiveViewersSheet.show(
                        context,
                        liveId: _activeLiveId,
                        viewerCount: _viewerCount,
                      ),
                      child: Container(
                        constraints: const BoxConstraints(minWidth: 34, minHeight: 34),
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.45),
                          borderRadius: BorderRadius.circular(18),
                          border: Border.all(color: Colors.white12, width: 0.8),
                        ),
                        child: Center(
                          child: Text(
                            _formatCompactMetric(_viewerCount),
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),

                    // Close X Button
                    GestureDetector(
                      onTap: _handleExitLive,
                      child: Container(
                        width: 34,
                        height: 34,
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.36),
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(Icons.close_rounded, color: Colors.white, size: 22),
                      ),
                    ),
                  ],
                ),
              ],
            ),

            const SizedBox(height: 8),

            // ROW 2 (Sub-Header): Diamond/Heart Counter | Hourly Rank | More Live >
            Row(
              children: [
                // Diamond / Earnings Counter Pill (e.g. 💎 38k / 🧡 1.34m)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.42),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: Colors.white12, width: 0.6),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        _diamondsEarned > 0 ? Icons.diamond_rounded : Icons.favorite_rounded,
                        color: const Color(0xFFFF8A50),
                        size: 14,
                      ),
                      const SizedBox(width: 5),
                      Text(
                        _formatCompactMetric(metricValue),
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),

                // Hourly Rank Pill (tapping opens LiveHourlyRankSheet)
                GestureDetector(
                  onTap: () => LiveHourlyRankSheet.show(context),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.42),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: Colors.white12, width: 0.6),
                    ),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.bar_chart_rounded, color: Color(0xFFFF9800), size: 15),
                        SizedBox(width: 5),
                        Text(
                          'Hourly Rank',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),

                const Spacer(),

                // More Live > Pill (tapping opens MoreLiveRoomsSheet)
                GestureDetector(
                  onTap: () {
                    MoreLiveRoomsSheet.show(
                      context,
                      currentLiveId: _activeLiveId,
                      onSelectRoom: (newHost, newLiveId, newChannel, roomData) {
                        Navigator.of(context).pushReplacement(
                          MaterialPageRoute(
                            builder: (_) => LiveRoomScreen(
                              host: newHost,
                              liveId: newLiveId,
                              channelName: newChannel,
                              title: roomData['title']?.toString(),
                              isHost: false,
                              initialSessionData: roomData,
                            ),
                          ),
                        );
                      },
                    );
                  },
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.42),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: Colors.white12, width: 0.6),
                    ),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          'More Live',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        SizedBox(width: 2),
                        Icon(Icons.chevron_right_rounded, color: Colors.white, size: 16),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  /// Floating Bottom-Right Live Session Timer Thumbnail Card (00:45:26)
  Widget _buildFloatingSessionTimerCard() {
    return Positioned(
      right: 12,
      bottom: 78,
      child: GestureDetector(
        onTap: () {
          InCallGiftSheet.show(
            context,
            receiverId: widget.host.id,
            receiverName: widget.host.name,
            callSessionId: _activeLiveId,
            streamId: _activeLiveId,
            contextType: 'live',
            onGiftSent: (anim) => _giftAnimKey.currentState?.playGiftAnimation(anim),
          );
        },
        child: Container(
          width: 60,
          height: 60,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: Colors.white30, width: 1),
            boxShadow: [
              BoxShadow(color: Colors.black.withValues(alpha: 0.45), blurRadius: 8),
            ],
          ),
          clipBehavior: Clip.antiAlias,
          child: Stack(
            fit: StackFit.expand,
            children: [
              CachedImageLoader(imageUrl: widget.host.avatarUrl, fit: BoxFit.cover),
              Container(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [Colors.transparent, Colors.black.withValues(alpha: 0.78)],
                  ),
                ),
              ),
              Positioned(
                left: 3,
                right: 3,
                bottom: 4,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 1.5),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.65),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    _formatSessionDuration(_liveElapsedSeconds),
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 9.5,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildMiniAvatar(String url) {
    return Container(
      width: 20,
      height: 20,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(color: Colors.white, width: 1.2),
      ),
      child: ClipOval(
        child: CachedImageLoader(imageUrl: url, fit: BoxFit.cover),
      ),
    );
  }

  /// Live Chat Floating Stream (Bottom-Left, Semi-Transparent, matching Screenshot 2)
  Widget _buildFloatingChatStream() {
    return Positioned(
      left: 12,
      bottom: 74,
      width: MediaQuery.of(context).size.width * 0.72,
      height: 240,
      child: ShaderMask(
        shaderCallback: (rect) {
          return const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Colors.transparent, Colors.black, Colors.black],
            stops: [0.0, 0.18, 1.0],
          ).createShader(rect);
        },
        blendMode: BlendMode.dstIn,
        child: ListView.builder(
          controller: _scrollController,
          physics: const BouncingScrollPhysics(),
          padding: EdgeInsets.zero,
          itemCount: _liveComments.length,
          itemBuilder: (context, index) {
            final c = _liveComments[index];
            return _buildCommentItem(c);
          },
        ),
      ),
    );
  }

  /// Comment row bubble matching Screenshot 2
  Widget _buildCommentItem(Map<String, dynamic> c) {
    final isGift = c['isGift'] == true;
    final isMe = c['isMe'] == true;
    final avatarUrl = c['avatar']?.toString() ?? '';
    final userName = c['user']?.toString() ?? 'Viewer';
    final messageText = c['text']?.toString() ?? '';
    final timeStr = c['time']?.toString() ?? '';

    if (isGift) {
      return Container(
        margin: const EdgeInsets.symmetric(vertical: 3),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: [
              const Color(0xFF6A1B29).withValues(alpha: 0.85),
              const Color(0xFF2E0C16).withValues(alpha: 0.85),
            ],
          ),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: const Color(0xFFFF1744).withValues(alpha: 0.4), width: 0.8),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('👑', style: TextStyle(fontSize: 13)),
            const SizedBox(width: 5),
            Text(
              userName,
              style: const TextStyle(color: Color(0xFFFFD54F), fontWeight: FontWeight.bold, fontSize: 11.5),
            ),
            const SizedBox(width: 4),
            Flexible(
              child: Text(
                messageText,
                style: const TextStyle(color: Colors.white, fontSize: 11.5),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            const SizedBox(width: 4),
            const Text('🌹', style: TextStyle(fontSize: 13)),
          ],
        ),
      );
    }

    return Container(
      margin: const EdgeInsets.symmetric(vertical: 2.5),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.45),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white.withValues(alpha: 0.08), width: 0.6),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // User Avatar Circle
          Container(
            width: 26,
            height: 26,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(
                color: isMe ? const Color(0xFFFF1744) : Colors.white24,
                width: 1.0,
              ),
            ),
            child: ClipOval(
              child: avatarUrl.isNotEmpty
                  ? CachedImageLoader(imageUrl: avatarUrl, fit: BoxFit.cover)
                  : Container(
                      color: const Color(0xFF2A2438),
                      child: Center(
                        child: Text(
                          userName.isNotEmpty ? userName[0].toUpperCase() : 'U',
                          style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.bold),
                        ),
                      ),
                    ),
            ),
          ),
          const SizedBox(width: 7),

          // Name + Time & Message
          Flexible(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    // User Level Badge from Database
                    Container(
                      margin: const EdgeInsets.only(right: 4),
                      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 0.6),
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(colors: [Color(0xFF7C4DFF), Color(0xFF651FFF)]),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        'Lv.${c['level'] ?? c['userLevel'] ?? 1}',
                        style: const TextStyle(color: Colors.white, fontSize: 7.5, fontWeight: FontWeight.bold),
                      ),
                    ),
                    Text(
                      userName,
                      style: TextStyle(
                        color: isMe ? const Color(0xFFFF5252) : const Color(0xFFFFD54F),
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    if (timeStr.isNotEmpty) ...[
                      const SizedBox(width: 5),
                      Text(
                        timeStr,
                        style: const TextStyle(
                          color: Colors.white54,
                          fontSize: 9,
                        ),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 1),
                Text(
                  messageText,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 11.5,
                    height: 1.25,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// Floating Love Hearts Overlay
  Widget _buildFloatingHeartsOverlay() {
    return Positioned(
      right: 14,
      bottom: 120,
      width: 70,
      height: 220,
      child: IgnorePointer(
        child: Stack(
          children: _hearts.map((h) {
            return Positioned(
              bottom: 0,
              right: h.left,
              child: _FloatingHeartWidget(heart: h),
            );
          }).toList(),
        ),
      ),
    );
  }

  /// Rose Combo Counter Badge matching Screenshot 2
  Widget _buildRoseComboBadge() {
    return Positioned(
      right: 68,
      bottom: 74,
      child: TweenAnimationBuilder<double>(
        tween: Tween(begin: 0.8, end: 1.15),
        duration: const Duration(milliseconds: 150),
        builder: (context, scale, child) => Transform.scale(
          scale: scale,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [Color(0xFFFF1744), Color(0xFFFF007F)],
              ),
              borderRadius: BorderRadius.circular(16),
              boxShadow: [
                BoxShadow(
                  color: const Color(0xFFFF1744).withValues(alpha: 0.6),
                  blurRadius: 10,
                  spreadRadius: 1,
                ),
              ],
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text('🌹', style: TextStyle(fontSize: 13)),
                const SizedBox(width: 3),
                Text(
                  'x$_roseComboCount',
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w900,
                    fontSize: 12,
                    fontStyle: FontStyle.italic,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // Quick comment chips removed per clean UI requirement
  Widget _buildQuickCommentChips() => const SizedBox.shrink();

  void _showCommentInputDialog() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        return Padding(
          padding: EdgeInsets.only(bottom: MediaQuery.of(ctx).viewInsets.bottom),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: const Color(0xFF1E1435).withValues(alpha: 0.95),
              borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
              border: Border.all(color: Colors.white24, width: 0.8),
            ),
            child: Row(
              children: [
                IconButton(
                  icon: const Icon(Icons.sentiment_satisfied_alt_rounded, color: Colors.white70, size: 22),
                  onPressed: () {
                    _commentController.text += '❤️';
                  },
                ),
                Expanded(
                  child: TextField(
                    controller: _commentController,
                    autofocus: true,
                    style: const TextStyle(color: Colors.white, fontSize: 13),
                    decoration: const InputDecoration(
                      hintText: "Type a live comment...",
                      hintStyle: TextStyle(color: Colors.white54, fontSize: 12),
                      border: InputBorder.none,
                    ),
                    onSubmitted: (_) {
                      Navigator.pop(ctx);
                      _sendComment();
                    },
                  ),
                ),
                GestureDetector(
                  onTap: () {
                    Navigator.pop(ctx);
                    _sendComment();
                  },
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        colors: [Color(0xFFFF1744), Color(0xFFFF007F)],
                      ),
                      borderRadius: BorderRadius.circular(18),
                    ),
                    child: const Text(
                      'Send',
                      style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 12),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  List<Map<String, dynamic>> _adminReactions = [];
  bool _reactionsLoaded = false;

  Future<void> _loadAdminReactions() async {
    if (_reactionsLoaded) return;
    _reactionsLoaded = true;
    try {
      final res = await http.get(
        Uri.parse(ApiConstants.reactions),
        headers: {'Accept': 'application/json'},
      ).timeout(const Duration(seconds: 6));
      if (res.statusCode == 200) {
        final body = jsonDecode(res.body);
        final list = body is List
            ? body
            : (body is Map && body['data'] is List ? body['data'] as List : []);
        if (mounted) {
          setState(() {
            _adminReactions = list.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
          });
        }
      }
    } catch (e) {
      debugPrint('[LiveRoom] Reactions load error: $e');
    }
  }

  Future<void> _showLiveReactionsSheet() async {
    await _loadAdminReactions();
    if (!mounted) return;
    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF160B30),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text(
                    '✨ Live Reactions',
                    style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w800),
                  ),
                  Text(
                    '${_adminReactions.length} available',
                    style: const TextStyle(color: Colors.white54, fontSize: 12),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              if (_adminReactions.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 20),
                  child: Center(
                    child: Text(
                      'No reactions configured in Admin Panel yet.',
                      style: TextStyle(color: Colors.white54, fontSize: 13),
                    ),
                  ),
                )
              else
                SizedBox(
                  height: 210,
                  child: GridView.builder(
                    gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: 4,
                      mainAxisSpacing: 10,
                      crossAxisSpacing: 10,
                      childAspectRatio: 0.9,
                    ),
                    itemCount: _adminReactions.length,
                    itemBuilder: (_, i) {
                      final r = _adminReactions[i];
                      final title = (r['title'] ?? r['name'] ?? 'React').toString();
                      final iconUrl = (r['image_url'] ?? r['icon_url'] ?? r['image'] ?? '').toString();
                      final emoji = (r['emoji'] ?? '🔥').toString();
                      return GestureDetector(
                        onTap: () {
                          Navigator.pop(ctx);
                          if (iconUrl.isNotEmpty && isGiftPlayerFormat(iconUrl)) {
                            _giftQueue.enqueue(
                              url: iconUrl,
                              senderName: _mySavedUser?['name']?.toString() ?? 'User',
                              giftName: title,
                            );
                          }
                          _commentController.text = '$emoji $title';
                          _sendComment();
                        },
                        child: Container(
                          padding: const EdgeInsets.all(6),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.08),
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(color: Colors.white12),
                          ),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              if (iconUrl.isNotEmpty)
                                Expanded(
                                  child: CachedImageLoader(
                                    imageUrl: iconUrl,
                                    width: 44,
                                    height: 44,
                                    fit: BoxFit.contain,
                                  ),
                                )
                              else
                                Text(emoji, style: const TextStyle(fontSize: 28)),
                              const SizedBox(height: 4),
                              Text(
                                title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(color: Colors.white70, fontSize: 10, fontWeight: FontWeight.w600),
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
    );
  }

  /// Bottom Floating Action Bar matching latest screenshot
  /// Bottom Action Bar matching Screenshots 2, 3, 4 pixel-for-pixel:
  /// `[Chat Bubble] [Grid + NEW]   [Gift] [Heart Follow] [Video Call 3420/min]`
  Widget _buildBottomBar() {
    final callRate = widget.host.pricePerMin > 0 ? widget.host.pricePerMin : 3420;

    return Positioned(
      bottom: 10,
      left: 12,
      right: 12,
      child: SafeArea(
        top: false,
        child: Row(
          children: [
            // 1. Live Chat Bubble Button
            GestureDetector(
              onTap: _showCommentInputDialog,
              child: Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.48),
                  shape: BoxShape.circle,
                  border: Border.all(color: Colors.white12, width: 0.8),
                ),
                child: const Icon(Icons.chat_bubble_rounded, color: Colors.white, size: 20),
              ),
            ),
            const SizedBox(width: 10),

            // 2. More Features Grid Button with Pink "NEW" Badge
            GestureDetector(
              onTap: _showMoreControlsSheet,
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.48),
                      shape: BoxShape.circle,
                      border: Border.all(color: Colors.white12, width: 0.8),
                    ),
                    child: const Icon(Icons.grid_view_rounded, color: Colors.white, size: 22),
                  ),
                  Positioned(
                    top: -6,
                    right: -10,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(colors: [Color(0xFFFF2E63), Color(0xFFFF4081)]),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        widget.isHost && _pendingJoinRequests.isNotEmpty
                            ? '${_pendingJoinRequests.length}'
                            : 'NEW',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 8.5,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),

            const Spacer(),

            // 3. Purple-Pink Glowing Gift Box Button
            GestureDetector(
              onTap: () {
                InCallGiftSheet.show(
                  context,
                  receiverId: widget.host.id,
                  receiverName: widget.host.name,
                  callSessionId: _activeLiveId,
                  streamId: _activeLiveId,
                  contextType: 'live',
                  onGiftSent: (anim) => _giftAnimKey.currentState?.playGiftAnimation(anim),
                );
              },
              child: ValueListenableBuilder<Map<String, String?>>(
                valueListenable: LiveSyncService.instance.appButtonsNotifier,
                builder: (context, buttons, _) {
                  final customGiftIcon = (buttons['call_gift'] ?? '').trim();
                  return Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: customGiftIcon.isEmpty
                          ? const LinearGradient(
                              colors: [Color(0xFF7C4DFF), Color(0xFFEC4899)],
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                            )
                          : null,
                      boxShadow: [
                        BoxShadow(color: const Color(0xFF9333EA).withValues(alpha: 0.5), blurRadius: 8),
                      ],
                    ),
                    child: customGiftIcon.isNotEmpty
                        ? ClipOval(
                            child: CachedImageLoader(
                              imageUrl: customGiftIcon,
                              width: 44,
                              height: 44,
                              fit: BoxFit.cover,
                            ),
                          )
                        : const Icon(Icons.card_giftcard_rounded, color: Colors.white, size: 23),
                  );
                },
              ),
            ),
            const SizedBox(width: 10),

            // 4. Pink Heart-Shaped Follow Button (matching Screenshots 2, 3, 4)
            GestureDetector(
              onTap: _toggleFollow,
              child: SizedBox(
                width: 50,
                height: 46,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    ShaderMask(
                      shaderCallback: (bounds) => LinearGradient(
                        colors: _isFollowing
                            ? const [Color(0xFF64748B), Color(0xFF475569)]
                            : const [Color(0xFFFFB6C1), Color(0xFFFF6B9D), Color(0xFFFF3366)],
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                      ).createShader(bounds),
                      child: const Icon(Icons.favorite_rounded, color: Colors.white, size: 46),
                    ),
                    Padding(
                      padding: const EdgeInsets.only(bottom: 3),
                      child: Text(
                        _isFollowing ? '✓' : 'Follow',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 10.5,
                          fontWeight: FontWeight.w900,
                          shadows: [Shadow(color: Colors.black45, blurRadius: 3)],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),

            // 5. Coral-Red Pill Video Call Button with Rate (e.g. Video Call 3420/min)
            if (!widget.isHost) ...[
              const SizedBox(width: 8),
              GestureDetector(
                onTap: _handleDirectVideoCallToHost,
                child: Container(
                  height: 44,
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      colors: [Color(0xFFFF5E62), Color(0xFFFF2E63)],
                      begin: Alignment.centerLeft,
                      end: Alignment.centerRight,
                    ),
                    borderRadius: BorderRadius.circular(24),
                    boxShadow: [
                      BoxShadow(
                        color: const Color(0xFFFF2E63).withValues(alpha: 0.55),
                        blurRadius: 10,
                        offset: const Offset(0, 2),
                      ),
                    ],
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.videocam_rounded, color: Colors.white, size: 22),
                      const SizedBox(width: 6),
                      Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Video Call',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 11.5,
                              fontWeight: FontWeight.w800,
                              height: 1.1,
                            ),
                          ),
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(Icons.monetization_on_rounded, color: Color(0xFFFFD54F), size: 10),
                              const SizedBox(width: 2),
                              Text(
                                '$callRate/min',
                                style: const TextStyle(
                                  color: Color(0xFFFFE082),
                                  fontSize: 9.5,
                                  fontWeight: FontWeight.w700,
                                  height: 1.1,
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
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildCircleActionItem({
    IconData? icon,
    String? emoji,
    required String label,
    required Color color,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: Colors.black.withValues(alpha: 0.5),
              border: Border.all(color: Colors.white24, width: 0.8),
            ),
            child: Center(
              child: emoji != null
                  ? Text(emoji, style: const TextStyle(fontSize: 18))
                  : Icon(icon, color: color, size: 20),
            ),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            style: const TextStyle(color: Colors.white70, fontSize: 9.5, fontWeight: FontWeight.w600),
          ),
        ],
      ),
    );
  }

  /// Dual-Host PK Split Screen matching Screenshots 1, 3, 4, 5 pixel-for-pixel:
  /// - Full-width Blue/Pink PK Score Bar + Centered "PK MM:SS" Countdown Pill
  /// - 50/50 Split Video with bottom-left & bottom-right host name pills
  /// - 6 Circular Guest/Join Seat Slots (3 Left | Glowing PK Emblem | 3 Right)
  Widget _buildPkBattleSplitScreen({
    required Widget leftWidget,
    required Widget rightWidget,
  }) {
    final totalScore = (_hostPkScore + _challengerPkScore) == 0 ? 1 : (_hostPkScore + _challengerPkScore);
    final hostRatio = (_hostPkScore + _challengerPkScore) == 0
        ? 0.5
        : (_hostPkScore / totalScore).clamp(0.14, 0.86);

    final minutes = (_pkSecondsRemaining ~/ 60).toString().padLeft(2, '0');
    final seconds = (_pkSecondsRemaining % 60).toString().padLeft(2, '0');

    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          colors: [Color(0xFF170B28), Color(0xFF1A0F2E), Color(0xFF0E0819)],
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
        ),
      ),
      child: SafeArea(
        bottom: false,
        child: Column(
          children: [
            const SizedBox(height: 92), // Space for Top Floating Header + Sub-Header

            // 1. Full-Width Dynamic Admin-Themed PK Progress Bar
            ListenableBuilder(
              listenable: _giftTickerController,
              builder: (context, _) {
                final tickerCfg = _giftTickerController.settings;
                final leftCol = GiftTickerSettingsModel.parseHex(tickerCfg.pkLeftColor, const Color(0xFFE11D48));
                final rightCol = GiftTickerSettingsModel.parseHex(tickerCfg.pkRightColor, const Color(0xFF2563EB));
                return SizedBox(
                  height: 22,
                  child: Row(
                    children: [
                      Expanded(
                        flex: (hostRatio * 100).round(),
                        child: Container(
                          padding: const EdgeInsets.only(left: 10),
                          alignment: Alignment.centerLeft,
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              colors: [leftCol, leftCol.withValues(alpha: 0.78)],
                            ),
                          ),
                          child: Text(
                            '$_hostPkScore',
                            style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w900),
                          ),
                        ),
                      ),
                      Container(
                        width: 4,
                        decoration: const BoxDecoration(
                          color: Colors.white,
                          boxShadow: [BoxShadow(color: Colors.white, blurRadius: 8, spreadRadius: 1)],
                        ),
                      ),
                      Expanded(
                        flex: ((1.0 - hostRatio) * 100).round(),
                        child: Container(
                          padding: const EdgeInsets.only(right: 10),
                          alignment: Alignment.centerRight,
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              colors: [rightCol.withValues(alpha: 0.78), rightCol],
                            ),
                          ),
                          child: Text(
                            '$_challengerPkScore',
                            style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w900),
                          ),
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),

            // 2. Split Video Area + Hanging "PK MM:SS" Timer Pill + Host Name Pills
            SizedBox(
              height: MediaQuery.of(context).size.height * 0.42,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  Row(
                    children: [
                      // Left: Host A Video
                      Expanded(
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            ClipRect(
                              child: BeautyFilterEngine.applyFilterToWidget(
                                filter: _currentFilter,
                                child: leftWidget,
                              ),
                            ),
                            Positioned(
                              left: 8,
                              bottom: 8,
                              child: Container(
                                padding: const EdgeInsets.fromLTRB(3, 3, 10, 3),
                                decoration: BoxDecoration(
                                  color: Colors.black.withValues(alpha: 0.52),
                                  borderRadius: BorderRadius.circular(18),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    ClipOval(
                                      child: CachedImageLoader(
                                        imageUrl: widget.host.avatarUrl,
                                        width: 22,
                                        height: 22,
                                        fit: BoxFit.cover,
                                      ),
                                    ),
                                    const SizedBox(width: 5),
                                    Text(
                                      widget.host.name,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w700),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      // Right: Host B Video
                      Expanded(
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            ClipRect(child: rightWidget),
                            Positioned(
                              right: 8,
                              bottom: 8,
                              child: Container(
                                padding: const EdgeInsets.fromLTRB(3, 3, 10, 3),
                                decoration: BoxDecoration(
                                  color: Colors.black.withValues(alpha: 0.52),
                                  borderRadius: BorderRadius.circular(18),
                                ),
                                child: const Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    CircleAvatar(
                                      radius: 11,
                                      backgroundColor: Color(0xFFEC4899),
                                      child: Icon(Icons.person, color: Colors.white, size: 13),
                                    ),
                                    SizedBox(width: 5),
                                    Text(
                                      'Opponent',
                                      style: TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w700),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),

                  // Hanging Centered "PK 00:32" Countdown Pill
                  Positioned(
                    top: 0,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
                      decoration: BoxDecoration(
                        color: const Color(0xFF1A152B).withValues(alpha: 0.88),
                        borderRadius: const BorderRadius.vertical(bottom: Radius.circular(14)),
                        border: Border.all(color: Colors.white24, width: 0.7),
                      ),
                      child: Text(
                        'PK $minutes:$seconds',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0.5,
                        ),
                      ),
                    ),
                  ),

                  // Auto-hiding Dynamic Admin-Configured PK Battle VS Banner
                  ListenableBuilder(
                    listenable: _giftTickerController,
                    builder: (context, _) {
                      final cfg = _giftTickerController.settings;
                      return CoHostVSBanner(
                        hostName: widget.host.name,
                        guestName: 'Opponent',
                        hostAvatar: widget.host.avatarUrl,
                        pkMediaUrl: cfg.pkBattleMediaUrl,
                        leftColor: GiftTickerSettingsModel.parseHex(cfg.pkLeftColor, const Color(0xFFE11D48)),
                        rightColor: GiftTickerSettingsModel.parseHex(cfg.pkRightColor, const Color(0xFF2563EB)),
                        showEmblem: cfg.pkShowEmblem,
                        pkWidthPercent: cfg.pkEmblemWidthPercent,
                        pkHeight: cfg.pkEmblemHeight,
                        pkAvatarSize: cfg.pkAvatarSize,
                      );
                    },
                  ),
                ],
              ),
            ),

            // 3. Six Circular Guest/Join Seat Slots Bar (3 Left | Glowing PK Emblem | 3 Right)
            Container(
              height: 52,
              padding: const EdgeInsets.symmetric(horizontal: 10),
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  colors: [Color(0xFF1C1D42), Color(0xFF281845), Color(0xFF421A3B)],
                ),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  _buildPkSeatSlot(0),
                  _buildPkSeatSlot(1),
                  _buildPkSeatSlot(2, highlightedAvatar: _myAvatarUrl.isNotEmpty ? _myAvatarUrl : null),
                  // Center Glowing PK Emblem
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                    decoration: BoxDecoration(
                      shape: BoxShape.rectangle,
                      borderRadius: BorderRadius.circular(18),
                      gradient: const LinearGradient(
                        colors: [Color(0xFF00D2FF), Color(0xFF7C3AED), Color(0xFFFF2E63)],
                      ),
                      boxShadow: [
                        BoxShadow(color: const Color(0xFFEC4899).withValues(alpha: 0.55), blurRadius: 10),
                      ],
                    ),
                    child: const Text(
                      'PK',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 16,
                        fontWeight: FontWeight.w900,
                        fontStyle: FontStyle.italic,
                      ),
                    ),
                  ),
                  _buildPkSeatSlot(3),
                  _buildPkSeatSlot(4),
                  _buildPkSeatSlot(5),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPkSeatSlot(int index, {String? highlightedAvatar}) {
    final hasAvatar = highlightedAvatar != null && highlightedAvatar.isNotEmpty && _isGuestConnected;
    return GestureDetector(
      onTap: widget.isHost ? _showHostJoinRequestsSheet : _handleAudienceHandRaiseRequest,
      child: Container(
        width: 36,
        height: 36,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: Colors.white.withValues(alpha: 0.12),
          border: Border.all(
            color: hasAvatar ? const Color(0xFFFFD54F) : Colors.white24,
            width: hasAvatar ? 2.0 : 1.0,
          ),
        ),
        child: hasAvatar
            ? ClipOval(child: CachedImageLoader(imageUrl: highlightedAvatar, fit: BoxFit.cover))
            : const Icon(Icons.event_seat_rounded, color: Colors.white54, size: 17),
      ),
    );
  }

  /// Host on 1-on-1 Private Call Photo Slideshow for Audience (Live Room & Chat remain active!)
  Widget _buildHostOnPrivateCallView() {
    return HostOnCallPhotoCarousel(
      host: widget.host,
      dynamicPhotos: _hostGalleryPhotos,
      customText: _hostBackSoonText ?? "Host is in a private call. Please wait, host will come back soon.",
    );
  }

  /// Dynamic Multi-Video Grid (Host + Co-Hosts)
  /// 5-User Dynamic Grid Layout (Top 2 users with flex 3, Bottom up to 3 users with flex 2)
  Widget buildFiveUserGrid(List<VideoTrack> videoTracks) {
    if (videoTracks.length == 1) {
      return BeautyFilterEngine.applyFilterToWidget(
        filter: _currentFilter,
        child: VideoTrackRenderer(
          videoTracks[0],
          fit: VideoViewFit.cover,
        ),
      );
    }

    if (videoTracks.length == 2) {
      return _buildPkBattleSplitScreen(
        leftWidget: VideoTrackRenderer(videoTracks[0], fit: VideoViewFit.cover),
        rightWidget: VideoTrackRenderer(videoTracks[1], fit: VideoViewFit.cover),
      );
    }

    return GridView.builder(
      padding: EdgeInsets.zero,
      physics: const NeverScrollableScrollPhysics(),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 2,
        childAspectRatio: 1.0,
        crossAxisSpacing: 2,
        mainAxisSpacing: 2,
      ),
      itemCount: videoTracks.length,
      itemBuilder: (context, i) => Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(8),
          color: Colors.black,
        ),
        clipBehavior: Clip.antiAlias,
        child: VideoTrackRenderer(
          videoTracks[i],
          fit: VideoViewFit.cover,
        ),
      ),
    );
  }

  Widget _buildVideoGrid({bool isMini = false}) {
    // 0. Check if host is on a 1-on-1 private call (Show photo carousel for both Host and Viewers)
    if (_isHostOnPrivateCall) {
      return _buildHostOnPrivateCallView();
    }

    // 1. Check LiveKit Tracks
    if (_liveKitRoom != null && _isLiveKitConnected) {
      if (_activeVideos.isNotEmpty) {
        return buildFiveUserGrid(_activeVideos);
      }
    }

    // 2. Agora RTC Engine Fallback Grid
    if (_rtcEngine != null && _isAgoraReady) {
      if (widget.isHost) {
        if (!_isGuestConnected) {
          return BeautyFilterEngine.applyFilterToWidget(
            filter: _currentFilter,
            child: AgoraVideoView(
              controller: VideoViewController(
                rtcEngine: _rtcEngine!,
                canvas: const VideoCanvas(uid: 0),
              ),
            ),
          );
        } else {
          return _buildPkBattleSplitScreen(
            leftWidget: AgoraVideoView(
              controller: VideoViewController(
                rtcEngine: _rtcEngine!,
                canvas: const VideoCanvas(uid: 0),
              ),
            ),
            rightWidget: _guestUid != null
                ? AgoraVideoView(
                    controller: VideoViewController.remote(
                      rtcEngine: _rtcEngine!,
                      canvas: VideoCanvas(uid: _guestUid!),
                      connection: RtcConnection(channelId: _activeChannelName),
                    ),
                  )
                : Container(
                    color: Colors.grey[900],
                    child: const Center(
                      child: Text('Connecting Guest...', style: TextStyle(color: Colors.white70)),
                    ),
                  ),
          );
        }
      } else {
        if (!_isGuestConnected) {
          return _hostUid != null
              ? BeautyFilterEngine.applyFilterToWidget(
                  filter: _currentFilter,
                  child: AgoraVideoView(
                    controller: VideoViewController.remote(
                      rtcEngine: _rtcEngine!,
                      canvas: VideoCanvas(uid: _hostUid!),
                      connection: RtcConnection(channelId: _activeChannelName),
                    ),
                  ),
                )
              : _buildCoverFallback();
        } else {
          return _buildPkBattleSplitScreen(
            leftWidget: _hostUid != null
                ? AgoraVideoView(
                    controller: VideoViewController.remote(
                      rtcEngine: _rtcEngine!,
                      canvas: VideoCanvas(uid: _hostUid!),
                      connection: RtcConnection(channelId: _activeChannelName),
                    ),
                  )
                : _buildCoverFallback(),
            rightWidget: AgoraVideoView(
              controller: VideoViewController(
                rtcEngine: _rtcEngine!,
                canvas: const VideoCanvas(uid: 0),
              ),
            ),
          );
        }
      }
    }

    // 3. Fallback placeholder cover
    return _buildCoverFallback();
  }

  Widget _buildCoverFallback() {
    return RepaintBoundary(
      child: BeautyFilterEngine.applyFilterToWidget(
        filter: _currentFilter,
        child: CachedImageLoader(
          imageUrl: widget.host.avatarUrl,
          fit: BoxFit.cover,
        ),
      ),
    );
  }

  Widget _buildActionButton({
    required IconData icon,
    required String label,
    required Color color,
    required VoidCallback onTap,
    bool isLoading = false,
  }) {
    return GestureDetector(
      onTap: isLoading ? null : onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: color.withValues(alpha: 0.6), width: 1),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (isLoading)
              SizedBox(
                width: 12,
                height: 12,
                child: CircularProgressIndicator(strokeWidth: 1.5, color: color),
              )
            else
              Icon(icon, color: color, size: 14),
            const SizedBox(width: 4),
            Text(
              label,
              style: TextStyle(color: color, fontSize: 11, fontWeight: FontWeight.bold),
            ),
          ],
        ),
      ),
    );
  }
}

class _FloatingHeartWidget extends StatefulWidget {
  final LiveHeart heart;
  const _FloatingHeartWidget({required this.heart});

  @override
  State<_FloatingHeartWidget> createState() => _FloatingHeartWidgetState();
}

class _FloatingHeartWidgetState extends State<_FloatingHeartWidget> with SingleTickerProviderStateMixin {
  late AnimationController _ctrl;
  late Animation<double> _translateY;
  late Animation<double> _opacity;
  late Animation<double> _scale;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(vsync: this, duration: const Duration(milliseconds: 1600));
    _translateY = Tween<double>(begin: 0, end: -180).animate(CurvedAnimation(parent: _ctrl, curve: Curves.easeOut));
    _opacity = Tween<double>(begin: 1.0, end: 0.0).animate(CurvedAnimation(parent: _ctrl, curve: const Interval(0.6, 1.0)));
    _scale = Tween<double>(begin: 0.4, end: 1.2).animate(CurvedAnimation(parent: _ctrl, curve: const Interval(0.0, 0.4)));
    _ctrl.forward();
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _ctrl,
      builder: (context, child) {
        return Transform.translate(
          offset: Offset(0, _translateY.value),
          child: Opacity(
            opacity: _opacity.value,
            child: Transform.scale(
              scale: _scale.value,
              child: Icon(Icons.favorite_rounded, color: widget.heart.color, size: 28),
            ),
          ),
        );
      },
    );
  }
}
