import 'dart:async';
import 'dart:ui';
import 'package:agora_rtc_engine/agora_rtc_engine.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:wakelock_plus/wakelock_plus.dart';
import '../../../main.dart';
import '../../../core/models/model_profile.dart';
import '../../../core/services/signaling_service.dart';
import '../../../core/services/foreground_task_service.dart';
import '../../../core/services/feature_permission_service.dart';
import '../../../core/utils/app_logger.dart';
import '../../../core/services/hive_cache_service.dart';
import '../../../core/services/live_sync_service.dart';
import '../../../core/services/realtime_ajax_service.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/avatar_with_frame.dart';
import '../../../core/widgets/cached_image_loader.dart';
import '../../auth/services/auth_api_service.dart';
import '../../wallet/services/wallet_api_service.dart';
import '../../wallet/widgets/in_call_recharge_gems_sheet.dart';
import '../../../core/utils/permission_helper.dart';
import '../services/call_api_service.dart';
import '../services/call_sound_manager.dart';
import '../services/streaming_service.dart';
import '../services/beauty_filter_engine.dart';
import '../services/pip_call_overlay.dart';
import '../widgets/call_end_confirmation_dialog.dart';
import '../widgets/in_call_promotional_recharge_overlay.dart';
import '../widgets/camera_filter_tray.dart';
import '../widgets/in_call_profile_sheet.dart';
import '../widgets/in_call_chat_overlay.dart';
import '../widgets/in_call_gift_sheet.dart';
import '../widgets/gift_animation_overlay.dart';
import '../../../core/widgets/safety_report_sheet.dart';
import 'live_room_screen.dart';

class ActiveAgoraCallSession {
  final String channelName;
  final RtcEngine engine;
  final int? remoteUid;
  final int callSeconds;
  final bool isConnecting;
  final bool isAudioMuted;
  final bool isVideoOff;
  final bool isSwappedVideo;
  final bool isVideoBlurred;

  ActiveAgoraCallSession({
    required this.channelName,
    required this.engine,
    this.remoteUid,
    required this.callSeconds,
    required this.isConnecting,
    required this.isAudioMuted,
    required this.isVideoOff,
    required this.isSwappedVideo,
    required this.isVideoBlurred,
  });
}

class AgoraCallScreen extends StatefulWidget {
  final ModelProfile model;
  final int? callId;
  final String channelName;
  final String appId;
  final String token;
  final int uid;
  final bool isFreeTrial;
  final int freeDurationSeconds;
  final int ratePerMinute;
  final bool isIncoming;
  final String? dialToneUrl;
  final bool isTempToken;
  final bool isVideo;
  final bool debugMode;
  final String logLevel;

  const AgoraCallScreen({
    super.key,
    required this.model,
    this.callId,
    required this.channelName,
    required this.appId,
    required this.token,
    required this.uid,
    this.isTempToken = false,
    this.isFreeTrial = false,
    this.freeDurationSeconds = 16,
    this.ratePerMinute = 100,
    this.isIncoming = false,
    this.dialToneUrl,
    this.isVideo = true,
    this.debugMode = false,
    this.logLevel = 'info',
  });

  @override
  State<AgoraCallScreen> createState() => _AgoraCallScreenState();
}

class _AgoraCallScreenState extends State<AgoraCallScreen> {
  static ActiveAgoraCallSession? _activeSession;

  final GlobalKey<InCallChatOverlayState> _chatKey = GlobalKey<InCallChatOverlayState>();
  final GlobalKey<GiftAnimationOverlayState> _giftAnimKey = GlobalKey<GiftAnimationOverlayState>();
  FilterPreset _currentFilter = BeautyFilterEngine.presets[0]; // Default Original (Admin-gated)

  RtcEngine? _engine;
  int? _remoteUid;
  bool _localUserJoined = false;
  bool _isConnecting = true;
  bool _isEndingCall = false;
  bool _hasInitiatedCall = false;

  bool _isAudioMuted = false;
  bool _isVideoOff = false;
  bool _isSwappedVideo = false;
  bool _isVideoBlurred = false;

  String _lastAgoraError = 'None';
  String _agoraConnectionState = 'Connecting...';

  int _callSeconds = 0;
  final Set<int> _playedCallGiftIds = {};
  Timer? _timer;
  Timer? _pollingTimer;
  Timer? _ajaxGiftSyncTimer;
  int _lastAgoraAjaxGiftId = 0;
  bool _agoraAjaxPrimed = false;
  final Set<int> _playedAgoraAjaxGiftIds = {};

  void _startAgoraCallAjaxSync() {
    _ajaxGiftSyncTimer?.cancel();
    _ajaxGiftSyncTimer = Timer.periodic(const Duration(milliseconds: 1500), (_) async {
      if (!mounted || _isEndingCall) return;
      final data = await RealtimeAjaxService.pollCallSync(
        callId: (_callId ?? widget.callId)?.toString(),
        channelName: _agoraChannelName ?? widget.channelName,
        peerId: widget.model.id,
        afterGiftId: _lastAgoraAjaxGiftId,
      );
      if (!mounted || data == null || _isEndingCall) return;

      final myCoins = data['my_coins'];
      if (myCoins != null) {
        final c = int.tryParse('$myCoins');
        if (c != null && c != _userGems) {
          setState(() => _userGems = c);
        }
      }

      final latestId = int.tryParse('${data['latest_gift_id'] ?? 0}') ?? _lastAgoraAjaxGiftId;
      final gifts = (data['gifts'] is List) ? (data['gifts'] as List) : const [];

      if (!_agoraAjaxPrimed) {
        _agoraAjaxPrimed = true;
        _lastAgoraAjaxGiftId = latestId;
        for (final g in gifts) {
          if (g is Map) {
            final gid = int.tryParse('${g['id'] ?? 0}') ?? 0;
            if (gid > 0) _playedAgoraAjaxGiftIds.add(gid);
          }
        }
      } else if (gifts.isNotEmpty) {
        _lastAgoraAjaxGiftId = latestId;
        final saved = HiveCacheService.getCachedUserProfile();
        final myId = int.tryParse('${saved?['id'] ?? saved?['user_id'] ?? 0}') ?? 0;

        for (final raw in gifts) {
          if (raw is! Map) continue;
          final gid = int.tryParse('${raw['id'] ?? 0}') ?? 0;
          if (gid <= 0 || !_playedAgoraAjaxGiftIds.add(gid)) continue;
          final senderId = int.tryParse('${raw['sender_id'] ?? 0}') ?? 0;
          if (myId > 0 && senderId == myId) continue;

          final gName = raw['gift_name']?.toString() ?? 'Gift';
          final animUrl = (raw['animation_url']?.toString().isNotEmpty == true)
              ? raw['animation_url'].toString()
              : (raw['icon_url']?.toString() ?? '');
          final senderName = raw['sender_name']?.toString() ?? widget.model.name;
          final coins = int.tryParse('${raw['total_coins'] ?? 100}') ?? 100;
          final qty = int.tryParse('${raw['quantity'] ?? 1}') ?? 1;

          _giftAnimKey.currentState?.playGiftAnimationDynamic(
            giftName: gName,
            animationUrl: animUrl,
            senderName: senderName,
            coins: coins,
            combo: qty,
          );
          _chatKey.currentState?.addIncomingMessage({
            'id': 'agora_ajax_gift_$gid',
            'sender_name': senderName,
            'message': '🎁 sent $gName ×$qty!',
            'type': 'gift',
          });
        }
      }

      if (data['is_ended'] == true && !_isEndingCall) {
        _endCall();
      }
    });
  }
  Timer? _ringTimeoutTimer;

  // Grace period before treating a dropped partner as a hang-up. Agora reports
  // userOfflineDropped on a temporary network loss; the partner usually rejoins
  // within seconds. A real hang-up arrives as userOfflineQuit or call.ended.
  Timer? _partnerLeftTimer;
  static const Duration _partnerLeftGrace = Duration(seconds: 15);
  StreamSubscription? _wsAcceptedSub;
  StreamSubscription? _wsEndedSub;
  StreamSubscription? _wsRejectedSub;
  StreamSubscription? _wsCancelledSub;
  StreamSubscription? _wsInCallMsgSub;
  StreamSubscription? _wsGiftSub;
  int _userGems = 0;
  bool _isRechargeSheetOpen = false;
  bool _isFreeTrialActive = true;
  int _freeTrialRemaining = 16;
  int _ratePerMinute = 100;
  bool _isPulseInProgress = false;
  bool _hasStartedTimer = false;

