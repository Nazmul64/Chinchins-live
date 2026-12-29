import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../../../core/models/model_profile.dart';
import '../../../core/services/profile_api_service.dart';
import '../../../core/widgets/cached_image_loader.dart';
import '../../../core/widgets/livu_empty_state_card.dart';
import '../services/match_api_service.dart';
import '../../call/screens/live_room_screen.dart';
import '../../discovery/widgets/random_match_spotlight_view.dart';
import '../../profile/screens/host_profile_screen.dart';

class MatchTabView extends StatefulWidget {
  final VoidCallback? onStartMatching;

  const MatchTabView({super.key, this.onStartMatching});

  @override
  State<MatchTabView> createState() => _MatchTabViewState();
}

class _MatchTabViewState extends State<MatchTabView>
    with AutomaticKeepAliveClientMixin, SingleTickerProviderStateMixin {
  // Pool of all available online users from database
  List<ModelProfile> _pool = [];

  // 9 slots: index 0 = center featured avatar, indices 1..8 = 8 orbiting avatars
  List<ModelProfile> _displayedSlots = [];

  late AnimationController _orbitController;
  Timer? _swapTimer;
  Timer? _apiPollTimer;

  int _currentSlotIndex = 0;
  int _poolCursor = 0;
  int _waitingCount = 0;
  bool _isSpotlightActive = false;

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    _orbitController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 18),
    )..repeat();

    _initializePoolAndSlots();
    _fetchLiveOnlineUsers();
    _startPeriodicSwapper();
  }

  @override
  void dispose() {
    _orbitController.dispose();
    _swapTimer?.cancel();
    _apiPollTimer?.cancel();
    super.dispose();
  }

  void _initializePoolAndSlots() {
    final basePool = ProfileApiService.getCachedHomeFeed();
    _pool = basePool.isNotEmpty ? basePool : ProfileApiService.getFallbackProfiles();
    _waitingCount = _pool.length;
    _rebuildSlotsFromPool();
  }

  void _rebuildSlotsFromPool() {
    _displayedSlots = [];
    if (_pool.isEmpty) return;
    for (int i = 0; i < 9; i++) {
      _displayedSlots.add(_pool[i % _pool.length]);
    }
    _poolCursor = 9 % math.max(1, _pool.length);
  }

  Future<void> _fetchLiveOnlineUsers() async {
    try {
      // 1. Fetch real online users from Match API (/api/match)
      final matchData = await MatchApiService.getMatchData(limit: 30);
      if (matchData != null && mounted) {
        if (matchData['hosts'] is List) {
          final hostsList = (matchData['hosts'] as List)
              .whereType<Map>()
              .map((h) => ModelProfile.fromJson(Map<String, dynamic>.from(h)))
              .toList();
          if (hostsList.isNotEmpty) {
            final dynamic rawCount =
                matchData['waiting_count'] ?? matchData['online_count'] ?? matchData['total'];
            final parsedCount = rawCount is int
                ? rawCount
                : (int.tryParse('${rawCount ?? ''}') ?? hostsList.length);
            setState(() {
              _pool = hostsList;
              _waitingCount = parsedCount > 0 ? parsedCount : hostsList.length;
              _rebuildSlotsFromPool();
            });
            _scheduleNextPoll();
            return;
          }
        }
      }

      // 2. Fallback to Home Feed API (real DB users)
      final liveFeed = await ProfileApiService.getHomeFeed();
      if (liveFeed.isNotEmpty && mounted) {
        final filtered = liveFeed.where((m) {
          final name = m.name.toLowerCase();
          return !name.contains('admin');
        }).toList();

        if (filtered.isNotEmpty) {
          setState(() {
            _pool = filtered;
            _waitingCount = filtered.length;
            _rebuildSlotsFromPool();
          });
        }
      }
    } catch (_) {}

    _scheduleNextPoll();
  }

  void _scheduleNextPoll() {
    _apiPollTimer?.cancel();
    _apiPollTimer = Timer.periodic(
      const Duration(seconds: 20),
      (_) => _fetchLiveOnlineUsers(),
    );
  }

  void _startPeriodicSwapper() {
    _swapTimer?.cancel();
    _swapTimer = Timer.periodic(const Duration(milliseconds: 2800), (_) {
      if (!mounted || _pool.length <= 1 || _displayedSlots.length < 9) return;

      const pattern = [1, 5, 3, 7, 2, 6, 4, 8, 0];
      final targetSlot = pattern[_currentSlotIndex % pattern.length];
      _currentSlotIndex++;

      final nextProfile = _pool[_poolCursor % _pool.length];
      _poolCursor = (_poolCursor + 1) % _pool.length;

      setState(() {
        _displayedSlots[targetSlot] = nextProfile;
      });
    });
  }

  void _onSlotTapped(ModelProfile profile) {
    if (profile.isLive || profile.activeLiveStreamId != null) {
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => LiveRoomScreen(
            host: profile,
            isHost: false,
            liveId: profile.activeLiveStreamId ?? profile.id,
            channelName: profile.liveChannelName ?? 'live_${profile.id}',
          ),
        ),
      );
      return;
    }
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => HostProfileScreen(model: profile),
      ),
    );
  }

  void _onStartMatchingPressed() {
    setState(() {
      _isSpotlightActive = true;
    });
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    if (_isSpotlightActive) {
      return RandomMatchSpotlightView(
        initialOnlineHint: _waitingCount,
        onExit: () {
          if (mounted) {
            setState(() => _isSpotlightActive = false);
          }
        },
      );
    }
    if (_displayedSlots.length < 9) {
      return Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            colors: [Color(0xFF0A0422), Color(0xFF140836), Color(0xFF070217)],
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
          ),
        ),
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(parent: BouncingScrollPhysics()),
          children: [
            SizedBox(height: MediaQuery.of(context).size.height * 0.08),
            LivUEmptyStateCard(
              onRefresh: _fetchLiveOnlineUsers,
            ),
          ],
        ),
      );
    }

    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          colors: [
            Color(0xFF090420),
            Color(0xFF130836),
            Color(0xFF0B0422),
            Color(0xFF060214),
          ],
          stops: [0.0, 0.38, 0.74, 1.0],
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
        ),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final screenWidth = constraints.maxWidth;
          final globeStageSize = math.min(screenWidth * 0.94, 370.0);
          final centerAvatarSize = globeStageSize * 0.34;
          final orbitAvatarSize = globeStageSize * 0.185;
          final orbitRadius = globeStageSize * 0.375;

          return SingleChildScrollView(
            physics: const BouncingScrollPhysics(),
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: constraints.maxHeight),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const SizedBox(height: 6),

                  // 🌌 Cosmic Dotted Globe + Orbiting Neon Rings + 1 Center + 8 Orbiting Avatars
                  SizedBox(
                    width: globeStageSize,
                    height: globeStageSize + 38,
                    child: Stack(
                      alignment: Alignment.center,
                      clipBehavior: Clip.none,
                      children: [
                        // Concentric Neon Purple Floor Ripples below the globe
                        Positioned(
                          bottom: 0,
                          child: SizedBox(
                            width: globeStageSize * 0.92,
                            height: 68,
                            child: CustomPaint(
                              painter: _FloorRipplesPainter(),
                            ),
                          ),
                        ),

                        // 3D Dotted Globe + Orbiting Rings + Floating Purple Hearts
                        Positioned(
                          top: 0,
                          child: AnimatedBuilder(
                            animation: _orbitController,
                            builder: (context, _) {
                              return SizedBox(
                                width: globeStageSize,
                                height: globeStageSize,
                                child: CustomPaint(
                                  painter: _CosmicGlobePainter(
                                    progress: _orbitController.value,
                                  ),
                                ),
                              );
                            },
                          ),
                        ),

                        // Floating Purple Hearts matching Screenshot 2
                        _buildFloatingHeart(left: 24, top: 26, size: 15, opacity: 0.85),
                        _buildFloatingHeart(right: 26, top: 10, size: 22, opacity: 0.95),
                        _buildFloatingHeart(right: 16, top: 56, size: 10, opacity: 0.75),
                        _buildFloatingHeart(left: 14, bottom: 72, size: 22, opacity: 0.92),
                        _buildFloatingHeart(left: 34, bottom: 44, size: 12, opacity: 0.75),
                        _buildFloatingHeart(right: 12, bottom: 72, size: 24, opacity: 0.92),

                        // 8 Orbiting User Avatars positioned evenly around the globe
                        ...List.generate(8, (i) {
                          // Start at top (-90 deg) and step 45 deg clockwise
                          final angle = (-math.pi / 2) + (i * math.pi / 4);
                          final cx = globeStageSize / 2;
                          final cy = globeStageSize / 2;
                          final dx = cx + orbitRadius * math.cos(angle) - (orbitAvatarSize / 2);
                          final dy = cy + orbitRadius * math.sin(angle) - (orbitAvatarSize / 2);
                          final profile = _displayedSlots[i + 1];

                          return Positioned(
                            left: dx,
                            top: dy,
                            child: _buildOrbitAvatar(
                              profile: profile,
                              size: orbitAvatarSize,
                            ),
                          );
                        }),

                        // Center Featured Large Circular Avatar + Pink Flame Badge 🔥
                        Positioned(
                          top: (globeStageSize - centerAvatarSize) / 2,
                          child: _buildCenterFeaturedAvatar(
                            profile: _displayedSlots[0],
                            size: centerAvatarSize,
                          ),
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(height: 6),

                  // 👥 Dynamic People Count (from Database)
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const Icon(
                        Icons.people_alt_rounded,
                        color: Colors.white,
                        size: 32,
                      ),
                      const SizedBox(width: 10),
                      Text(
                        '$_waitingCount',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 40,
                          fontWeight: FontWeight.w900,
                          letterSpacing: 1.0,
                          height: 1.0,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),

                  // Subtitle: People waiting to meet you
                  Text(
                    'People waiting to meet you',
                    style: TextStyle(
                      color: Colors.white.withValues(alpha: 0.92),
                      fontSize: 16,
                      fontWeight: FontWeight.w500,
                      letterSpacing: 0.2,
                    ),
                  ),

                  const SizedBox(height: 22),

                  // ⚡ Start Matching > Glowing Gradient Pill CTA Button
                  Stack(
                    alignment: Alignment.center,
                    clipBehavior: Clip.none,
                    children: [
                      // Soft glowing floor aura under button
                      Positioned(
                        bottom: -14,
                        child: Container(
                          width: math.min(screenWidth * 0.72, 270),
                          height: 26,
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(50),
                            boxShadow: [
                              BoxShadow(
                                color: const Color(0xFFB5179E).withValues(alpha: 0.45),
                                blurRadius: 28,
                                spreadRadius: 4,
                              ),
                            ],
                          ),
                        ),
                      ),
                      Container(
                        width: math.min(screenWidth * 0.84, 330),
                        height: 58,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(30),
                          gradient: const LinearGradient(
                            colors: [
                              Color(0xFF6A24F5), // Electric Royal Purple
                              Color(0xFFB61DF0), // Vivid Neon Violet
                              Color(0xFFFF1A9B), // Hot Pink
                            ],
                            begin: Alignment.centerLeft,
                            end: Alignment.centerRight,
                          ),
                          border: Border.all(
                            color: Colors.white.withValues(alpha: 0.35),
                            width: 1.2,
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: const Color(0xFF9D17EE).withValues(alpha: 0.52),
                              blurRadius: 22,
                              offset: const Offset(0, 6),
                            ),
                            BoxShadow(
                              color: const Color(0xFFFF1A9B).withValues(alpha: 0.35),
                              blurRadius: 18,
                              offset: const Offset(4, 2),
                            ),
                          ],
                        ),
                        child: Material(
                          color: Colors.transparent,
                          child: InkWell(
                            borderRadius: BorderRadius.circular(30),
                            onTap: _onStartMatchingPressed,
                            splashColor: Colors.white24,
                            highlightColor: Colors.white10,
                            child: const Padding(
                              padding: EdgeInsets.symmetric(horizontal: 22),
                              child: Row(
                                children: [
                                  Spacer(),
                                  Icon(
                                    Icons.bolt_rounded,
                                    color: Colors.white,
                                    size: 27,
                                  ),
                                  SizedBox(width: 6),
                                  Text(
                                    'Start Matching',
                                    style: TextStyle(
                                      color: Colors.white,
                                      fontSize: 19,
                                      fontWeight: FontWeight.w800,
                                      letterSpacing: 0.3,
                                    ),
                                  ),
                                  Spacer(),
                                  Icon(
                                    Icons.chevron_right_rounded,
                                    color: Colors.white,
                                    size: 26,
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),

                  const SizedBox(height: 28),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildFloatingHeart({
    double? left,
    double? right,
    double? top,
    double? bottom,
    required double size,
    required double opacity,
  }) {
    return Positioned(
      left: left,
      right: right,
      top: top,
      bottom: bottom,
      child: IgnorePointer(
        child: Icon(
          Icons.favorite_rounded,
          size: size,
          color: const Color(0xFFB84DFF).withValues(alpha: opacity),
          shadows: [
            Shadow(
              color: const Color(0xFFD946EF).withValues(alpha: 0.7),
              blurRadius: 12,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCenterFeaturedAvatar({
    required ModelProfile profile,
    required double size,
  }) {
    return GestureDetector(
      onTap: () => _onSlotTapped(profile),
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Container(
            width: size,
            height: size,
            padding: const EdgeInsets.all(3),
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: Colors.white,
              boxShadow: [
                BoxShadow(
                  color: const Color(0xFFA855F7).withValues(alpha: 0.75),
                  blurRadius: 24,
                  spreadRadius: 3,
                ),
                BoxShadow(
                  color: const Color(0xFFEC4899).withValues(alpha: 0.35),
                  blurRadius: 14,
                ),
              ],
            ),
            child: ClipOval(
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 650),
                child: KeyedSubtree(
                  key: ValueKey('center_${profile.id}_${profile.avatarUrl}'),
                  child: CachedImageLoader(
                    imageUrl: profile.avatarUrl,
                    fit: BoxFit.cover,
                    width: size,
                    height: size,
                  ),
                ),
              ),
            ),
          ),
          // Hot Pink Flame Badge 🔥 at top-right matching Screenshot 2
          Positioned(
            top: 2,
            right: 2,
            child: Container(
              width: 30,
              height: 30,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: const LinearGradient(
                  colors: [Color(0xFFFF2A85), Color(0xFFFF006E)],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                border: Border.all(color: Colors.white.withValues(alpha: 0.55), width: 1.2),
                boxShadow: [
                  BoxShadow(
                    color: const Color(0xFFFF006E).withValues(alpha: 0.7),
                    blurRadius: 10,
                  ),
                ],
              ),
              child: const Icon(
                Icons.local_fire_department_rounded,
                color: Colors.white,
                size: 18,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildOrbitAvatar({
    required ModelProfile profile,
    required double size,
  }) {
    return GestureDetector(
      onTap: () => _onSlotTapped(profile),
      child: Container(
        width: size,
        height: size,
        padding: const EdgeInsets.all(2.3),
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: Colors.white.withValues(alpha: 0.95),
          boxShadow: [
            BoxShadow(
              color: const Color(0xFF9333EA).withValues(alpha: 0.65),
              blurRadius: 14,
              spreadRadius: 1,
            ),
          ],
        ),
        child: ClipOval(
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 600),
            transitionBuilder: (child, anim) => FadeTransition(
              opacity: anim,
              child: ScaleTransition(
                scale: Tween<double>(begin: 0.9, end: 1.0).animate(anim),
                child: child,
              ),
            ),
            child: KeyedSubtree(
              key: ValueKey('orbit_${profile.id}_${profile.avatarUrl}'),
              child: CachedImageLoader(
                imageUrl: profile.avatarUrl,
                fit: BoxFit.cover,
                width: size,
                height: size,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Renders the glowing 3D dotted cosmic globe + orbital neon purple/pink rings + glowing stars
class _CosmicGlobePainter extends CustomPainter {
  final double progress;

  _CosmicGlobePainter({required this.progress});

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final globeRadius = size.width * 0.35;

    // 1. Outer ambient violet-blue radial glow
    final ambientPaint = Paint()
      ..shader = RadialGradient(
        colors: [
          const Color(0xFF6D28D9).withValues(alpha: 0.55),
          const Color(0xFF4C1D95).withValues(alpha: 0.32),
          const Color(0xFF2E1065).withValues(alpha: 0.08),
          Colors.transparent,
        ],
        stops: const [0.0, 0.45, 0.78, 1.0],
      ).createShader(Rect.fromCircle(center: center, radius: size.width * 0.52));
    canvas.drawCircle(center, size.width * 0.52, ambientPaint);

    // 2. Globe sphere body with rich indigo/purple gradient
    final spherePaint = Paint()
      ..shader = RadialGradient(
        center: const Alignment(-0.2, -0.25),
        radius: 0.9,
        colors: [
          const Color(0xFF6366F1).withValues(alpha: 0.42),
          const Color(0xFF4338CA).withValues(alpha: 0.38),
          const Color(0xFF2E1065).withValues(alpha: 0.65),
        ],
      ).createShader(Rect.fromCircle(center: center, radius: globeRadius));
    canvas.drawCircle(center, globeRadius, spherePaint);

    // 3. Dotted latitude/longitude matrix on the 3D sphere (slowly rotates with progress)
    final dotPaint = Paint()..style = PaintingStyle.fill;
    final rotOffset = progress * math.pi * 2;
    const latSteps = 14;
    for (int i = 1; i < latSteps; i++) {
      final phi = (i / latSteps) * math.pi; // 0..pi
      final ringR = globeRadius * math.sin(phi);
      final y = center.dy - globeRadius * math.cos(phi);
      final dotsInRing = math.max(8, (ringR / 7).round());

      for (int j = 0; j < dotsInRing; j++) {
        final theta = (j / dotsInRing) * math.pi * 2 + rotOffset;
        final z = math.sin(theta);
        if (z < -0.15) continue; // back hemisphere faded/hidden
        final x = center.dx + ringR * math.cos(theta);
        final alpha = ((z + 0.15) / 1.15).clamp(0.12, 0.75);
        dotPaint.color = Color.lerp(
          const Color(0xFF818CF8),
          const Color(0xFFE879F9),
          (i / latSteps),
        )!
            .withValues(alpha: alpha * 0.65);
        canvas.drawCircle(Offset(x, y), 1.35, dotPaint);
      }
    }

    // 4. Glowing purple rim around the globe
    final rimPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.0
      ..shader = const LinearGradient(
        colors: [
          Color(0xFF818CF8),
          Color(0xFFC084FC),
          Color(0xFFE879F9),
          Color(0xFF818CF8),
        ],
      ).createShader(Rect.fromCircle(center: center, radius: globeRadius))
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4);
    canvas.drawCircle(center, globeRadius, rimPaint);

    // 5. Outer orbital rings (neon purple & magenta)
    final outerRingR = size.width * 0.415;
    final orbitPaint1 = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6
      ..color = const Color(0xFFC084FC).withValues(alpha: 0.52);
    canvas.drawCircle(center, outerRingR, orbitPaint1);

    // Tilted glowing elliptical orbits
    canvas.save();
    canvas.translate(center.dx, center.dy);
    canvas.rotate(-0.28);
    final ellipse1 = Rect.fromCenter(
      center: Offset.zero,
      width: size.width * 0.90,
      height: size.width * 0.62,
    );
    canvas.drawOval(
      ellipse1,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5
        ..color = const Color(0xFFD946EF).withValues(alpha: 0.45),
    );
    canvas.restore();

    canvas.save();
    canvas.translate(center.dx, center.dy);
    canvas.rotate(0.32);
    final ellipse2 = Rect.fromCenter(
      center: Offset.zero,
      width: size.width * 0.88,
      height: size.width * 0.56,
    );
    canvas.drawOval(
      ellipse2,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.3
        ..color = const Color(0xFF8B5CF6).withValues(alpha: 0.40),
    );
    canvas.restore();

    // 6. Glowing orbiting sparkle dots along the outer ring
    for (int k = 0; k < 4; k++) {
      final a = progress * math.pi * 2 + (k * math.pi / 2) + 0.4;
      final ox = center.dx + outerRingR * math.cos(a);
      final oy = center.dy + outerRingR * math.sin(a);

      canvas.drawCircle(
        Offset(ox, oy),
        6.0,
        Paint()
          ..color = const Color(0xFFE879F9).withValues(alpha: 0.55)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5),
      );
      canvas.drawCircle(
        Offset(ox, oy),
        2.6,
        Paint()..color = Colors.white,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _CosmicGlobePainter oldDelegate) =>
      oldDelegate.progress != progress;
}

/// Concentric neon purple perspective floor ripples below the globe
class _FloorRipplesPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height * 0.52);

    // Ambient horizontal glow
    final bgGlow = Paint()
      ..shader = RadialGradient(
        colors: [
          const Color(0xFF9333EA).withValues(alpha: 0.42),
          const Color(0xFF6D28D9).withValues(alpha: 0.16),
          Colors.transparent,
        ],
      ).createShader(Rect.fromLTWH(0, 0, size.width, size.height));
    canvas.drawOval(Rect.fromLTWH(0, 4, size.width, size.height - 8), bgGlow);

    final radii = [0.96, 0.78, 0.60, 0.42];
    for (int i = 0; i < radii.length; i++) {
      final w = size.width * radii[i];
      final h = size.height * radii[i] * 0.75;
      final rect = Rect.fromCenter(center: center, width: w, height: h);
      final paint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = i == 1 ? 1.8 : 1.2
        ..color = Color.lerp(
          const Color(0xFF7C3AED),
          const Color(0xFFE879F9),
          i / radii.length,
        )!
            .withValues(alpha: 0.28 + (i * 0.12));
      canvas.drawOval(rect, paint);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
