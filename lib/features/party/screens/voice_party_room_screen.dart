import 'dart:async';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:livekit_client/livekit_client.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:wakelock_plus/wakelock_plus.dart';
import '../../../core/models/group_room.dart';
import '../../../core/models/live_gift_event.dart';
import '../../../core/services/live_sync_service.dart';
import '../../../core/services/party_room_api_service.dart';
import '../../../core/services/platform_engagement_api_service.dart';
import '../../../core/services/live_gift_reverb_service.dart';
import '../../../core/services/realtime_ajax_service.dart';
import '../../../core/services/signaling_service.dart';
import '../../../core/widgets/host_ended_room_screen.dart';
import '../../../core/widgets/live_gift_animation_overlay.dart';
import '../../../core/widgets/cached_image_loader.dart';
import '../../../core/widgets/safety_report_sheet.dart';
import '../../../services/livekit_service.dart';
import '../widgets/room_seat_widget.dart';
import '../widgets/seat_requests_sheet.dart';
import '../../chat/widgets/gift_picker_modal.dart';
import '../../games/widgets/live_room_game_sheet.dart';
import '../../auth/services/auth_api_service.dart';
import '../../profile/services/level_bases_api_service.dart';
import '../../wallet/screens/wallet_screen.dart';

class VoicePartyRoomScreen extends StatefulWidget {
  final GroupPartyRoom room;
  final Future<Map<String, dynamic>>? pendingCreateFuture;

  const VoicePartyRoomScreen({
    super.key,
    required this.room,
    this.pendingCreateFuture,
  });

  @override
  State<VoicePartyRoomScreen> createState() => _VoicePartyRoomScreenState();
}

