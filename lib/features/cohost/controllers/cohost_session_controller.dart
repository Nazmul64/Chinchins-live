import 'dart:async';
import 'package:flutter/widgets.dart';
import '../models/cohost_models.dart';
import '../services/cohost_api_service.dart';
import '../services/cohost_reverb_service.dart';

/// Centralized Flutter Co-Host Session Orchestrator & Lifecycle Manager.
///
/// Handles:
/// - Subscribing to authenticated Reverb private channels (user, live-room, cohost-session)
/// - Deduplicated event handling (prevents duplicate VS animations)
/// - Triggering VS animation ONLY after confirmed RTC participant connection
/// - App background/foreground lifecycle restoration & connection status sync
/// - Clean leave/remove/end without terminating the primary host's live stream
class CohostSessionController extends ChangeNotifier with WidgetsBindingObserver {
  final int currentUserId;
  final int? liveStreamId;
  final Future<bool> Function(CohostRtcCredentials creds)? onConnectRtc;
  final Future<void> Function()? onDisconnectCohostRtc;

  CohostSessionModel? _activeSession;
  CohostInvitationModel? _incomingInvitation;
  bool _showVsAnimation = false;
  String _connectionStatus = 'connected';
  bool _isMuted = false;
  bool _isCameraOff = false;

  final Set<int> _vsTriggeredSessionIds = {};
  StreamSubscription<Map<String, dynamic>>? _reverbSub;

  CohostSessionModel? get activeSession => _activeSession;
  CohostInvitationModel? get incomingInvitation => _incomingInvitation;
  bool get showVsAnimation => _showVsAnimation;
  String get connectionStatus => _connectionStatus;
  bool get isMuted => _isMuted;
  bool get isCameraOff => _isCameraOff;
  bool get isPrimaryHost => _activeSession != null && _activeSession!.hostAId == currentUserId;

  CohostSessionController({
    required this.currentUserId,
    this.liveStreamId,
    this.onConnectRtc,
    this.onDisconnectCohostRtc,
  });

  Future<void> init() async {
    WidgetsBinding.instance.addObserver(this);
    final reverb = CohostReverbService();
    await reverb.subscribeUserChannel(currentUserId);
    if (liveStreamId != null) {
      await reverb.subscribeLiveRoomChannel(liveStreamId!);
    }

    _reverbSub = reverb.eventStream.listen(_handleReverbEvent);
    await syncActiveSession();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (_activeSession == null) return;
    if (state == AppLifecycleState.resumed) {
      _connectionStatus = 'reconnecting';
      notifyListeners();
      syncActiveSession();
    }
  }

  Future<void> syncActiveSession() async {
    final session = await CohostApiService.getStatus(liveStreamId: liveStreamId);
    if (session != null && session.isActive) {
      _activeSession = session;
      _connectionStatus = 'connected';
      await CohostReverbService().subscribeSessionChannel(session.sessionId);
      notifyListeners();
    } else if (_activeSession != null && (session == null || !session.isActive)) {
      _activeSession = null;
      _showVsAnimation = false;
      notifyListeners();
    }
  }

  void _handleReverbEvent(Map<String, dynamic> event) {
    final name = event['event_name']?.toString() ?? '';

    switch (name) {
      case 'CohostInvitationReceived':
        final inv = CohostInvitationModel.fromJson(event);
        if (inv.invitationId > 0) {
          _incomingInvitation = inv;
          notifyListeners();
        }
        break;

      case 'CohostInvitationCancelled':
      case 'CohostInvitationExpired':
        final invId = int.tryParse(event['invitation_id']?.toString() ?? '');
        if (_incomingInvitation != null && _incomingInvitation!.invitationId == invId) {
          _incomingInvitation = null;
          notifyListeners();
        }
        break;

      case 'CohostSessionCreated':
      case 'CohostInvitationAccepted':
        if (event['session'] is Map) {
          _activeSession = CohostSessionModel.fromJson(Map<String, dynamic>.from(event['session']));
          CohostReverbService().subscribeSessionChannel(_activeSession!.sessionId);
          notifyListeners();
        }
        break;

      case 'CohostParticipantJoined':
      case 'CohostSessionStarted':
        if (event['session'] is Map) {
          _activeSession = CohostSessionModel.fromJson(Map<String, dynamic>.from(event['session']));
        }
        final sid = _activeSession?.sessionId ?? int.tryParse(event['session_id']?.toString() ?? '0') ?? 0;
        // Trigger VS animation ONLY once per valid connected session
        if (sid > 0 && !_vsTriggeredSessionIds.contains(sid)) {
          _vsTriggeredSessionIds.add(sid);
          _showVsAnimation = true;
          _connectionStatus = 'connected';
          notifyListeners();
        }
        break;

      case 'CohostConnectionUpdated':
        final uid = int.tryParse(event['user_id']?.toString() ?? '');
        if (uid != null && uid != currentUserId) {
          _connectionStatus = event['connection_status']?.toString() ?? _connectionStatus;
          notifyListeners();
        }
        break;

      case 'CohostParticipantLeft':
      case 'CohostParticipantRemoved':
      case 'CohostSessionEnded':
        final sid = int.tryParse(event['session_id']?.toString() ?? '');
        if (_activeSession == null || sid == _activeSession!.sessionId) {
          _cleanupLocalSession();
        }
        break;
    }
  }

