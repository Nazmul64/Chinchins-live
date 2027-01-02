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
  await LiveSyncService.instance.init();

  // Start real-time sync & profile icons sync immediately (no 1.8s delay)
  LiveSyncService.instance.start();
  CustomerProfileIconService.syncIconsBackground();
  Future.delayed(const Duration(milliseconds: 1200), () {
    AppCacheService.prefetchAllStaticData();
  });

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
      valueListenable: LiveSyncService.instance.appColorsNotifier,
      builder: (context, appColors, _) {
        return ValueListenableBuilder<Map<String, dynamic>?>(
          valueListenable: LiveSyncService.instance.globalAppThemeNotifier,
          builder: (context, globalTheme, _) {
            return ValueListenableBuilder<Map<String, dynamic>?>(
              valueListenable: LiveSyncService.instance.userActiveThemeNotifier,
              builder: (context, userTheme, _) {
                final activeTheme = userTheme ?? globalTheme;
                final bool useCustomPalette = appColors != null && appColors['is_custom_active'] == true;

                final primary = _parseHexColor(activeTheme?['primary_color']) ??
                    (useCustomPalette ? _parseHexColor(appColors['primary_color']) : null);
                final secondary = useCustomPalette ? _parseHexColor(appColors['secondary_color']) : null;
                final bg = _parseHexColor(activeTheme?['background_color']) ??
                    (useCustomPalette ? _parseHexColor(appColors['background_color']) : null);
                final surface = useCustomPalette ? _parseHexColor(appColors['surface_color']) : null;
                final btnStart = useCustomPalette ? _parseHexColor(appColors['button_start_color']) : null;
                final btnText = useCustomPalette ? _parseHexColor(appColors['button_text_color']) : null;
                final navBg = useCustomPalette ? _parseHexColor(appColors['nav_bar_bg_color']) : null;
                final navActive = useCustomPalette ? _parseHexColor(appColors['nav_bar_active_color']) : null;

                final base = AppTheme.darkTheme;
                final hasAnyOverride = primary != null || secondary != null || bg != null || surface != null || btnStart != null || navBg != null;
                final effectiveThemeData = hasAnyOverride
                    ? base.copyWith(
                        primaryColor: primary ?? base.primaryColor,
                        scaffoldBackgroundColor: bg ?? base.scaffoldBackgroundColor,
                        cardColor: surface ?? base.cardColor,
                        colorScheme: base.colorScheme.copyWith(
                          primary: primary ?? base.colorScheme.primary,
                          secondary: secondary ?? base.colorScheme.secondary,
                          surface: surface ?? bg ?? base.colorScheme.surface,
                        ),
                        elevatedButtonTheme: btnStart != null
                            ? ElevatedButtonThemeData(
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: btnStart,
                                  foregroundColor: btnText ?? Colors.white,
                                ),
                              )
                            : base.elevatedButtonTheme,
                        bottomNavigationBarTheme: base.bottomNavigationBarTheme.copyWith(
                          backgroundColor: navBg ?? base.bottomNavigationBarTheme.backgroundColor,
                          selectedItemColor: navActive ?? primary ?? base.bottomNavigationBarTheme.selectedItemColor,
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
      },
    );
  }
}