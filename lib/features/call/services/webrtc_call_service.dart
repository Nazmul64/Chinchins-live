import 'dart:async';
import 'dart:convert';
import 'package:flutter_webrtc/flutter_webrtc.dart';
import '../../../core/services/signaling_service.dart';
import '../../../core/utils/app_logger.dart';
import '../../../core/utils/permission_helper.dart';
import '../../auth/services/auth_api_service.dart';
import 'call_api_service.dart';

class WebRTCCallService {
  final RTCVideoRenderer localRenderer = RTCVideoRenderer();
  final RTCVideoRenderer remoteRenderer = RTCVideoRenderer();

  MediaStream? _localStream;
  MediaStream? _remoteStream;
  RTCPeerConnection? _peerConnection;
  Timer? _signalingTimer;
  Timer? _speakerphonePulseTimer;
  Timer? _offerRebroadcastTimer;
  bool _isInitialized = false;
  bool _isDisposed = false;
  bool _hasRemoteAnswer = false;
  bool _hasAnsweredOffer = false;
  int _lastSignalId = 0;
  final Set<String> _processedSignalIds = {};
  final List<RTCIceCandidate> _pendingIceCandidates = [];
  final List<Map> _earlyPendingSignals = [];
  String? _currentUserId;

  bool get isDisposed => _isDisposed;

  StreamSubscription? _wsAcceptedSub;
  StreamSubscription? _wsOfferSub;
  StreamSubscription? _wsAnswerSub;
  StreamSubscription? _wsCandidateSub;
  StreamSubscription? _wsEndSub;

  final List<String> debugLogs = [];
  String pcState = 'Not Created';
  String iceState = 'Not Started';
  String offerState = 'Idle';
  String answerState = 'Idle';
  int iceCandidatesSent = 0;
  int iceCandidatesReceived = 0;
  String lastError = 'None';
  Function()? onDebugUpdate;
  Function(RTCIceConnectionState state)? onIceStateChanged;
  Function(Map<String, dynamic> data)? onCallAccepted;

  void _log(String msg) {
    final time = DateTime.now().toIso8601String().substring(11, 19);
    final entry = '[$time] $msg';
    debugLogs.insert(0, entry);
    if (debugLogs.length > 60) debugLogs.removeLast();
    AppLogger.info('WebRTC', msg);
    onDebugUpdate?.call();
  }

  bool _isSpeakerOn = true;
  bool get isSpeakerOn => _isSpeakerOn;

  bool get isInitialized => _isInitialized;
  MediaStream? get localStream => _localStream;
  MediaStream? get remoteStream => _remoteStream;
  RTCPeerConnection? get peerConnection => _peerConnection;
  int get lastSignalId => _lastSignalId;
  bool get hasRemoteAnswer => _hasRemoteAnswer;
  bool get hasAnsweredOffer => _hasAnsweredOffer;
  bool get hasRemoteStream =>
      _remoteStream != null &&
      _remoteStream!.getVideoTracks().isNotEmpty &&
      _remoteStream!.getVideoTracks().any((t) => t.enabled);

  static List<Map<String, dynamic>>? _cachedIceServers;

  /// Safe SDP optimization for Opus 128kbps crystal-clear voice and 720p/1080p HD video bitrate
  static String optimizeSdp(String rawSdp) {
    if (rawSdp.isEmpty) return rawSdp;
    var sdp = rawSdp.replaceAll('\r\n', '\n').replaceAll('\r', '\n');
    final lines = sdp.split('\n');
    final newLines = <String>[];
    String? opusPayload;

    // Find Opus payload ID first
    for (final line in lines) {
      if (line.contains('a=rtpmap:') && line.toLowerCase().contains('opus/48000')) {
        final match = RegExp(r'a=rtpmap:(\d+)\s+opus/48000', caseSensitive: false).firstMatch(line);
        if (match != null) {
          opusPayload = match.group(1);
          break;
        }
      }
    }

    for (int i = 0; i < lines.length; i++) {
      final line = lines[i];

      // If this is an existing fmtp for opus, optimize parameters in-place without duplicates
      if (opusPayload != null && line.startsWith('a=fmtp:$opusPayload')) {
        newLines.add('a=fmtp:$opusPayload minptime=10;useinbandfec=1;stereo=1;sprop-stereo=1;maxaveragebitrate=128000;cbr=1');
        continue;
      }

      newLines.add(line);

      // If there was no existing fmtp for opus in the original SDP, insert right after rtpmap
      if (opusPayload != null && line.startsWith('a=rtpmap:$opusPayload') && !sdp.contains('a=fmtp:$opusPayload')) {
        newLines.add('a=fmtp:$opusPayload minptime=10;useinbandfec=1;stereo=1;sprop-stereo=1;maxaveragebitrate=128000;cbr=1');
      }

      // Add high bitrate bandwidth line for crystal clear HD video
      if (line.startsWith('m=video')) {
        newLines.add('b=AS:2500');
        newLines.add('b=TIAS:2500000');
      }
    }

    return '${newLines.join('\r\n')}\r\n';
  }

