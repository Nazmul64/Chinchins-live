import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../../../core/services/live_sync_service.dart';
import '../../../core/widgets/cached_image_loader.dart';
import '../../games/screens/games_hub_screen.dart';
import '../../wallet/screens/monthly_card_screen.dart';
import '../../wallet/services/vip_cards_api_service.dart';
import 'floating_promo_video_mobile.dart'
    if (dart.library.html) 'floating_promo_video_web.dart';

class DraggableExtraGemsWidget extends StatefulWidget {
  final Offset initialPosition;
  final Duration introDuration;

  const DraggableExtraGemsWidget({
    super.key,
    this.initialPosition = const Offset(10, 360),
    this.introDuration = const Duration(seconds: 3),
  });

  @override
  State<DraggableExtraGemsWidget> createState() => _DraggableExtraGemsWidgetState();
}

class _DraggableExtraGemsWidgetState extends State<DraggableExtraGemsWidget>
    with WidgetsBindingObserver {
  static bool _hasShownInitialIntro = false;
  static Offset? _savedCompactPosition;

  late Offset _position;
  bool _isDismissed = false;
  bool _isEnabled = true;
  bool _isExpanded = false;
  bool _wentToBackground = false;
  Timer? _autoShrinkTimer;
  StreamSubscription<LiveSyncEvent>? _liveSyncSub;

  String _mediaUrl = '';
  bool _isVideo = false;
  String _title = 'Extra Gems';
  String _subtitle = 'Monthly Card';
  String _targetAction = 'OPEN_PREMIUM_VIP';

  static bool _detectIsVideo(String url, String? mediaType) {
    if (mediaType?.toLowerCase() == 'video') return true;
    final clean = url.split('?').first.toLowerCase();
    return clean.endsWith('.webm') ||
        clean.endsWith('.mp4') ||
        clean.endsWith('.mov') ||
        clean.endsWith('.m4v') ||
        clean.endsWith('.ogg');
  }

  void _applyBannerData(Map<String, dynamic> data) {
    final enabled = data['is_enabled'] != false;
    final rawMedia = data['media_url'] ??
        data['video_url'] ??
        data['image_url'] ??
        data['image'] ??
        data['custom_image'];
    final title = data['title']?.toString() ?? _title;
    final subtitle = data['subtitle']?.toString() ?? data['tag']?.toString() ?? _subtitle;
    final targetAction =
        data['target_action']?.toString() ?? data['action_type']?.toString() ?? _targetAction;
    final mediaType = data['media_type']?.toString();

    _isEnabled = enabled;
    _title = title;
    _subtitle = subtitle;
    _targetAction = targetAction;

    if (rawMedia != null && rawMedia.toString().trim().isNotEmpty) {
      final rawStr = rawMedia.toString().trim();
      _mediaUrl = CachedImageLoader.normalize(rawStr);
      _isVideo = _detectIsVideo(rawStr, mediaType);
    }
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _position = _savedCompactPosition ?? widget.initialPosition;

    // Instant synchronous cache load (0.00ms!)
    final cached = VipCardsApiService.getCachedFloatingBanner();
    if (cached != null) {
      _applyBannerData(cached);
    }

    // Expand to full view on fresh app launch (and on resume from background),
    // NOT every time the user merely switches Home sub-tabs.
    if (_isEnabled && !_hasShownInitialIntro) {
      _hasShownInitialIntro = true;
      _triggerExpandedIntro();
    } else {
      _isExpanded = false;
    }

    // Always force-refresh from Admin Panel API so newly uploaded videos & action toggles apply immediately
    _loadBannerConfig();
    _liveSyncSub = LiveSyncService.instance.onDomains(
      {'vip_cards', 'global'},
      () {
        if (mounted) _loadBannerConfig();
      },
    );
  }

  @override
  void dispose() {
    _liveSyncSub?.cancel();
    _autoShrinkTimer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused || state == AppLifecycleState.hidden) {
      _wentToBackground = true;
    } else if (state == AppLifecycleState.resumed && _wentToBackground) {
      _wentToBackground = false;
      if (!mounted || !_isEnabled) return;
      _loadBannerConfig();
      setState(() {
        _isDismissed = false;
        _isExpanded = true;
      });
      _scheduleAutoShrink();
    }
  }

  void _triggerExpandedIntro() {
    _isExpanded = true;
    _scheduleAutoShrink();
  }

  void _scheduleAutoShrink() {
    _autoShrinkTimer?.cancel();
    _autoShrinkTimer = Timer(widget.introDuration, () {
      if (mounted && _isExpanded) {
        setState(() {
          _isExpanded = false;
        });
      }
    });
  }

  void _shrinkToCompact() {
    _autoShrinkTimer?.cancel();
    if (mounted && _isExpanded) {
      setState(() {
        _isExpanded = false;
      });
    }
  }

  Future<void> _loadBannerConfig() async {
    try {
      final bannerData = await VipCardsApiService.getFloatingBanner(forceRefresh: true);
      if (!mounted) return;

      final wasEnabled = _isEnabled;
      setState(() {
        _applyBannerData(bannerData);
        if (!_isEnabled) {
          _isExpanded = false;
          _autoShrinkTimer?.cancel();
        } else if (!wasEnabled) {
          _isDismissed = false;
          _triggerExpandedIntro();
        }
      });
    } catch (_) {}
  }

  void _onTap() {
    // Shrink smoothly when user taps during the expanded intro so it's compact when they return
    if (_isExpanded) {
      _shrinkToCompact();
    }

    final action = _targetAction.trim().toUpperCase();
    if (action == 'OPEN_GAME_CENTER' || action == 'GAME_CENTER' || action == 'OPEN_GAMES') {
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (context) => const GamesHubScreen(),
        ),
      );
      return;
    }

    // Default / OPEN_PREMIUM_VIP / OPEN_MONTHLY_CARD -> Weekly & Monthly VIP Privilege Card screen
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => const MonthlyCardScreen(),
      ),
    );
  }

  Widget _buildMediaContent({required bool isExpanded}) {
    if (_mediaUrl.isNotEmpty && _isVideo) {
      return SizedBox.expand(
        key: ValueKey('video|$_mediaUrl'),
        child: buildFloatingPromoVideo(_mediaUrl),
      );
    }

    if (_mediaUrl.isNotEmpty) {
      return CachedImageLoader(
        key: ValueKey('img|$_mediaUrl'),
        imageUrl: _mediaUrl,
        width: double.infinity,
        height: double.infinity,
        fit: BoxFit.contain,
      );
    }

    // Sleek Fallback VIP Card Badge
    return Center(
      child: AspectRatio(
        aspectRatio: 1,
        child: Container(
          margin: const EdgeInsets.all(6),
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [Color(0xFFFFD54F), Color(0xFFFF8F00), Color(0xFFE65100)],
            ),
            borderRadius: BorderRadius.circular(isExpanded ? 28 : 20),
            border: Border.all(color: const Color(0xFFFFF9C4), width: isExpanded ? 2.5 : 1.5),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.5),
                blurRadius: 12,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Padding(
              padding: const EdgeInsets.all(10),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Icon(Icons.workspace_premium_rounded, color: Colors.white, size: 40),
                  const SizedBox(height: 4),
                  Text(
                    _title,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 13,
                      fontWeight: FontWeight.w900,
                      letterSpacing: 0.3,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  Text(
                    _subtitle,
                    style: const TextStyle(
                      color: Color(0xFFFFF9C4),
                      fontSize: 10.5,
                      fontWeight: FontWeight.bold,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_isDismissed || !_isEnabled) return const SizedBox.shrink();

    return Positioned.fill(
      child: LayoutBuilder(
        builder: (context, constraints) {
          final areaWidth = constraints.maxWidth;
          final areaHeight = constraints.maxHeight;

          // Compact size: full-width video card matching the portrait promo aspect ratio
          final double compactWidth = _isVideo
              ? (areaWidth * 0.44).clamp(168.0, 210.0).toDouble()
              : (areaWidth * 0.36).clamp(138.0, 166.0).toDouble();
          final double compactHeight = _isVideo
              ? (compactWidth * 1.32).clamp(210.0, 275.0).toDouble()
              : compactWidth;

          // Expanded intro size: near full-width, crystal clear centered hero view
          final double expandedWidth = math.min(
            areaWidth * 0.86,
            areaHeight * 0.56,
          ).clamp(260.0, 380.0).toDouble();
          final double expandedHeight = _isVideo
              ? (expandedWidth * 1.28).clamp(320.0, areaHeight * 0.72).toDouble()
              : expandedWidth;

          final double currentWidth = _isExpanded ? expandedWidth : compactWidth;
          final double currentHeight = _isExpanded ? expandedHeight : compactHeight;

          final double compactLeft = _position.dx
              .clamp(8.0, math.max(8.0, areaWidth - compactWidth - 8.0))
              .toDouble();
          final double compactTop = _position.dy
              .clamp(60.0, math.max(60.0, areaHeight - compactHeight - 16.0))
              .toDouble();

          final double currentLeft = _isExpanded
              ? (areaWidth - expandedWidth) / 2
              : compactLeft;
          final double currentTop = _isExpanded
              ? (areaHeight - expandedHeight) / 2
              : compactTop;

          return Stack(
            clipBehavior: Clip.none,
            children: [
              // Subtle backdrop dim only while expanded (tapping backdrop shrinks cleanly; ignores touches when compact)
              IgnorePointer(
                ignoring: !_isExpanded,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: _shrinkToCompact,
                  child: AnimatedOpacity(
                    opacity: _isExpanded ? 1.0 : 0.0,
                    duration: const Duration(milliseconds: 450),
                    curve: Curves.easeInOut,
                    child: Container(
                      color: Colors.black.withValues(alpha: 0.42),
                    ),
                  ),
                ),
              ),

              // Single smoothly animated floating widget (zero video reload/flicker when shrinking!)
              AnimatedPositioned(
                duration: const Duration(milliseconds: 650),
                curve: Curves.easeInOutCubic,
                left: currentLeft,
                top: currentTop,
                width: currentWidth,
                height: currentHeight,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onPanUpdate: _isExpanded
                      ? null
                      : (details) {
                          setState(() {
                            final double newX = (compactLeft + details.delta.dx)
                                .clamp(8.0, math.max(8.0, areaWidth - compactWidth - 8.0))
                                .toDouble();
                            final double newY = (compactTop + details.delta.dy)
                                .clamp(60.0, math.max(60.0, areaHeight - compactHeight - 16.0))
                                .toDouble();
                            _position = Offset(newX, newY);
                            _savedCompactPosition = _position;
                          });
                        },
                  onTap: _onTap,
                  child: Stack(
                    alignment: Alignment.center,
                    clipBehavior: Clip.none,
                    children: [
                      // Subtle golden aura only for non-video fallback/static icons
                      if (!_isVideo)
                        Container(
                          width: currentWidth * 0.85,
                          height: currentHeight * 0.85,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            boxShadow: [
                              BoxShadow(
                                color: const Color(0xFFFFD700).withValues(alpha: 0.35),
                                blurRadius: _isExpanded ? 32 : 16,
                                spreadRadius: _isExpanded ? 6 : 2,
                              ),
                            ],
                          ),
                        ),

                      // Persistent transparent media widget (plays continuously with no flicker)
                      _buildMediaContent(isExpanded: _isExpanded),

                      // Close / Shrink (X) button — shrinks to compact when big, dismisses when compact
                      Positioned(
                        top: _isExpanded ? 8 : 6,
                        left: _isExpanded ? null : 6,
                        right: _isExpanded ? 8 : null,
                        child: GestureDetector(
                          onTap: () {
                            if (_isExpanded) {
                              _shrinkToCompact();
                            } else {
                              _autoShrinkTimer?.cancel();
                              setState(() => _isDismissed = true);
                            }
                          },
                          child: Container(
                            padding: EdgeInsets.all(_isExpanded ? 6.0 : 4.5),
                            decoration: BoxDecoration(
                              color: Colors.black.withValues(alpha: 0.72),
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: Colors.white70,
                                width: 1.1,
                              ),
                              boxShadow: [
                                BoxShadow(
                                  color: Colors.black.withValues(alpha: 0.45),
                                  blurRadius: 6,
                                ),
                              ],
                            ),
                            child: Icon(
                              Icons.close_rounded,
                              color: Colors.white,
                              size: _isExpanded ? 18 : 13,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
