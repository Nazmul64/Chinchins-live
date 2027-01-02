import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import '../constants/api_constants.dart';
import '../widgets/cached_image_loader.dart';
import 'country_service.dart';
import 'customer_profile_icon_service.dart';
import 'gifts_api_service.dart';
import 'live_gift_reverb_service.dart';
import 'signaling_service.dart';
import '../../features/auth/services/auth_api_service.dart';
import '../../features/call/services/streaming_service.dart';
import '../../features/wallet/services/wallet_api_service.dart';

class LiveSyncEvent {
  final Set<String> changedDomains;
  final Map<String, dynamic>? user;
  final bool userChanged;

  const LiveSyncEvent({
    required this.changedDomains,
    this.user,
    this.userChanged = false,
  });

  bool hasAny(Iterable<String> domains) {
    if (changedDomains.contains('global')) return true;
    for (final d in domains) {
      if (changedDomains.contains(d)) return true;
    }
    return false;
  }
}

/// Global Zero-Reload Real-Time Sync Engine ("AJAX" Poller).
/// Polls GET /api/live-sync every 2 seconds and broadcasts domain version changes
/// + live user wallet/KYC/level/lock/gifts state across all active Flutter screens.
class LiveSyncService {
  LiveSyncService._();
  static final LiveSyncService instance = LiveSyncService._();

  final StreamController<LiveSyncEvent> _controller =
      StreamController<LiveSyncEvent>.broadcast();

  Stream<LiveSyncEvent> get stream => _controller.stream;

  Timer? _timer;
  bool _inFlight = false;
  final Map<String, int> _versions = {};
  Map<String, dynamic>? _lastUser;
  bool _initialized = false;

  /// Live Global App Theme activated by Admin (affects entire app live via AJAX).
  final ValueNotifier<Map<String, dynamic>?> globalAppThemeNotifier = ValueNotifier(null);

  /// Live Personal Theme equipped by THIS user (affects ONLY this user's app/stream live via AJAX).
  final ValueNotifier<Map<String, dynamic>?> userActiveThemeNotifier = ValueNotifier(null);

  /// Live Admin App Colors Studio palette (background, surface, buttons, nav bar, text, gold — AJAX).
  final ValueNotifier<Map<String, dynamic>?> appColorsNotifier = ValueNotifier(null);

  /// Live Admin "All Buttons" custom icon URLs map (Bottom Nav + 1-to-1 Call / Live Stream — AJAX).
  final ValueNotifier<Map<String, String?>> appButtonsNotifier = ValueNotifier({});

  Color? colorToken(String key) {
    final map = appColorsNotifier.value;
    if (map == null || map['is_custom_active'] != true) return null;
    final raw = map[key]?.toString().replaceAll('#', '').trim() ?? '';
    if (raw.length == 6) {
      final v = int.tryParse('FF$raw', radix: 16);
      if (v != null) return Color(v);
    }
    return null;
  }

  String? buttonIconUrl(String key) {
    final v = appButtonsNotifier.value[key];
    return (v != null && v.isNotEmpty) ? v : null;
  }

  Map<String, dynamic>? get latestUser => _lastUser;
  Map<String, dynamic>? get effectiveTheme => userActiveThemeNotifier.value ?? globalAppThemeNotifier.value;

  static const String _prefButtonsKey = 'live_sync_app_buttons_v1';
  static const String _prefColorsKey = 'live_sync_app_colors_v1';
  static const String _prefGlobalThemeKey = 'live_sync_global_theme_v1';
  bool _cacheLoaded = false;

  /// Restore persisted Admin button icons, colors & global theme from local disk (0ms at app launch).
  Future<void> init() async {
    if (_cacheLoaded) return;
    _cacheLoaded = true;
    try {
      final prefs = await SharedPreferences.getInstance();
      final rawButtons = prefs.getString(_prefButtonsKey);
      if (rawButtons != null && rawButtons.isNotEmpty) {
        final decoded = jsonDecode(rawButtons);
        if (decoded is Map) {
          final map = <String, String?>{};
          decoded.forEach((k, v) => map[k.toString()] = v?.toString());
          if (map.isNotEmpty) {
            appButtonsNotifier.value = map;
          }
        }
      }
      final rawColors = prefs.getString(_prefColorsKey);
      if (rawColors != null && rawColors.isNotEmpty) {
        final decoded = jsonDecode(rawColors);
        if (decoded is Map) {
          appColorsNotifier.value = Map<String, dynamic>.from(decoded);
        }
      }
      final rawTheme = prefs.getString(_prefGlobalThemeKey);
      if (rawTheme != null && rawTheme.isNotEmpty) {
        final decoded = jsonDecode(rawTheme);
        if (decoded is Map) {
          globalAppThemeNotifier.value = Map<String, dynamic>.from(decoded);
        }
      }
    } catch (_) {}
  }

