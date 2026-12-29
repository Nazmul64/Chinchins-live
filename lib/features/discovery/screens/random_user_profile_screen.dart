import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../../core/models/chat_message.dart';
import '../../../core/services/signaling_service.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/cached_image_loader.dart';
import '../../../core/widgets/safety_report_sheet.dart';
import '../../call/services/call_sound_manager.dart';
import '../../call/services/streaming_service.dart';
import '../../chat/screens/chat_detail_screen.dart';
import '../../chat/services/chat_api_service.dart';
import '../../profile/screens/host_profile_screen.dart';
import '../models/random_discovery_user.dart';
import '../services/random_discovery_api_service.dart';

class RandomUserProfileScreen extends StatefulWidget {
  final RandomDiscoveryUser user;

  const RandomUserProfileScreen({
    super.key,
    required this.user,
  });

  @override
  State<RandomUserProfileScreen> createState() => _RandomUserProfileScreenState();
}

class _RandomUserProfileScreenState extends State<RandomUserProfileScreen> {
  late RandomDiscoveryUser _user;
  bool _isLoadingProfile = true;
  bool _isFollowBusy = false;
  bool _isRequestingCall = false;
  StreamSubscription<Map<String, dynamic>>? _availabilitySub;

  @override
  void initState() {
    super.initState();
    _user = widget.user;
    _loadFullProfile();
    _subscribeAvailability();
  }

  @override
  void dispose() {
    _availabilitySub?.cancel();
    super.dispose();
  }

  void _subscribeAvailability() {
    _availabilitySub = SignalingService().onUserAvailabilityChanged.listen((ev) {
      if (!mounted) return;
      final dynamic rawUid = ev['user_id'] ?? ev['user']?['id'];
      final int? uid = rawUid is int ? rawUid : int.tryParse('${rawUid ?? ''}');
      if (uid != _user.id) return;

      final bool online = ev['is_online'] == true;
      final String availability = (ev['availability'] ?? (online ? 'available' : 'offline')).toString().toLowerCase();

      setState(() {
        _user = _user.copyWith(isOnline: online, availability: availability);
      });
    });
  }

  Future<void> _loadFullProfile() async {
    final fresh = await RandomDiscoveryApiService.fetchUserProfile(_user.id);
    if (!mounted) return;
    setState(() {
      _isLoadingProfile = false;
      if (fresh != null) {
        _user = fresh;
      }
    });
  }