  // In-call Quick Messages
  int _freeMessageChances = 2;
  String? _sentMessageFeedback;
  final List<String> _quickMessages = [
    'Be my girlfriend',
    "Hi , what's up babe ?",
    'Can we talk privately?',
    'You look so pretty! ❤️',
  ];

  Map<String, dynamic>? _featuredPackage;
  int _featuredPackageCoins = 0;
  int? _callId;
  late String _agoraAppId;
  late String _agoraToken;
  late String _agoraChannelName;
  late int _agoraUid;
  late bool _isTempToken;
  bool _hasStartedAgoraEngine = false;

  @override
  void initState() {
    super.initState();
    StreamingService.isCallActive = true;
    try {
      WakelockPlus.enable();
    } catch (_) {}
    _callId = widget.callId;
    _userGems = WalletApiService.getCachedCoins();
    _agoraAppId = widget.appId;
    _agoraToken = widget.token;
    _agoraChannelName = widget.channelName;
    _agoraUid = widget.uid;
    _isTempToken = widget.isTempToken;
    _isFreeTrialActive = true;
    _freeTrialRemaining = widget.freeDurationSeconds > 0 ? widget.freeDurationSeconds : 16;
    _ratePerMinute = widget.ratePerMinute > 0
        ? widget.ratePerMinute
        : (widget.model.pricePerMin > 0 ? widget.model.pricePerMin : 100);

    if (_activeSession != null && _activeSession!.channelName == widget.channelName) {
      // Reattach to running active session smoothly
      _engine = _activeSession!.engine;
      _remoteUid = _activeSession!.remoteUid;
      _callSeconds = _activeSession!.callSeconds;
      _isConnecting = _activeSession!.isConnecting;
      _isAudioMuted = _activeSession!.isAudioMuted;
      _isVideoOff = _activeSession!.isVideoOff;
      _isSwappedVideo = _activeSession!.isSwappedVideo;
      _isVideoBlurred = _activeSession!.isVideoBlurred;
      _localUserJoined = true;
      _activeSession = null;
      _startCallTimer();
    } else {
      if (!widget.isIncoming) {
        _isConnecting = true;
        CallSoundManager.playOutgoingRingtone(widget.dialToneUrl);

        // 🛑 ৪৫ সেকেন্ড রিংগিং টাইমআউট
        _ringTimeoutTimer?.cancel();
        _ringTimeoutTimer = Timer(const Duration(seconds: 50), () {
          if (_isConnecting && !_isEndingCall) {
            CallSoundManager.stopRingtone();
            _endCall();
          }
        });

        if (_callId == null && !_hasInitiatedCall) {
          _initiateOutgoingCall();
        } else {
          _initAgoraEngine();
        }
      } else {
        _isConnecting = false;
        _initAgoraEngine();
      }
    }

    _loadUserBalance();
    _loadFeaturedPackage();
    _loadCallConfig();
    _startAgoraCallAjaxSync();
    FeaturePermissionService.instance.refreshPermissions().then((allowed) {
      if (!allowed && mounted) {
        setState(() => _currentFilter = BeautyFilterEngine.presets[0]);
        BeautyFilterEngine.resetAgoraEngine(_engine);
      }
    });
    _startCallStatusPolling();
    _subscribeSignalingEvents();
  }

