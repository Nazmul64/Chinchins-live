import 'dart:async';
import 'dart:convert';
import 'package:dart_pusher_channels/dart_pusher_channels.dart';
import 'package:flutter/foundation.dart';
import '../../../core/constants/api_constants.dart';
import '../../../core/services/live_gift_reverb_service.dart';
import '../../auth/services/auth_api_service.dart';

/// Authenticated Laravel Reverb Realtime Event Handler for Co-host / VS Live Streaming.
///
/// Reuses the existing `LiveGiftReverbService` WebSocket client (zero duplicate sockets)
/// and provides `event_id` deduplication so duplicate events NEVER trigger duplicate VS animations.
class CohostReverbService {
  static final CohostReverbService _instance = CohostReverbService._internal();
  factory CohostReverbService() => _instance;
  CohostReverbService._internal();

  final Set<String> _processedEventIds = {};
  final Map<String, Channel> _channels = {};
  final Map<String, List<StreamSubscription>> _subs = {};

  final StreamController<Map<String, dynamic>> _eventController =
      StreamController<Map<String, dynamic>>.broadcast();
  Stream<Map<String, dynamic>> get eventStream => _eventController.stream;

  static const List<String> _cohostEvents = [
    'CohostInvitationReceived',
    'CohostInvitationAccepted',
    'CohostInvitationRejected',
    'CohostInvitationCancelled',
    'CohostInvitationExpired',
    'CohostSessionCreated',
    'CohostSessionStarted',
    'CohostParticipantJoined',
    'CohostParticipantLeft',
    'CohostParticipantRemoved',
    'CohostConnectionUpdated',
    'CohostSessionEnded',
  ];

  Future<void> subscribeToPrivateChannel(String channelName) async {
    final fullChannel = channelName.startsWith('private-') ? channelName : 'private-$channelName';
    if (_channels.containsKey(fullChannel)) return;

    final reverb = LiveGiftReverbService();
    await reverb.init();
    final client = reverb.pusherClient;
    if (client == null || client.isDisposed) return;

    final token = await AuthApiService.getToken();
    final authEndpoint = Uri.parse('${ApiConstants.baseUrl}/broadcasting/auth');

    final channel = client.privateChannel(
      fullChannel,
      authorizationDelegate: EndpointAuthorizableChannelTokenAuthorizationDelegate.forPrivateChannel(
        authorizationEndpoint: authEndpoint,
        headers: {
          'Accept': 'application/json',
          if (token != null && token.isNotEmpty) 'Authorization': 'Bearer $token',
        },
      ),
    );

    final subs = <StreamSubscription>[];
    for (final evtName in _cohostEvents) {
      subs.add(
        channel.bind(evtName).listen((event) {
          _handleRawEvent(evtName, event.data);
        }),
      );
      // Also listen with Laravel's leading dot format if emitted
      subs.add(
        channel.bind('.$evtName').listen((event) {
          _handleRawEvent(evtName, event.data);
        }),
      );
    }

    _channels[fullChannel] = channel;
    _subs[fullChannel] = subs;
    channel.subscribeIfNotUnsubscribed();
    debugPrint('[CohostReverb] Subscribed to $fullChannel');
  }

  Future<void> subscribeUserChannel(int userId) async {
    await subscribeToPrivateChannel('user.$userId');
  }

  Future<void> subscribeLiveRoomChannel(int liveRoomId) async {
    await subscribeToPrivateChannel('live-room.$liveRoomId');
  }

  Future<void> subscribeSessionChannel(int sessionId) async {
    await subscribeToPrivateChannel('cohost-session.$sessionId');
  }

  void _handleRawEvent(String eventName, dynamic rawData) {
    try {
      Map<String, dynamic> payload = {};
      if (rawData is String && rawData.isNotEmpty) {
        final decoded = jsonDecode(rawData);
        if (decoded is Map) payload = Map<String, dynamic>.from(decoded);
      } else if (rawData is Map) {
        payload = Map<String, dynamic>.from(rawData);
      }

      // Idempotency protection via event_id UUID
      final eventId = payload['event_id']?.toString();
      if (eventId != null && eventId.isNotEmpty) {
        if (_processedEventIds.contains(eventId)) {
          debugPrint('[CohostReverb] Skipping duplicate event $eventName ($eventId)');
          return;
        }
        _processedEventIds.add(eventId);
        if (_processedEventIds.length > 400) {
          _processedEventIds.remove(_processedEventIds.first);
        }
      }

      payload['event_name'] = eventName;
      _eventController.add(payload);
    } catch (e) {
      debugPrint('[CohostReverb] Parse error for $eventName: $e');
    }
  }

  Future<void> unsubscribeChannel(String channelName) async {
    final fullChannel = channelName.startsWith('private-') ? channelName : 'private-$channelName';
    final subs = _subs.remove(fullChannel);
    if (subs != null) {
      for (final s in subs) {
        await s.cancel();
      }
    }
    final ch = _channels.remove(fullChannel);
    ch?.unsubscribe();
  }
}