  /// Initialize Local Media with Full HD Camera & Advanced Noise Cancellation Audio
  Future<bool> initializeMedia({bool isAudioOnly = false}) async {
    try {
      _isDisposed = false;
      await PermissionHelper.requestCallPermissions(isAudioOnly: isAudioOnly);

      final savedUser = await AuthApiService.getSavedUser();
      _currentUserId = savedUser?['id']?.toString() ?? savedUser?['user_id']?.toString() ?? savedUser?['account_id']?.toString();

      await localRenderer.initialize();
      await remoteRenderer.initialize();

      final Map<String, dynamic> mediaConstraints = {
        'audio': {
          'echoCancellation': true,
          'noiseSuppression': true,
          'autoGainControl': true,
        },
        'video': isAudioOnly
            ? false
            : {
                'facingMode': 'user',
                'width': 1280,
                'height': 720,
                'frameRate': 30,
              },
      };

      try {
        _localStream = await navigator.mediaDevices.getUserMedia(mediaConstraints);
      } catch (e) {
        _log('Camera HD fallback: $e');
        _localStream = await navigator.mediaDevices.getUserMedia({
          'audio': true,
          'video': isAudioOnly ? false : {'facingMode': 'user'},
        });
      }

      if (_localStream != null) {
        for (final track in _localStream!.getTracks()) {
          track.enabled = true;
        }
      }

      localRenderer.srcObject = _localStream;
      _isInitialized = true;
      _log('LOCAL_CAMERA_INITIALIZED (Audio: ${_localStream?.getAudioTracks().length}, Video: ${_localStream?.getVideoTracks().length})');

      enforceLoudSpeakerphone();
      return _isInitialized;
    } catch (e, st) {
      lastError = e.toString();
      _log('ERROR in initializeMedia: $e');
      AppLogger.error('WebRTCInitError', e, st);
      return false;
    }
  }

  /// Force maximum loud speakerphone output safely without disrupting audio stream
  void enforceLoudSpeakerphone() {
    try {
      Helper.setSpeakerphoneOn(true);
      _isSpeakerOn = true;
    } catch (_) {}
  }

  /// Ensure all audio tracks are enabled and unmuted
  void unmuteAllAudio() {
    if (_localStream != null) {
      for (final track in _localStream!.getAudioTracks()) {
        try {
          track.enabled = true;
        } catch (_) {}
      }
    }
    if (_remoteStream != null) {
      for (final track in _remoteStream!.getAudioTracks()) {
        try {
          track.enabled = true;
        } catch (_) {}
      }
    }
    enforceLoudSpeakerphone();
  }

  List<Map<String, dynamic>> _sanitizeIceServers(List<Map<String, dynamic>> rawIceServers) {
    final List<Map<String, dynamic>> sanitized = [];

    for (final server in rawIceServers) {
      dynamic rawUrls = server['urls'] ?? server['url'];
      if (rawUrls == null) continue;

      final List<String> urlList = [];
      if (rawUrls is List) {
        for (final item in rawUrls) {
          if (item != null && item.toString().trim().isNotEmpty) {
            urlList.add(item.toString().trim());
          }
        }
      } else if (rawUrls is String && rawUrls.trim().isNotEmpty) {
        urlList.add(rawUrls.trim());
      }

      if (urlList.isEmpty) continue;

      for (final uri in urlList) {
        if (uri.startsWith('stun:')) {
          final cleanStun = uri.split('?').first;
          if (cleanStun.isNotEmpty) {
            sanitized.add({'urls': cleanStun});
          }
        } else if (uri.startsWith('turn:') || uri.startsWith('turns:')) {
          final isChinchins = uri.contains('chinchins.live') || uri.contains('2.25.131.55') || server['username'] == 'chinchins';
          final username = server['username']?.toString().trim() ?? (isChinchins ? 'chinchins' : 'openrelay');
          final credential = (server['credential'] ?? server['password'])?.toString().trim() ??
              (isChinchins ? 'ChinchinsSecret2026TurnKey' : 'openrelay');
          if (username.isNotEmpty && credential.isNotEmpty) {
            sanitized.add({
              'urls': uri,
              'username': username,
              'credential': credential,
            });
          }
        }
      }
    }

    // High-availability global STUN + multi-protocol UDP/TCP/TLS TURN relay servers
    sanitized.addAll([
      {
        'urls': [
          'stun:2.25.131.55:3478',
          'stun:chinchins.live:3478',
          'stun:stun.l.google.com:19302',
          'stun:stun1.l.google.com:19302',
          'stun:stun2.l.google.com:19302',
          'stun:stun3.l.google.com:19302',
          'stun:stun4.l.google.com:19302',
          'stun:stun.cloudflare.com:3478',
          'stun:global.stun.twilio.com:3478',
          'stun:stun.relay.metered.ca:80',
        ],
      },
      {
        'urls': [
          'turn:2.25.131.55:3478?transport=udp',
          'turn:2.25.131.55:3478?transport=tcp',
          'turn:chinchins.live:3478?transport=udp',
          'turn:chinchins.live:3478?transport=tcp',
          'turns:2.25.131.55:5349?transport=tcp',
          'turns:chinchins.live:5349?transport=tcp',
        ],
        'username': 'chinchins',
        'credential': 'ChinchinsSecret2026TurnKey',
      },
      {
        'urls': [
          'turn:2.25.131.55:3478?transport=udp',
          'turn:2.25.131.55:3478?transport=tcp',
          'turn:chinchins.live:3478?transport=udp',
          'turn:chinchins.live:3478?transport=tcp',
        ],
        'username': 'chinchins',
        'credential': 'chinchins',
      },
      {
        'urls': [
          'turn:openrelay.metered.ca:80',
          'turn:openrelay.metered.ca:80?transport=tcp',
          'turn:openrelay.metered.ca:443',
          'turn:openrelay.metered.ca:443?transport=tcp',
          'turns:openrelay.metered.ca:443?transport=tcp',
          'turns:openrelay.metered.ca:5349',
          'turn:global.relay.metered.ca:80',
          'turn:global.relay.metered.ca:80?transport=tcp',
          'turn:global.relay.metered.ca:443',
          'turn:global.relay.metered.ca:443?transport=tcp',
          'turns:global.relay.metered.ca:443?transport=tcp',
          'turns:global.relay.metered.ca:5349',
        ],
        'username': 'openrelay',
        'credential': 'openrelay',
      },
    ]);

    return sanitized;
  }

