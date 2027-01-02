import 'dart:async';
import 'package:flutter/material.dart';
import '../../../core/models/model_profile.dart';
import '../../../core/services/live_sync_service.dart';
import '../../../core/widgets/cached_image_loader.dart';
import '../../../core/services/signaling_service.dart';
import '../../../core/services/foreground_task_service.dart';
import '../../../core/services/callkit_service.dart';
import '../../../core/services/remote_config_service.dart';
import '../../../core/services/feature_permission_service.dart';
import '../../../core/services/app_update_service.dart';
import '../../../core/services/device_registration_service.dart';
import '../../../core/services/notification_api_service.dart';
import '../../auth/services/auth_api_service.dart';
import '../../explore/screens/hot_explore_screen.dart';
import '../../games/screens/games_hub_screen.dart';
import '../../messages/screens/messages_screen.dart';
import '../../me/screens/me_screen.dart';
import '../../call/screens/incoming_call_screen.dart';
import '../../call/services/call_api_service.dart';
import '../../call/services/call_sound_manager.dart';
import '../../chat/services/chat_api_service.dart';
import '../../call/screens/go_live_screen.dart';
import '../../call/screens/smart_host_calling_screen.dart';
import '../../call/services/smart_host_call_service.dart';
import '../../call/services/streaming_service.dart';
import '../../social/screens/social_feed_screen.dart';
import '../../rewards/services/daily_rewards_api_service.dart';
import '../../rewards/widgets/daily_checkin_dialog.dart';
import '../widgets/app_side_drawer.dart';
import '../../../main.dart';

class MainNavigationScreen extends StatefulWidget {
  final bool refreshOnStart;

  const MainNavigationScreen({
    super.key,
    this.refreshOnStart = false,
  });

  @override
  State<MainNavigationScreen> createState() => _MainNavigationScreenState();
}

class _MainNavigationScreenState extends State<MainNavigationScreen> {
  final GlobalKey<ScaffoldState> _scaffoldKey = GlobalKey<ScaffoldState>();
  int _currentIndex = 0;
  Timer? _heartbeatTimer;
  Timer? _incomingCallPollTimer;
  bool _isCheckingIncomingCall = false;
  int _incomingPollTick = 0;
  StreamSubscription? _wsIncomingCallSub;
  StreamSubscription? _wsEndedSub;
  StreamSubscription? _wsCancelledSub;
  StreamSubscription? _wsRejectedSub;
  int? _activeIncomingCallId;

  late final List<Widget> _screens = [
    HotExploreScreen(
      onMenuTap: () => _scaffoldKey.currentState?.openDrawer(),
      refreshOnStart: widget.refreshOnStart,
    ),
    const GamesHubScreen(),
    const MessagesScreen(),
    const MeScreen(),
  ];

  @override
  void initState() {
    super.initState();
    ChatApiService.getConversations();
    _initWebSocketSignaling();
    _startIncomingCallFallbackPolling();
    _startUserHeartbeat();
    _initAppServices();
  }