class _VoicePartyRoomScreenState extends State<VoicePartyRoomScreen>
    with TickerProviderStateMixin {
  final GlobalKey<State<LiveGiftAnimationOverlay>> _giftOverlayKey = GlobalKey();
  final LiveKitService _liveKitService = LiveKitService();
  Room? _room;
  EventsListener<RoomEvent>? _liveKitListener;

  late GroupPartyRoom _currentRoom;
  late List<RoomSeat> _seats;
  final List<PartyRoomMessage> _messages = [];
  final TextEditingController _chatController = TextEditingController();
  final ScrollController _scrollController = ScrollController();

  bool _isMyMicMuted = false;
  bool _amIOnSeat = false;
  int? _mySeatIndex;
  bool _isHost = false;
  String? _myUserId;
  String? _myUserName;
  String? _myUserAvatar;
  int _myLevel = 1;
  bool _hasRequestedSeat = false;
  int _pendingRequestsCount = 0;

  // Active Speaker & Top Gifter tracker
  String? _activeSpeakerName;
  String _topGifterName = 'Arif';
  bool _isFollowedHost = false;
  int _seatCount = 8; // Supports 8 (2x4) or 12 (3x4) seats

  // VIP Entry Banner state (assets/images/vip_entry_banner.png)
  String? _entryBannerName;
  String? _entryBannerAvatar;
  Timer? _entryBannerTimer;

  // Floating Gift Combo Banner state (e.g. Janisya Rose x3)
  String? _comboSenderName;
  String? _comboSenderAvatar;
  String? _comboGiftName;
  String? _comboGiftImage;
  int _comboCount = 0;
  DateTime? _lastComboTime;
  Timer? _comboBannerTimer;

  Timer? _pollingTimer;
  Timer? _billingTimer;
  int _lastPartyAjaxGiftId = 0;
  bool _partyAjaxPrimed = false;
  final Set<int> _playedPartyAjaxGiftIds = {};

  Future<void> _pollPartyAjax() async {
    if (!mounted) return;
    final data = await RealtimeAjaxService.pollPartySync(
      roomId: widget.room.id,
      hostId: widget.room.hostId,
      afterGiftId: _lastPartyAjaxGiftId,
    );
    if (!mounted || data == null) return;

    final latestId = int.tryParse('${data['latest_gift_id'] ?? 0}') ?? _lastPartyAjaxGiftId;
    final gifts = (data['gifts'] is List) ? (data['gifts'] as List) : const [];

    if (!_partyAjaxPrimed) {
      _partyAjaxPrimed = true;
      _lastPartyAjaxGiftId = latestId;
      for (final g in gifts) {
        if (g is Map) {
          final gid = int.tryParse('${g['id'] ?? 0}') ?? 0;
          if (gid > 0) _playedPartyAjaxGiftIds.add(gid);
        }
      }
    } else if (gifts.isNotEmpty) {
      _lastPartyAjaxGiftId = latestId;
      for (final raw in gifts) {
        if (raw is! Map) continue;
        final gid = int.tryParse('${raw['id'] ?? 0}') ?? 0;
        if (gid <= 0 || !_playedPartyAjaxGiftIds.add(gid)) continue;

        final senderIdStr = raw['sender_id']?.toString() ?? '';
        if (_myUserId != null && _myUserId!.isNotEmpty && senderIdStr == _myUserId) continue;

        final gName = raw['gift_name']?.toString() ?? 'Gift';
        final animUrl = (raw['animation_url']?.toString().isNotEmpty == true)
            ? raw['animation_url'].toString()
            : (raw['icon_url']?.toString() ?? '');
        final iconUrl = raw['icon_url']?.toString() ?? animUrl;
        final senderName = raw['sender_name']?.toString() ?? 'User';
        final senderAvatar = raw['sender_avatar']?.toString() ?? '';
        final qty = int.tryParse('${raw['quantity'] ?? 1}') ?? 1;
        final coins = int.tryParse('${raw['total_coins'] ?? 10}') ?? 10;

        final lowerAnim = animUrl.toLowerCase();
        final fmt = (lowerAnim.endsWith('.mp4') || lowerAnim.endsWith('.webm'))
            ? 'video'
            : (lowerAnim.endsWith('.svga')
                ? 'svga'
                : (lowerAnim.endsWith('.json') ? 'lottie' : 'image'));

        final event = LiveGiftEvent(
          streamId: widget.room.id,
          senderId: int.tryParse(senderIdStr) ?? 0,
          senderName: senderName,
          senderAvatar: senderAvatar,
          giftId: int.tryParse('${raw['gift_id'] ?? 0}') ?? 0,
          giftName: gName,
          iconUrl: iconUrl,
          fileUrl: animUrl,
          format: fmt,
          coinsSpent: coins,
          comboCount: qty,
        );
        (_giftOverlayKey.currentState as dynamic)?.playGift(event);
        _triggerGiftComboBanner(
          senderName: senderName,
          senderAvatar: senderAvatar,
          giftName: gName,
          giftImage: iconUrl,
          count: qty,
        );
        setState(() => _topGifterName = senderName);
        _addMessageSafely(PartyRoomMessage(
          id: DateTime.now().millisecondsSinceEpoch,
          roomId: widget.room.id,
          type: 'gift',
          message: '$senderName sent $gName ×$qty',
          senderName: senderName,
          senderAvatar: senderAvatar,
          createdAt: DateTime.now(),
        ));
      }
    }

    if (!_isHost && data['is_ended'] == true && mounted) {
      _roomClosedOrLeft = true;
      _pollingTimer?.cancel();
      PartyRoomApiService.removeCachedPartyRoom(widget.room.id);
      unawaited(_room?.disconnect() ?? Future.value());
      HostEndedRoomScreen.showAndRedirectHome(
        context,
        title: 'Party Room Ended',
        hostName: _currentRoom.hostName.isNotEmpty ? _currentRoom.hostName : 'Host',
        hostAvatar: _currentRoom.hostAvatar,
      );
    }
  }

  @override
  void initState() {
    super.initState();
    try {
      WakelockPlus.enable();
    } catch (_) {}
    _currentRoom = widget.room;
    _seatCount = widget.room.maxSeats >= 12 ? 12 : 8;
    _seats = List.from(widget.room.seats);

    // Ensure seats exist for 8 (2x4) or 12 (3x4) layout
    while (_seats.length < _seatCount) {
      _seats.add(RoomSeat(seatIndex: _seats.length));
    }

    // Ensure Host is on Seat 0 (Seat #1) with SVIP / Avatar Frame if equipped
    final liveUser = LiveSyncService.instance.latestUser;
    final savedUserSync = AuthApiService.getSavedUserSync();
    final hostSvipFrame = (liveUser?['svip_frame_url']?.toString().isNotEmpty == true)
        ? liveUser!['svip_frame_url'].toString()
        : ((savedUserSync?['svip_frame_url']?.toString().isNotEmpty == true)
            ? savedUserSync!['svip_frame_url'].toString()
            : ((savedUserSync?['avatar_frame_url']?.toString().isNotEmpty == true)
                ? savedUserSync!['avatar_frame_url'].toString()
                : null));
    final bool isMeHostInit = (savedUserSync?['id']?.toString() == widget.room.hostId);

    if (_seats.isNotEmpty && _seats[0].isEmpty) {
      _seats[0] = RoomSeat(
        seatIndex: 0,
        userId: widget.room.hostId,
        userName: widget.room.hostName.isNotEmpty ? widget.room.hostName : 'Host',
        userAvatar: widget.room.hostAvatar,
        frameSvgUrl: isMeHostInit ? (hostSvipFrame ?? LevelBasesApiService.getFrameUrlForLevel(_myLevel)) : null,
        isHost: true,
        status: 'occupied',
        role: 'host',
      );
    } else if (_seats.isNotEmpty && isMeHostInit && hostSvipFrame != null && hostSvipFrame.isNotEmpty) {
      final s0 = _seats[0];
      _seats[0] = RoomSeat(
        seatIndex: s0.seatIndex,
        userId: s0.userId,
        accountId: s0.accountId,
        userName: s0.userName,
        userAvatar: s0.userAvatar,
        frameSvgUrl: hostSvipFrame,
        isHost: true,
        isMuted: s0.isMuted,
        isVideoMuted: s0.isVideoMuted,
        isSpeaking: s0.isSpeaking,
        level: s0.level,
        isVerified: s0.isVerified,
        coinsReceived: s0.coinsReceived,
        status: s0.status,
        role: s0.role,
      );
    }


    _initUserData();
    if (widget.pendingCreateFuture != null) {
      // Background AJAX creation — seamlessly binds real server room ID without blocking UI!
      widget.pendingCreateFuture!.then((res) {
        if (!mounted || _roomClosedOrLeft) {
          if (res['success'] == true && res['room'] is GroupPartyRoom) {
            final created = res['room'] as GroupPartyRoom;
            PartyRoomApiService.removeCachedPartyRoom(created.id);
            unawaited(PartyRoomApiService.endRoom(created.id));
          }
          return;
        }
        if (res['success'] == true && res['room'] is GroupPartyRoom) {
          final created = res['room'] as GroupPartyRoom;
          setState(() {
            _currentRoom = created;
          });
          _joinRoomOnServer();
          _loadMessages();
        }
      }).catchError((_) {});
    } else {
      _joinRoomOnServer();
      _loadMessages();
    }
    _checkPendingRequests();

    // 1. Subscribe to Live Gifts & Reverb WebSockets
    LiveGiftReverbService().subscribeToLiveRoom(
      streamId: widget.room.id,
      onGiftReceived: (giftEvent) {
        if (mounted) {
          (_giftOverlayKey.currentState as dynamic)?.playGift(giftEvent);
          _triggerGiftComboBanner(
            senderName: giftEvent.senderName,
            senderAvatar: giftEvent.senderAvatar,
            giftName: giftEvent.giftName,
            giftImage: giftEvent.iconUrl,
            count: 1,
          );
          setState(() {
            _topGifterName = giftEvent.senderName;
          });
          _addMessageSafely(PartyRoomMessage(
            id: DateTime.now().millisecondsSinceEpoch,
            roomId: widget.room.id,
            type: 'gift',
            message: '${giftEvent.senderName} sent ${giftEvent.giftName} ×1',
            senderName: giftEvent.senderName,
            senderAvatar: giftEvent.senderAvatar,
            createdAt: DateTime.now(),
          ));
        }
      },
      onMessageReceived: (message) {
        _addMessageSafely(message);
      },
      onSeatUpdated: (seatData) {
        if (mounted) {
          _handleReverbSeatUpdate(seatData);
        }
      },
      onSeatRequested: (reqData) {
        if (mounted && _isHost) {
          _handleIncomingSeatRequest(reqData);
        }
      },
    );

    // 2. Real-time AJAX poll every 2 seconds (gifts, seats, room status, requests)
    _pollPartyAjax();
    _pollingTimer = Timer.periodic(const Duration(seconds: 2), (_) {
      _refreshRoomState();
      _pollPartyAjax();
      if (_isHost) _checkPendingRequests();
    });

    // 3. 50/50 Minute Billing Timer (Every 60 seconds)
    _billingTimer = Timer.periodic(const Duration(seconds: 60), (_) {
      _runMinuteBilling();
    });
  }

  void _addMessageSafely(PartyRoomMessage newMessage) {
    if (!mounted) return;
    final isExist = _messages.any((msg) =>
        msg.id == newMessage.id ||
        (msg.message == newMessage.message &&
            msg.senderName == newMessage.senderName &&
            DateTime.now().difference(msg.createdAt).inSeconds.abs() < 3));

    if (!isExist) {
      setState(() {
        _messages.add(newMessage);
      });
      _scrollChatToBottom();
    }
  }

  void _handleIncomingSeatRequest(Map<String, dynamic> reqData) {
    _checkPendingRequests();
    if (!mounted || !_isHost) return;

    final reqId = reqData['request_id'] ?? reqData['id'] ?? reqData['invitation_id'];
    final uName = reqData['user_name'] ?? reqData['name'] ?? (reqData['user'] is Map ? (reqData['user']['display_name'] ?? reqData['user']['name']) : 'একজন দর্শক');
    final sIdx = reqData['seat_index'] ?? 2;

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF131A26),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text('সিট রিকোয়েস্ট 🎙️', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 16)),
        content: Text('$uName সিট $sIdx-এ বসতে চান।', style: const TextStyle(color: Colors.white70, fontSize: 13)),
        actions: [
          TextButton(
            onPressed: () async {
              Navigator.pop(ctx);
              if (reqId != null) {
                await PartyRoomApiService.respondSeatRequest(widget.room.id, reqId, action: 'reject');
                _checkPendingRequests();
              }
            },
            child: const Text('Reject', style: TextStyle(color: Colors.redAccent)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF10B981),
              shape: const StadiumBorder(),
            ),
            onPressed: () async {
              Navigator.pop(ctx);
              if (reqId != null) {
                final res = await PartyRoomApiService.respondSeatRequest(widget.room.id, reqId, action: 'accept');
                if (res['success'] == true) {
                  _refreshRoomState();
                  if (mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text('$uName-এর রিকোয়েস্ট গ্রহণ করা হয়েছে')),
                    );
                  }
                }
                _checkPendingRequests();
              }
            },
            child: const Text('Accept', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
  }

  Future<void> _initUserData() async {
    final user = await AuthApiService.getSavedUser();
    if (user != null && mounted) {
      final uid = user['id']?.toString() ?? '';
      setState(() {
        _myUserId = uid;
        _myUserName = user['name']?.toString() ?? user['nickname']?.toString() ?? 'You';
        _myUserAvatar = user['avatar_url']?.toString() ?? user['avatar']?.toString() ?? '';
        _myLevel = user['level'] is int ? user['level'] as int : (int.tryParse(user['level']?.toString() ?? '1') ?? 1);
        _isHost = (_currentRoom.hostId == uid) ||
            (_currentRoom.seats.isNotEmpty && _currentRoom.seats.first.userId == uid);

        // Check if user is currently seated
        final mySeat = _seats.indexWhere((s) => s.userId == uid);
        if (mySeat != -1) {
          _amIOnSeat = true;
          _mySeatIndex = mySeat;
        } else if (_isHost) {
          _amIOnSeat = true;
          _mySeatIndex = 0;
        }
      });
    }
    _initLiveKitAudio();
  }

  Future<void> _initLiveKitAudio() async {
    try {
      await Permission.microphone.request();

      // Ensure audio outputs through phone loudspeaker
      try {
        await AudioManager.instance.setSpeakerOutputPreferred(true);
      } catch (e) {
        debugPrint('[VoiceParty] Speakerphone error: $e');
      }

      final isSpeaker = _amIOnSeat || _isHost;
      String token = _currentRoom.rtc?.livekitToken ??
          _currentRoom.rtc?.token ??
          widget.room.rtc?.livekitToken ??
          widget.room.rtc?.token ??
          '';
      String livekitUrl = _currentRoom.rtc?.livekitUrl ??
          widget.room.rtc?.livekitUrl ??
          'wss://chinchins.live/livekit';

      if (token.isEmpty) {
        final fresh = await PartyRoomApiService.getPartyRoomDetails(widget.room.id);
        if (fresh != null) {
          if (mounted) setState(() => _currentRoom = fresh);
          token = fresh.rtc?.livekitToken ?? fresh.rtc?.token ?? '';
          livekitUrl = fresh.rtc?.livekitUrl ?? livekitUrl;
        }
      }

      _room = await _liveKitService.connectToRoom(
        token: token.isNotEmpty ? token : 'party_voice_${widget.room.id}',
        isHost: isSpeaker,
        isAudioOnly: true,
        customServerUrl: livekitUrl,
      );

      if (_room != null && mounted) {
        _liveKitListener = _room!.createListener();
        _liveKitListener!
          ..on<ParticipantConnectedEvent>((_) {
            if (mounted) setState(() {});
          })
          ..on<ParticipantDisconnectedEvent>((_) {
            if (mounted) setState(() {});
          })
          ..on<TrackMutedEvent>((_) {
            if (mounted) setState(() {});
          })
          ..on<TrackUnmutedEvent>((_) {
            if (mounted) setState(() {});
          })
          ..on<ActiveSpeakersChangedEvent>((event) {
            if (mounted) _handleLiveKitSpeakers(event.speakers);
          });

        // Default mic unmuted when seated/host
        if (isSpeaker) {
          await _room!.localParticipant?.setMicrophoneEnabled(true);
          setState(() => _isMyMicMuted = false);
        }

        try {
          await AudioManager.instance.setSpeakerOutputPreferred(true);
        } catch (_) {}

        if (mounted) {
          setState(() {});
        }
      }
    } catch (e) {
      debugPrint('[VoiceParty] LiveKit connect error: $e');
    }
  }

  void _handleLiveKitSpeakers(List<Participant> speakers) {
    final speakingIdentities = speakers.map((p) => p.identity).toSet();
    bool changed = false;
    final updatedSeats = List<RoomSeat>.from(_seats);
    String? currentSpeaker;

    for (int i = 0; i < updatedSeats.length; i++) {
      final seat = updatedSeats[i];
      if (seat.isEmpty) continue;

      final isUserSpeaking = speakingIdentities.contains(seat.userId) ||
          speakingIdentities.contains(seat.accountId) ||
          speakingIdentities.contains(seat.userName) ||
          (seat.userId == _myUserId && _room?.localParticipant?.isSpeaking == true);

      if (isUserSpeaking && currentSpeaker == null) {
        currentSpeaker = seat.userName;
      }

      if (seat.isSpeaking != isUserSpeaking) {
        updatedSeats[i] = seat.copyWith(isSpeaking: isUserSpeaking);
        changed = true;
      }
    }

    if (changed && mounted) {
      setState(() {
        _seats = updatedSeats;
        _activeSpeakerName = currentSpeaker;
      });

      if (_amIOnSeat) {
        final myIsSpeaking = _room?.localParticipant?.isSpeaking == true;
        PartyRoomApiService.notifySpeakingState(widget.room.id, isSpeaking: myIsSpeaking);
      }
    }
  }

  void _handleReverbSeatUpdate(Map<String, dynamic> data) {
    final rawIdx = data['seat_index'] != null ? int.tryParse(data['seat_index'].toString()) : null;
    int seatIdx = 0;
    if (rawIdx != null) {
      seatIdx = rawIdx > 0 ? (rawIdx - 1) : rawIdx;
    }
    if (seatIdx < 0 || seatIdx >= _seats.length) return;

    final userData = data['user'] is Map<String, dynamic>
        ? data['user'] as Map<String, dynamic>
        : (data['user_profile'] is Map<String, dynamic> ? data['user_profile'] as Map<String, dynamic> : null);

    final userId = data['user_id']?.toString() ?? userData?['id']?.toString();
    final userName = userData?['name']?.toString() ?? userData?['nickname']?.toString() ?? data['user_name']?.toString();
    final userAvatar = userData?['avatar_url']?.toString() ?? userData?['avatar']?.toString() ?? data['avatar_url']?.toString();
    final isSpeaking = data['is_speaking'] == true;
    final isMuted = data['is_muted'] == true;
    final isKicked = data['action'] == 'kicked' || data['status'] == 'empty' || (userId == null || userId == '0' || userId.isEmpty);

    setState(() {
      if (isKicked) {
        _seats[seatIdx] = RoomSeat(seatIndex: seatIdx);
        if (userId == _myUserId) {
          _amIOnSeat = false;
          _mySeatIndex = null;
          _room?.localParticipant?.setMicrophoneEnabled(false);
        }
      } else {
        _seats[seatIdx] = _seats[seatIdx].copyWith(
          userId: userId,
          userName: userName ?? _seats[seatIdx].userName,
          userAvatar: userAvatar ?? _seats[seatIdx].userAvatar,
          isSpeaking: isSpeaking,
          isMuted: isMuted,
          status: 'occupied',
          role: seatIdx == 0 ? 'host' : 'guest',
        );
        if (userId == _myUserId) {
          _amIOnSeat = true;
          _mySeatIndex = seatIdx;
          _room?.localParticipant?.setMicrophoneEnabled(!isMuted);
        }
      }
    });
  }

  Future<void> _joinRoomOnServer() async {
    if (_currentRoom.id.startsWith('temp_')) return;
    await PartyRoomApiService.joinRoom(_currentRoom.id);
  }

  Future<void> _checkPendingRequests() async {
    if (!_isHost) return;
    final requests = await PartyRoomApiService.getSeatRequests(widget.room.id);
    if (mounted) {
      setState(() {
        _pendingRequestsCount = requests.length;
      });
    }
  }

  Future<void> _loadMessages() async {
    if (_currentRoom.id.startsWith('temp_')) return;
    final msgs = await PartyRoomApiService.getMessages(_currentRoom.id);
    if (mounted && msgs.isNotEmpty) {
      setState(() {
        _messages.clear();
        _messages.addAll(msgs);
      });
      _scrollChatToBottom();
    } else if (mounted && _messages.isEmpty) {
      setState(() {
        _messages.add(PartyRoomMessage(
          id: 1,
          roomId: widget.room.id,
          type: 'system',
          message: widget.room.announcement ?? '📢 লাইভ ভয়েস রুমে স্বাগতম! সবার সাথে আনন্দের সাথে আড্ডা দিন ✨',
          createdAt: DateTime.now(),
        ));
      });
    }
  }

  Future<void> _refreshRoomState() async {
    if (_currentRoom.id.startsWith('temp_')) return;
    final updated = await PartyRoomApiService.getPartyRoomDetails(_currentRoom.id);
    if (updated != null && mounted) {
      final liveUser = LiveSyncService.instance.latestUser;
      final savedUserSync = AuthApiService.getSavedUserSync();
      final myFrame = (liveUser?['svip_frame_url']?.toString().isNotEmpty == true)
          ? liveUser!['svip_frame_url'].toString()
          : ((savedUserSync?['svip_frame_url']?.toString().isNotEmpty == true)
              ? savedUserSync!['svip_frame_url'].toString()
              : savedUserSync?['avatar_frame_url']?.toString());
      setState(() {
        _currentRoom = updated;
        _seats = List.from(updated.seats);
        while (_seats.length < 8) {
          _seats.add(RoomSeat(seatIndex: _seats.length));
        }
        if (_isHost && _seats.isNotEmpty && myFrame != null && myFrame.isNotEmpty) {
          final s0 = _seats[0];
          _seats[0] = RoomSeat(
            seatIndex: s0.seatIndex,
            userId: s0.userId ?? _currentRoom.hostId,
            accountId: s0.accountId,
            userName: s0.userName ?? _currentRoom.hostName,
            userAvatar: s0.userAvatar ?? _currentRoom.hostAvatar,
            frameSvgUrl: myFrame,
            isHost: true,
            isMuted: s0.isMuted,
            isVideoMuted: s0.isVideoMuted,
            isSpeaking: s0.isSpeaking,
            level: s0.level,
            isVerified: s0.isVerified,
            coinsReceived: s0.coinsReceived,
            status: 'occupied',
            role: 'host',
          );
        }

        if (_seats.isNotEmpty && _seats[0].isEmpty) {
          _seats[0] = RoomSeat(
            seatIndex: 0,
            userId: _currentRoom.hostId,
            userName: _currentRoom.hostName,
            userAvatar: _currentRoom.hostAvatar,
            isHost: true,
            status: 'occupied',
            role: 'host',
          );
        }

        if (_myUserId != null) {
          final mySeat = _seats.indexWhere((s) => s.userId == _myUserId);
          if (mySeat != -1) {
            _amIOnSeat = true;
            _mySeatIndex = mySeat;
          } else if (!_isHost) {
            _amIOnSeat = false;
            _mySeatIndex = null;
          }
        }
      });
    }
  }

  Future<void> _runMinuteBilling() async {
    if (_amIOnSeat && !_isHost) {
      final res = await PartyRoomApiService.deductInterval(widget.room.id, minutes: 1);
      if (res['insufficient_balance'] == true || res['evicted_from_seat'] == true) {
        if (mounted) {
          await _room?.localParticipant?.setMicrophoneEnabled(false);

          setState(() {
            if (_mySeatIndex != null && _mySeatIndex! < _seats.length) {
              _seats[_mySeatIndex!] = RoomSeat(seatIndex: _mySeatIndex!);
            }
            _amIOnSeat = false;
            _mySeatIndex = null;
            _messages.add(PartyRoomMessage(
              id: DateTime.now().millisecondsSinceEpoch,
              roomId: widget.room.id,
              type: 'system',
              message: '⚠️ কয়েন ব্যালেন্স শেষ হওয়ায় আপনাকে স্পিকার স্টেজ থেকে অডিয়েন্সে সরানো হয়েছে।',
              createdAt: DateTime.now(),
            ));
          });
          _scrollChatToBottom();

          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: const Text('কয়েন শেষ! কথা বলতে রিচার্জ করুন।'),
              backgroundColor: const Color(0xFFFF1744),
              action: SnackBarAction(
                label: 'Recharge',
                textColor: Colors.white,
                onPressed: () => Navigator.push(
                  context,
                  MaterialPageRoute(builder: (context) => const WalletScreen()),
                ),
              ),
            ),
          );
        }
      }
    }
  }

  @override
  void dispose() {
    try {
      ScaffoldMessenger.of(context).hideCurrentSnackBar();
    } catch (_) {}
    try {
      WakelockPlus.disable();
    } catch (_) {}
    LiveGiftReverbService().unsubscribeFromLiveRoom(widget.room.id);
    SignalingService().leavePartyRoom(widget.room.id);
    _pollingTimer?.cancel();
    _pollingTimer = null;
    _billingTimer?.cancel();
    _billingTimer = null;
    _entryBannerTimer?.cancel();
    _comboBannerTimer?.cancel();
    _chatController.dispose();
    _scrollController.dispose();

    _liveKitListener?.dispose();
    _liveKitService.disconnect();
    _room?.disconnect();
    _room?.dispose();

    if (!_roomClosedOrLeft) {
      _roomClosedOrLeft = true;
      if (_isHost) {
        PartyRoomApiService.endRoom(widget.room.id);
      } else {
        PartyRoomApiService.leaveRoom(widget.room.id);
      }
    }

    super.dispose();
  }

  void _scrollChatToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollController.hasClients) {
        _scrollController.animateTo(
          _scrollController.position.maxScrollExtent + 60,
          duration: const Duration(milliseconds: 250),
          curve: Curves.easeOut,
        );
      }
    });
  }

  Future<void> _sendChatMessage() async {
    final text = _chatController.text.trim();
    if (text.isEmpty) return;

    _chatController.clear();

    // Optimistically add message locally immediately
    final localMsg = PartyRoomMessage(
      id: DateTime.now().millisecondsSinceEpoch,
      roomId: widget.room.id,
      type: 'text',
      message: text,
      senderName: _myUserName ?? 'You',
      senderAvatar: _myUserAvatar,
      senderLevel: _myLevel,
      senderIsVerified: true,
      reactions: const {},
      createdAt: DateTime.now(),
    );

    _addMessageSafely(localMsg);

    await PartyRoomApiService.sendMessage(widget.room.id, message: text);
  }

  void _toggleReaction(int msgIndex, String emoji) {
    setState(() {
      final msg = _messages[msgIndex];
      final currentMap = Map<String, int>.from(msg.reactions);
      final count = currentMap[emoji] ?? 0;
      currentMap[emoji] = count + 1;
      _messages[msgIndex] = msg.copyWith(reactions: currentMap);
    });
  }

  Future<void> _showReactionPicker(int msgIndex) async {
    final adminReactions = await PlatformEngagementApiService.getReactions();
    if (!mounted) return;

    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF131A26),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
        child: adminReactions.isNotEmpty
            ? Wrap(
                spacing: 12,
                runSpacing: 12,
                alignment: WrapAlignment.center,
                children: adminReactions.map((r) {
                  final imgUrl = (r['image_url'] ?? '').toString();
                  final label = (r['title'] ?? '🔥').toString();
                  return InkWell(
                    onTap: () {
                      Navigator.pop(ctx);
                      _toggleReaction(msgIndex, label);
                    },
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 48,
                          height: 48,
                          padding: const EdgeInsets.all(6),
                          decoration: BoxDecoration(
                            color: const Color(0xFF1E293B),
                            shape: BoxShape.circle,
                            border: Border.all(color: const Color(0xFF334155)),
                          ),
                          child: imgUrl.isNotEmpty
                              ? ClipOval(
                                  child: CachedNetworkImage(
                                    imageUrl: imgUrl,
                                    fit: BoxFit.cover,
                                    errorWidget: (_, __, ___) => Center(child: Text(label, style: const TextStyle(fontSize: 18))),
                                  ),
                                )
                              : Center(child: Text(label, style: const TextStyle(fontSize: 20))),
                        ),
                        const SizedBox(height: 4),
                        Text(label, style: const TextStyle(color: Colors.white70, fontSize: 10)),
                      ],
                    ),
                  );
                }).toList(),
              )
            : Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: ['💜', '😂', '🔥', '❤️', '👏', '🎉'].map((emoji) {
                  return InkWell(
                    onTap: () {
                      Navigator.pop(ctx);
                      _toggleReaction(msgIndex, emoji);
                    },
                    child: Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: const Color(0xFF1E293B),
                        shape: BoxShape.circle,
                        border: Border.all(color: const Color(0xFF334155)),
                      ),
                      child: Text(emoji, style: const TextStyle(fontSize: 24)),
                    ),
                  );
                }).toList(),
              ),
      ),
    );
  }

  void _handleSeatTap(int index) async {
    final seat = _seats[index];

    if (seat.isEmpty) {
      // Direct Take Seat or Request
      final res = await PartyRoomApiService.takeSeat(widget.room.id, seatIndex: index + 1);
      if (mounted) {
        if (res['success'] == true) {
          await _room?.localParticipant?.setMicrophoneEnabled(true);

          setState(() {
            if (_mySeatIndex != null && _mySeatIndex! < _seats.length) {
              _seats[_mySeatIndex!] = RoomSeat(seatIndex: _mySeatIndex!);
            }
            _seats[index] = RoomSeat(
              seatIndex: index,
              userId: _myUserId ?? '1',
              userName: _myUserName ?? 'You',
              userAvatar: _myUserAvatar,
              frameSvgUrl: (LiveSyncService.instance.latestUser?['svip_frame_url']?.toString().isNotEmpty == true)
                  ? LiveSyncService.instance.latestUser!['svip_frame_url'].toString()
                  : ((AuthApiService.getSavedUserSync()?['svip_frame_url']?.toString().isNotEmpty == true)
                      ? AuthApiService.getSavedUserSync()!['svip_frame_url'].toString()
                      : LevelBasesApiService.getFrameUrlForLevel(_myLevel)),
              isSpeaking: false,
              isMuted: false,
              status: 'occupied',
              role: index == 0 ? 'host' : 'guest',
            );
            _amIOnSeat = true;
            _isMyMicMuted = false;
            _mySeatIndex = index;
            _messages.add(PartyRoomMessage(
              id: DateTime.now().millisecondsSinceEpoch,
              roomId: widget.room.id,
              type: 'system',
              message: '🎤 You joined Seat ${index + 1}!',
              createdAt: DateTime.now(),
            ));
          });
          _scrollChatToBottom();
        } else {
          _requestToSpeak(seatIndex: index + 1);
        }
      }
    } else {
      _showUserSeatOptions(seat);
    }
  }

  void _requestToSpeak({int? seatIndex}) async {
    if (_hasRequestedSeat) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('আপনার রিকোয়েস্ট ইতিমধ্যে পাঠানো হয়েছে')),
      );
      return;
    }

    final res = await PartyRoomApiService.requestSeat(widget.room.id, seatIndex: seatIndex);
    if (mounted) {
      setState(() => _hasRequestedSeat = true);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(res['message'] ?? 'হোস্টের কাছে কথা বলার রিকোয়েস্ট পাঠানো হয়েছে!'),
          backgroundColor: const Color(0xFF00E5FF),
        ),
      );
    }
  }

  void _showUserSeatOptions(RoomSeat seat) {
    final isSelf = seat.userId == _myUserId;

    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF131A26),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (context) => Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            CircleAvatar(
              radius: 32,
              backgroundColor: const Color(0xFF1E293B),
              child: ClipOval(
                child: (seat.userAvatar != null && seat.userAvatar!.isNotEmpty)
                    ? CachedImageLoader(imageUrl: seat.userAvatar!, fit: BoxFit.cover)
                    : Text(
                        (seat.userName?.isNotEmpty == true) ? seat.userName![0].toUpperCase() : 'U',
                        style: const TextStyle(color: Colors.white, fontSize: 24, fontWeight: FontWeight.bold),
                      ),
              ),
            ),
            const SizedBox(height: 10),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  seat.userName ?? 'Guest',
                  style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold),
                ),
                if (seat.isVerified) ...[
                  const SizedBox(width: 4),
                  const Icon(Icons.verified_rounded, color: Color(0xFF00E5FF), size: 16),
                ],
              ],
            ),
            const SizedBox(height: 4),
            Text(
              'Seat ${seat.seatIndex + 1} ${seat.isHost ? "• Host 👑" : "• Speaker 🎙️"}',
              style: const TextStyle(color: Color(0xFFFFD700), fontSize: 13, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 20),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                _buildActionChip(Icons.card_giftcard_rounded, 'Send Gift', () {
                  Navigator.pop(context);
                  _openGiftPicker(seat.userId ?? widget.room.hostId);
                }),
                if (isSelf)
                  _buildActionChip(Icons.logout_rounded, 'Leave Seat', () async {
                    Navigator.pop(context);
                    await PartyRoomApiService.leaveSeat(widget.room.id);
                    await _room?.localParticipant?.setMicrophoneEnabled(false);

                    if (mounted) {
                      setState(() {
                        _seats[seat.seatIndex] = RoomSeat(seatIndex: seat.seatIndex);
                        _amIOnSeat = false;
                        _mySeatIndex = null;
                        _messages.add(PartyRoomMessage(
                          id: DateTime.now().millisecondsSinceEpoch,
                          roomId: widget.room.id,
                          type: 'system',
                          message: '👋 You stepped down from Seat ${seat.seatIndex + 1}',
                          createdAt: DateTime.now(),
                        ));
                      });
                      _scrollChatToBottom();
                    }
                  })
                else if (_isHost)
                  _buildActionChip(Icons.person_remove_rounded, 'Kick Seat', () async {
                    Navigator.pop(context);
                    await PartyRoomApiService.kickSeat(widget.room.id, seatIndex: seat.seatIndex + 1, userId: seat.userId);
                    if (mounted) {
                      setState(() {
                        _seats[seat.seatIndex] = RoomSeat(seatIndex: seat.seatIndex);
                        _messages.add(PartyRoomMessage(
                          id: DateTime.now().millisecondsSinceEpoch,
                          roomId: widget.room.id,
                          type: 'system',
                          message: '🚫 Host removed ${seat.userName} from Seat ${seat.seatIndex + 1}',
                          createdAt: DateTime.now(),
                        ));
                      });
                      _scrollChatToBottom();
                    }
                  }),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildActionChip(IconData icon, String label, VoidCallback onTap) {
    return GestureDetector(
      onTap: onTap,
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: const Color(0xFF1E293B),
              shape: BoxShape.circle,
              border: Border.all(color: const Color(0xFF334155)),
            ),
            child: Icon(icon, color: Colors.white, size: 22),
          ),
          const SizedBox(height: 6),
          Text(label, style: const TextStyle(color: Colors.white70, fontSize: 11)),
        ],
      ),
    );
  }

  void _openGuestRequestsModal() {
    SeatRequestsBottomSheet.show(
      context,
      roomId: widget.room.id,
      onResponded: (req, accepted) {
        if (accepted) {
          _refreshRoomState();
        }
        _checkPendingRequests();
      },
    );
  }

  void _triggerVipEntryBanner(String name, String? avatar) {
    _entryBannerTimer?.cancel();
    if (!mounted) return;
    setState(() {
      _entryBannerName = name;
      _entryBannerAvatar = avatar;
    });
    _entryBannerTimer = Timer(const Duration(seconds: 4), () {
      if (mounted) {
        setState(() {
          _entryBannerName = null;
          _entryBannerAvatar = null;
        });
      }
    });
  }

  void _triggerGiftComboBanner({
    required String senderName,
    String? senderAvatar,
    required String giftName,
    String? giftImage,
    int count = 1,
  }) {
    _comboBannerTimer?.cancel();
    if (!mounted) return;
    final now = DateTime.now();
    final isSameCombo = _comboSenderName == senderName &&
        _comboGiftName == giftName &&
        _lastComboTime != null &&
        now.difference(_lastComboTime!).inSeconds < 7;

    setState(() {
      _comboSenderName = senderName;
      _comboSenderAvatar = senderAvatar;
      _comboGiftName = giftName;
      _comboGiftImage = giftImage;
      _comboCount = isSameCombo ? (_comboCount + count) : count;
      _lastComboTime = now;
    });

    _comboBannerTimer = Timer(const Duration(seconds: 5), () {
      if (mounted) {
        setState(() {
          _comboSenderName = null;
          _comboCount = 0;
        });
      }
    });
  }

  void _setSeatCount(int newCount) {
    setState(() {
      _seatCount = newCount;
      while (_seats.length < _seatCount) {
        _seats.add(RoomSeat(seatIndex: _seats.length));
      }
    });
  }

  void _openGiftPicker([dynamic receiverId]) {
    final targetId = receiverId ?? widget.room.hostId;
    final seatedRecipients = _seats
        .where((s) => !s.isEmpty && s.userId != null && s.userId!.isNotEmpty)
        .map((s) => <String, dynamic>{
              'id': s.userId!,
              'seatNumber': s.seatIndex + 1,
              'name': s.userName ?? 'Seat ${s.seatIndex + 1}',
              'avatar': s.userAvatar ?? '',
            })
        .toList();

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => GiftPickerModal(
        streamId: widget.room.id,
        receiverId: targetId.toString(),
        roomRecipients: seatedRecipients,
        onMultiGiftSelected: (gift, receiverIds, quantity) async {
          final targets = receiverIds.isEmpty ? [targetId.toString()] : receiverIds;
          final messenger = ScaffoldMessenger.of(context);
          final giftId = gift.giftId > 0 ? gift.giftId : (int.tryParse(gift.id) ?? 1);

          for (final rid in targets) {
            final res = await PartyRoomApiService.sendGift(
              widget.room.id,
              giftId: giftId,
              receiverId: rid,
              count: quantity,
            );
            if (!mounted) return;
            if (res['insufficient_balance'] == true) {
              messenger.showSnackBar(
                SnackBar(
                  content: const Text('Insufficient gems balance! Please top up.'),
                  backgroundColor: const Color(0xFFFF1744),
                  action: SnackBarAction(
                    label: 'Recharge',
                    textColor: Colors.white,
                    onPressed: () {
                      if (mounted) {
                        Navigator.push(
                          context,
                          MaterialPageRoute(builder: (context) => const WalletScreen()),
                        );
                      }
                    },
                  ),
                ),
              );
              return;
            }
          }

          final targetLabel = targets.length > 1
              ? 'All (${targets.length})'
              : (_seats
                      .where((s) => s.userId == targets.first)
                      .map((s) => s.userName ?? 'Host')
                      .firstOrNull ??
                  'Host');

          final localEvent = LiveGiftEvent(
            streamId: widget.room.id,
            senderId: int.tryParse(_myUserId ?? '0') ?? 0,
            senderName: _myUserName ?? 'You',
            senderAvatar: _myUserAvatar ?? '',
            giftId: giftId,
            giftName: gift.name,
            iconUrl: gift.imageUrl,
            fileUrl: gift.animationUrl ?? gift.imageUrl,
            coinsSpent: gift.coins * quantity * targets.length,
            format: gift.animationType,
            displayType: 'fullscreen',
          );

          if (mounted) {
            (_giftOverlayKey.currentState as dynamic)?.playGift(localEvent);
            _triggerGiftComboBanner(
              senderName: _myUserName ?? 'You',
              senderAvatar: _myUserAvatar,
              giftName: gift.name,
              giftImage: gift.imageUrl,
              count: quantity * targets.length,
            );
            setState(() {
              _topGifterName = _myUserName ?? 'You';
              _messages.add(PartyRoomMessage(
                id: DateTime.now().millisecondsSinceEpoch,
                roomId: widget.room.id,
                type: 'gift',
                message: '${_myUserName ?? 'You'} sent ${gift.name} to $targetLabel ×$quantity',
                senderName: _myUserName ?? 'You',
                senderAvatar: _myUserAvatar,
                createdAt: DateTime.now(),
              ));
            });
            _scrollChatToBottom();
          }
        },
        onGiftSelected: (gift) async {
          final messenger = ScaffoldMessenger.of(context);
          final res = await PartyRoomApiService.sendGift(
            widget.room.id,
            giftId: gift.giftId > 0 ? gift.giftId : (int.tryParse(gift.id) ?? 1),
            receiverId: targetId,
            count: 1,
          );

          if (!mounted) return;
          if (res['insufficient_balance'] == true) {
            messenger.showSnackBar(
              SnackBar(
                content: const Text('Insufficient gems balance! Please top up.'),
                backgroundColor: const Color(0xFFFF1744),
                action: SnackBarAction(
                  label: 'Recharge',
                  textColor: Colors.white,
                  onPressed: () {
                    if (mounted) {
                      Navigator.push(
                        context,
                        MaterialPageRoute(builder: (context) => const WalletScreen()),
                      );
                    }
                  },
                ),
              ),
            );
            return;
          }

          final localEvent = LiveGiftEvent(
            streamId: widget.room.id,
            senderId: int.tryParse(_myUserId ?? '0') ?? 0,
            senderName: _myUserName ?? 'You',
            senderAvatar: _myUserAvatar ?? '',
            giftId: gift.giftId > 0 ? gift.giftId : (int.tryParse(gift.id) ?? 1),
            giftName: gift.name,
            iconUrl: gift.imageUrl,
            fileUrl: gift.animationUrl ?? gift.imageUrl,
            coinsSpent: gift.coins,
            format: gift.animationType,
            displayType: 'fullscreen',
          );

          if (mounted) {
            (_giftOverlayKey.currentState as dynamic)?.playGift(localEvent);
            _triggerGiftComboBanner(
              senderName: _myUserName ?? 'You',
              senderAvatar: _myUserAvatar,
              giftName: gift.name,
              giftImage: gift.imageUrl,
              count: 1,
            );
            setState(() {
              _topGifterName = _myUserName ?? 'You';
              _messages.add(PartyRoomMessage(
                id: DateTime.now().millisecondsSinceEpoch,
                roomId: widget.room.id,
                type: 'gift',
                message: '${_myUserName ?? 'You'} sent ${gift.name} ×1',
                senderName: _myUserName ?? 'You',
                senderAvatar: _myUserAvatar,
                createdAt: DateTime.now(),
              ));
            });
            _scrollChatToBottom();
          }
        },
      ),
    );
  }

  void _toggleMic() async {
    final nextState = !_isMyMicMuted;
    setState(() {
      _isMyMicMuted = nextState;
      if (_mySeatIndex != null && _mySeatIndex! < _seats.length) {
        _seats[_mySeatIndex!] = _seats[_mySeatIndex!].copyWith(isMuted: nextState);
      }
    });
    await _room?.localParticipant?.setMicrophoneEnabled(!nextState);
    await PartyRoomApiService.toggleMic(widget.room.id, isMuted: nextState);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF0D0818),
      body: Stack(
        children: [
          // 1. Deep Stage Spotlight Gradient Background
          Positioned.fill(
            child: Container(
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  colors: [
                    Color(0xFF0C0716),
                    Color(0xFF1F1233),
                    Color(0xFF2B213A),
                    Color(0xFF1C1726),
                  ],
                  stops: [0.0, 0.35, 0.72, 1.0],
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                ),
              ),
            ),
          ),

          // Subtle Stage Spotlight Cone Glow at Top
          Positioned(
            top: -40,
            left: 0,
            right: 0,
            height: 260,
            child: IgnorePointer(
              child: Container(
                decoration: BoxDecoration(
                  gradient: RadialGradient(
                    center: const Alignment(0.15, -0.8),
                    radius: 1.1,
                    colors: [
                      const Color(0xFF6366F1).withValues(alpha: 0.22),
                      const Color(0xFFA855F7).withValues(alpha: 0.08),
                      Colors.transparent,
                    ],
                  ),
                ),
              ),
            ),
          ),

          // 2. Main Responsive Column
          SafeArea(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // TOP APP BAR (Host pill + ID + Follow +, Stats, Viewers, Close X)
                _buildTopAppBar(),

                // VOICE SERVICE STATUS PILL (speaking / listening)
                _buildVoiceServicePill(),

                // 8-SEAT (2x4) or 12-SEAT (3x4) STAGE GRID
                _buildVoiceStageGrid(),

                // VIP ENTRY BANNER (assets/images/vip_entry_banner.png)
                if (_entryBannerName != null) _buildVipEntryBanner(),

                // FLOATING GIFT COMBO BANNER (e.g. Janisya Rose x3)
                if (_comboSenderName != null && _comboCount > 0) _buildGiftComboBanner(),

                // UNLIMITED REAL-TIME LIVE CHAT STREAM
                Expanded(
                  child: _buildLiveChatList(),
                ),

                // BOTTOM ACTION BAR (Say Hi..., Mic, Emoji, Gift, Games, More)
                _buildBottomActionBar(),
              ],
            ),
          ),

          // Real-Time Live Gift Animation & Sender VIP Banner Overlay
          LiveGiftAnimationOverlay(key: _giftOverlayKey),
        ],
      ),
    );
  }

  /// 1. Top Bar Widget (Matching Voice Room reference UI)
  Widget _buildTopAppBar() {
    final roomHostAvatar = _currentRoom.hostAvatar.isNotEmpty ? _currentRoom.hostAvatar : widget.room.hostAvatar;
    final roomTitle = _currentRoom.title.isNotEmpty
        ? _currentRoom.title
        : (_currentRoom.hostName.isNotEmpty ? _currentRoom.hostName : 'Welcome');
    final roomIdStr = _currentRoom.roomId.isNotEmpty ? _currentRoom.roomId : _currentRoom.id;
    final activeAudienceCount = _currentRoom.audienceCount;

    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 6, 12, 4),
      child: Row(
        children: [
          // Host / Room Pill
          Container(
            constraints: const BoxConstraints(maxWidth: 215),
            padding: const EdgeInsets.fromLTRB(4, 4, 6, 4),
            decoration: BoxDecoration(
              color: Colors.black.withValues(alpha: 0.38),
              borderRadius: BorderRadius.circular(24),
              border: Border.all(color: Colors.white.withValues(alpha: 0.12)),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                // Rounded-square Host Avatar
                ClipRRect(
                  borderRadius: BorderRadius.circular(10),
                  child: Container(
                    width: 34,
                    height: 34,
                    color: const Color(0xFF1E293B),
                    child: roomHostAvatar.isNotEmpty
                        ? CachedImageLoader(imageUrl: roomHostAvatar, fit: BoxFit.cover)
                        : Center(
                            child: Text(
                              roomTitle.isNotEmpty ? roomTitle[0].toUpperCase() : 'H',
                              style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 14),
                            ),
                          ),
                  ),
                ),
                const SizedBox(width: 8),
                Flexible(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        roomTitle,
                        style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 13),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      Text(
                        'ID : $roomIdStr',
                        style: const TextStyle(color: Colors.white60, fontSize: 10.5),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                // Purple Follow "+" Pill
                GestureDetector(
                  onTap: () {
                    setState(() => _isFollowedHost = !_isFollowedHost);
                    if (_isFollowedHost) {
                      _triggerVipEntryBanner(_myUserName ?? 'You', _myUserAvatar);
                    }
                  },
                  child: Container(
                    width: 34,
                    height: 24,
                    decoration: BoxDecoration(
                      gradient: _isFollowedHost
                          ? const LinearGradient(colors: [Color(0xFF10B981), Color(0xFF059669)])
                          : const LinearGradient(colors: [Color(0xFF8B5CF6), Color(0xFF7C3AED)]),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Icon(
                      _isFollowedHost ? Icons.check_rounded : Icons.add_rounded,
                      color: Colors.white,
                      size: 16,
                    ),
                  ),
                ),
              ],
            ),
          ),

          const Spacer(),

          // Pending Seat Requests Badge (for Host)
          if (_isHost && _pendingRequestsCount > 0)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: InkWell(
                onTap: _openGuestRequestsModal,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFF1744),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.pan_tool_rounded, color: Colors.white, size: 12),
                      const SizedBox(width: 3),
                      Text(
                        '$_pendingRequestsCount',
                        style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.bold),
                      ),
                    ],
                  ),
                ),
              ),
            ),

          // Stats / Ranking Icon
          InkWell(
            onTap: () {
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text('👑 Top Gifter: $_topGifterName'),
                  duration: const Duration(seconds: 2),
                ),
              );
            },
            borderRadius: BorderRadius.circular(10),
            child: Container(
              width: 30,
              height: 30,
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(9),
                border: Border.all(color: Colors.white24, width: 0.9),
              ),
              child: const Icon(Icons.bar_chart_rounded, color: Colors.white, size: 17),
            ),
          ),
          const SizedBox(width: 10),

          // Audience Count
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.people_outline_rounded, color: Colors.white70, size: 17),
              const SizedBox(width: 4),
              Text(
                '$activeAudienceCount',
                style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w600),
              ),
            ],
          ),
          const SizedBox(width: 10),

          // Close X Button
          InkWell(
            onTap: () => _handleLeaveAction(),
            borderRadius: BorderRadius.circular(16),
            child: const Padding(
              padding: EdgeInsets.all(4),
              child: Icon(Icons.close_rounded, color: Colors.white70, size: 22),
            ),
          ),
        ],
      ),
    );
  }

  /// Voice Service Status Pill ("Voice service • speaking (i)" / "listening")
  Widget _buildVoiceServicePill() {
    final isSpeakingMode = (_amIOnSeat || _isHost) && !_isMyMicMuted;
    final statusText = isSpeakingMode
        ? (_activeSpeakerName != null && _activeSpeakerName!.isNotEmpty ? 'speaking · $_activeSpeakerName' : 'speaking')
        : 'listening';
    final dotColor = isSpeakingMode ? const Color(0xFF10B981) : const Color(0xFF3B82F6);

    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 2, 12, 6),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(
          color: Colors.black.withValues(alpha: 0.36),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: Colors.white.withValues(alpha: 0.1)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text(
              'Voice service',
              style: TextStyle(color: Colors.white60, fontSize: 11),
            ),
            const SizedBox(width: 6),
            Container(
              width: 7,
              height: 7,
              decoration: BoxDecoration(
                color: dotColor,
                shape: BoxShape.circle,
                boxShadow: [BoxShadow(color: dotColor.withValues(alpha: 0.7), blurRadius: 5)],
              ),
            ),
            const SizedBox(width: 5),
            Text(
              statusText,
              style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w600),
            ),
            const SizedBox(width: 5),
            const Icon(Icons.info_outline_rounded, color: Colors.white54, size: 13),
          ],
        ),
      ),
    );
  }

  /// VIP Room Entry Banner using assets/images/vip_entry_banner.png
  Widget _buildVipEntryBanner() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
      child: SizedBox(
        height: 62,
        width: double.infinity,
        child: Stack(
          alignment: Alignment.center,
          children: [
            Image.asset(
              'assets/images/vip_entry_banner.png',
              fit: BoxFit.contain,
              width: double.infinity,
              height: 62,
            ),
            Padding(
              padding: const EdgeInsets.only(top: 10, left: 32, right: 32),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  CircleAvatar(
                    radius: 12,
                    backgroundColor: Colors.white24,
                    backgroundImage: (_entryBannerAvatar != null && _entryBannerAvatar!.isNotEmpty)
                        ? CachedNetworkImageProvider(_entryBannerAvatar!)
                        : null,
                    child: (_entryBannerAvatar == null || _entryBannerAvatar!.isEmpty)
                        ? Text(
                            (_entryBannerName ?? 'V')[0].toUpperCase(),
                            style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.bold),
                          )
                        : null,
                  ),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(
                      '${_entryBannerName ?? 'VIP'} joined the room',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w800,
                        shadows: [Shadow(color: Colors.black54, blurRadius: 4)],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Floating Gift Combo Banner (e.g. Janisya | Rose | 🌹 ×3)
  Widget _buildGiftComboBanner() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 6, 14, 4),
      child: Container(
        padding: const EdgeInsets.fromLTRB(6, 5, 14, 5),
        decoration: BoxDecoration(
          color: Colors.black.withValues(alpha: 0.48),
          borderRadius: BorderRadius.circular(28),
          border: Border.all(color: Colors.white.withValues(alpha: 0.14)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            CircleAvatar(
              radius: 16,
              backgroundColor: const Color(0xFF2D1B4E),
              backgroundImage: (_comboSenderAvatar != null && _comboSenderAvatar!.isNotEmpty)
                  ? CachedNetworkImageProvider(_comboSenderAvatar!)
                  : null,
              child: (_comboSenderAvatar == null || _comboSenderAvatar!.isEmpty)
                  ? Text(
                      (_comboSenderName ?? 'U')[0].toUpperCase(),
                      style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.bold),
                    )
                  : null,
            ),
            const SizedBox(width: 8),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  _comboSenderName ?? 'Guest',
                  style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.bold),
                ),
                Text(
                  _comboGiftName ?? 'Gift',
                  style: const TextStyle(color: Colors.white70, fontSize: 10.5),
                ),
              ],
            ),
            const SizedBox(width: 10),
            if (_comboGiftImage != null && _comboGiftImage!.isNotEmpty)
              CachedImageLoader(imageUrl: _comboGiftImage!, width: 30, height: 30, fit: BoxFit.contain)
            else
              const Text('🌹', style: TextStyle(fontSize: 22)),
            const SizedBox(width: 6),
            Text(
              '×$_comboCount',
              style: const TextStyle(
                color: Color(0xFFFFD54F),
                fontSize: 16,
                fontWeight: FontWeight.w900,
                fontStyle: FontStyle.italic,
                shadows: [Shadow(color: Colors.black87, blurRadius: 4)],
              ),
            ),
          ],
        ),
      ),
    );
  }

  bool _roomClosedOrLeft = false;

  Future<void> _handleLeaveAction() async {
    if (_isHost) {
      final confirmEnd = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          backgroundColor: const Color(0xFF131A26),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          title: const Text('রুম শেষ করবেন?', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
          content: const Text('হোস্ট রুম থেকে বের হলে রুমটি সমাপ্ত হবে।', style: TextStyle(color: Colors.white70, fontSize: 13)),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('বাতিল', style: TextStyle(color: Colors.white54)),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFFFF1744)),
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('End Room', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
            ),
          ],
        ),
      );
      if (confirmEnd != true || !mounted) return;

      _roomClosedOrLeft = true;
      _pollingTimer?.cancel();
      final activeId = _currentRoom.id;
      PartyRoomApiService.removeCachedPartyRoom(activeId);
      PartyRoomApiService.removeCachedPartyRoom(widget.room.id);
      // Instant 0ms AJAX room termination without blocking Host UI!
      if (!activeId.startsWith('temp_')) {
        unawaited(PartyRoomApiService.endRoom(activeId));
      }
      unawaited(_room?.disconnect() ?? Future.value());
      if (mounted) {
        Navigator.pop(context, {'ended': true, 'room_id': activeId});
      }
    } else {
      _roomClosedOrLeft = true;
      _pollingTimer?.cancel();
      final activeId = _currentRoom.id;
      if (!activeId.startsWith('temp_')) {
        unawaited(PartyRoomApiService.leaveRoom(activeId));
      }
      unawaited(_room?.disconnect() ?? Future.value());
      if (mounted) {
        Navigator.pop(context, {'left': true, 'room_id': activeId});
      }
    }
  }

  /// 2. Voice Stage Grid (Supports 8-seat 2x4 & 12-seat 3x4)
  Widget _buildVoiceStageGrid() {
    final screenWidth = MediaQuery.of(context).size.width;
    final isTablet = screenWidth > 600;
    final visibleCount = _seatCount.clamp(8, _seats.length);
    final rowCount = (visibleCount / 4).ceil();

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      child: isTablet
          ? GridView.builder(
              physics: const NeverScrollableScrollPhysics(),
              shrinkWrap: true,
              gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: screenWidth > 900 ? 8 : 6,
                childAspectRatio: 0.85,
                crossAxisSpacing: 6,
                mainAxisSpacing: 6,
              ),
              itemCount: visibleCount,
              itemBuilder: (ctx, index) => RoomSeatWidget(
                seat: _seats[index],
                isTopGifter: false,
                onTap: () => _handleSeatTap(index),
              ),
            )
          : Column(
              children: List.generate(rowCount, (r) {
                final start = r * 4;
                return Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  child: Row(
                    children: List.generate(4, (c) {
                      final idx = start + c;
                      if (idx >= _seats.length) {
                        return const Expanded(child: SizedBox.shrink());
                      }
                      return Expanded(
                        child: RoomSeatWidget(
                          seat: _seats[idx],
                          isTopGifter: false,
                          onTap: () => _handleSeatTap(idx),
                        ),
                      );
                    }),
                  ),
                );
              }),
            ),
    );
  }

  /// 5. Live Chat Stream List (Join pills, Gift pills, and Ornate Winged VIP Chat Bubbles)
  Widget _buildLiveChatList() {
    return ListView.builder(
      controller: _scrollController,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      itemCount: _messages.length,
      itemBuilder: (context, index) {
        final msg = _messages[index];
        final isNotice = msg.type == 'system' ||
            msg.message.contains('joined the room') ||
            msg.message.startsWith('📢') ||
            msg.message.startsWith('🎉') ||
            msg.message.startsWith('⚠️');
        final isGift = msg.type == 'gift' || msg.message.startsWith('🎁') || msg.message.contains(' sent ');

        if (isNotice) {
          final sender = msg.senderName ?? '';
          return Align(
            alignment: Alignment.centerLeft,
            child: Container(
              margin: const EdgeInsets.only(bottom: 6),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              decoration: BoxDecoration(
                color: Colors.black.withValues(alpha: 0.32),
                borderRadius: BorderRadius.circular(16),
              ),
              child: RichText(
                text: TextSpan(
                  style: const TextStyle(color: Colors.white70, fontSize: 12),
                  children: sender.isNotEmpty && msg.message.startsWith(sender)
                      ? [
                          TextSpan(
                            text: sender,
                            style: const TextStyle(color: Color(0xFF38BDF8), fontWeight: FontWeight.w700),
                          ),
                          TextSpan(text: msg.message.substring(sender.length)),
                        ]
                      : [TextSpan(text: msg.message)],
                ),
              ),
            ),
          );
        }

        if (isGift) {
          final sender = msg.senderName ?? '';
          return Align(
            alignment: Alignment.centerLeft,
            child: Container(
              margin: const EdgeInsets.only(bottom: 6),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
              decoration: BoxDecoration(
                color: Colors.black.withValues(alpha: 0.36),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: const Color(0xFFFFD54F).withValues(alpha: 0.28)),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Flexible(
                    child: RichText(
                      text: TextSpan(
                        style: const TextStyle(color: Colors.white, fontSize: 12),
                        children: sender.isNotEmpty && msg.message.startsWith(sender)
                            ? [
                                TextSpan(
                                  text: sender,
                                  style: const TextStyle(color: Color(0xFFFFD54F), fontWeight: FontWeight.w700),
                                ),
                                TextSpan(text: msg.message.substring(sender.length)),
                              ]
                            : [TextSpan(text: msg.message)],
                      ),
                    ),
                  ),
                  const SizedBox(width: 5),
                  const Text('🌹', style: TextStyle(fontSize: 15)),
                ],
              ),
            ),
          );
        }

        // Decorated VIP Winged Chat Bubble
        return Container(
          margin: const EdgeInsets.only(bottom: 10),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Sender Avatar
              CircleAvatar(
                radius: 16,
                backgroundColor: const Color(0xFF1E293B),
                child: ClipOval(
                  child: (msg.senderAvatar != null && msg.senderAvatar!.isNotEmpty)
                      ? CachedImageLoader(imageUrl: msg.senderAvatar!, fit: BoxFit.cover)
                      : Text(
                          (msg.senderName?.isNotEmpty == true) ? msg.senderName![0].toUpperCase() : 'U',
                          style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.bold),
                        ),
                ),
              ),
              const SizedBox(width: 8),

              // Name, Gender/Age Pill & Winged VIP Bubble
              Flexible(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          msg.senderName ?? 'Guest',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        if (msg.senderIsVerified) ...[
                          const SizedBox(width: 3),
                          const Icon(Icons.verified_rounded, color: Color(0xFF00E5FF), size: 12),
                        ],
                      ],
                    ),
                    const SizedBox(height: 3),
                    // Gender + Age / Level Pill (♂ 18)
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 1.5),
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(
                          colors: [Color(0xFF38BDF8), Color(0xFF2563EB)],
                        ),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        '♂ ${18 + (_myLevel % 10)}',
                        style: const TextStyle(color: Colors.white, fontSize: 9.5, fontWeight: FontWeight.bold),
                      ),
                    ),
                    const SizedBox(height: 5),

                    // Ornate Winged Purple-Gold VIP Chat Bubble
                    GestureDetector(
                      onLongPress: () => _showReactionPicker(index),
                      child: Stack(
                        clipBehavior: Clip.none,
                        children: [
                          Container(
                            constraints: const BoxConstraints(minWidth: 110, maxWidth: 230),
                            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                            decoration: BoxDecoration(
                              gradient: const LinearGradient(
                                colors: [Color(0xFF4C1D95), Color(0xFF31105F)],
                                begin: Alignment.topLeft,
                                end: Alignment.bottomRight,
                              ),
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(color: const Color(0xFFFFD54F), width: 1.8),
                              boxShadow: [
                                BoxShadow(
                                  color: const Color(0xFFA855F7).withValues(alpha: 0.45),
                                  blurRadius: 10,
                                  spreadRadius: 0.5,
                                ),
                              ],
                            ),
                            child: Text(
                              msg.message,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                                height: 1.3,
                              ),
                            ),
                          ),
                          // Top-left & Top-right Wing / Sparkle Ornaments
                          const Positioned(
                            top: -7,
                            left: -7,
                            child: Text('🪽', style: TextStyle(fontSize: 14)),
                          ),
                          const Positioned(
                            top: -7,
                            right: -7,
                            child: Text('✨', style: TextStyle(fontSize: 13)),
                          ),
                          // Bottom corner gems
                          Positioned(
                            bottom: -4,
                            left: -4,
                            child: Container(
                              width: 10,
                              height: 10,
                              decoration: BoxDecoration(
                                color: const Color(0xFFA855F7),
                                shape: BoxShape.circle,
                                border: Border.all(color: const Color(0xFFFFD54F), width: 1.4),
                              ),
                            ),
                          ),
                          Positioned(
                            bottom: -4,
                            right: -4,
                            child: Container(
                              width: 10,
                              height: 10,
                              decoration: BoxDecoration(
                                color: const Color(0xFFEC4899),
                                shape: BoxShape.circle,
                                border: Border.all(color: const Color(0xFFFFD54F), width: 1.4),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),

                    // Reaction Pills
                    if (msg.reactions.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: Wrap(
                          spacing: 4,
                          children: msg.reactions.entries.map((entry) {
                            return InkWell(
                              onTap: () => _toggleReaction(index, entry.key),
                              borderRadius: BorderRadius.circular(10),
                              child: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                decoration: BoxDecoration(
                                  color: Colors.black45,
                                  borderRadius: BorderRadius.circular(10),
                                  border: Border.all(color: Colors.white24),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text(entry.key, style: const TextStyle(fontSize: 10)),
                                    const SizedBox(width: 3),
                                    Text(
                                      '${entry.value}',
                                      style: const TextStyle(color: Colors.white70, fontSize: 10, fontWeight: FontWeight.bold),
                                    ),
                                  ],
                                ),
                              ),
                            );
                          }).toList(),
                        ),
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

  void _showQuickEmojiSheet() {
    const emojis = ['😍', '🔥', '😂', '👏', '❤️', '🎉', '👑', '🌹', '😘', '💎', '🥳', '🙌'];
    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF1A0F2E),
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (ctx) => Padding(
        padding: const EdgeInsets.all(16),
        child: Wrap(
          spacing: 12,
          runSpacing: 12,
          alignment: WrapAlignment.center,
          children: emojis.map((e) {
            return GestureDetector(
              onTap: () {
                Navigator.pop(ctx);
                _chatController.text = '${_chatController.text}$e';
                _sendChatMessage();
              },
              child: Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Center(child: Text(e, style: const TextStyle(fontSize: 24))),
              ),
            );
          }).toList(),
        ),
      ),
    );
  }

  void _showMoreToolsSheet() {
    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF1A0F2E),
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(22))),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Room Tools', style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold)),
              const SizedBox(height: 16),
              Wrap(
                spacing: 20,
                runSpacing: 14,
                children: [
                  _buildActionChip(
                    Icons.grid_view_rounded,
                    _seatCount == 8 ? '12 Seats' : '8 Seats',
                    () {
                      Navigator.pop(ctx);
                      _setSeatCount(_seatCount == 8 ? 12 : 8);
                    },
                  ),
                  if (!_amIOnSeat && !_isHost)
                    _buildActionChip(
                      Icons.pan_tool_rounded,
                      _hasRequestedSeat ? 'Requested' : 'Request Seat',
                      () {
                        Navigator.pop(ctx);
                        _requestToSpeak();
                      },
                    ),
                  if (_isHost)
                    _buildActionChip(
                      Icons.people_alt_rounded,
                      'Seat Requests',
                      () {
                        Navigator.pop(ctx);
                        _openGuestRequestsModal();
                      },
                    ),
                  _buildActionChip(
                    Icons.auto_awesome_rounded,
                    'VIP Entry',
                    () {
                      Navigator.pop(ctx);
                      _triggerVipEntryBanner(_myUserName ?? 'VIP Guest', _myUserAvatar);
                    },
                  ),
                  _buildActionChip(
                    Icons.flag_outlined,
                    'Report Room',
                    () {
                      Navigator.pop(ctx);
                      SafetyReportSheet.show(
                        context,
                        targetType: 'live_room',
                        targetId: int.tryParse(_currentRoom.id),
                        reportedUserId: int.tryParse(_currentRoom.hostId),
                        targetLabel: _currentRoom.title,
                      );
                    },
                  ),
                ],
              ),
              const SizedBox(height: 10),
            ],
          ),
        ),
      ),
    );
  }

  /// 6. Bottom Action Control Bar (Matching Voice Room reference screenshots)
  Widget _buildBottomActionBar() {
    final showMicButton = _amIOnSeat || _isHost;

    return Container(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
      color: Colors.transparent,
      child: Row(
        children: [
          // 1. "Say Hi..." Input Pill
          Expanded(
            child: Container(
              height: 40,
              padding: const EdgeInsets.symmetric(horizontal: 14),
              decoration: BoxDecoration(
                color: Colors.black.withValues(alpha: 0.36),
                borderRadius: BorderRadius.circular(22),
                border: Border.all(color: Colors.white.withValues(alpha: 0.12)),
              ),
              child: TextField(
                controller: _chatController,
                style: const TextStyle(color: Colors.white, fontSize: 13),
                decoration: const InputDecoration(
                  hintText: 'Say Hi...',
                  hintStyle: TextStyle(color: Colors.white54, fontSize: 13),
                  border: InputBorder.none,
                  isDense: true,
                  contentPadding: EdgeInsets.symmetric(vertical: 10),
                ),
                textInputAction: TextInputAction.send,
                onSubmitted: (_) => _sendChatMessage(),
              ),
            ),
          ),
          const SizedBox(width: 8),

          // 2. Conditional Mic Button (shown when on seat / host, hidden in listening mode)
          if (showMicButton) ...[
            InkWell(
              onTap: _toggleMic,
              borderRadius: BorderRadius.circular(20),
              child: Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: _isMyMicMuted
                      ? const Color(0xFFEF4444).withValues(alpha: 0.85)
                      : Colors.white.withValues(alpha: 0.18),
                  border: Border.all(color: Colors.white24),
                ),
                child: Icon(
                  _isMyMicMuted ? Icons.mic_off_rounded : Icons.mic_rounded,
                  color: Colors.white,
                  size: 20,
                ),
              ),
            ),
            const SizedBox(width: 8),
          ],

          // 3. Emoji Button
          InkWell(
            onTap: _showQuickEmojiSheet,
            borderRadius: BorderRadius.circular(20),
            child: const SizedBox(
              width: 34,
              height: 34,
              child: Icon(Icons.sentiment_satisfied_alt_outlined, color: Colors.white, size: 26),
            ),
          ),
          const SizedBox(width: 8),

          // 4. Gift Box Button
          InkWell(
            onTap: () => _openGiftPicker(),
            borderRadius: BorderRadius.circular(20),
            child: const SizedBox(
              width: 36,
              height: 36,
              child: Center(child: Text('🎁', style: TextStyle(fontSize: 24))),
            ),
          ),
          const SizedBox(width: 8),

          // 5. Games Button (LiveRoomGameSheet)
          InkWell(
            onTap: () {
              LiveRoomGameSheet.show(
                context: context,
                roomId: widget.room.id,
                isHost: _isHost,
              );
            },
            borderRadius: BorderRadius.circular(20),
            child: const SizedBox(
              width: 34,
              height: 34,
              child: Icon(Icons.sports_esports_outlined, color: Colors.white, size: 26),
            ),
          ),
          const SizedBox(width: 8),

          // 6. More Grid Menu (8/12 seats, requests, VIP entry, report)
          InkWell(
            onTap: _showMoreToolsSheet,
            borderRadius: BorderRadius.circular(20),
            child: const SizedBox(
              width: 34,
              height: 34,
              child: Icon(Icons.grid_view_rounded, color: Colors.white, size: 25),
            ),
          ),
        ],
      ),
    );
  }
}


