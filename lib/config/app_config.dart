import 'package:flutter/foundation.dart' show kIsWeb;

class AppConfig {
  static const bool isLocalMode = kIsWeb;

  // Base REST API URL
  static const String baseUrl = isLocalMode
      ? 'http://127.0.0.1:8000/api'
      : 'https://chinchins.live/api';

  // WebSocket & Reverb (Pusher) Credentials
  static const String reverbAppKey = 'chinchins-key';
  static const String reverbHost = isLocalMode ? '127.0.0.1' : 'chinchins.live';
  static const int reverbPort = isLocalMode ? 8080 : 443;
  static const int reverbWsPort = 8080;
  static const int reverbWssPort = isLocalMode ? 8080 : 443;
  static const bool reverbUseTLS = !isLocalMode;
  static const String reverbScheme = isLocalMode ? 'http' : 'https';
  static const String reverbWsPath = '/ws';
  static const String authEndpoint = isLocalMode
      ? 'http://127.0.0.1:8000/api/broadcasting/auth'
      : 'https://chinchins.live/api/broadcasting/auth';

  // WebRTC ICE Servers (STUN/TURN) Config
  static const Map<String, dynamic> rtcConfiguration = {
    'iceServers': [
      {
        'urls': [
          'stun:stun.l.google.com:19302',
          'stun:stun1.l.google.com:19302',
          'stun:stun2.l.google.com:19302',
          'stun:stun.cloudflare.com:3478',
          'stun:chinchins.live:3478',
        ],
      },
      {
        'urls': [
          'turn:chinchins.live:3478?transport=udp',
          'turn:chinchins.live:3478?transport=tcp',
        ],
        'username': 'chinchins',
        'credential': 'ChinchinsSecret2026TurnKey',
      },
      {
        'urls': [
          'turn:openrelay.metered.ca:443',
          'turn:openrelay.metered.ca:443?transport=tcp',
        ],
        'username': 'openrelay',
        'credential': 'openrelay',
      },
    ],
  };
}

