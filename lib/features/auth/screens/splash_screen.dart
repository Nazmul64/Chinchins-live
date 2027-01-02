import 'dart:async';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import '../../../core/services/app_cache_service.dart';
import '../../../core/services/app_preloader.dart';
import '../../../core/services/customer_profile_icon_service.dart';
import '../../../core/services/fast_api_client.dart';
import '../../../core/services/gifts_api_service.dart';
import '../../../core/services/live_sync_service.dart';
import '../../../core/services/preloader_service.dart';
import '../../../core/services/profile_api_service.dart';
import '../../../core/widgets/cached_image_loader.dart';
import '../../../core/theme/app_colors.dart';
import '../../navigation/screens/main_navigation_screen.dart';
import '../../wallet/services/vip_cards_api_service.dart';
import '../../wallet/services/wallet_api_service.dart';
import '../../../core/services/device_registration_service.dart';
import '../services/auth_api_service.dart';
import 'login_screen.dart';

class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> with SingleTickerProviderStateMixin {
  late AnimationController _animController;
  late Animation<double> _scaleAnimation;
  late Animation<double> _fadeAnimation;

  @override
  void initState() {
    super.initState();
    _animController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1000),
    );

    _scaleAnimation = Tween<double>(begin: 0.8, end: 1.0).animate(
      CurvedAnimation(parent: _animController, curve: Curves.easeOutBack),
    );

    _fadeAnimation = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(parent: _animController, curve: Curves.easeIn),
    );

    _animController.forward();
    _checkAuthentication();
  }

  bool _isRasterImageUrl(String? raw) {
    if (raw == null || raw.isEmpty) return false;
    final lower = raw.split('?').first.toLowerCase();
    if (!(lower.startsWith('http://') || lower.startsWith('https://'))) return false;
    // Skip SVGs, videos, SVGA, Lottie JSON — Flutter's raster image decoder cannot decode them
    if (lower.endsWith('.svg') ||
        lower.endsWith('.mp4') ||
        lower.endsWith('.webm') ||
        lower.endsWith('.mov') ||
        lower.endsWith('.m4v') ||
        lower.endsWith('.svga') ||
        lower.endsWith('.json')) {
      return false;
    }
    return lower.endsWith('.png') ||
        lower.endsWith('.jpg') ||
        lower.endsWith('.jpeg') ||
        lower.endsWith('.webp') ||
        lower.endsWith('.gif');
  }

  void _safePrecache(String? url) {
    if (!_isRasterImageUrl(url) || !mounted) return;
    precacheImage(
      CachedNetworkImageProvider(url!),
      context,
      onError: (_, __) {},
    ).catchError((_) {});
  }

  void _precachePackageAndGiftImages() {
    try {
      // 1. Precache fallback & cached gifts in memory (raster images only)
      final gifts = GiftsApiService.cachedCatalog ?? GiftsApiService.getFallbackGifts();
      for (final g in gifts) {
        _safePrecache(g.iconUrl);
      }

      // 2. Precache diamond packages & payment icons (raster images only)
      final packages = WalletApiService.getCachedPackagesSync();
      for (final pkg in packages) {
        final iconUrl = pkg['icon_url'] ?? pkg['icon'] ?? pkg['image_url'];
        _safePrecache(iconUrl?.toString());
      }

      // 3. Precache Home Floating VIP / Extra Gems banner image (skip videos/SVGs)
      final floating = VipCardsApiService.getCachedFloatingBanner();
      if (floating != null) {
        _safePrecache(floating['image_url']?.toString());
      }

      // 4. Precache Bottom Nav & Profile Menu Icons + first 10 cached Home Feed avatars
      unawaited(LiveSyncService.instance.precacheButtonIcons(context));
      unawaited(CustomerProfileIconService.precacheAllIcons(context));
      final cachedFeed = ProfileApiService.getCachedHomeFeed();
      if (cachedFeed.isNotEmpty) {
        unawaited(CachedImageLoader.precacheUrls(
          context,
          cachedFeed.take(10).map((m) => m.avatarUrl),
          limit: 10,
          memCacheWidth: 480,
        ));
      }
    } catch (_) {}
  }

  Future<void> _checkAuthentication() async {
    final startTime = DateTime.now();

    // 1. Initialize fast cache layer and check saved token in parallel
    await FastApiClient.init();
    final token = await AuthApiService.getToken();
    final savedUser = await AuthApiService.getSavedUser();

    // Kick off global static pre-fetch (gifts, payment gateways, coin packages, floating banner) in parallel
    unawaited(AppCacheService.prefetchAllStaticData());
    unawaited(AppPreloader.initAppData());
    unawaited(VipCardsApiService.getFloatingBanner());

    // Precache all diamond package and gift images immediately into Flutter image cache
    if (mounted) {
      _precachePackageAndGiftImages();
    }

    // If authenticated, kick off background session & essential preloading in parallel immediately
    if (token != null && token.isNotEmpty) {
      unawaited(AuthApiService.syncSessionInBackground());
      unawaited(DeviceRegistrationService.registerDevice());
      PreloaderService.preloadAppEssentials();
    }

    // Keep pleasant smooth branded entrance (350ms max)
    final elapsed = DateTime.now().difference(startTime);
    if (elapsed.inMilliseconds < 350) {
      await Future.delayed(Duration(milliseconds: 350 - elapsed.inMilliseconds));
    }

    if (!mounted) return;

    if (token != null && token.isNotEmpty && savedUser != null) {
      // User is authenticated -> Go directly to Main Screen instantly
      Navigator.pushReplacement(
        context,
        PageRouteBuilder(
          pageBuilder: (context, animation, secondaryAnimation) => const MainNavigationScreen(),
          transitionsBuilder: (context, animation, secondaryAnimation, child) {
            return FadeTransition(opacity: animation, child: child);
          },
          transitionDuration: const Duration(milliseconds: 300),
        ),
      );
    } else {
      // No valid session -> Go to Login Screen
      Navigator.pushReplacement(
        context,
        PageRouteBuilder(
          pageBuilder: (context, animation, secondaryAnimation) => const LoginScreen(),
          transitionsBuilder: (context, animation, secondaryAnimation, child) {
            return FadeTransition(opacity: animation, child: child);
          },
          transitionDuration: const Duration(milliseconds: 300),
        ),
      );
    }
  }

  @override
  void dispose() {
    _animController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.backgroundDark,
      body: Container(
        width: double.infinity,
        height: double.infinity,
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            colors: [
              Color(0xFF1E0E2B),
              Color(0xFF0F0B18),
              Color(0xFF07050C),
            ],
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
          ),
        ),
        child: SafeArea(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Spacer(),
              AnimatedBuilder(
                animation: _animController,
                builder: (context, child) {
                  return FadeTransition(
                    opacity: _fadeAnimation,
                    child: Transform.scale(
                      scale: _scaleAnimation.value,
                      child: child,
                    ),
                  );
                },
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 100,
                      height: 100,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(24),
                        boxShadow: [
                          BoxShadow(
                            color: AppColors.neonPink.withValues(alpha: 0.4),
                            blurRadius: 32,
                            spreadRadius: 4,
                          ),
                        ],
                      ),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(24),
                        child: Image.asset(
                          'assets/icon/app_icon.png',
                          width: 100,
                          height: 100,
                          fit: BoxFit.cover,
                        ),
                      ),
                    ),
                    const SizedBox(height: 22),
                    const Text(
                      'Chinchins Live',
                      style: TextStyle(
                        fontSize: 30,
                        fontWeight: FontWeight.bold,
                        color: Colors.white,
                        letterSpacing: 0.8,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Live Video Voice Party & Chat',
                      style: TextStyle(
                        color: AppColors.textSecondary.withValues(alpha: 0.85),
                        fontSize: 14,
                        fontWeight: FontWeight.w500,
                        letterSpacing: 0.3,
                      ),
                    ),
                  ],
                ),
              ),
              const Spacer(),
              const SizedBox(
                width: 24,
                height: 24,
                child: CircularProgressIndicator(
                  strokeWidth: 2.5,
                  color: AppColors.neonPink,
                ),
              ),
              const SizedBox(height: 48),
            ],
          ),
        ),
      ),
    );
  }
}