  Future<void> _initiateOutgoingCall() async {
    if (_hasInitiatedCall || _isEndingCall || widget.isIncoming) return;
    _hasInitiatedCall = true;

    final res = await CallApiService.initiateCall(
      receiverId: widget.model.id,
      receiverAccountId: widget.model.accountId,
      callType: widget.isVideo ? 'video' : 'audio',
      channelName: widget.channelName,
    );

    if (!mounted || _isEndingCall) return;

    if (res['is_low_balance'] == true || res['code'] == 'INSUFFICIENT_BALANCE') {
      await CallSoundManager.stopRingtone();
      if (mounted) {
        Navigator.pop(context);
        InCallRechargeGemsSheet.show(
          context,
          model: widget.model,
          userGems: _userGems,
          ratePerMinute: _ratePerMinute,
        );
      }
      return;
    }

    if (res['is_offline'] == true || res['is_busy'] == true || res['success'] == false) {
      await CallSoundManager.stopRingtone();
      if (mounted) {
        Navigator.pop(context);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(res['message']?.toString() ?? 'Call could not be connected'),
            backgroundColor: AppColors.cardDarkElevated,
            duration: const Duration(seconds: 2),
          ),
        );
      }
      return;
    }

    final newCallId = res['call_id'] ?? (res['data'] is Map ? res['data']['call_id'] ?? res['data']['id'] : null);
    if (newCallId != null) {
      _callId = newCallId is int ? newCallId : int.tryParse(newCallId.toString());
      if (_callId != null) {
        SignalingService().subscribeToCallRoom(_callId.toString());
        _startCallStatusPolling();
      }
    }

    // Update Agora credentials returned by backend before joining channel
    final String? resAppId = (res['agora_app_id'] ?? res['data']?['agora_app_id'])?.toString().trim();
    final String? resToken = (res['agora_token'] ?? res['token'] ?? res['data']?['agora_token'] ?? res['data']?['token'])?.toString().trim();
    final String? resChannel = (res['channel_name'] ?? res['room_name'] ?? res['data']?['channel_name'])?.toString().trim();
    final dynamic resUid = res['agora_uid'] ?? res['uid'] ?? res['data']?['agora_uid'] ?? res['data']?['uid'];

    if (resAppId != null && resAppId.isNotEmpty) _agoraAppId = resAppId;
    if (resToken != null && resToken.isNotEmpty) _agoraToken = resToken;
    if (resChannel != null && resChannel.isNotEmpty) _agoraChannelName = resChannel;
    if (resUid != null) {
      final parsedUid = resUid is int ? resUid : int.tryParse(resUid.toString());
      if (parsedUid != null && parsedUid > 0) _agoraUid = parsedUid;
    }
    if (res['is_temp_token'] == true || res['data']?['is_temp_token'] == true) {
      _isTempToken = true;
    }

    if (!_hasStartedAgoraEngine && mounted && !_isEndingCall) {
      await _initAgoraEngine();
    }
  }

  void _subscribeSignalingEvents() {
    final signaling = SignalingService();
    final cId = _callId ?? widget.callId;
    if (cId != null) {
      signaling.subscribeToCallRoom(cId.toString());
    }
    if (widget.channelName.isNotEmpty && widget.channelName != widget.callId?.toString()) {
      signaling.subscribeToCallRoom(widget.channelName);
    }

    _wsAcceptedSub = signaling.onCallAccepted.listen((data) {
      AppLogger.call('AgoraWS', '🟢 Call Accepted event received via WebSocket: $data');
      _ringTimeoutTimer?.cancel();
      _ringTimeoutTimer = null;
      CallSoundManager.stopRingtone();
      if (mounted) {
        setState(() {
          _isConnecting = false;
        });
        _startCallTimer();
      }
    });

    _wsEndedSub = signaling.onCallEnded.listen((data) {
      final payload = (data['data'] is Map) ? data['data'] as Map<String, dynamic> : data;
      final dynamic evCallId = payload['call_id'] ?? payload['id'] ?? payload['session_id'] ?? data['call_id'] ?? data['id'];
      final dynamic evChannel = payload['channel_name'] ?? payload['room_name'] ?? payload['channel'] ?? data['channel_name'] ?? data['room_name'];
      final myCallId = _callId ?? widget.callId;
      final myChannel = widget.channelName;
      final bool matchesCallId = evCallId != null && myCallId != null && evCallId.toString() == myCallId.toString();
      final bool matchesChannel = evChannel != null && myChannel.isNotEmpty && evChannel.toString() == myChannel;
      if (!matchesCallId && !matchesChannel) return;
      AppLogger.call('AgoraWS', '🔴 Call Ended event received via WebSocket: $data');
      CallSoundManager.stopRingtone();
      if (mounted && !_isEndingCall) {
        _endCall();
      }
    });
    _wsRejectedSub = signaling.onCallRejected.listen((data) {
      final payload = (data['data'] is Map) ? data['data'] as Map<String, dynamic> : data;
      final dynamic evCallId = payload['call_id'] ?? payload['id'] ?? payload['session_id'] ?? data['call_id'] ?? data['id'];
      final dynamic evChannel = payload['channel_name'] ?? payload['room_name'] ?? payload['channel'] ?? data['channel_name'] ?? data['room_name'];
      final myCallId = _callId ?? widget.callId;
      final myChannel = widget.channelName;
      final bool matchesCallId = evCallId != null && myCallId != null && evCallId.toString() == myCallId.toString();
      final bool matchesChannel = evChannel != null && myChannel.isNotEmpty && evChannel.toString() == myChannel;
      if (!matchesCallId && !matchesChannel) return;
      AppLogger.call('AgoraWS', '❌ Call Rejected event received via WebSocket: $data');
      CallSoundManager.stopRingtone();
      if (mounted && !_isEndingCall) {
        _endCall();
      }
    });
    _wsCancelledSub = signaling.onCallCancelled.listen((data) {
      final payload = (data['data'] is Map) ? data['data'] as Map<String, dynamic> : data;
      final dynamic evCallId = payload['call_id'] ?? payload['id'] ?? payload['session_id'] ?? data['call_id'] ?? data['id'];
      final dynamic evChannel = payload['channel_name'] ?? payload['room_name'] ?? payload['channel'] ?? data['channel_name'] ?? data['room_name'];
      final myCallId = _callId ?? widget.callId;
      final myChannel = widget.channelName;
      final bool matchesCallId = evCallId != null && myCallId != null && evCallId.toString() == myCallId.toString();
      final bool matchesChannel = evChannel != null && myChannel.isNotEmpty && evChannel.toString() == myChannel;
      if (!matchesCallId && !matchesChannel) return;
      if (_isCallLive) {
        AppLogger.call('AgoraWS', '🛡️ Guard: Ignoring late call.cancelled because call is already live!');
        return;
      }
      AppLogger.call('AgoraWS', '⚠️ Call Cancelled event received via WebSocket: $data');
      CallSoundManager.stopRingtone();
      if (mounted && !_isEndingCall) {
        _endCall();
      }
    });
    _wsInCallMsgSub = signaling.onInCallMessage.listen((data) {
      debugPrint('[AgoraCallScreen] Received InCallMessage via WebSocket: $data');
      if (mounted) {
        _chatKey.currentState?.addIncomingMessage(data);
      }
    });

    _wsGiftSub = signaling.onLiveGift.listen((data) {
      debugPrint('[AgoraCallScreen] Received Gift via WebSocket: $data');
      final giftData = data['gift_data'] ?? data['gift'];
      final giftName = (giftData is Map ? giftData['name'] : null) ?? data['gift_name'] ?? 'Luxury Gift';
      final coins = data['total_coins'] ?? (giftData is Map ? giftData['coin_price'] : null) ?? data['coins'] ?? 100;
      final animUrl = (giftData is Map ? (giftData['animation_asset_url'] ?? giftData['icon_url']) : null) ??
          data['animation_url']?.toString() ?? data['animation_asset_url']?.toString() ?? data['image_url']?.toString();
      final senderName = data['sender_name'] ?? data['user_name'] ?? data['sender']?['name'] ?? 'Partner';

      if (mounted) {
        _giftAnimKey.currentState?.playGiftAnimationDynamic(
          giftName: giftName,
          animationUrl: animUrl,
          senderName: senderName,
          coins: coins is int ? coins : int.tryParse('$coins') ?? 100,
        );

        _chatKey.currentState?.addIncomingMessage({
          'id': 'gift_${DateTime.now().millisecondsSinceEpoch}',
          'sender_name': senderName,
          'message': '🎁 sent $giftName ($coins Coins)!',
          'type': 'gift',
          'is_me': false,
        });
      }
    });
  }

  void _startCallStatusPolling() {
    final effectiveCallId = _callId ?? widget.callId;
    if (effectiveCallId == null || _isEndingCall) return;
    _pollingTimer?.cancel();
    _pollingTimer = Timer.periodic(const Duration(milliseconds: 3000), (_) {
      if (_isEndingCall || !mounted) {
        _pollingTimer?.cancel();
        _pollingTimer = null;
        return;
      }
      _pollCallStatus();
    });
  }

  Future<void> _loadCallConfig() async {
    try {
      final cfg = await CallApiService.getCallConfig();
      if (cfg != null && mounted) {
        final dynamic freeSecs = cfg['free_trial_duration_seconds'] ?? cfg['free_duration_seconds'] ?? cfg['free_trial_seconds'];
        if (freeSecs != null) {
          final parsed = int.tryParse(freeSecs.toString());
          if (parsed != null && parsed > 0 && _callSeconds == 0) {
            setState(() {
              _freeTrialRemaining = parsed;
            });
          }
        }
        final dynamic rpm = cfg['video_call_rate'] ?? cfg['rate_per_minute'];
        if (rpm != null) {
          final parsedRpm = int.tryParse(rpm.toString());
          if (parsedRpm != null && parsedRpm > 0) {
            setState(() {
              _ratePerMinute = parsedRpm;
            });
          }
        }
      }
    } catch (_) {}
  }

  Future<void> _loadFeaturedPackage() async {
    try {
      final packages = await WalletApiService.getCoinPackages();
      if (packages.isNotEmpty && mounted) {
        setState(() {
          _featuredPackage = packages.first;
          final dynamic coins = _featuredPackage?['coins'] ?? _featuredPackage?['gems'];
          _featuredPackageCoins = coins is int ? coins : (int.tryParse(coins?.toString() ?? '0') ?? 1000);
        });
      }
    } catch (_) {}
  }

  Future<void> _loadUserBalance() async {
    try {
      final balanceData = await WalletApiService.getWalletBalance();
      if (balanceData != null && mounted) {
        final coinsVal = balanceData['coins'] ?? balanceData['user_coins'] ?? balanceData['current_coins'];
        setState(() {
          _userGems = coinsVal is int
              ? coinsVal
              : int.tryParse(coinsVal?.toString() ?? '0') ?? 0;
        });
      }
    } catch (_) {}
  }

  Future<void> _initAgoraEngine() async {
    if (_hasStartedAgoraEngine) return;
    // Strict mutual exclusivity: if Admin switched to VPS Hosting, Agora is 100% blocked.
    if (!StreamingService.cachedIsAgora) {
      AppLogger.call('AgoraInit', '🛑 Blocked Agora init because Admin active_driver is VPS Hosting.');
      return;
    }
    _hasStartedAgoraEngine = true;
    try {
      // Release active LiveRoom microphone & audio engine so 1-to-1 call audio works cleanly
      await LiveRoomScreen.pauseAudioForPrivateCall();
      AppLogger.call('AgoraInit', '🚀 Initializing Agora. AppId: $_agoraAppId, Channel: $_agoraChannelName, UID: $_agoraUid, isVideo: ${widget.isVideo}');
      await PermissionHelper.requestCallPermissions(isAudioOnly: !widget.isVideo);
      ForegroundTaskService.enterCallMode(isVideo: widget.isVideo);

      _engine = createAgoraRtcEngine();
      await _engine!.initialize(RtcEngineContext(
        appId: _agoraAppId,
        channelProfile: ChannelProfileType.channelProfileCommunication,
      ));

      // Set dynamic logging level
      LogLevel level = LogLevel.logLevelInfo;
      if (widget.logLevel == 'error') level = LogLevel.logLevelError;
      if (widget.logLevel == 'warning') level = LogLevel.logLevelWarn;
      if (widget.logLevel == 'verbose' || widget.logLevel == 'debug' || widget.debugMode) {
        level = LogLevel.logLevelDebug;
      }
      await _engine!.setLogLevel(level);

      _engine!.registerEventHandler(
        RtcEngineEventHandler(
          onJoinChannelSuccess: (RtcConnection connection, int elapsed) {
            AppLogger.call('AgoraJoinSuccess', '✅ Local user UID ${connection.localUid} joined channel "${connection.channelId}" in ${elapsed}ms');
            // Re-ensure speakerphone & local/remote audio are unmuted after joining
            _engine?.enableLocalAudio(true);
            _engine?.muteLocalAudioStream(_isAudioMuted);
            _engine?.muteAllRemoteAudioStreams(false);
            if (!kIsWeb) {
              _engine?.setEnableSpeakerphone(true).catchError((_) {});
            }
            if (mounted) {
              setState(() {
                _localUserJoined = true;
                _agoraConnectionState = 'Channel Joined (UID: ${connection.localUid})';
              });
            }
          },
          onUserJoined: (RtcConnection connection, int remoteUid, int elapsed) {
            AppLogger.call('AgoraUserJoined', '🎉 Partner connected! Remote UID: $remoteUid joined after ${elapsed}ms');
            _partnerLeftTimer?.cancel();
            _partnerLeftTimer = null;
            if (mounted) {
              _ringTimeoutTimer?.cancel();
              _ringTimeoutTimer = null;
              CallSoundManager.stopRingtone().then((_) {
                // Re-claim Android audio focus & unmute after ringtone stops
                _engine?.enableLocalAudio(true);
                _engine?.muteLocalAudioStream(_isAudioMuted);
                _engine?.muteAllRemoteAudioStreams(false);
                if (!kIsWeb) {
                  _engine?.setEnableSpeakerphone(true).catchError((_) {});
                }
              });
              setState(() {
                _remoteUid = remoteUid;
                _isConnecting = false;
                _agoraConnectionState = 'Remote User Joined (UID: $remoteUid)';
              });
              final connectedCallId = _callId ?? widget.callId;
              if (connectedCallId != null) {
                CallApiService.notifyCallConnected(
                  callId: connectedCallId,
                  mediaStatus: 'connected',
                );
              }
              _startCallTimer();
            }
          },
          onUserOffline: (RtcConnection connection, int remoteUid, UserOfflineReasonType reason) {
            if (!mounted || _isEndingCall) return;
            // Ignore other UIDs (e.g. a stale session of the same channel).
            if (_remoteUid != null && remoteUid != _remoteUid) return;
            AppLogger.call('AgoraUserOffline', '⚠️ Remote UID $remoteUid went offline. Reason: $reason (${reason == UserOfflineReasonType.userOfflineQuit ? "Quit/Hangup" : "Network Dropped"})');
            setState(() {
              _remoteUid = null;
              _agoraConnectionState = 'Remote User Offline ($reason)';
            });
            if (reason == UserOfflineReasonType.userOfflineQuit) {
              AppLogger.call('AgoraEndReason', 'Ending call immediately: Partner explicitly quit (userOfflineQuit).');
              _endCall();
            } else if (reason == UserOfflineReasonType.userOfflineDropped) {
              AppLogger.warn('AgoraGrace', 'Network drop detected for partner. 15s grace timer started. Waiting for reconnect...');
              // Network drop: wait for the partner to rejoin before hanging up.
              _partnerLeftTimer?.cancel();
              _partnerLeftTimer = Timer(_partnerLeftGrace, () {
                _partnerLeftTimer = null;
                if (mounted && !_isEndingCall && _remoteUid == null) {
                  AppLogger.error('AgoraDropTimeout', '🚨 15s grace period expired without partner rejoining! Closing dropped call.');
                  _endCall();
                }
              });
            }
          },
          onConnectionStateChanged: (RtcConnection connection, ConnectionStateType state, ConnectionChangedReasonType reason) {
            AppLogger.call('AgoraConnectionState', 'State: $state, Reason: $reason');
            if (mounted) {
              setState(() {
                _agoraConnectionState = '$state ($reason)';
                if (state == ConnectionStateType.connectionStateConnected) {
                  _localUserJoined = true;
                }
              });
            }
          },
          onTokenPrivilegeWillExpire: (RtcConnection connection, String token) async {
            AppLogger.warn('AgoraToken', 'Token expiring soon. Auto-renewing from backend...');
            await _renewAgoraToken();
          },
          // Fired when the token has already expired (e.g. the renew above
          // failed). Without handling it Agora drops the connection mid-call.
          onRequestToken: (RtcConnection connection) async {
            AppLogger.warn('AgoraToken', 'Token expired! Requesting new token from backend...');
            await _renewAgoraToken();
          },
          onError: (ErrorCodeType err, String msg) {
            AppLogger.error('AgoraError', 'ErrorCode $err: $msg');
            if (mounted) {
              setState(() {
                _lastAgoraError = 'Code $err: $msg';
              });
              if (err == ErrorCodeType.errTokenExpired || err == ErrorCodeType.errInvalidToken) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text('Agora token invalid or expired. Check Admin settings.'),
                    backgroundColor: Colors.redAccent,
                  ),
                );
              }
            }
          },
        ),
      );

      // ALWAYS enable audio for BOTH Video and Audio calls!
      await _engine!.enableAudio();
      await _engine!.enableLocalAudio(true);

      bool cameraReady = false;
      if (widget.isVideo) {
        await _engine!.enableVideo();
        try {
          await _engine!.enableLocalVideo(true);
          await _engine!.setVideoEncoderConfiguration(
            const VideoEncoderConfiguration(
              dimensions: VideoDimensions(width: 720, height: 1280),
              frameRate: 24,
              bitrate: 1500,
              orientationMode: OrientationMode.orientationModeAdaptive,
            ),
          );
          await _engine!.startPreview();
          cameraReady = true;
          // Show local camera preview IMMEDIATELY without waiting for cloud joinChannel handshake!
          if (mounted && !_localUserJoined) {
            setState(() => _localUserJoined = true);
          }
        } catch (camErr) {
          debugPrint('[AgoraCallScreen] Camera preview skipped (no camera available): $camErr');
        }
      }

      // Standard Android/iOS 1-to-1 voice/video communication audio profile (uses native AAudio/Oboe cleanly)
      await _engine!.setAudioProfile(
        profile: AudioProfileType.audioProfileDefault,
        scenario: AudioScenarioType.audioScenarioDefault,
      );
      try {
        await _engine!.setDefaultAudioRouteToSpeakerphone(true);
        await _engine!.setEnableSpeakerphone(true);
      } catch (_) {}
      await _engine!.muteLocalAudioStream(_isAudioMuted);
      await _engine!.muteAllRemoteAudioStreams(false);
      try {
        await _engine!.adjustRecordingSignalVolume(120);
        await _engine!.adjustPlaybackSignalVolume(120);
      } catch (_) {}

      // In Agora Console, "Generate Temp Token" generates token with UID 0.
      // Dynamic HMAC-SHA256 tokens generated by Laravel backend are signed for _agoraUid.
      final int uidToJoin = _isTempToken ? 0 : _agoraUid;
      debugPrint('[AgoraCallScreen] Joining channel: $_agoraChannelName, uid: $uidToJoin, isTempToken: $_isTempToken');

      await _engine!.joinChannel(
        token: _agoraToken,
        channelId: _agoraChannelName,
        uid: uidToJoin,
        options: ChannelMediaOptions(
          clientRoleType: ClientRoleType.clientRoleBroadcaster,
          channelProfile: ChannelProfileType.channelProfileCommunication,
          autoSubscribeAudio: true,
          autoSubscribeVideo: widget.isVideo,
          publishCameraTrack: widget.isVideo && cameraReady,
          publishMicrophoneTrack: true,
          enableAudioRecordingOrPlayout: true,
        ),
      );
    } catch (e) {
      debugPrint('[AgoraCallScreen] _initAgoraEngine error: $e');
      if (mounted) {
        setState(() {
          _lastAgoraError = 'Init Exception: $e';
        });
      }
    }
  }

  Future<void> _renewAgoraToken() async {
    try {
      final newToken = await StreamingService.refreshAgoraToken(
        channelName: _agoraChannelName,
        uid: _isTempToken ? 0 : _agoraUid,
      );
      if (newToken.isNotEmpty && _engine != null) {
        await _engine!.renewToken(newToken);
        debugPrint('[AgoraCallScreen] Agora Token successfully renewed!');
      }
    } catch (e) {
      debugPrint('[AgoraCallScreen] Token renew error: $e');
    }
  }

  /// True once the partner's media is (or was) in the channel. Late
  /// cancel/missed/timeout events must not cut an answered call.
  bool get _isCallLive => _remoteUid != null || (_hasStartedTimer && !_isConnecting);

  void _startCallTimer() {
    if (_hasStartedTimer) return;
    _hasStartedTimer = true;

    _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) return;
      bool trialJustEnded = false;
      setState(() {
        _callSeconds++;
        if (_isFreeTrialActive && _freeTrialRemaining > 0) {
          _freeTrialRemaining--;
          if (_freeTrialRemaining <= 0) {
            _isFreeTrialActive = false;
            trialJustEnded = true;
          }
        }
      });

      // Free trial + per-minute billing apply to the caller only (same as
      // VideoCallScreen). Before, the receiving host also ran this, so a host
      // with a low own balance got muted/blurred after the free trial.
      if (widget.isIncoming) return;

      if (trialJustEnded) {
        final effectiveGems = _userGems > WalletApiService.getCachedCoins()
            ? _userGems
            : WalletApiService.getCachedCoins();
        if (effectiveGems != _userGems) {
          _userGems = effectiveGems;
        }
        if (effectiveGems < _ratePerMinute) {
          setState(() {
            _isVideoBlurred = true;
          });
          _engine?.muteLocalAudioStream(true);
          _showInCallRechargeSheet();
        } else if ((_callId ?? widget.callId) != null) {
          _sendInCallPulse();
        }
      } else if ((_callId ?? widget.callId) != null && _callSeconds % 60 == 0 && !_isFreeTrialActive) {
        _sendInCallPulse();
      }
    });
  }

  Future<void> _pollCallStatus() async {
    final effectiveCallId = _callId ?? widget.callId;
    if (effectiveCallId == null || _isEndingCall) return;
    try {
      final statusData = await CallApiService.getCallStatus(
        effectiveCallId,
        channelName: widget.channelName,
      );
      if (!mounted || statusData == null || _isEndingCall) return;
      final rawStatus = statusData['status'];
      final dataMap = statusData['data'] is Map ? statusData['data'] as Map<String, dynamic> : null;
      final status = (dataMap?['status'] ?? (rawStatus is String ? rawStatus : null))?.toString().toLowerCase();

      final bool isRinging = statusData['is_ringing'] == true ||
          dataMap?['is_ringing'] == true ||
          status == 'ringing' ||
          status == 'initiated' ||
          status == 'dialing';
      if (isRinging) return; // 🛑 Never accept while still ringing!

      final isTerminated = statusData['is_terminated'] == true ||
          statusData['data']?['is_terminated'] == true ||
          status == 'ended' ||
          status == 'rejected' ||
          status == 'cancelled' ||
          status == 'declined' ||
          status == 'missed' ||
          status == 'timeout';
      if ((status == 'connected' || status == 'accepted') && !isRinging) {
        _ringTimeoutTimer?.cancel();
        _ringTimeoutTimer = null;
        CallSoundManager.stopRingtone();
        if (mounted) {
          final serverDuration = int.tryParse('${dataMap?['duration_seconds'] ?? statusData['duration_seconds'] ?? 0}') ?? 0;
          setState(() {
            _isConnecting = false;
            if (serverDuration > 0 && (serverDuration - _callSeconds).abs() >= 2) {
              _callSeconds = serverDuration;
            }
          });
          _startCallTimer();
        }
      }

      // Sync recent in-call gifts via polling fallback (ensures receiver ALWAYS sees gift animation)
      final rawRecentGifts = dataMap?['recent_gifts'];
      if (rawRecentGifts is List && rawRecentGifts.isNotEmpty && mounted) {
        final savedUser = await AuthApiService.getSavedUser();
        final myId = int.tryParse('${savedUser?['id'] ?? 0}') ?? 0;
        for (final item in rawRecentGifts) {
          if (item is! Map) continue;
          final ugId = int.tryParse('${item['id'] ?? 0}') ?? 0;
          if (ugId <= 0 || _playedCallGiftIds.contains(ugId)) continue;
          _playedCallGiftIds.add(ugId);
          final senderId = int.tryParse('${item['sender_id'] ?? 0}') ?? 0;
          if (myId > 0 && senderId == myId) continue; // Sender already played locally
          final giftName = item['gift_name']?.toString() ?? 'Luxury Gift';
          final animUrl = item['animation_url']?.toString() ?? item['image_url']?.toString();
          final senderName = item['sender_name']?.toString() ?? 'Partner';
          final coins = int.tryParse('${item['coins'] ?? 0}') ?? 0;
          _giftAnimKey.currentState?.playGiftAnimationDynamic(
            giftName: giftName,
            animationUrl: animUrl,
            senderName: senderName,
            coins: coins,
          );
          _chatKey.currentState?.addIncomingMessage({
            'id': 'poll_gift_$ugId',
            'sender_name': senderName,
            'message': '🎁 sent $giftName ($coins Coins)!',
            'type': 'gift',
            'is_me': false,
          });
        }
      }
      AppLogger.call('AgoraPoll', 'Status polled: "$status" | isLive: $_isCallLive | isConnecting: $_isConnecting | raw: ${statusData['status']}');
      if (_isCallLive) {
        // Once answered, only a real end closes the call. Stale
        // missed/timeout/cancelled rows from the ring-timeout job are ignored.
        if (status == 'ended' || status == 'completed') {
          AppLogger.call('AgoraPoll', 'Server reported call $status for live call. Ending call.');
          _endCall();
        }
        return;
      }
      if (status == 'rejected' || status == 'declined' || (!_isConnecting && isTerminated)) {
        AppLogger.call('AgoraPoll', 'Call terminated before answer with status: $status. Ending call.');
        CallSoundManager.stopRingtone();
        _endCall();
      }
    } catch (e) {
      AppLogger.error('AgoraPollError', e);
    }
  }

  Future<void> _sendInCallPulse() async {
    final effectiveCallId = _callId ?? widget.callId;
    if (_isPulseInProgress || effectiveCallId == null || _isRechargeSheetOpen) return;
    _isPulseInProgress = true;

    try {
      AppLogger.call('AgoraBilling', 'Sending in-call billing pulse for callId: $effectiveCallId');
      final res = await CallApiService.deductIntervalPulse(
        callId: effectiveCallId,
        elapsedSeconds: _callSeconds,
        coins: _ratePerMinute,
      );

      if (!mounted) return;

      if (res['should_terminate_call'] == true || res['code'] == 'LOW_BALANCE_DEPOSIT_REQUIRED') {
        setState(() {
          _isVideoBlurred = true;
        });
        _engine?.muteLocalAudioStream(true);
        _engine?.muteAllRemoteAudioStreams(true);
        _showInCallRechargeSheet();
      } else if (res['success'] == true) {
        if (res['current_coins'] != null) {
          setState(() {
            _userGems = (res['current_coins'] is int)
                ? res['current_coins']
                : int.tryParse(res['current_coins'].toString()) ?? _userGems;
            _isVideoBlurred = false;
          });
          _engine?.muteLocalAudioStream(false);
          _engine?.muteAllRemoteAudioStreams(false);
        }
      }
    } catch (_) {}
    _isPulseInProgress = false;
  }

  void _showInCallRechargeSheet() {
    if (_isRechargeSheetOpen || !mounted) return;
    _isRechargeSheetOpen = true;

    InCallPromotionalRechargeOverlay.show(
      context,
      activeHost: widget.model,
      callSessionId: _callId ?? widget.callId,
      userGems: _userGems,
      ratePerMinute: _ratePerMinute,
      onTerminateCallToHome: () {
        _isRechargeSheetOpen = false;
        _endCall();
      },
      onContinuePaidCall: (addedGems) {
        _isRechargeSheetOpen = false;
        if (!mounted) return;
        setState(() {
          _userGems += addedGems;
          _isVideoBlurred = false;
        });
        _engine?.muteLocalAudioStream(false);
        _engine?.muteAllRemoteAudioStreams(false);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('🎉 Gems added! Paid video call resumed.'),
            backgroundColor: AppColors.onlineGreen,
            duration: Duration(seconds: 2),
          ),
        );
      },
    ).then((_) {
      _isRechargeSheetOpen = false;
    });
  }

  void _sendQuickMessage(String message) {
    if (_freeMessageChances > 0) {
      setState(() {
        _freeMessageChances--;
        _sentMessageFeedback = message;
      });
    } else {
      setState(() {
        _sentMessageFeedback = message;
      });
    }

    _chatKey.currentState?.addIncomingMessage({
      'sender_name': 'You',
      'message': message,
      'is_me': true,
      'type': 'quick_reply',
      'created_at': DateTime.now().toIso8601String(),
    });

    final dynamic sessionId = widget.callId ?? widget.channelName;
    if (sessionId != null) {
      CallApiService.sendCallChatMessage(
        callSessionId: sessionId,
        receiverId: widget.model.id,
        message: message,
        type: 'quick_reply',
      );
    }

    Timer(const Duration(seconds: 3), () {
      if (mounted && _sentMessageFeedback == message) {
        setState(() {
          _sentMessageFeedback = null;
        });
      }
    });
  }

  static void _endActiveSession({int? callId, int? durationSeconds}) async {
    if (_activeSession != null) {
      try {
        await _activeSession!.engine.leaveChannel();
        await _activeSession!.engine.release();
      } catch (_) {}
      _activeSession = null;
    }
    if (callId != null) {
      try {
        await CallApiService.endCall(callId: callId, durationSeconds: durationSeconds ?? 0);
      } catch (_) {}
    }
  }

  /// 🛑 Mandate 2: Centralized Call Session Disposal (Loop Killer)
  void disposeCallSession() {
    _isEndingCall = true;
    _hasInitiatedCall = true;
    StreamingService.isCallActive = false;
    _timer?.cancel();
    _timer = null;
    _ajaxGiftSyncTimer?.cancel();
    _ajaxGiftSyncTimer = null;
    _pollingTimer?.cancel();
    _pollingTimer = null;
    _ringTimeoutTimer?.cancel();
    _ringTimeoutTimer = null;
    _partnerLeftTimer?.cancel();
    ForegroundTaskService.exitCallMode();
    _partnerLeftTimer = null;
    _wsAcceptedSub?.cancel();
    _wsAcceptedSub = null;
    _wsEndedSub?.cancel();
    _wsEndedSub = null;
    _wsRejectedSub?.cancel();
    _wsRejectedSub = null;
    _wsCancelledSub?.cancel();
    _wsCancelledSub = null;
    _wsInCallMsgSub?.cancel();
    _wsInCallMsgSub = null;
    _wsGiftSub?.cancel();
    _wsGiftSub = null;
    CallSoundManager.stopRingtone();
    if (_engine != null) {
      try {
        _engine!.leaveChannel();
        _engine!.release();
      } catch (_) {}
      _engine = null;
    }
    final callIdStr = _callId?.toString() ?? widget.callId?.toString() ?? widget.channelName;
    if (callIdStr.isNotEmpty) {
      SignalingService().leaveCallRoom(callIdStr);
    }
    _callId = null;
    // Resume LiveRoom audio if user was hosting/watching a Live Stream before this call
    LiveRoomScreen.resumeAudioAfterPrivateCall();
  }

  void terminateCallCompletely() {
    _endCall();
  }

  /// 🔴 Mandate 3: Immediate Call End & Cancel Action
  Future<void> _endCall() async {
    if (_isEndingCall) return;
    _isEndingCall = true;

    final callId = _callId ?? widget.callId;
    final channelName = widget.channelName;
    final isConnecting = _isConnecting;
    final callSecs = _callSeconds;

    AppLogger.call('AgoraCallEnd', '🔴 _endCall triggered! Duration: ${callSecs}s, CallId: $callId, Channel: $channelName, isConnecting: $isConnecting');

    PiPCallOverlay.hideMiniWindow();
    _activeSession = null;

    // ⚡ 1. Immediately dispose all timers, players, agora engine (Mandate 2)
    disposeCallSession();

    // ⚡ 2. Instantly close screen (0.00ms delay) (Mandate 3)
    if (mounted) {
      Navigator.of(context).popUntil((route) => route.isFirst);
    }

    // ⚡ 3. Fire POST /api/call/end (or cancel) to server (Mandate 3)
    if (callId != null) {
      Future.microtask(() async {
        try {
          if (isConnecting || callSecs <= 0) {
            await CallApiService.cancelCall(callId: callId);
          } else {
            await CallApiService.endCall(
              callId: callId,
              channelName: channelName,
              durationSeconds: callSecs,
            );
          }
        } catch (_) {}
      });
    }
  }

  Future<void> _handleUserHangup() async {
    if (!_isConnecting && _callSeconds > 0) {
      final shouldEnd = await showCallEndConfirmationDialog(
        context,
        peerName: widget.model.name,
      );
      if (shouldEnd != true) return;
    }
    _endCall();
  }

  @override
  void dispose() {
    try {
      WakelockPlus.disable();
    } catch (_) {}

    // If minimized, preserve engine for PiP window restoration
    if (PiPCallOverlay.isMinimized && _activeSession != null) {
      debugPrint('[AgoraCallScreen] Preserving active session for PiP overlay');
    } else {
      _isEndingCall = true;
      disposeCallSession();
      _activeSession = null;
    }
    super.dispose();
  }

  String _formatDuration(int seconds) {
    final mins = (seconds ~/ 60).toString().padLeft(2, '0');
    final secs = (seconds % 60).toString().padLeft(2, '0');
    return '$mins:$secs';
  }

  void _minimizeToPiP() {
    if (_engine == null) return;
    // For outgoing calls widget.callId is null; the real id comes from /call/initiate.
    final pipCallId = _callId ?? widget.callId;
    _activeSession = ActiveAgoraCallSession(
      channelName: widget.channelName,
      engine: _engine!,
      remoteUid: _remoteUid,
      callSeconds: _callSeconds,
      isConnecting: _isConnecting,
      isAudioMuted: _isAudioMuted,
      isVideoOff: _isVideoOff,
      isSwappedVideo: _isSwappedVideo,
      isVideoBlurred: _isVideoBlurred,
    );

    PiPCallOverlay.showMiniWindow(
      context,
      remoteVideoView: RepaintBoundary(
        child: _remoteUid != null && widget.isVideo && _engine != null
            ? _buildVideoView(isMain: true)
            : _buildVoiceAudioState(),
      ),
      peerName: widget.model.name,
      callDurationText: _formatDuration(_callSeconds),
      callSessionId: pipCallId ?? widget.channelName,
      onTapRestore: () {
        final navState = ChinchinsLiveApp.navigatorKey.currentState ?? Navigator.of(context, rootNavigator: true);
        navState.push(
          MaterialPageRoute(
            builder: (_) => AgoraCallScreen(
              model: widget.model,
              callId: pipCallId,
              channelName: widget.channelName,
              appId: widget.appId,
              token: widget.token,
              uid: widget.uid,
              isTempToken: widget.isTempToken,
              isFreeTrial: widget.isFreeTrial,
              freeDurationSeconds: widget.freeDurationSeconds,
              ratePerMinute: widget.ratePerMinute,
              isIncoming: widget.isIncoming,
              dialToneUrl: widget.dialToneUrl,
              isVideo: widget.isVideo,
              debugMode: widget.debugMode,
              logLevel: widget.logLevel,
            ),
          ),
        );
      },
      onEndCall: () {
        _endActiveSession(callId: pipCallId, durationSeconds: _callSeconds);
      },
    );
    Navigator.of(context).pop();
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
      child: Scaffold(
        backgroundColor: Colors.black,
        body: Stack(
          children: [
            // 1. Remote Video / Background View
            Positioned.fill(
              child: _isConnecting
                  ? _buildConnectingState()
                  : (_remoteUid != null && widget.isVideo && _engine != null
                      ? _buildVideoView(isMain: true)
                      : _buildVoiceAudioState()),
            ),

            // 2. Top Bar (Host Profile Info & Balance / Coins Packages)
            Positioned(
              top: MediaQuery.of(context).padding.top + 8,
              left: 14,
              right: 14,
              child: Row(
                children: [
                  IconButton(
                    icon: const Icon(Icons.keyboard_arrow_down_rounded, color: Colors.white, size: 34),
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(minWidth: 36, minHeight: 36),
                    onPressed: _minimizeToPiP,
                  ),
                  const SizedBox(width: 4),
                  // Host Badge
                  GestureDetector(
                    onTap: () {
                      InCallProfileSheet.show(context, model: widget.model);
                    },
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.65),
                        borderRadius: BorderRadius.circular(24),
                        border: Border.all(color: Colors.white24),
                      ),
                      child: Row(
                        children: [
                          AvatarWithFrame(
                            avatarUrl: widget.model.avatarUrl,
                            frameUrl: widget.model.avatarFrameUrl,
                            size: 32,
                          ),
                          const SizedBox(width: 8),
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                widget.model.name,
                                style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.bold),
                              ),
                              Row(
                                children: [
                                  const Icon(Icons.fiber_manual_record, color: Color(0xFF00E676), size: 10),
                                  const SizedBox(width: 4),
                                  Text(
                                    _formatDuration(_callSeconds),
                                    style: const TextStyle(color: Colors.white70, fontSize: 11),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                  const Spacer(),

                  // Featured Coin Package / Recharge Button (Configured from Admin Panel)
                  GestureDetector(
                    onTap: _showInCallRechargeSheet,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(
                          colors: [Color(0xFFFFB300), Color(0xFFFF6D00)],
                        ),
                        borderRadius: BorderRadius.circular(20),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.orange.withValues(alpha: 0.4),
                            blurRadius: 8,
                            offset: const Offset(0, 2),
                          ),
                        ],
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.diamond_rounded, color: Colors.white, size: 16),
                          const SizedBox(width: 4),
                          Text(
                            '${_userGems > 0 ? _userGems : WalletApiService.getCachedCoins()} Gems',
                            style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.bold),
                          ),
                        ],
                      ),
                    ),
                  ),

                ],
              ),
            ),

            // 3. Local / Remote Camera PiP Preview & Dev Mode (Top Right)
            if (widget.isVideo && _engine != null && !_isVideoOff && (_localUserJoined || _remoteUid != null))
              Positioned(
                top: MediaQuery.of(context).padding.top + 60,
                right: 16,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    GestureDetector(
                      onTap: () {
                        setState(() {
                          _isSwappedVideo = !_isSwappedVideo;
                        });
                      },
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(16),
                        child: Container(
                          width: 105,
                          height: 150,
                          decoration: BoxDecoration(
                            border: Border.all(color: Colors.white38, width: 1.5),
                            borderRadius: BorderRadius.circular(16),
                            boxShadow: const [
                              BoxShadow(color: Colors.black45, blurRadius: 10, offset: Offset(0, 4)),
                            ],
                          ),
                          child: _buildVideoView(isMain: false),
                        ),
                      ),
                    ),
                  ],
                ),
              ),

            // 4. Right Sidebar: In-Call Actions (Beauty Filter, Live Chat, Gifts)
            Positioned(
              right: 14,
              bottom: 160,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  // ✨ Admin-Controlled TikTok-Style Beauty Filters Button
                  ValueListenableBuilder<bool>(
                    valueListenable: FeaturePermissionService.instance.cameraFilterAccessNotifier,
                    builder: (context, hasFilterAccess, _) {
                      if (!hasFilterAccess) return const SizedBox.shrink();
                      return Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          _buildFloatingActionButton(
                            buttonKey: 'call_beauty',
                            icon: Icons.auto_fix_high_rounded,
                            label: 'Beauty',
                            color: AppColors.neonPink,
                            onTap: () {
                              CameraFilterTray.show(
                                context,
                                currentFilter: _currentFilter,
                                onFilterSelected: (preset) {
                                  setState(() => _currentFilter = preset);
                                  BeautyFilterEngine.applyToAgoraEngine(_engine, preset);
                                },
                              );
                            },
                          ),
                          const SizedBox(height: 12),
                        ],
                      );
                    },
                  ),

                  // 💬 In-Call Live Chat Drawer Toggle (Text & Image Sharing)
                  _buildFloatingActionButton(
                    buttonKey: 'call_chat',
                    icon: Icons.chat_bubble_rounded,
                    label: 'Chat',
                    color: const Color(0xFF00E5FF),
                    onTap: () {
                      _chatKey.currentState?.toggleChatDrawer();
                    },
                  ),
                  const SizedBox(height: 12),

                  // 🎁 Virtual Luxury Gifts Button
                  _buildFloatingActionButton(
                    buttonKey: 'call_gift',
                    icon: Icons.card_giftcard_rounded,
                    label: 'Gift',
                    color: const Color(0xFFFFD54F),
                    onTap: () {
                      InCallGiftSheet.show(
                        context,
                        receiverId: widget.model.id,
                        receiverName: widget.model.name,
                        callSessionId: widget.callId ?? widget.channelName,
                        onGiftSent: (anim) {
                          _giftAnimKey.currentState?.playGiftAnimation(anim);
                          _chatKey.currentState?.addIncomingMessage({
                            'id': 'gift_${DateTime.now().millisecondsSinceEpoch}',
                            'sender_name': 'You',
                            'message': '🎁 sent ${anim.giftName} (${anim.coins} Coins)!',
                            'type': 'gift',
                            'is_me': true,
                          });
                        },
                      );
                    },
                  ),
                ],
              ),
            ),

            // 5, 6, 7 & 8. ইন-কল লাইভ চ্যাট, কুইক মেসেজ এবং বটম কন্ট্রোল টুলবার (একক রেসপনসিভ কলাম)
            Positioned(
              left: 12,
              right: 12,
              bottom: 16,
              child: SafeArea(
                top: false,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // কুইক মেসেজ সেন্ড ফিডব্যাক টোস্ট
                    if (_sentMessageFeedback != null)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 6),
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                          decoration: BoxDecoration(
                            color: Colors.black.withValues(alpha: 0.8),
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(color: AppColors.neonPink, width: 1),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(Icons.favorite, color: AppColors.neonPink, size: 14),
                              const SizedBox(width: 6),
                              Text(
                                _sentMessageFeedback!,
                                style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w600),
                              ),
                            ],
                          ),
                        ),
                      ),

                    // ইন-কল লাইভ চ্যাট ওভারলে (বাম পাশে রেন্ডার হবে)
                    Padding(
                      padding: const EdgeInsets.only(right: 64),
                      child: InCallChatOverlay(
                        key: _chatKey,
                        callSessionId: widget.callId ?? widget.channelName,
                        receiverId: widget.model.id,
                        receiverName: widget.model.name,
                      ),
                    ),
                    const SizedBox(height: 8),

                    // ইন-কল কুইক মেসেজ বার
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      physics: const BouncingScrollPhysics(),
                      child: Row(
                        children: [
                          for (final msg in _quickMessages)
                            Padding(
                              padding: const EdgeInsets.only(right: 8),
                              child: GestureDetector(
                                onTap: () => _sendQuickMessage(msg),
                                child: Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                                  decoration: BoxDecoration(
                                    color: Colors.black.withValues(alpha: 0.65),
                                    borderRadius: BorderRadius.circular(20),
                                    border: Border.all(color: Colors.white.withValues(alpha: 0.3), width: 1),
                                  ),
                                  child: Text(
                                    msg,
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),

                    // বটম টুলবার কন্ট্রোলস (Mute, Camera, Flip, Hangup, Recharge)
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                      children: [
                        // Mute / Unmute Mic Toggle
                        _buildCircleButton(
                          buttonKey: 'call_mic',
                          icon: _isAudioMuted ? Icons.mic_off_rounded : Icons.mic_rounded,
                          color: _isAudioMuted ? Colors.redAccent : Colors.white24,
                          onTap: () async {
                            final nextMuted = !_isAudioMuted;
                            setState(() => _isAudioMuted = nextMuted);
                            try {
                              await _engine?.muteLocalAudioStream(nextMuted);
                            } catch (_) {}
                            if (!mounted) return;
                            ScaffoldMessenger.of(context).clearSnackBars();
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text(nextMuted ? '🔇 Microphone muted' : '🎙️ Microphone unmuted'),
                                duration: const Duration(seconds: 1),
                                backgroundColor: nextMuted ? Colors.redAccent : const Color(0xFF10B981),
                              ),
                            );
                          },
                        ),

                        // Camera Toggle
                        if (widget.isVideo)
                          _buildCircleButton(
                            buttonKey: 'call_camera',
                            icon: _isVideoOff ? Icons.videocam_off_rounded : Icons.videocam_rounded,
                            color: _isVideoOff ? Colors.redAccent : Colors.white24,
                            onTap: () {
                              setState(() => _isVideoOff = !_isVideoOff);
                              _engine?.muteLocalVideoStream(_isVideoOff);
                            },
                          ),

                        // End Call Hangup
                        ValueListenableBuilder<Map<String, String?>>(
                          valueListenable: LiveSyncService.instance.appButtonsNotifier,
                          builder: (context, _, _) {
                            final endUrl = LiveSyncService.instance.buttonIconUrl('call_end');
                            return GestureDetector(
                              onTap: _handleUserHangup,
                              child: endUrl != null
                                  ? SizedBox(
                                      width: 60,
                                      height: 60,
                                      child: CachedImageLoader(
                                        imageUrl: CachedImageLoader.normalize(endUrl),
                                        width: 60,
                                        height: 60,
                                        fit: BoxFit.contain,
                                      ),
                                    )
                                  : Container(
                                      width: 60,
                                      height: 60,
                                      decoration: const BoxDecoration(
                                        color: Color(0xFFFF2E63),
                                        shape: BoxShape.circle,
                                        boxShadow: [
                                          BoxShadow(
                                            color: Color(0xFFFF2E63),
                                            blurRadius: 16,
                                            offset: Offset(0, 4),
                                          ),
                                        ],
                                      ),
                                      child: const Icon(Icons.call_end_rounded, color: Colors.white, size: 28),
                                    ),
                            );
                          },
                        ),

                        // Switch Camera / Bag
                        if (widget.isVideo)
                          _buildCircleButton(
                            buttonKey: 'call_bag',
                            icon: Icons.switch_camera_rounded,
                            color: Colors.white24,
                            onTap: () async {
                              try {
                                await _engine?.switchCamera();
                              } catch (_) {}
                            },
                          ),

                        // Recharge Sheet / Gift Button
                        _buildCircleButton(
                          buttonKey: 'call_gift',
                          icon: Icons.card_giftcard_rounded,
                          color: AppColors.neonPink.withValues(alpha: 0.35),
                          onTap: _showInCallRechargeSheet,
                        ),

                        // Safety Report Button (In-App Child Safety Compliance)
                        _buildCircleButton(
                          buttonKey: 'call_report',
                          icon: Icons.flag_outlined,
                          color: const Color(0xFFFF5252).withValues(alpha: 0.45),
                          onTap: () {
                            SafetyReportSheet.show(
                              context,
                              targetType: 'video_call',
                              targetId: widget.callId,
                              reportedUserId: int.tryParse(widget.model.id),
                              targetLabel: widget.model.name,
                            );
                          },
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),

            // 9. Luxury Full-Screen Gift Animation Overlay
            Positioned.fill(
              child: GiftAnimationOverlay(
                key: _giftAnimKey,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCircleButton({
    String? buttonKey,
    required IconData icon,
    required Color color,
    required VoidCallback onTap,
  }) {
    return ValueListenableBuilder<Map<String, String?>>(
      valueListenable: LiveSyncService.instance.appButtonsNotifier,
      builder: (context, _, _) {
        final customUrl = buttonKey != null ? LiveSyncService.instance.buttonIconUrl(buttonKey) : null;
        return GestureDetector(
          onTap: onTap,
          child: customUrl != null
              ? SizedBox(
                  width: 46,
                  height: 46,
                  child: CachedImageLoader(
                    imageUrl: CachedImageLoader.normalize(customUrl),
                    width: 46,
                    height: 46,
                    fit: BoxFit.contain,
                  ),
                )
              : Container(
                  width: 46,
                  height: 46,
                  decoration: BoxDecoration(
                    color: color,
                    shape: BoxShape.circle,
                    border: Border.all(color: Colors.white30),
                  ),
                  child: Icon(icon, color: Colors.white, size: 22),
                ),
        );
      },
    );
  }

  Widget _buildFloatingActionButton({
    String? buttonKey,
    required IconData icon,
    required String label,
    required Color color,
    required VoidCallback onTap,
  }) {
    return ValueListenableBuilder<Map<String, String?>>(
      valueListenable: LiveSyncService.instance.appButtonsNotifier,
      builder: (context, _, _) {
        final customUrl = buttonKey != null ? LiveSyncService.instance.buttonIconUrl(buttonKey) : null;
        return GestureDetector(
          onTap: onTap,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (customUrl != null)
                SizedBox(
                  width: 44,
                  height: 44,
                  child: CachedImageLoader(
                    imageUrl: CachedImageLoader.normalize(customUrl),
                    width: 44,
                    height: 44,
                    fit: BoxFit.contain,
                  ),
                )
              else
                Container(
                  width: 42,
                  height: 42,
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.65),
                    shape: BoxShape.circle,
                    border: Border.all(color: color.withValues(alpha: 0.8), width: 1.5),
                    boxShadow: [
                      BoxShadow(
                        color: color.withValues(alpha: 0.35),
                        blurRadius: 10,
                        spreadRadius: 1,
                      ),
                    ],
                  ),
                  child: Icon(icon, color: Colors.white, size: 20),
                ),
              const SizedBox(height: 3),
              Text(
                label,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 10,
                  fontWeight: FontWeight.bold,
                  shadows: [Shadow(color: Colors.black, blurRadius: 4)],
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildVideoView({required bool isMain}) {
    if (_engine == null) return const SizedBox.shrink();

    // If swapped: main shows local (uid 0), pip shows remote (_remoteUid)
    // If not swapped: main shows remote (_remoteUid), pip shows local (uid 0)
    final bool showLocal = isMain ? _isSwappedVideo : !_isSwappedVideo;

    if (showLocal) {
      return ColorFiltered(
        colorFilter: ColorFilter.matrix(_currentFilter.matrix),
        child: AgoraVideoView(
          controller: VideoViewController(
            rtcEngine: _engine!,
            canvas: const VideoCanvas(uid: 0),
          ),
        ),
      );
    } else {
      if (_remoteUid == null) {
        return _buildConnectingState();
      }
      final remoteView = AgoraVideoView(
        controller: VideoViewController.remote(
          rtcEngine: _engine!,
          canvas: VideoCanvas(uid: _remoteUid),
          connection: RtcConnection(channelId: widget.channelName),
        ),
      );

      if (isMain && _isVideoBlurred) {
        return ImageFiltered(
          imageFilter: ImageFilter.blur(sigmaX: 55, sigmaY: 55),
          child: Stack(
            fit: StackFit.expand,
            children: [
              remoteView,
              Container(color: Colors.black.withValues(alpha: 0.65)),
            ],
          ),
        );
      }
      return remoteView;
    }
  }


  Widget _buildConnectingState() {
    return Stack(
      fit: StackFit.expand,
      children: [
        // 1. Rich Full-Screen Background Avatar with Frosted Glass & Jewel Tone Gradient
        CachedImageLoader(
          imageUrl: widget.model.avatarUrl,
          fit: BoxFit.cover,
          width: double.infinity,
          height: double.infinity,
        ),
        // Glassmorphism Frost & Gradient Lighting Overlay
        ClipRect(
          child: BackdropFilter(
            filter: ImageFilter.blur(sigmaX: 22, sigmaY: 22),
            child: Container(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Colors.black.withValues(alpha: 0.45),
                    const Color(0xFF140D26).withValues(alpha: 0.65),
                    Colors.black.withValues(alpha: 0.88),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildVoiceAudioState() {
    return Stack(
      fit: StackFit.expand,
      children: [
        CachedImageLoader(
          imageUrl: widget.model.avatarUrl,
          fit: BoxFit.cover,
          width: double.infinity,
          height: double.infinity,
        ),
        ClipRect(
          child: BackdropFilter(
            filter: ImageFilter.blur(sigmaX: 24, sigmaY: 24),
            child: Container(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Colors.black.withValues(alpha: 0.5),
                    const Color(0xFF130B24).withValues(alpha: 0.7),
                    Colors.black.withValues(alpha: 0.9),
                  ],
                ),
              ),
            ),
          ),
        ),
        Center(
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
              Container(
                width: 150,
                height: 150,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  boxShadow: [
                    BoxShadow(
                      color: AppColors.onlineGreen.withValues(alpha: 0.4),
                      blurRadius: 32,
                      spreadRadius: 4,
                    ),
                  ],
                ),
                child: AvatarWithFrame(
                  avatarUrl: widget.model.avatarUrl,
                  frameUrl: widget.model.avatarFrameUrl,
                  level: widget.model.currentLevel > 0 ? widget.model.currentLevel : widget.model.level,
                  badgeColor: widget.model.badgeColor,
                  glowColor: widget.model.glowColor,
                  size: 142,
                  showLevelBadge: true,
                ),
              ),
              const SizedBox(height: 20),
              Text(
                widget.model.name,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 24,
                  fontWeight: FontWeight.bold,
                  shadows: [
                    Shadow(color: Colors.black87, blurRadius: 12, offset: Offset(0, 2)),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.6),
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: const Color(0xFF00E676).withValues(alpha: 0.45)),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.fiber_manual_record, color: Color(0xFF00E676), size: 10),
                    const SizedBox(width: 6),
                    Text(
                      _formatDuration(_callSeconds),
                      style: const TextStyle(
                        color: Color(0xFF00E676),
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.5,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          ),
        ),
      ],
    );
  }
}


