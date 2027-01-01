import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'core/services/app_cache_service.dart';
import 'core/services/customer_profile_icon_service.dart';
import 'core/services/firebase_push_service.dart';
import 'core/services/foreground_task_service.dart';
import 'core/services/fast_api_client.dart';
import 'core/services/hive_cache_service.dart';
import 'core/services/live_sync_service.dart';
import 'core/services/local_vault.dart';
import 'core/services/screen_protection_service.dart';
import 'core/theme/app_theme.dart';
import 'core/utils/app_logger.dart';
import 'features/auth/screens/splash_screen.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  AppLogger.navigatorKey = ChinchinsLiveApp.navigatorKey;

  // ⚡ Initialize Firebase Core & Messaging (Real FCM Push Notifications)
  await FirebasePushService.init();

  // ⚡ Initialize Foreground Task & CallKit for background VPS calling
  ForegroundTaskService.init();

  // ⚡ Initialize L1/L2 Local Fast Storage, Hive & Disk Caches
  await HiveCacheService.init();
  await FastApiClient.init();
  await LocalVault.init();
  await CustomerProfileIconService.init();

  // ⚡ Fast In-Memory Static Data Pre-fetching (Non-blocking)
  AppCacheService.prefetchAllStaticData();
  CustomerProfileIconService.syncIconsBackground();
  LiveSyncService.instance.start();

  // Allow screenshots and screen recording
  await ScreenProtectionService.instance.allowScreenshots();

  // Global Flutter framework error handling
  FlutterError.onError = (FlutterErrorDetails details) {
    AppLogger.error('FlutterError', details.exceptionAsString(), details.stack);
    FlutterError.presentError(details);
  };

  // Global Platform / Async error handling
  PlatformDispatcher.instance.onError = (error, stack) {
    AppLogger.error('PlatformDispatcher', error.toString(), stack);
    return true;
  };

  AppLogger.info('AppInit', 'Chinchins Live Production Active');
  // Set system UI overlay style to dark with translucent navigation
  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: Brightness.light,
      systemNavigationBarColor: Color(0xFF12101E),
      systemNavigationBarIconBrightness: Brightness.light,
    ),
  );

  runApp(const ChinchinsLiveApp());
}

class ChinchinsLiveApp extends StatelessWidget {
  static final GlobalKey<NavigatorState> navigatorKey = GlobalKey<NavigatorState>();

  const ChinchinsLiveApp({super.key});

  Color? _parseHexColor(dynamic hex) {
    if (hex == null) return null;
    final clean = hex.toString().replaceAll('#', '').trim();
    if (clean.length == 6) {
      final v = int.tryParse('FF$clean', radix: 16);
      if (v != null) return Color(v);
    } else if (clean.length == 8) {
      final v = int.tryParse(clean, radix: 16);
      if (v != null) return Color(v);
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<Map<String, dynamic>?>(
      valueListenable: LiveSyncService.instance.globalAppThemeNotifier,
      builder: (context, globalTheme, _) {
        return ValueListenableBuilder<Map<String, dynamic>?>(
          valueListenable: LiveSyncService.instance.userActiveThemeNotifier,
          builder: (context, userTheme, __) {
            final activeTheme = userTheme ?? globalTheme;
            final primary = _parseHexColor(activeTheme?['primary_color']);
            final bg = _parseHexColor(activeTheme?['background_color']);

            final base = AppTheme.darkTheme;
            final effectiveThemeData = (primary != null || bg != null)
                ? base.copyWith(
                    primaryColor: primary ?? base.primaryColor,
                    scaffoldBackgroundColor: bg ?? base.scaffoldBackgroundColor,
                    colorScheme: base.colorScheme.copyWith(
                      primary: primary ?? base.colorScheme.primary,
                      surface: bg ?? base.colorScheme.surface,
                    ),
                  )
                : base;

            return MaterialApp(
              navigatorKey: navigatorKey,
              title: 'Chinchins Live',
              debugShowCheckedModeBanner: false,
              theme: effectiveThemeData,
              home: const SplashScreen(),
            );
          },
        );
      },
    );
  }
}