  Future<RTCPeerConnection?> _createPeerConnectionInternal(
    dynamic callId,
    String? channelName,
    Function(MediaStream stream)? onRemoteStreamConnected, {
    required bool isCaller,
  }) async {
    try {
      List<Map<String, dynamic>> cleanIceServers;
      if (_cachedIceServers != null && _cachedIceServers!.isNotEmpty) {
        cleanIceServers = _cachedIceServers!;
      } else {
        final rawIceServers = await CallApiService.getIceServers();
        cleanIceServers = _sanitizeIceServers(rawIceServers);
        _cachedIceServers = cleanIceServers;
      }
      _log('ICE_SERVERS_LOADED: ${cleanIceServers.length}');

      final Map<String, dynamic> configuration = {
        'iceServers': cleanIceServers,
        'sdpSemantics': 'unified-plan',
        'iceTransportPolicy': 'all',
        'bundlePolicy': 'max-bundle',
        'rtcpMuxPolicy': 'require',
      };

      final Map<String, dynamic> constraints = {
        'mandatory': {},
        'optional': [
          {'DtlsSrtpKeyAgreement': true},
        ],
      };

      final pc = await createPeerConnection(configuration, constraints);
      _peerConnection = pc;
      pcState = 'Created';

      // 1. Add All Local Audio & Video Tracks to PeerConnection with SendRecv Transceivers
      if (_localStream != null) {
        for (final track in _localStream!.getTracks()) {
          try {
            track.enabled = true;
            await pc.addTrack(track, _localStream!);
            _log('LOCAL_TRACK_ADDED: ${track.kind}');
          } catch (e) {
            _log('AddTrackError: $e');
          }
        }
      }

      // 2. Ensure Unified-Plan Transceivers are strictly set to SendRecv direction
      try {
        final transceivers = await pc.getTransceivers();
        for (final t in transceivers) {
          await t.setDirection(TransceiverDirection.SendRecv);
        }
      } catch (_) {}

      // 3. Remote Track Event: Bind remote stream and refresh renderer
      pc.onTrack = (RTCTrackEvent event) async {
        _log('REMOTE_TRACK_RECEIVED: ${event.track.kind}');
        try {
          event.track.enabled = true;
        } catch (_) {}

        if (event.streams.isNotEmpty) {
          _remoteStream = event.streams[0];
        } else {
          _remoteStream ??= await createLocalMediaStream('remote_${DateTime.now().millisecondsSinceEpoch}');
          if (!_remoteStream!.getTracks().any((t) => t.id == event.track.id)) {
            _remoteStream!.addTrack(event.track);
          }
        }

        try {
          for (final track in _remoteStream!.getTracks()) {
            track.enabled = true;
          }
        } catch (_) {}

        if (remoteRenderer.srcObject != _remoteStream) {
          remoteRenderer.srcObject = _remoteStream;
        }
        _log('REMOTE_STREAM_ATTACHED (kind: ${event.track.kind}, videoCount: ${_remoteStream?.getVideoTracks().length ?? 0}, audioCount: ${_remoteStream?.getAudioTracks().length ?? 0})');
        onRemoteStreamConnected?.call(_remoteStream!);

        enforceLoudSpeakerphone();
      };

      pc.onAddStream = (MediaStream stream) {
        _log('REMOTE_ADD_STREAM: ${stream.id}');
        try {
          for (final track in stream.getTracks()) {
            track.enabled = true;
          }
        } catch (_) {}
        _remoteStream = stream;
        if (remoteRenderer.srcObject != _remoteStream) {
          remoteRenderer.srcObject = _remoteStream;
        }
        onRemoteStreamConnected?.call(_remoteStream!);
        enforceLoudSpeakerphone();
      };

      pc.onConnectionState = (RTCPeerConnectionState state) {
        pcState = state.toString().split('.').last.replaceAll('RTCPeerConnectionState', '');
        _log('PEER_CONNECTION_STATE: $pcState');
        if (state == RTCPeerConnectionState.RTCPeerConnectionStateConnected) {
          _log('PEER_CONNECTED_SUCCESS');
          enforceLoudSpeakerphone();
        }
      };

      pc.onIceConnectionState = (RTCIceConnectionState state) {
        iceState = state.toString().split('.').last.replaceAll('RTCIceConnectionState', '');
        _log('ICE_CONNECTION_STATE: $iceState');
        onIceStateChanged?.call(state);
        if (state == RTCIceConnectionState.RTCIceConnectionStateConnected ||
            state == RTCIceConnectionState.RTCIceConnectionStateCompleted) {
          _log('ICE_CONNECTED_SUCCESS');
          enforceLoudSpeakerphone();
        } else if (state == RTCIceConnectionState.RTCIceConnectionStateDisconnected) {
          _log('ICE_DISCONNECTED: Waiting for peer reconnection without dropping call...');
        } else if (state == RTCIceConnectionState.RTCIceConnectionStateFailed) {
          _log('ICE_CONNECTION_FAILED! Attempting ICE restart...');
          try {
            pc.restartIce();
          } catch (_) {}
        }
      };

      pc.onIceCandidate = (RTCIceCandidate candidate) {
        if (candidate.candidate != null && candidate.candidate!.isNotEmpty) {
          iceCandidatesSent++;
          _log('ICE_CANDIDATE_SENT (#$iceCandidatesSent)');
          CallApiService.sendSignal(
            callId: callId,
            channelName: channelName,
            type: 'candidate',
            payload: {
              'candidate': candidate.candidate,
              'sdpMid': candidate.sdpMid,
              'sdpMLineIndex': candidate.sdpMLineIndex,
              'sender_role': isCaller ? 'caller' : 'receiver',
              'sender_id': _currentUserId,
            },
          );
        }
      };

      return pc;
    } catch (e, st) {
      lastError = e.toString();
      _log('ERROR in createPeerConnection: $e');
      AppLogger.error('CreatePeerConnectionError', e, st);
      return null;
    }
  }