  Future<void> _initiateManualCall(String callType) async {
    if (_isRequestingCall) return;

    if (!_user.isOnline || _user.availability == 'offline') {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('User is currently offline. Returning to available users...'),
          backgroundColor: Colors.orangeAccent,
        ),
      );
      Navigator.pop(context, 'unavailable');
      return;
    }

    if (!_user.isAvailable) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('User is currently ${_user.availabilityLabel}.'),
          backgroundColor: Colors.orangeAccent,
        ),
      );
      return;
    }

    setState(() => _isRequestingCall = true);
    final res = await RandomDiscoveryApiService.sendCallRequest(
      receiverId: _user.id,
      callType: callType,
    );

    if (!mounted) return;
    setState(() => _isRequestingCall = false);

    if (res['status'] == true && res['data'] is Map) {
      final data = Map<String, dynamic>.from(res['data']);
      final int requestId = (data['call_request_id'] is int)
          ? data['call_request_id'] as int
          : int.tryParse('${data['call_request_id'] ?? data['id'] ?? 0}') ?? 0;
      final int callId = (data['call_id'] is int)
          ? data['call_id'] as int
          : int.tryParse('${data['call_id'] ?? requestId}') ?? requestId;
      final String roomId = (data['room_id'] ?? data['channel_name'] ?? 'room_$requestId').toString();
      final int maxRingTime = (data['max_ring_time'] is int)
          ? data['max_ring_time'] as int
          : _user.maxRingTime;

      final outcome = await showDialog<Map<String, dynamic>>(
        context: context,
        barrierDismissible: false,
        builder: (_) => _OutgoingCallRingingDialog(
          user: _user,
          callRequestId: requestId,
          callType: callType,
          maxRingSeconds: maxRingTime,
        ),
      );

      if (!mounted) return;

      if (outcome != null && outcome['result'] == 'accepted') {
        final model = _user.toModelProfile();
        StreamingService.startDynamicCall(
          context: context,
          model: model,
          callId: callId,
          channelName: roomId,
          callType: callType,
          ratePerMinute: callType == 'video' ? _user.videoCallRate : _user.audioCallRate,
          isIncoming: false,
          initialSessionData: data,
        );
      } else if (outcome != null && outcome['message'] != null) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(outcome['message'].toString()),
            backgroundColor: AppColors.cardDarkElevated,
          ),
        );
      }
      return;
    }

    final code = (res['code'] ?? '').toString();
    final msg = (res['message'] ?? 'Unable to send call request.').toString();

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(msg), backgroundColor: Colors.redAccent),
    );

    if (code == 'USER_OFFLINE' || code == 'USER_UNAVAILABLE') {
      Navigator.pop(context, 'unavailable');
    } else if (code == 'USER_BLOCKED') {
      Navigator.pop(context, 'blocked');
    }
  }

  Future<void> _toggleFollow() async {
    if (_isFollowBusy) return;
    setState(() => _isFollowBusy = true);
    final nextState = !_user.isFollowed;
    try {
      if (nextState) {
        await RandomDiscoveryApiService.followUser(_user.id);
      } else {
        await RandomDiscoveryApiService.unfollowUser(_user.id);
      }
      if (mounted) {
        setState(() => _user = _user.copyWith(isFollowed: nextState));
      }
    } catch (_) {}
    if (mounted) setState(() => _isFollowBusy = false);
  }

  void _openMessage() {
    final thread = ChatThread(
      id: 't_${_user.id}',
      modelId: _user.id.toString(),
      name: _user.name,
      avatarUrl: _user.avatarUrl,
      lastMessage: '',
      time: 'Now',
      isOnline: _user.isOnline,
      videoCallRate: _user.videoCallRate,
      messages: const [],
    );
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => ChatDetailScreen(thread: thread)),
    );
  }

  void _openGiftProfile() {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => HostProfileScreen(model: _user.toModelProfile())),
    );
  }

  void _reportUser() {
    SafetyReportSheet.show(
      context,
      targetType: 'user',
      reportedUserId: _user.id,
      targetId: _user.id,
      targetLabel: _user.name,
    );
  }

  Future<void> _blockUser() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.cardDarkElevated,
        title: const Text('Block User', style: TextStyle(color: Colors.white)),
        content: Text(
          'Block ${_user.name}? They will no longer appear in your Random Discovery list or be able to call you.',
          style: const TextStyle(color: Colors.white70),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel', style: TextStyle(color: Colors.white60)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.redAccent),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Block', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );

    if (confirmed != true) return;
    await ChatApiService.blockUser(_user.id.toString());
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('${_user.name} has been blocked.')),
    );
    Navigator.pop(context, 'blocked');
  }

  @override
  Widget build(BuildContext context) {
    final statusColor = !_user.isOnline
        ? Colors.grey
        : (_user.availability == 'available'
            ? AppColors.onlineGreen
            : (_user.availability == 'busy' ? Colors.redAccent : Colors.orangeAccent));

    return Scaffold(
      backgroundColor: const Color(0xFF0C0A18),
      body: CustomScrollView(
        physics: const BouncingScrollPhysics(),
        slivers: [
          // Large Profile Picture Sliver Header
          SliverAppBar(
            expandedHeight: 380,
            pinned: true,
            backgroundColor: const Color(0xFF120F24),
            leading: IconButton(
              icon: Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.45),
                  shape: BoxShape.circle,
                ),
                child: const Icon(Icons.arrow_back_ios_new_rounded, color: Colors.white, size: 18),
              ),
              onPressed: () => Navigator.pop(context),
            ),
            actions: [
              PopupMenuButton<String>(
                icon: Container(
                  padding: const EdgeInsets.all(6),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.45),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(Icons.more_vert_rounded, color: Colors.white, size: 20),
                ),
                color: AppColors.cardDarkElevated,
                onSelected: (val) {
                  if (val == 'report') _reportUser();
                  if (val == 'block') _blockUser();
                },
                itemBuilder: (_) => const [
                  PopupMenuItem(
                    value: 'report',
                    child: Row(
                      children: [
                        Icon(Icons.flag_rounded, color: Colors.orangeAccent, size: 18),
                        SizedBox(width: 8),
                        Text('Report User', style: TextStyle(color: Colors.white)),
                      ],
                    ),
                  ),
                  PopupMenuItem(
                    value: 'block',
                    child: Row(
                      children: [
                        Icon(Icons.block_rounded, color: Colors.redAccent, size: 18),
                        SizedBox(width: 8),
                        Text('Block User', style: TextStyle(color: Colors.redAccent)),
                      ],
                    ),
                  ),
                ],
              ),
            ],
            flexibleSpace: FlexibleSpaceBar(
              background: Stack(
                fit: StackFit.expand,
                children: [
                  CachedImageLoader(imageUrl: _user.avatarUrl, fit: BoxFit.cover),
                  Container(
                    decoration: const BoxDecoration(
                      gradient: LinearGradient(
                        colors: [
                          Color(0x55000000),
                          Colors.transparent,
                          Color(0xEE0C0A18),
                        ],
                        stops: [0.0, 0.45, 1.0],
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                      ),
                    ),
                  ),
                  Positioned(
                    left: 18,
                    right: 18,
                    bottom: 18,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                              decoration: BoxDecoration(
                                color: statusColor.withValues(alpha: 0.2),
                                borderRadius: BorderRadius.circular(20),
                                border: Border.all(color: statusColor),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Container(
                                    width: 8,
                                    height: 8,
                                    decoration: BoxDecoration(color: statusColor, shape: BoxShape.circle),
                                  ),
                                  const SizedBox(width: 6),
                                  Text(
                                    _user.availabilityLabel,
                                    style: TextStyle(
                                      color: statusColor,
                                      fontSize: 12,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            if (_user.isLive) ...[
                              const SizedBox(width: 8),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                                decoration: BoxDecoration(
                                  color: Colors.redAccent,
                                  borderRadius: BorderRadius.circular(20),
                                ),
                                child: const Text(
                                  'LIVE',
                                  style: TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w900),
                                ),
                              ),
                            ],
                          ],
                        ),
                        const SizedBox(height: 10),
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                _user.name,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 24,
                                  fontWeight: FontWeight.w900,
                                ),
                              ),
                            ),
                            if (_user.age != null)
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                decoration: BoxDecoration(
                                  color: AppColors.neonPink,
                                  borderRadius: BorderRadius.circular(14),
                                ),
                                child: Text(
                                  '${_user.age} yrs',
                                  style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.bold),
                                ),
                              ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Row(
                          children: [
                            Text('${_user.countryFlag} ${_user.country}',
                                style: const TextStyle(color: Colors.white70, fontSize: 13.5)),
                            const SizedBox(width: 14),
                            GestureDetector(
                              onTap: () {
                                Clipboard.setData(ClipboardData(text: _user.userId));
                                ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(content: Text('User ID copied'), duration: Duration(seconds: 1)),
                                );
                              },
                              child: Row(
                                children: [
                                  Text(
                                    'ID: ${_user.userId}',
                                    style: const TextStyle(color: Colors.white54, fontSize: 12.5),
                                  ),
                                  const SizedBox(width: 4),
                                  const Icon(Icons.copy_rounded, color: Colors.white38, size: 13),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),

          // Profile Body Content
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(18, 16, 18, 36),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Last Active & Rate Info Strip
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: const Color(0xFF17132A),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: Colors.white10),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceAround,
                      children: [
                        _infoStat(Icons.access_time_rounded, 'Last Active', _user.lastActive),
                        Container(width: 1, height: 28, color: Colors.white12),
                        _infoStat(Icons.diamond_rounded, 'Video Call', '${_user.videoCallRate}/min'),
                        Container(width: 1, height: 28, color: Colors.white12),
                        _infoStat(Icons.verified_user_rounded, 'Level', 'Lv.${_user.level}'),
                      ],
                    ),
                  ),
                  const SizedBox(height: 18),

                  // Bio / About Me
                  const Text(
                    'About Me',
                    style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 8),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: const Color(0xFF17132A),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: Colors.white10),
                    ),
                    child: _isLoadingProfile && _user.bio.isEmpty
                        ? const Text('Loading bio...', style: TextStyle(color: Colors.white38, fontSize: 13))
                        : Text(
                            _user.bio.isNotEmpty
                                ? _user.bio
                                : 'Hi! I am available for a friendly video or voice chat on Chinchins Live.',
                            style: const TextStyle(color: Colors.white70, fontSize: 14, height: 1.5),
                          ),
                  ),
                  const SizedBox(height: 22),

                  // 1. PRIMARY PREMIUM VIDEO CALL BUTTON
                  if (_user.videoCallEnabled)
                    GestureDetector(
                      onTap: _isRequestingCall ? null : () => _initiateManualCall('video'),
                      child: Container(
                        width: double.infinity,
                        padding: const EdgeInsets.symmetric(vertical: 16),
                        decoration: BoxDecoration(
                          gradient: AppColors.primaryGradient,
                          borderRadius: BorderRadius.circular(18),
                          boxShadow: [
                            BoxShadow(
                              color: AppColors.neonPink.withValues(alpha: 0.45),
                              blurRadius: 18,
                              offset: const Offset(0, 6),
                            ),
                          ],
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            if (_isRequestingCall)
                              const SizedBox(
                                width: 20,
                                height: 20,
                                child: CircularProgressIndicator(strokeWidth: 2.2, color: Colors.white),
                              )
                            else
                              const Icon(Icons.videocam_rounded, color: Colors.white, size: 26),
                            const SizedBox(width: 10),
                            const Text(
                              'Video Call',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 17,
                                fontWeight: FontWeight.w900,
                                letterSpacing: 0.3,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  const SizedBox(height: 12),

                  // 2. Voice Call & Message Row
                  Row(
                    children: [
                      if (_user.voiceCallEnabled) ...[
                        Expanded(
                          child: _secondaryActionButton(
                            icon: Icons.call_rounded,
                            label: 'Voice Call',
                            color: const Color(0xFF00C853),
                            onTap: _isRequestingCall ? null : () => _initiateManualCall('audio'),
                          ),
                        ),
                        const SizedBox(width: 10),
                      ],
                      Expanded(
                        child: _secondaryActionButton(
                          icon: Icons.chat_bubble_rounded,
                          label: 'Message',
                          color: const Color(0xFF2979FF),
                          onTap: _openMessage,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),

                  // 3. Follow, Gift, Report, Block Action Bar
                  Row(
                    children: [
                      Expanded(
                        child: _compactActionChip(
                          icon: _user.isFollowed ? Icons.favorite_rounded : Icons.favorite_border_rounded,
                          label: _user.isFollowed ? 'Following' : 'Follow',
                          color: _user.isFollowed ? AppColors.neonPink : Colors.white70,
                          onTap: _toggleFollow,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: _compactActionChip(
                          icon: Icons.card_giftcard_rounded,
                          label: 'Gift',
                          color: AppColors.gemYellow,
                          onTap: _openGiftProfile,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: _compactActionChip(
                          icon: Icons.flag_outlined,
                          label: 'Report',
                          color: Colors.orangeAccent,
                          onTap: _reportUser,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: _compactActionChip(
                          icon: Icons.block_rounded,
                          label: 'Block',
                          color: Colors.redAccent,
                          onTap: _blockUser,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _infoStat(IconData icon, String label, String value) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, color: AppColors.neonPink, size: 18),
        const SizedBox(height: 4),
        Text(value, style: const TextStyle(color: Colors.white, fontSize: 12.5, fontWeight: FontWeight.bold)),
        Text(label, style: const TextStyle(color: Colors.white54, fontSize: 10.5)),
      ],
    );
  }

  Widget _secondaryActionButton({
    required IconData icon,
    required String label,
    required Color color,
    VoidCallback? onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 13),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.16),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: color.withValues(alpha: 0.5)),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, color: color, size: 20),
            const SizedBox(width: 8),
            Text(
              label,
              style: TextStyle(color: color, fontSize: 14, fontWeight: FontWeight.bold),
            ),
          ],
        ),
      ),
    );
  }

  Widget _compactActionChip({
    required IconData icon,
    required String label,
    required Color color,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10),
        decoration: BoxDecoration(
          color: const Color(0xFF17132A),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: Colors.white12),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, color: color, size: 19),
            const SizedBox(height: 4),
            Text(
              label,
              style: TextStyle(color: color, fontSize: 11, fontWeight: FontWeight.w600),
            ),
          ],
        ),
      ),
    );
  }
}