  void _initAppServices() {
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      // Precache nav & profile icons immediately without blocking Home Feed
      unawaited(LiveSyncService.instance.precacheButtonIcons(context));

      // Stagger secondary background services slightly so Home Feed images get 100% network priority
      await Future.delayed(const Duration(milliseconds: 900));
      if (!mounted) return;

      // 1. Fetch live remote configurations & feature toggles & call/ringtone settings
      await RemoteConfigService.instance.fetchRemoteConfig();
      await CallApiService.getCallSettings();
      unawaited(FeaturePermissionService.instance.refreshPermissions());

      // 2. Check for In-App OTA Updates (display modal if new version/force update available)
      if (mounted) {
        await AppUpdateService.checkForUpdates(context);
      }

      // 3. Register device specifications & push wake token on VPS
      await DeviceRegistrationService.registerDevice();

      // 4. Start polling real-time notification alerts (profile views, gifts, calls)
      NotificationApiService.instance.startNotificationPolling();

      // 5. Check 7-Day Daily Rewards & Claim popup trigger (< 5ms Redis cached / API)
      try {
        final dailyStatus = await DailyRewardsApiService.getDailyRewardsStatus();
        if (mounted && dailyStatus != null && dailyStatus.shouldOpenPopup && dailyStatus.canClaim) {
          Future.delayed(const Duration(milliseconds: 600), () {
            if (mounted && !StreamingService.isCallActive) {
              DailyCheckInDialog.show(context, status: dailyStatus);
            }
          });
        }
      } catch (_) {}
    });
  }

  final Set<int> _recentlyEndedCallIds = {};

  void _initWebSocketSignaling() async {
    try {
      // 🚀 Start Foreground Task so WebSocket stays permanently alive on VPS even on lock screen
      ForegroundTaskService.startService();

      // 📞 Initialize CallKit actions
      CallkitService.init(
        onAccept: (data) async {
          final dynamic rawCallId = data['call_id'] ?? data['id'];
          final int? cId = rawCallId is int ? rawCallId : int.tryParse(rawCallId?.toString() ?? '');
          final String? chName = data['channel_name']?.toString() ?? data['room_name']?.toString();
          Map<String, dynamic>? acceptData;
          if (cId != null && cId > 0) {
            acceptData = await CallApiService.acceptCall(callId: cId, channelName: chName);
          }
          if (!mounted) return;
          final navContext = ChinchinsLiveApp.navigatorKey.currentContext ?? context;
          if (!navContext.mounted) return;
          final callerModel = ModelProfile.fromJson({
            'id': (data['caller_id'] ?? data['caller']?['id'] ?? '').toString(),
            'account_id': (data['caller_account_id'] ?? data['caller']?['account_id'] ?? '').toString(),
            'name': (data['caller_name'] ?? data['caller']?['name'] ?? 'Chinchins User').toString(),
            'avatar': (data['caller_avatar'] ?? data['caller']?['avatar'] ?? 'https://chinchins.live/uploads/app/logo.png').toString(),
            'video_call_rate': data['rate_per_minute'] ?? 100,
          });
          StreamingService.startDynamicCall(
            context: navContext,
            model: callerModel,
            callId: cId,
            channelName: chName ?? 'incoming_call_${cId ?? DateTime.now().millisecondsSinceEpoch}',
            callType: (data['call_type'] ?? 'video').toString(),
            isFreeTrial: data['is_free_trial'] == true,
            freeDurationSeconds: data['free_duration_seconds'] is int ? data['free_duration_seconds'] as int : 16,
            ratePerMinute: data['rate_per_minute'] is int ? data['rate_per_minute'] as int : 100,
            isIncoming: true,
            initialSessionData: acceptData ?? data,
          );
        },
        onDecline: (data) {
          StreamingService.isCallActive = false;
          _activeIncomingCallId = null;
          final dynamic rawCallId = data['call_id'] ?? data['id'];
          final int? cId = rawCallId is int ? rawCallId : int.tryParse(rawCallId?.toString() ?? '');
          if (cId != null && cId > 0) {
            CallApiService.rejectCall(callId: cId, reason: 'declined');
          }
          CallkitService.endAllCalls();
        },
      );

      final token = await AuthApiService.getToken();
      final savedUser = await AuthApiService.getSavedUser();
      final userId = savedUser?['id']?.toString() ?? savedUser?['user_id']?.toString();
      final accountId = savedUser?['account_id']?.toString() ?? savedUser?['display_id']?.toString();
      if (token != null && token.isNotEmpty) {
        final signaling = SignalingService();
        await signaling.init(token);
        if (userId != null || accountId != null) {
          await signaling.subscribeToUser(userId ?? accountId, accountId: accountId);
        }
        _wsIncomingCallSub?.cancel();
        _wsIncomingCallSub = signaling.onIncomingCall.listen((data) {
          if (mounted) {
            _handleIncomingCallData(data);
          }
        });
        _wsEndedSub?.cancel();
        _wsEndedSub = signaling.onCallEnded.listen((data) {
          _activeIncomingCallId = null;
          CallkitService.endAllCalls();
          final dynamic rawCallId = data['call_id'] ?? data['id'] ?? data['session_id'];
          if (rawCallId != null) {
            final id = int.tryParse(rawCallId.toString());
            if (id != null) {
              _recentlyEndedCallIds.add(id);
              Future.delayed(const Duration(seconds: 15), () => _recentlyEndedCallIds.remove(id));
            }
          }
        });
        _wsCancelledSub?.cancel();
        _wsCancelledSub = signaling.onCallCancelled.listen((data) {
          _activeIncomingCallId = null;
          CallkitService.endAllCalls();
          final dynamic rawCallId = data['call_id'] ?? data['id'] ?? data['session_id'];
          if (rawCallId != null) {
            final id = int.tryParse(rawCallId.toString());
            if (id != null) {
              _recentlyEndedCallIds.add(id);
              Future.delayed(const Duration(seconds: 15), () => _recentlyEndedCallIds.remove(id));
            }
          }
        });
        _wsRejectedSub?.cancel();
        _wsRejectedSub = signaling.onCallRejected.listen((data) {
          _activeIncomingCallId = null;
          CallkitService.endAllCalls();
          final dynamic rawCallId = data['call_id'] ?? data['id'] ?? data['session_id'];
          if (rawCallId != null) {
            final id = int.tryParse(rawCallId.toString());
            if (id != null) {
              _recentlyEndedCallIds.add(id);
              Future.delayed(const Duration(seconds: 15), () => _recentlyEndedCallIds.remove(id));
            }
          }
        });
      }
    } catch (_) {}
  }

  /// Fallback incoming call polling so calls arrive reliably even if WebSocket is disconnected/delayed
  void _startIncomingCallFallbackPolling() {
    _incomingCallPollTimer?.cancel();
    _incomingPollTick = 0;
    _incomingCallPollTimer = Timer.periodic(const Duration(seconds: 3), (_) async {
      _incomingPollTick++;
      if (!mounted || StreamingService.isCallActive || _isCheckingIncomingCall) return;
      // When WebSocket is connected, only run a safety check every ~12s (every 4th tick)
      if (SignalingService().isConnected && (_incomingPollTick % 4 != 0)) return;
      _isCheckingIncomingCall = true;
      try {
        final incoming = await CallApiService.checkIncomingCall();
        if (incoming != null && mounted && !StreamingService.isCallActive) {
          _handleIncomingCallData(incoming);
        }
      } catch (_) {
      } finally {
        _isCheckingIncomingCall = false;
      }
    });
  }

  /// Keep user presence online so incoming calls can be routed reliably
  void _startUserHeartbeat() {
    CallApiService.sendHeartbeat(status: 'online', deviceType: 'android');
    unawaited(SmartHostCallService.updatePresence(isOnline: true, availability: 'available'));
    _heartbeatTimer = Timer.periodic(const Duration(seconds: 25), (_) {
      CallApiService.sendHeartbeat(status: 'online', deviceType: 'android');
      unawaited(SmartHostCallService.updatePresence(
        isOnline: true,
        availability: StreamingService.isCallActive ? 'busy' : 'available',
      ));
    });
  }

  void _handleIncomingCallData(Map<String, dynamic> incoming) async {
    final payload = incoming['data'] is Map ? Map<String, dynamic>.from(incoming['data']) : incoming;
    final dynamic rawCallId = payload['call_id'] ?? payload['id'] ?? payload['session_id'] ?? payload['call_session_id'] ?? incoming['call_id'] ?? incoming['id'];
    
    int? callId;
    if (rawCallId is int && rawCallId > 0) {
      callId = rawCallId;
    } else if (rawCallId != null) {
      callId = int.tryParse(rawCallId.toString());
    }

    if (callId == null || callId <= 0) {
      debugPrint('[MainNavigationScreen] Ignored incoming call event with invalid callId: $rawCallId');
      return;
    }

    final rawCaller = (payload['caller'] is Map ? payload['caller'] : null) ??
        (payload['sender'] is Map ? payload['sender'] : null) ??
        (payload['user'] is Map ? payload['user'] : null) ??
        (payload['from_user'] is Map ? payload['from_user'] : null) ??
        (incoming['caller'] is Map ? incoming['caller'] : null) ??
        (incoming['sender'] is Map ? incoming['sender'] : null) ??
        (incoming['user'] is Map ? incoming['user'] : null) ??
        {};
    final caller = Map<String, dynamic>.from(rawCaller);
    
    final callerId = caller['id']?.toString() ??
        caller['user_id']?.toString() ??
        caller['account_id']?.toString() ??
        payload['caller_id']?.toString() ??
        payload['from_user_id']?.toString() ??
        payload['sender_id']?.toString() ??
        payload['user_id']?.toString() ??
        incoming['caller_id']?.toString() ??
        '';
    final callerAccountId = caller['account_id']?.toString() ?? callerId;

    final rawReceiver = (payload['receiver'] is Map ? payload['receiver'] : null) ??
        (payload['target'] is Map ? payload['target'] : null) ??
        (incoming['receiver'] is Map ? incoming['receiver'] : null) ??
        (incoming['target'] is Map ? incoming['target'] : null) ??
        {};
    final receiver = Map<String, dynamic>.from(rawReceiver);

    final receiverId = receiver['id']?.toString() ??
        receiver['user_id']?.toString() ??
        receiver['account_id']?.toString() ??
        payload['receiver_id']?.toString() ??
        payload['target_id']?.toString() ??
        payload['to_user_id']?.toString() ??
        incoming['receiver_id']?.toString() ??
        '';
    final receiverAccountId = receiver['account_id']?.toString() ?? receiverId;

    // 🛑 1. CRITICAL: PREVENT SELF-CALL LOOP (Synchronous 0ms check first!)
    final savedUser = AuthApiService.getSavedUserSync() ?? await AuthApiService.getSavedUser();
    final myId = savedUser?['id']?.toString() ?? savedUser?['user_id']?.toString();
    final myAccountId = savedUser?['account_id']?.toString() ?? savedUser?['display_id']?.toString();

    // A) If I am the caller -> BLOCK IMMEDIATELY (Caller never receives own call)
    if (myId != null && myId.isNotEmpty) {
      if (callerId == myId || callerAccountId == myId) {
        debugPrint('[MainNavigationScreen] 🛑 SELF-CALL BLOCKED: Caller ID ($callerId) matches current User ID ($myId). Ghost call ignored.');
        return;
      }
    }
    if (myAccountId != null && myAccountId.isNotEmpty) {
      if (callerId == myAccountId || callerAccountId == myAccountId) {
        debugPrint('[MainNavigationScreen] 🛑 SELF-CALL BLOCKED: Caller Account ID ($callerAccountId) matches current User Account ID ($myAccountId). Ghost call ignored.');
        return;
      }
    }

    // B) If I am NOT the intended receiver -> BLOCK IMMEDIATELY
    if (receiverId.isNotEmpty && myId != null && myId.isNotEmpty) {
      final bool matchesMyId = receiverId == myId || receiverAccountId == myId;
      final bool matchesMyAccount = myAccountId != null && (receiverId == myAccountId || receiverAccountId == myAccountId);
      if (!matchesMyId && !matchesMyAccount) {
        debugPrint('[MainNavigationScreen] 🛑 MISMATCH RECEIVER: Call intended for receiver ($receiverId), not current user ($myId). Dropped.');
        return;
      }
    }

    // 🛑 2. Block if recently ended or already on active call screen
    if (_recentlyEndedCallIds.contains(callId)) {
      debugPrint('[MainNavigationScreen] Ignored ghost incoming call from recently ended callId: $callId');
      return;
    }

    if (StreamingService.isCallActive) {
      debugPrint('[MainNavigationScreen] Blocked incoming call: User is already active in a call session.');
      return;
    }

    if (callId != _activeIncomingCallId) {
      _activeIncomingCallId = callId;
      StreamingService.isCallActive = true;

      final callerName = caller['name'] ??
          caller['display_name'] ??
          caller['username'] ??
          payload['caller_name'] ??
          payload['user_name'] ??
          'Chinchins User';
      final callerAvatar = caller['avatar'] ??
          caller['avatar_url'] ??
          caller['profile_photo'] ??
          payload['caller_avatar'] ??
          'https://chinchins.live/uploads/app/logo.png';

      final callerCountry = (caller['country'] ??
              caller['country_name'] ??
              payload['caller_country'] ??
              payload['country'] ??
              incoming['caller_country'] ??
              incoming['country'] ??
              '')
          .toString()
          .trim();

      final callerCity = (caller['city'] ??
              caller['location'] ??
              payload['caller_city'] ??
              incoming['caller_city'] ??
              '')
          .toString()
          .trim();

      final callerGender = caller['gender'] ??
          payload['caller_gender'] ??
          incoming['caller_gender'] ??
          'female';

      final callerAge = caller['age'] ??
          payload['caller_age'] ??
          incoming['caller_age'] ??
          22;

      final model = ModelProfile.fromJson({
        'id': callerId,
        'account_id': callerAccountId,
        'name': callerName,
        'avatar': callerAvatar,
        'profile_image': callerAvatar,
        'age': callerAge,
        'gender': callerGender,
        'country': callerCountry,
        'location': callerCity,
        'video_call_rate': payload['rate_per_minute'] ?? incoming['rate_per_minute'] ?? 100,
      });

      final channelName = (payload['channel_name'] ??
              payload['room_name'] ??
              payload['call_channel'] ??
              payload['call_session_id'] ??
              incoming['channel_name'] ??
              'call_$callId')
          .toString();

      final ringtoneUrl = (payload['incoming_ringtone_url'] ??
              payload['ringtone_url'] ??
              payload['ringtone'] ??
              incoming['incoming_ringtone_url'] ??
              incoming['ringtone_url'])
          ?.toString();

      if (ringtoneUrl != null && ringtoneUrl.isNotEmpty) {
        CallSoundManager.setDynamicRingtones(incomingUrl: ringtoneUrl);
      }

      // 📞 Trigger CallKit Full-Screen Notification / Call UI
      CallkitService.showIncomingCall(
        callId: callId.toString(),
        callerName: callerName,
        callerAvatar: callerAvatar,
        channelName: channelName,
        callType: (payload['call_type'] ?? incoming['call_type'] ?? 'video').toString(),
        extraData: payload,
      );

      if (!mounted) return;
      final navState = ChinchinsLiveApp.navigatorKey.currentState ?? Navigator.of(context);
      navState.push(
        MaterialPageRoute(
          builder: (context) => IncomingCallScreen(
            model: model,
            callId: callId,
            channelName: channelName,
            isFreeTrial: payload['is_free_trial'] == true || incoming['is_free_trial'] == true,
            freeDurationSeconds: payload['free_duration_seconds'] ?? incoming['free_duration_seconds'] ?? 10,
            ratePerMinute: payload['rate_per_minute'] ?? incoming['rate_per_minute'] ?? 100,
            ringtoneUrl: ringtoneUrl,
            initialSessionData: payload,
          ),
        ),
      ).then((_) {
        _activeIncomingCallId = null;
        CallkitService.endAllCalls();
      });
    }
  }

  @override
  void dispose() {
    _heartbeatTimer?.cancel();
    _incomingCallPollTimer?.cancel();
    _wsIncomingCallSub?.cancel();
    _wsEndedSub?.cancel();
    _wsCancelledSub?.cancel();
    _wsRejectedSub?.cancel();
    NotificationApiService.instance.stopNotificationPolling();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      key: _scaffoldKey,
      drawer: const AppSideDrawer(),
      body: IndexedStack(
        index: _currentIndex,
        children: _screens,
      ),
      bottomNavigationBar: ValueListenableBuilder<Map<String, dynamic>?>(
        valueListenable: LiveSyncService.instance.appColorsNotifier,
        builder: (context, _, _) {
          return ValueListenableBuilder<Map<String, String?>>(
            valueListenable: LiveSyncService.instance.appButtonsNotifier,
            builder: (context, _, _) {
              final navBg = LiveSyncService.instance.colorToken('nav_bar_bg_color') ?? const Color(0xFF0F0E17);
              final navActive = LiveSyncService.instance.colorToken('nav_bar_active_color') ?? const Color(0xFFFF2A6D);
              final navText = LiveSyncService.instance.colorToken('text_primary_color') ?? Colors.white;
              final goLiveUrl = LiveSyncService.instance.buttonIconUrl('nav_go_live');
              final inboxUrl = LiveSyncService.instance.buttonIconUrl('nav_inbox');

              return Container(
                height: 64,
                padding: const EdgeInsets.symmetric(horizontal: 12),
                decoration: BoxDecoration(
                  color: navBg,
                  border: const Border(
                    top: BorderSide(color: Color(0xFF26223B), width: 0.6),
                  ),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceAround,
                  children: [
                    // 1. Home
                    _buildCustomNavItem(
                      index: 0,
                      buttonKey: 'nav_home',
                      icon: Icons.home_rounded,
                      unselectedIcon: Icons.home_outlined,
                      label: 'Home',
                      activeColor: navActive,
                      inactiveColor: navText,
                    ),

                    // 2. Games Center (32 Games)
                    _buildCustomNavItem(
                      index: 1,
                      buttonKey: 'nav_games',
                      icon: Icons.sports_esports_rounded,
                      unselectedIcon: Icons.sports_esports_outlined,
                      label: 'Games',
                      activeColor: navActive,
                      inactiveColor: navText,
                    ),

                    // 3. Center Glowing Go Live Button (Clean uploaded image if set in Admin All Buttons!)
                    GestureDetector(
                      onTap: _openCreateActionSheet,
                      child: goLiveUrl != null
                          ? SizedBox(
                              width: 48,
                              height: 48,
                              child: CachedImageLoader(
                                imageUrl: CachedImageLoader.normalize(goLiveUrl),
                                width: 48,
                                height: 48,
                                memCacheWidth: 128,
                                fit: BoxFit.contain,
                                placeholder: Container(
                                  width: 48,
                                  height: 48,
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    gradient: LinearGradient(
                                      colors: [navActive, LiveSyncService.instance.colorToken('button_end_color') ?? const Color(0xFFFF007F)],
                                      begin: Alignment.topLeft,
                                      end: Alignment.bottomRight,
                                    ),
                                  ),
                                  child: const Center(
                                    child: Icon(Icons.add_rounded, color: Colors.white, size: 28),
                                  ),
                                ),
                              ),
                            )
                          : Container(
                              width: 48,
                              height: 48,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                gradient: LinearGradient(
                                  colors: [navActive, LiveSyncService.instance.colorToken('button_end_color') ?? const Color(0xFFFF007F)],
                                  begin: Alignment.topLeft,
                                  end: Alignment.bottomRight,
                                ),
                                boxShadow: [
                                  BoxShadow(
                                    color: navActive.withValues(alpha: 0.55),
                                    blurRadius: 14,
                                    spreadRadius: 1,
                                  ),
                                ],
                              ),
                              child: const Center(
                                child: Icon(Icons.add_rounded, color: Colors.white, size: 28),
                              ),
                            ),
                    ),

                    // 4. Inbox with dynamic unread badge
                    GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () => setState(() => _currentIndex = 2),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Stack(
                              clipBehavior: Clip.none,
                              children: [
                                if (inboxUrl != null)
                                  CachedImageLoader(
                                    imageUrl: CachedImageLoader.normalize(inboxUrl),
                                    width: 24,
                                    height: 24,
                                    memCacheWidth: 96,
                                    fit: BoxFit.contain,
                                    placeholder: Icon(
                                      _currentIndex == 2 ? Icons.chat_bubble_rounded : Icons.chat_bubble_outline_rounded,
                                      color: _currentIndex == 2 ? navActive : navText,
                                      size: 22,
                                    ),
                                  )
                                else
                                  Icon(
                                    _currentIndex == 2 ? Icons.chat_bubble_rounded : Icons.chat_bubble_outline_rounded,
                                    color: _currentIndex == 2 ? navActive : navText,
                                    size: 22,
                                  ),
                                ValueListenableBuilder<int>(
                                  valueListenable: ChatApiService.totalUnreadBadgeNotifier,
                                  builder: (context, badgeCount, _) {
                                    if (badgeCount <= 0) return const SizedBox.shrink();
                                    return Positioned(
                                      top: -4,
                                      right: -8,
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                                        constraints: const BoxConstraints(minWidth: 16, minHeight: 16),
                                        decoration: BoxDecoration(
                                          color: const Color(0xFFFF0055),
                                          borderRadius: BorderRadius.circular(8),
                                        ),
                                        child: Center(
                                          child: Text(
                                            badgeCount > 99 ? '99+' : '$badgeCount',
                                            style: const TextStyle(
                                              color: Colors.white,
                                              fontSize: 9,
                                              fontWeight: FontWeight.bold,
                                            ),
                                          ),
                                        ),
                                      ),
                                    );
                                  },
                                ),
                              ],
                            ),
                            const SizedBox(height: 3),
                            Text(
                              'Inbox',
                              style: TextStyle(
                                color: navText,
                                fontSize: 10,
                                fontWeight: _currentIndex == 2 ? FontWeight.bold : FontWeight.w500,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),

                    // 5. Profile / Me
                    _buildCustomNavItem(
                      index: 3,
                      buttonKey: 'nav_profile',
                      icon: Icons.person_rounded,
                      unselectedIcon: Icons.person_outline_rounded,
                      label: 'Profile',
                      activeColor: navActive,
                      inactiveColor: navText,
                    ),
                  ],
                ),
              );
            },
          );
        },
      ),
    );
  }

  void _openCreateActionSheet() {
    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF151029),
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(width: 40, height: 4, decoration: BoxDecoration(color: Colors.white24, borderRadius: BorderRadius.circular(2))),
              const SizedBox(height: 14),
              const Text('Create & Share', style: TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.w800)),
              const SizedBox(height: 14),
              ListTile(
                leading: const CircleAvatar(backgroundColor: Color(0xFFFF2A6D), child: Icon(Icons.videocam_rounded, color: Colors.white)),
                title: const Text('Go Live', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700)),
                subtitle: const Text('Start real-time Agora live video broadcast', style: TextStyle(color: Colors.white60, fontSize: 12)),
                onTap: () {
                  Navigator.pop(ctx);
                  Navigator.push(context, MaterialPageRoute(builder: (_) => const GoLiveScreen()));
                },
              ),
              ListTile(
                leading: const CircleAvatar(backgroundColor: Color(0xFFEC4899), child: Icon(Icons.phone_in_talk_rounded, color: Colors.white)),
                title: const Text('Smart Host Calling (Free Trial)', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700)),
                subtitle: const Text('Discover available users & start direct or random video calls', style: TextStyle(color: Colors.white60, fontSize: 12)),
                onTap: () {
                  Navigator.pop(ctx);
                  Navigator.push(context, MaterialPageRoute(builder: (_) => const SmartHostCallingScreen()));
                },
              ),
              ListTile(
                leading: const CircleAvatar(backgroundColor: Color(0xFF9333EA), child: Icon(Icons.movie_creation_rounded, color: Colors.white)),
                title: const Text('Upload Short Video (Reels)', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700)),
                subtitle: const Text('Post a TikTok-style short video with Like, Comment & Share', style: TextStyle(color: Colors.white60, fontSize: 12)),
                onTap: () {
                  Navigator.pop(ctx);
                  Navigator.push(context, MaterialPageRoute(builder: (_) => const SocialFeedScreen(initialTab: 1, autoOpenCreate: true)));
                },
              ),
              ListTile(
                leading: const CircleAvatar(backgroundColor: Color(0xFF2563EB), child: Icon(Icons.add_photo_alternate_rounded, color: Colors.white)),
                title: const Text('Create Photo Post', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700)),
                subtitle: const Text('Share pictures & moments to the Social Media feed', style: TextStyle(color: Colors.white60, fontSize: 12)),
                onTap: () {
                  Navigator.pop(ctx);
                  Navigator.push(context, MaterialPageRoute(builder: (_) => const SocialFeedScreen(initialTab: 0, autoOpenCreate: true)));
                },
              ),
              ListTile(
                leading: const CircleAvatar(backgroundColor: Color(0xFF059669), child: Icon(Icons.explore_rounded, color: Colors.white)),
                title: const Text('Browse Posts & Shorts Feed', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700)),
                subtitle: const Text('Watch Reels, Like, Comment & Share posts', style: TextStyle(color: Colors.white60, fontSize: 12)),
                onTap: () {
                  Navigator.pop(ctx);
                  Navigator.push(context, MaterialPageRoute(builder: (_) => const SocialFeedScreen(initialTab: 0)));
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildCustomNavItem({
    required int index,
    required String buttonKey,
    required IconData icon,
    required IconData unselectedIcon,
    required String label,
    required Color activeColor,
    required Color inactiveColor,
  }) {
    final isSelected = _currentIndex == index;
    final customUrl = LiveSyncService.instance.buttonIconUrl(buttonKey);
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => setState(() => _currentIndex = index),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (customUrl != null)
              CachedImageLoader(
                imageUrl: CachedImageLoader.normalize(customUrl),
                width: 24,
                height: 24,
                memCacheWidth: 96,
                fit: BoxFit.contain,
                placeholder: Icon(
                  isSelected ? icon : unselectedIcon,
                  color: isSelected ? activeColor : inactiveColor,
                  size: 22,
                ),
              )
            else
              Icon(
                isSelected ? icon : unselectedIcon,
                color: isSelected ? activeColor : inactiveColor,
                size: 22,
              ),
            const SizedBox(height: 3),
            Text(
              label,
              style: TextStyle(
                color: inactiveColor,
                fontSize: 10,
                fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