  Future<void> startCallAsCaller({
    required dynamic callId,
    String? channelName,
    Function(MediaStream stream)? onRemoteStreamConnected,
    Function()? onCallEnded,
  }) async {
    _hasRemoteAnswer = false;
    _lastSignalId = 0;
    _processedSignalIds.clear();
    _pendingIceCandidates.clear();

    final pc = await _createPeerConnectionInternal(
      callId,
      channelName,
      onRemoteStreamConnected,
      isCaller: true,
    );

    if (pc == null) return;

    try {
      final offer = await pc.createOffer({
        'mandatory': {
          'OfferToReceiveAudio': true,
          'OfferToReceiveVideo': true,
        },
        'optional': [],
      });

      await pc.setLocalDescription(offer);
      offerState = 'Sent';
      _log('OFFER_CREATED_AND_SENT (sdp length: ${offer.sdp?.length ?? 0})');

      final sendSdp = optimizeSdp(offer.sdp ?? '');
      await CallApiService.sendSignal(
        callId: callId,
        channelName: channelName,
        type: 'offer',
        payload: {
          'sdp': sendSdp,
          'type': offer.type ?? 'offer',
          'sender_role': 'caller',
          'sender_id': _currentUserId,
        },
      );

      // Re-broadcast offer periodically up to 20 times (~40s) until receiver answers so late-joining receivers always get the offer
      _offerRebroadcastTimer?.cancel();
      _offerRebroadcastTimer = null;
      int rebroadcastCount = 0;
      _offerRebroadcastTimer = Timer.periodic(const Duration(milliseconds: 2000), (timer) async {
        rebroadcastCount++;
        if (_isDisposed || _hasRemoteAnswer || _peerConnection == null || rebroadcastCount > 20) {
          timer.cancel();
          _offerRebroadcastTimer = null;
          return;
        }
        try {
          _log('RE_BROADCAST_OFFER (#$rebroadcastCount)');
          await CallApiService.sendSignal(
            callId: callId,
            channelName: channelName,
            type: 'offer',
            payload: {
              'sdp': sendSdp,
              'type': offer.type ?? 'offer',
              'sender_role': 'caller',
              'sender_id': _currentUserId,
            },
          );
        } catch (_) {}
      });
    } catch (e) {
      lastError = 'Offer Error: $e';
      _log('ERROR in startCallAsCaller (createOffer): $e');
      return;
    }

    _setupWebSocketSignaling(callId, channelName, true, onRemoteStreamConnected, onCallEnded);
    _startSignalingPolling(callId, channelName, true, onRemoteStreamConnected, onCallEnded);
  }