/// Outgoing Call Ringing Dialog waiting for Receiver Accept / Reject / Timeout
class _OutgoingCallRingingDialog extends StatefulWidget {
  final RandomDiscoveryUser user;
  final int callRequestId;
  final String callType;
  final int maxRingSeconds;

  const _OutgoingCallRingingDialog({
    required this.user,
    required this.callRequestId,
    required this.callType,
    required this.maxRingSeconds,
  });

  @override
  State<_OutgoingCallRingingDialog> createState() => _OutgoingCallRingingDialogState();
}

class _OutgoingCallRingingDialogState extends State<_OutgoingCallRingingDialog>
    with SingleTickerProviderStateMixin {
  late AnimationController _ringController;
  Timer? _pollTimer;
  Timer? _countdownTimer;
  int _remainingSeconds = 45;
  bool _resolved = false;

  StreamSubscription? _acceptedSub;
  StreamSubscription? _rejectedSub;
  StreamSubscription? _missedSub;

  @override
  void initState() {
    super.initState();
    _remainingSeconds = widget.maxRingSeconds;
    _ringController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1100),
    )..repeat(reverse: true);

    CallSoundManager.playOutgoingRingtone();
    _subscribeRealtime();
    _startPolling();
    _startCountdown();
  }

  bool _matchesCall(Map<String, dynamic> data) {
    final payload = data['data'] is Map ? Map<String, dynamic>.from(data['data']) : data;
    final dynamic id = payload['call_request_id'] ?? payload['call_id'] ?? payload['id'] ?? data['call_id'] ?? data['id'];
    return id != null && id.toString() == widget.callRequestId.toString();
  }

  void _subscribeRealtime() {
    final signaling = SignalingService();
    _acceptedSub = signaling.onCallAccepted.listen((data) {
      if (_matchesCall(data)) {
        _finish({'result': 'accepted'});
      }
    });
    _rejectedSub = signaling.onCallRejected.listen((data) {
      if (_matchesCall(data)) {
        _finish({'result': 'rejected', 'message': '${widget.user.name} declined your call.'});
      }
    });
    _missedSub = signaling.onCallMissed.listen((data) {
      if (_matchesCall(data)) {
        _finish({'result': 'timeout', 'message': 'No answer from ${widget.user.name}.'});
      }
    });
  }

  void _startPolling() {
    _pollTimer = Timer.periodic(const Duration(seconds: 2), (_) async {
      if (_resolved || !mounted) return;
      final status = await RandomDiscoveryApiService.getCallRequestStatus(widget.callRequestId);
      if (_resolved || !mounted || status == null) return;
      final s = (status['status'] ?? '').toString().toLowerCase();
      if (s == 'accepted') {
        _finish({'result': 'accepted'});
      } else if (s == 'rejected') {
        _finish({'result': 'rejected', 'message': '${widget.user.name} declined your call.'});
      } else if (s == 'missed') {
        _finish({'result': 'timeout', 'message': 'Call timed out — no answer.'});
      } else if (s == 'cancelled') {
        _finish({'result': 'cancelled', 'message': 'Call cancelled.'});
      }
    });
  }

  void _startCountdown() {
    _countdownTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (_resolved || !mounted) return;
      if (_remainingSeconds <= 1) {
        _finish({'result': 'timeout', 'message': 'Call timed out — no answer.'});
      } else {
        setState(() => _remainingSeconds--);
      }
    });
  }

  void _finish(Map<String, dynamic> outcome) {
    if (_resolved) return;
    _resolved = true;
    _pollTimer?.cancel();
    _countdownTimer?.cancel();
    _acceptedSub?.cancel();
    _rejectedSub?.cancel();
    _missedSub?.cancel();
    CallSoundManager.stopRingtone();
    if (mounted) {
      Navigator.of(context).pop(outcome);
    }
  }

  Future<void> _cancelCall() async {
    await RandomDiscoveryApiService.cancelCallRequest(widget.callRequestId);
    _finish({'result': 'cancelled', 'message': 'Call cancelled.'});
  }

  @override
  void dispose() {
    _pollTimer?.cancel();
    _countdownTimer?.cancel();
    _acceptedSub?.cancel();
    _rejectedSub?.cancel();
    _missedSub?.cancel();
    CallSoundManager.stopRingtone();
    _ringController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: const Color(0xFF141126),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ScaleTransition(
              scale: Tween<double>(begin: 0.94, end: 1.06).animate(
                CurvedAnimation(parent: _ringController, curve: Curves.easeInOut),
              ),
              child: Container(
                width: 96,
                height: 96,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(color: AppColors.neonPink, width: 3),
                  boxShadow: [
                    BoxShadow(
                      color: AppColors.neonPink.withValues(alpha: 0.45),
                      blurRadius: 20,
                      spreadRadius: 2,
                    ),
                  ],
                ),
                child: ClipOval(
                  child: CachedImageLoader(imageUrl: widget.user.avatarUrl, fit: BoxFit.cover),
                ),
              ),
            ),
            const SizedBox(height: 16),
            Text(
              widget.user.name,
              style: const TextStyle(color: Colors.white, fontSize: 19, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 6),
            Text(
              widget.callType == 'video' ? 'Calling (Video)...' : 'Calling (Voice)...',
              style: const TextStyle(color: AppColors.onlineGreen, fontSize: 13.5, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 4),
            Text(
              'Waiting for answer (${_remainingSeconds}s)',
              style: const TextStyle(color: Colors.white54, fontSize: 12),
            ),
            const SizedBox(height: 24),
            GestureDetector(
              onTap: _cancelCall,
              child: Container(
                width: 64,
                height: 64,
                decoration: const BoxDecoration(
                  shape: BoxShape.circle,
                  color: Color(0xFFFF2D55),
                ),
                child: const Icon(Icons.call_end_rounded, color: Colors.white, size: 30),
              ),
            ),
            const SizedBox(height: 8),
            const Text('Cancel', style: TextStyle(color: Colors.white60, fontSize: 12)),
          ],
        ),
      ),
    );
  }
}