  /// Precache all bottom navigation & call button icon URLs into Flutter image cache.
  Future<void> precacheButtonIcons(BuildContext context) async {
    final urls = appButtonsNotifier.value.values.where((v) => v != null && v.isNotEmpty);
    if (urls.isEmpty) return;
    await CachedImageLoader.precacheUrls(context, urls, limit: 20, memCacheWidth: 128);
  }

  /// Start the global real-time sync loop (immediate first poll + 2.5s AJAX sync, guarded by _inFlight).
  void start() {
    if (_timer != null && _timer!.isActive) return;
    unawaited(_pollOnce());
    _timer = Timer.periodic(const Duration(milliseconds: 2500), (_) => _pollOnce());
  }

  void stop() {
    _timer?.cancel();
    _timer = null;
  }

  /// Convenience helper for screens to react to specific admin domains or user state changes.
  StreamSubscription<LiveSyncEvent> onDomains(
    Set<String> domains,
    VoidCallback callback, {
    bool onUserChange = false,
  }) {
    return stream.listen((event) {
      if (event.hasAny(domains) || (onUserChange && event.userChanged)) {
        callback();
      }
    });
  }

  Future<void> pollNow() => _pollOnce();

  Future<void> _pollOnce() async {
    if (_inFlight) return;
    _inFlight = true;
    try {
      final token = await AuthApiService.getToken();
      final headers = <String, String>{
        'Accept': 'application/json',
        'Cache-Control': 'no-cache',
      };
      if (token != null && token.isNotEmpty) {
        headers['Authorization'] = 'Bearer $token';
      }

      final uri = Uri.parse('${ApiConstants.baseUrl}/live-sync?_t=${DateTime.now().millisecondsSinceEpoch}');
      final res = await http.get(uri, headers: headers).timeout(const Duration(seconds: 4));

      if (res.statusCode != 200) return;
      final body = jsonDecode(res.body);
      if (body is! Map) return;

      final rawVersions = body['versions'];
      final changed = <String>{};

      if (rawVersions is Map) {
        rawVersions.forEach((key, val) {
          final k = key.toString();
          final v = int.tryParse('$val') ?? 0;
          if (_initialized) {
            final prev = _versions[k];
            if (prev != null && v > prev) {
              changed.add(k);
            }
          }
          _versions[k] = v;
        });
      }

      // Live Global App Theme (Admin-controlled)
      final nextGlobalTheme = body['global_app_theme'] is Map
          ? Map<String, dynamic>.from(body['global_app_theme'] as Map)
          : null;
      if ('${globalAppThemeNotifier.value?['id']}_${globalAppThemeNotifier.value?['asset_url']}' !=
          '${nextGlobalTheme?['id']}_${nextGlobalTheme?['asset_url']}') {
        globalAppThemeNotifier.value = nextGlobalTheme;
        unawaited(SharedPreferences.getInstance().then((p) {
          if (nextGlobalTheme != null) {
            p.setString(_prefGlobalThemeKey, jsonEncode(nextGlobalTheme));
          } else {
            p.remove(_prefGlobalThemeKey);
          }
        }));
        if (_initialized) changed.add('themes');
      }

      // Live Admin App Colors Studio palette
      if (body['app_colors'] is Map) {
        final nextColors = Map<String, dynamic>.from(body['app_colors'] as Map);
        final nextSig = jsonEncode(nextColors);
        final prevSig = appColorsNotifier.value != null ? jsonEncode(appColorsNotifier.value) : '';
        if (nextSig != prevSig) {
          appColorsNotifier.value = nextColors;
          unawaited(SharedPreferences.getInstance().then((p) => p.setString(_prefColorsKey, nextSig)));
          if (_initialized) changed.add('app_colors');
        }
      }

      // Live Streaming Engine mutual exclusivity (Agora Cloud ONLY vs VPS LiveKit/Reverb ONLY)
      if (body['streaming_engine'] is Map) {
        final eng = Map<String, dynamic>.from(body['streaming_engine'] as Map);
        final prevAgora = StreamingService.cachedIsAgora;
        StreamingService.syncDriverFromConfig(eng);
        if (StreamingService.cachedIsAgora) {
          // Agora active => strictly stop Laravel Reverb / VPS WebSockets
          if (SignalingService().isConnected) {
            SignalingService().disconnect();
          }
          if (LiveGiftReverbService().isConnected) {
            LiveGiftReverbService().init(); // triggers immediate Agora-mode disconnect
          }
        } else if (prevAgora && !StreamingService.cachedIsAgora) {
          // Switched to VPS Hosting => strictly disable Agora & reconnect Laravel Reverb WebSockets live!
          final authTok = await AuthApiService.getToken();
          if (authTok != null && authTok.isNotEmpty) {
            SignalingService().init(authTok);
          }
          LiveGiftReverbService().init();
        }
        if (_initialized && prevAgora != StreamingService.cachedIsAgora) {
          changed.add('streaming_engine');
        }
      }

      // Live Admin "All Buttons" custom icon URLs
      if (body['app_buttons'] is Map) {
        final nextBtns = <String, String?>{};
        (body['app_buttons'] as Map).forEach((k, v) {
          nextBtns[k.toString()] = v?.toString();
        });
        final nextSig = jsonEncode(nextBtns);
        final prevSig = jsonEncode(appButtonsNotifier.value);
        if (nextSig != prevSig) {
          appButtonsNotifier.value = nextBtns;
          unawaited(SharedPreferences.getInstance().then((p) => p.setString(_prefButtonsKey, nextSig)));
          if (_initialized) changed.add('app_buttons');
        }
      }

      bool userChanged = false;
      Map<String, dynamic>? liveUser;
      if (body['user'] is Map) {
        liveUser = Map<String, dynamic>.from(body['user'] as Map);
        final liveCoins = int.tryParse('${liveUser['coins'] ?? 0}') ?? 0;
        WalletApiService.updateCachedCoins(liveCoins);

        final nextUserTheme = liveUser['active_theme'] is Map
            ? Map<String, dynamic>.from(liveUser['active_theme'] as Map)
            : null;
        if ('${userActiveThemeNotifier.value?['id']}_${userActiveThemeNotifier.value?['asset_url']}' !=
            '${nextUserTheme?['id']}_${nextUserTheme?['asset_url']}') {
          userActiveThemeNotifier.value = nextUserTheme;
          if (_initialized) userChanged = true;
        }

        if (_lastUser != null) {
          const watchKeys = [
            'coins',
            'beans',
            'level_number',
            'is_verified',
            'kyc_status',
            'is_locked',
            'svip_level',
            'svip_frame_url',
            'gifts_received_count',
            'gifts_received_total',
          ];
          for (final wk in watchKeys) {
            if ('${_lastUser![wk]}' != '${liveUser[wk]}') {
              userChanged = true;
              break;
            }
          }
        }
        _lastUser = liveUser;
      }

      if (!_initialized) {
        _initialized = true;
        return;
      }

      // Auto-sync global caches when specific admin domains change
      if (changed.contains('profile_ui')) {
        CustomerProfileIconService.syncIconsBackground();
      }
      if (changed.contains('gifts')) {
        GiftsApiService.invalidateCache();
      }
      if (changed.contains('countries') || changed.contains('global')) {
        CountryService.invalidateCache();
        CountryService.getCountries(forceRefresh: true);
      }

      if (changed.isNotEmpty || userChanged) {
        _controller.add(LiveSyncEvent(
          changedDomains: changed,
          user: liveUser,
          userChanged: userChanged,
        ));
      }
    } catch (e) {
      if (kDebugMode) {
        // Silent background poll
      }
    } finally {
      _inFlight = false;
    }
  }
}