  Future<void> startCallAsReceiver({
    required dynamic callId,
    String? channelName,
    Function(MediaStream stream)? onRemoteStreamConnected,
    Function()? onCallEnded,
  }) async {
    _hasAnsweredOffer = false;
    _lastSignalId = 0;
    _processedSignalIds.clear();
    _pendingIceCandidates.clear();
    _earlyPendingSignals.clear();

    // 1. Immediately subscribe to WebSocket signaling and start HTTP polling so NO offer/signal is missed
    _setupWebSocketSignaling(callId, channelName, false, onRemoteStreamConnected, onCallEnded);
    _startSignalingPolling(callId, channelName, false, onRemoteStreamConnected, onCallEnded);

    // 2. Initialize PeerConnection
    final pc = await _createPeerConnectionInternal(
      callId,
      channelName,
      onRemoteStreamConnected,
      isCaller: false,
    );

    if (pc == null) return;

    // 3. Immediately drain and process any early offer or candidate signals received during initialization
    if (_earlyPendingSignals.isNotEmpty) {
      final queued = List<Map>.from(_earlyPendingSignals);
      _earlyPendingSignals.clear();
      for (final sig in queued) {
        await _processSignalItem(sig, false, callId, channelName, onRemoteStreamConnected, onCallEnded);
      }
    }
  }

  String _sanitizeSdp(String rawSdp) {
    if (rawSdp.isEmpty) return '';
    var sdp = rawSdp.trim();

    // 1. Unescape escaped characters
    sdp = sdp.replaceAll(r'\r\n', '\n').replaceAll(r'\n', '\n').replaceAll(r'\r', '\n');
    sdp = sdp.replaceAll('\r\n', '\n').replaceAll('\r', '\n');

    // 2. Locate SDP starting boundary (must start with v=0)
    final v0Index = sdp.indexOf('v=0');
    if (v0Index >= 0) {
      sdp = sdp.substring(v0Index);
    }

    // 3. Filter line-by-line: every valid SDP line starts with <type>=<value>
    final lines = sdp.split('\n');
    final validLines = <String>[];
    for (final rawLine in lines) {
      final line = rawLine.trim();
      if (line.isEmpty) continue;
      if (RegExp(r'^[a-z]=[^\r\n]*$', caseSensitive: false).hasMatch(line)) {
        var cleanLine = line;
        while (cleanLine.endsWith('"') || cleanLine.endsWith("'") || cleanLine.endsWith('\\')) {
          cleanLine = cleanLine.substring(0, cleanLine.length - 1).trim();
        }
        if (cleanLine.isNotEmpty) {
          validLines.add(cleanLine);
        }
      } else {
        if (validLines.isNotEmpty && (line.startsWith('}') || line.startsWith('{') || line.startsWith('"') || line.startsWith(','))) {
          break;
        }
      }
    }

    if (validLines.isEmpty) return '';
    return '${validLines.join('\r\n')}\r\n';
  }

  String _extractSdp(Map signal, Map payload) {
    dynamic raw = payload['sdp'] ??
        signal['sdp'] ??
        payload['description'] ??
        signal['description'] ??
        payload['session_description'] ??
        signal['session_description'] ??
        payload['payload'] ??
        signal['payload'] ??
        payload['data'] ??
        signal['data'];

    while (raw is Map) {
      final inner = raw['sdp'] ?? raw['description'] ?? raw['session_description'] ?? raw['payload'] ?? raw['data'];
      if (inner == null || inner == raw) break;
      raw = inner;
    }

    if (raw == null) return '';

    String sdp = raw.toString().trim();

    for (int i = 0; i < 3; i++) {
      final trimmed = sdp.trim();
      if ((trimmed.startsWith('{') && trimmed.endsWith('}')) || (trimmed.startsWith('"') && trimmed.endsWith('"'))) {
        try {
          final decoded = jsonDecode(trimmed);
          if (decoded is Map) {
            final inner = decoded['sdp'] ?? decoded['description'] ?? decoded['session_description'] ?? decoded['payload'];
            if (inner != null) {
              sdp = inner.toString().trim();
              continue;
            }
          } else if (decoded is String) {
            sdp = decoded.trim();
            continue;
          }
        } catch (_) {}
      }
      break;
    }

    return _sanitizeSdp(sdp);
  }

  void _setupWebSocketSignaling(
    dynamic callId,
    String? channelName,
    bool isCaller,
    Function(MediaStream stream)? onRemoteStreamConnected,
    Function()? onCallEnded,
  ) {
    _wsAcceptedSub?.cancel();
    _wsOfferSub?.cancel();
    _wsAnswerSub?.cancel();
    _wsCandidateSub?.cancel();
    _wsEndSub?.cancel();

    final signaling = SignalingService();
    if (callId != null) {
      signaling.subscribeToCallRoom(callId.toString());
    }
    if (channelName != null && channelName.isNotEmpty && channelName != callId?.toString()) {
      signaling.subscribeToCallRoom(channelName);
    }

    bool matchesSession(Map<String, dynamic> data) {
      final payload = (data['data'] is Map) ? data['data'] as Map<String, dynamic> : data;
      final dynamic evCallId = payload['call_id'] ?? payload['id'] ?? payload['session_id'] ?? data['call_id'] ?? data['id'];
      final dynamic evChannel = payload['channel_name'] ?? payload['room_name'] ?? payload['channel'] ?? data['channel_name'] ?? data['room_name'];
      
      if (evCallId != null && callId != null) {
        return evCallId.toString() == callId.toString();
      }
      if (evChannel != null && channelName != null && channelName.isNotEmpty) {
        return evChannel.toString() == channelName.toString();
      }
      return false;
    }

    _wsAcceptedSub = signaling.onCallAccepted.listen((data) {
      if (!matchesSession(data)) return;
      _log('WS_EVENT_CALL_ACCEPTED');
      onCallAccepted?.call(data);
      if (isCaller) {
        enforceLoudSpeakerphone();
      }
    });

    _wsOfferSub = signaling.onWebRTCOffer.listen((data) {
      if (!matchesSession(data)) return;
      _log('WS_EVENT_OFFER');
      _processSignalItem(data, isCaller, callId, channelName, onRemoteStreamConnected, onCallEnded);
    });

    _wsAnswerSub = signaling.onWebRTCAnswer.listen((data) {
      if (!matchesSession(data)) return;
      _log('WS_EVENT_ANSWER');
      _processSignalItem(data, isCaller, callId, channelName, onRemoteStreamConnected, onCallEnded);
    });

    _wsCandidateSub = signaling.onWebRTCICECandidate.listen((data) {
      if (!matchesSession(data)) return;
      _log('WS_EVENT_CANDIDATE');
      _processSignalItem(data, isCaller, callId, channelName, onRemoteStreamConnected, onCallEnded);
    });

    _wsEndSub = signaling.onCallEnded.listen((data) {
      if (!matchesSession(data)) return;
      _log('WS_EVENT_CALL_ENDED');
      onCallEnded?.call();
    });
  }