  /// Host B accepts invitation -> receives provider-locked RTC credentials -> connects RTC -> confirms join.
  Future<bool> acceptIncomingInvitation(CohostInvitationModel inv) async {
    _incomingInvitation = null;
    _connectionStatus = 'connecting';
    notifyListeners();

    final res = await CohostApiService.acceptInvitation(inv.invitationId);
    if (res['status'] != true || res['data'] is! Map) {
      _connectionStatus = 'connected';
      notifyListeners();
      return false;
    }

    final data = Map<String, dynamic>.from(res['data']);
    final session = CohostSessionModel.fromJson(Map<String, dynamic>.from(data['session']));
    final creds = CohostRtcCredentials.fromJson(Map<String, dynamic>.from(data['rtc_credentials']));

    _activeSession = session;
    await CohostReverbService().subscribeSessionChannel(session.sessionId);

    // Connect using existing RTC provider (LiveKit OR Agora — never mixed)
    bool rtcOk = true;
    if (onConnectRtc != null) {
      rtcOk = await onConnectRtc!(creds);
    }

    if (rtcOk) {
      await CohostApiService.confirmJoined(session.sessionId);
      _connectionStatus = 'connected';
      if (!_vsTriggeredSessionIds.contains(session.sessionId)) {
        _vsTriggeredSessionIds.add(session.sessionId);
        _showVsAnimation = true;
      }
      notifyListeners();
      return true;
    }

    await CohostApiService.leaveSession(session.sessionId);
    _cleanupLocalSession();
    return false;
  }

  Future<void> rejectIncomingInvitation(CohostInvitationModel inv) async {
    _incomingInvitation = null;
    notifyListeners();
    await CohostApiService.rejectInvitation(inv.invitationId);
  }

  void hideVsAnimation() {
    if (_showVsAnimation) {
      _showVsAnimation = false;
      notifyListeners();
    }
  }

  Future<void> toggleMute() async {
    _isMuted = !_isMuted;
    notifyListeners();
    if (_activeSession != null) {
      await CohostApiService.updateConnectionStatus(
        sessionId: _activeSession!.sessionId,
        isMuted: _isMuted,
      );
    }
  }

  Future<void> toggleCamera() async {
    _isCameraOff = !_isCameraOff;
    notifyListeners();
    if (_activeSession != null) {
      await CohostApiService.updateConnectionStatus(
        sessionId: _activeSession!.sessionId,
        isCameraOff: _isCameraOff,
      );
    }
  }

  Future<void> removeCohost() async {
    if (_activeSession == null || !isPrimaryHost) return;
    await CohostApiService.removeParticipant(_activeSession!.sessionId, _activeSession!.hostBId);
    _cleanupLocalSession();
  }

  Future<void> leaveOrEndSession() async {
    if (_activeSession == null) return;
    if (isPrimaryHost) {
      await CohostApiService.endSession(_activeSession!.sessionId);
    } else {
      await CohostApiService.leaveSession(_activeSession!.sessionId);
    }
    _cleanupLocalSession();
  }

  void _cleanupLocalSession() {
    final sid = _activeSession?.sessionId;
    _activeSession = null;
    _showVsAnimation = false;
    _connectionStatus = 'connected';
    if (sid != null) {
      CohostReverbService().unsubscribeChannel('cohost-session.$sid');
    }
    if (!isPrimaryHost) {
      onDisconnectCohostRtc?.call();
    }
    notifyListeners();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _reverbSub?.cancel();
    super.dispose();
  }
}