  void _startSignalingPolling(
    dynamic callId,
    String? channelName,
    bool isCaller,
    Function(MediaStream stream)? onRemoteStreamConnected,
    Function()? onCallEnded,
  ) {
    _signalingTimer?.cancel();
    _signalingTimer = null;
    if (_isDisposed || callId == null) return;

    // ⚡ If WebSockets is connected, WebSockets handles offer/answer/candidate in real-time.
    // HTTP Polling is strictly a slow fallback (every 3000ms) only when WebSockets is disconnected or before handshake.
    bool isFetching = false;

    _signalingTimer = Timer.periodic(const Duration(milliseconds: 3000), (timer) async {
      if (_isDisposed || _peerConnection == null) {
        timer.cancel();
        _signalingTimer = null;
        return;
      }

      // If peer is already connected and WebSockets is healthy, pause HTTP polling
      if ((_hasRemoteAnswer || _hasAnsweredOffer) && SignalingService().isConnected) {
        timer.cancel();
        _signalingTimer = null;
        return;
      }

      if (isFetching) return;
      isFetching = true;

      try {
        final signals = await CallApiService.receiveSignals(
          callId: callId,
          channelName: channelName,
          lastSignalId: _lastSignalId,
          autoRead: false,
        );

        if (_isDisposed || _peerConnection == null) return;

        for (final signal in signals) {
          if (_isDisposed || _peerConnection == null) break;
          final dynamic rawSigId = signal['id'];
          final int? parsedSigId = rawSigId is int ? rawSigId : int.tryParse(rawSigId?.toString() ?? '');
          if (parsedSigId != null && parsedSigId > _lastSignalId) {
            _lastSignalId = parsedSigId;
          }

          await _processSignalItem(signal, isCaller, callId, channelName, onRemoteStreamConnected, onCallEnded);
        }
      } catch (e) {
        _log('PollingError: $e');
      } finally {
        isFetching = false;
      }
    });
  }

  Future<void> _processSignalItem(
    Map signal,
    bool isCaller,
    dynamic callId,
    String? channelName,
    Function(MediaStream stream)? onRemoteStreamConnected,
    Function()? onCallEnded,
  ) async {
    if (_isDisposed) return;
    if (_peerConnection == null) {
      if (!_isDisposed) {
        _earlyPendingSignals.add(signal);
      }
      return;
    }

    dynamic rawPayload = signal['payload'];
    if (rawPayload is String) {
      try {
        rawPayload = jsonDecode(rawPayload);
      } catch (_) {}
    }
    final Map payload = (rawPayload is Map) ? Map.from(rawPayload) : Map.from(signal);

    final rawType = (signal['type'] ?? payload['type'] ?? signal['event'] ?? signal['signal_type'] ?? '').toString().toLowerCase();
    final signalId = signal['id']?.toString() ?? '${rawType}_${signal['created_at'] ?? signal.hashCode}';

    // Normalize signal type
    String type = rawType;
    if (rawType.contains('offer')) {
      type = 'offer';
    } else if (rawType.contains('answer')) {
      type = 'answer';
    } else if (rawType.contains('candidate') || rawType.contains('ice')) {
      type = 'candidate';
    } else if (rawType.contains('bye') ||
        rawType.contains('hangup') ||
        rawType.contains('ended') ||
        rawType.contains('cancel') ||
        rawType.contains('reject') ||
        rawType.contains('declined')) {
      type = 'call_ended';
    }

    // De-duplication check
    if (type == 'offer' && !_hasAnsweredOffer) {
      // Always allow unfulfilled offers to be processed
    } else if (type == 'candidate') {
      final candStr = payload['candidate']?.toString() ?? payload['ice_candidate']?.toString() ?? payload['iceCandidate']?.toString();
      final candSig = 'cand_${candStr.hashCode}';
      if (_processedSignalIds.contains(candSig)) return;
      _processedSignalIds.add(candSig);
    } else {
      if (_processedSignalIds.contains(signalId)) return;
      _processedSignalIds.add(signalId);
    }

    final senderRole = (payload['sender_role'] ?? signal['sender_role'])?.toString().toLowerCase();
    final senderId = (signal['sender_id'] ?? signal['user_id'] ?? payload['sender_id'] ?? payload['user_id'])?.toString();

    // Ignore self-emitted signals
    if (_currentUserId != null && senderId != null && senderId == _currentUserId) {
      return;
    }
    if (isCaller && senderRole == 'caller') {
      return;
    }
    if (!isCaller && senderRole == 'receiver') {
      return;
    }

    final action = (payload['action'] ?? payload['event'] ?? '').toString().toLowerCase();
    final status = (payload['status'] ?? payload['call_status'] ?? '').toString().toLowerCase();
    if (type == 'accepted' || type == 'accept' || action == 'call_accepted' || action == 'call.accepted' || status == 'connected' || status == 'accepted') {
      _log('CALL_ACCEPTED_SIGNAL_RECEIVED');
      onCallAccepted?.call(payload.isNotEmpty ? Map<String, dynamic>.from(payload) : Map<String, dynamic>.from(signal));
      return;
    }

    if (type == 'call_ended') {
      _signalingTimer?.cancel();
      _signalingTimer = null;
      _offerRebroadcastTimer?.cancel();
      _offerRebroadcastTimer = null;
      onCallEnded?.call();
      return;
    }

    if (isCaller) {
      // Caller processes Answer from Receiver
      if (type == 'answer' && !_hasRemoteAnswer) {
        final sdp = _extractSdp(signal, payload);
        if (sdp.isNotEmpty && _peerConnection != null) {
          answerState = 'Received';
          _log('ANSWER_RECEIVED_BY_CALLER (sdp len: ${sdp.length})');
          try {
            await _peerConnection!.setRemoteDescription(RTCSessionDescription(sdp, 'answer'));
            _hasRemoteAnswer = true;
            _offerRebroadcastTimer?.cancel();
            _offerRebroadcastTimer = null;
            _log('SET_REMOTE_DESCRIPTION_ANSWER_SUCCESS');
            await _drainPendingCandidates();
            enforceLoudSpeakerphone();
            // Keep polling active until ICE connects so late ICE candidates are never dropped when WS is disconnected
          } catch (e) {
            lastError = 'SetRemoteDescAnswerError: $e';
            _log('SetRemoteDescAnswerError: $e');
          }
        }
      } else if (type == 'candidate') {
        await _handleIncomingCandidate(payload);
      }
    } else {
      // Receiver processes Offer from Caller
      if (type == 'offer' && !_hasAnsweredOffer) {
        final sdp = _extractSdp(signal, payload);
        if (sdp.isNotEmpty && _peerConnection != null) {
          offerState = 'Received';
          _log('OFFER_RECEIVED_BY_RECEIVER (sdp len: ${sdp.length})');
          try {
            await _peerConnection!.setRemoteDescription(RTCSessionDescription(sdp, 'offer'));
            _hasAnsweredOffer = true;
            _log('SET_REMOTE_DESCRIPTION_OFFER_SUCCESS');
            await _drainPendingCandidates();

            final answer = await _peerConnection!.createAnswer({
              'mandatory': {
                'OfferToReceiveAudio': true,
                'OfferToReceiveVideo': true,
              },
              'optional': [],
            });

            await _peerConnection!.setLocalDescription(answer);
            await _drainPendingCandidates();
            answerState = 'Sent';
            _log('ANSWER_CREATED_AND_SENT (sdp len: ${answer.sdp?.length ?? 0})');

            final sendSdp = optimizeSdp(answer.sdp ?? '');
            await CallApiService.sendSignal(
              callId: callId,
              channelName: channelName,
              type: 'answer',
              payload: {
                'sdp': sendSdp,
                'type': answer.type ?? 'answer',
                'sender_role': 'receiver',
                'sender_id': _currentUserId,
              },
            );

            enforceLoudSpeakerphone();
            // Keep polling active until ICE connects so late ICE candidates from caller are never dropped
          } catch (e) {
            lastError = 'SetRemoteDescOfferError: $e';
            _log('SetRemoteDescOfferError: $e');
          }
        }
      } else if (type == 'candidate') {
        await _handleIncomingCandidate(payload);
      }
    }
  }

  Future<void> _handleIncomingCandidate(Map payload) async {
    String? candidateStr;
    String? sdpMid;
    dynamic sdpMLineIndex;

    dynamic rawCandidate = payload['candidate'] ?? payload['ice_candidate'] ?? payload['iceCandidate'];
    if (rawCandidate is Map) {
      candidateStr = rawCandidate['candidate']?.toString();
      sdpMid = rawCandidate['sdpMid']?.toString() ?? rawCandidate['sdp_mid']?.toString();
      sdpMLineIndex = rawCandidate['sdpMLineIndex'] ?? rawCandidate['sdp_mline_index'];
    } else if (rawCandidate != null) {
      candidateStr = rawCandidate.toString();
      sdpMid = payload['sdpMid']?.toString() ?? payload['sdp_mid']?.toString();
      sdpMLineIndex = payload['sdpMLineIndex'] ?? payload['sdp_mline_index'];
    }

    if (candidateStr != null && candidateStr.trim().isNotEmpty) {
      final int mLineIdx = sdpMLineIndex is int
          ? sdpMLineIndex
          : int.tryParse(sdpMLineIndex?.toString() ?? '0') ?? 0;

      iceCandidatesReceived++;
      _log('ICE_CANDIDATE_RECEIVED (#$iceCandidatesReceived)');
      final cand = RTCIceCandidate(candidateStr.trim(), sdpMid, mLineIdx);

      final remoteDesc = await _peerConnection?.getRemoteDescription();
      if (remoteDesc != null && remoteDesc.sdp != null && remoteDesc.sdp!.isNotEmpty) {
        try {
          await _peerConnection?.addCandidate(cand);
          _log('CANDIDATE_ADDED_TO_PEER');
        } catch (e) {
          _log('AddCandidateError: $e');
        }
      } else {
        _pendingIceCandidates.add(cand);
        _log('CANDIDATE_QUEUED_PENDING_REMOTE_DESC (Total: ${_pendingIceCandidates.length})');
      }
    }
  }

  Future<void> _drainPendingCandidates() async {
    if (_peerConnection == null || _pendingIceCandidates.isEmpty) return;
    _log('DRAINING_${_pendingIceCandidates.length}_PENDING_CANDIDATES');
    for (final cand in List<RTCIceCandidate>.from(_pendingIceCandidates)) {
      try {
        await _peerConnection!.addCandidate(cand);
      } catch (e) {
        _log('DrainCandidateError: $e');
      }
    }
    _pendingIceCandidates.clear();
  }

  Future<void> switchCamera() async {
    if (_localStream != null) {
      final videoTrack = _localStream!.getVideoTracks().firstOrNull;
      if (videoTrack != null) {
        try {
          await Helper.switchCamera(videoTrack);
        } catch (_) {}
      }
    }
  }

  /// Mute or unmute local microphone track
  void setAudioMuted(bool isMuted) {
    if (_localStream != null) {
      for (final track in _localStream!.getAudioTracks()) {
        track.enabled = !isMuted;
      }
    }
  }

  /// Mute or unmute incoming remote audio stream (silencing other party)
  void setRemoteAudioMuted(bool isMuted) {
    if (_remoteStream != null) {
      for (final track in _remoteStream!.getAudioTracks()) {
        track.enabled = !isMuted;
      }
    }
  }

  /// Mute or unmute all call audio (both mic and incoming speaker sound)
  void setCallMuted(bool isMuted) {
    setAudioMuted(isMuted);
    setRemoteAudioMuted(isMuted);
  }

  void toggleMute(bool isMuted) {
    setCallMuted(isMuted);
  }

  void toggleCamera(bool isOff) {
    if (_localStream != null) {
      for (final track in _localStream!.getVideoTracks()) {
        track.enabled = !isOff;
      }
    }
  }

  Future<void> toggleSpeakerphone(bool isSpeaker) async {
    try {
      await Helper.setSpeakerphoneOn(isSpeaker);
      _isSpeakerOn = isSpeaker;
    } catch (_) {}
  }

  Future<void> dispose() async {
    _isDisposed = true;

    _signalingTimer?.cancel();
    _signalingTimer = null;
    _speakerphonePulseTimer?.cancel();
    _speakerphonePulseTimer = null;
    _offerRebroadcastTimer?.cancel();
    _offerRebroadcastTimer = null;

    _wsAcceptedSub?.cancel();
    _wsAcceptedSub = null;
    _wsOfferSub?.cancel();
    _wsOfferSub = null;
    _wsAnswerSub?.cancel();
    _wsAnswerSub = null;
    _wsCandidateSub?.cancel();
    _wsCandidateSub = null;
    _wsEndSub?.cancel();
    _wsEndSub = null;

    _processedSignalIds.clear();
    _pendingIceCandidates.clear();
    _earlyPendingSignals.clear();

    try {
      SignalingService().leaveCallRoom();
    } catch (_) {}

    if (_peerConnection != null) {
      try {
        await _peerConnection!.close();
      } catch (_) {}
      _peerConnection = null;
    }

    if (_localStream != null) {
      for (final track in _localStream!.getTracks()) {
        try {
          track.stop();
        } catch (_) {}
      }
      _localStream = null;
    }

    if (_remoteStream != null) {
      for (final track in _remoteStream!.getTracks()) {
        try {
          track.stop();
        } catch (_) {}
      }
      _remoteStream = null;
    }

    try {
      if (localRenderer.srcObject != null) {
        localRenderer.srcObject = null;
      }
    } catch (_) {}
    try {
      if (remoteRenderer.srcObject != null) {
        remoteRenderer.srcObject = null;
      }
    } catch (_) {}
    try {
      await localRenderer.dispose();
    } catch (_) {}
    try {
      await remoteRenderer.dispose();
    } catch (_) {}

    _isInitialized = false;
    _hasRemoteAnswer = false;
    _hasAnsweredOffer = false;
  }
}
