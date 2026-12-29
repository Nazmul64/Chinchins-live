import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../../../core/services/signaling_service.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/cached_image_loader.dart';
import '../../auth/services/auth_api_service.dart';
import '../models/random_discovery_user.dart';
import '../screens/random_user_profile_screen.dart';
import '../services/random_discovery_api_service.dart';

/// Full-screen Random Match Spotlight matching the exact reference UI:
/// 1. Fast count-up animation from 1 -> onlineCount when started.
/// 2. Shows ONLY currently online & available users, one by one in random order.
/// 3. Smooth horizontal pink/purple progress bar; when finished, auto-advances to next online user.
/// 4. Bottom-left preview card + Love/Follow heart button.
/// 5. Bottom-right own avatar preview card + "Skip >>" pill button.
/// 6. Tapping user profile info / card opens Profile Details for manual Video/Voice Call (never auto-calls).
class RandomMatchSpotlightView extends StatefulWidget {
  final VoidCallback? onExit;
  final int initialOnlineHint;

  const RandomMatchSpotlightView({
    super.key,
    this.onExit,
    this.initialOnlineHint = 0,
  });

  @override
  State<RandomMatchSpotlightView> createState() => _RandomMatchSpotlightViewState();
}

class _RandomMatchSpotlightViewState extends State<RandomMatchSpotlightView>
    with TickerProviderStateMixin {
  static const Duration _cardDuration = Duration(seconds: 8);

  late AnimationController _progressController;
  late AnimationController _countAnimController;
  late AnimationController _heartFloatController;

  List<RandomDiscoveryUser> _queue = [];
  int _currentIndex = 0;
  int _currentPage = 1;
  int _seed = 0;
  bool _hasMore = false;
  bool _isFetchingMore = false;

  // Fast 1 -> N count-up state
  bool _isCounting = true;
  int _targetOnlineCount = 1;
  int _displayedCount = 1;
  bool _apiLoaded = false;
  String? _emptyError;

  // Logged-in user's own avatar for bottom-right inset card
  String _myAvatarUrl = 'https://chinchins.live/uploads/app/logo.png';

  // Liked / followed user IDs in this session
  final Set<int> _likedUserIds = {};
  bool _showHeartBurst = false;

  StreamSubscription<Map<String, dynamic>>? _availabilitySub;

  RandomDiscoveryUser? get _currentUser =>
      (_queue.isNotEmpty && _currentIndex < _queue.length) ? _queue[_currentIndex] : null;

  @override
  void initState() {
    super.initState();

    _progressController = AnimationController(
      vsync: this,
      duration: _cardDuration,
    )..addStatusListener((status) {
        if (status == AnimationStatus.completed && mounted && !_isCounting) {
          _advanceToNextUser();
        }
      });

    _countAnimController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1350),
    )..addListener(() {
        if (!mounted) return;
        final curved = Curves.easeOutCubic.transform(_countAnimController.value);
        final nextVal = math.max(1, (1 + (_targetOnlineCount - 1) * curved).round());
        if (nextVal != _displayedCount) {
          setState(() => _displayedCount = nextVal);
        }
      })
      ..addStatusListener((status) {
        if (status == AnimationStatus.completed && mounted && _apiLoaded) {
          _revealCurrentUser();
        }
      });

    _heartFloatController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 3),
    )..repeat(reverse: true);

    _loadMyAvatar();
    _subscribeRealtimeAvailability();
    _startRandomMatchSession();
  }

  @override
  void dispose() {
    _progressController.dispose();
    _countAnimController.dispose();
    _heartFloatController.dispose();
    _availabilitySub?.cancel();
    super.dispose();
  }

  Future<void> _loadMyAvatar() async {
    final saved = await AuthApiService.getSavedUser();
    if (saved != null && mounted) {
      final raw = (saved['avatar_url'] ?? saved['avatar'] ?? '').toString().trim();
      if (raw.isNotEmpty) {
        setState(() => _myAvatarUrl = raw);
      }
    }
  }

  void _subscribeRealtimeAvailability() {
    _availabilitySub?.cancel();
    _availabilitySub = SignalingService().onUserAvailabilityChanged.listen((ev) {
      if (!mounted) return;
      final dynamic rawUid = ev['user_id'] ?? ev['user']?['id'];
      final int? uid = rawUid is int ? rawUid : int.tryParse('${rawUid ?? ''}');
      if (uid == null) return;

      final String evName = (ev['event'] ?? '').toString().toLowerCase();
      final String avail = (ev['availability'] ?? '').toString().toLowerCase();
      if (evName == 'user.offline' || evName == 'user.busy' || avail == 'offline' || avail == 'busy' || avail == 'dnd') {
        final bool wasCurrent = _currentUser?.id == uid;
        setState(() {
          _queue.removeWhere((u) => u.id == uid);
          if (_currentIndex >= _queue.length && _queue.isNotEmpty) {
            _currentIndex = 0;
          }
        });
        if (wasCurrent && !_isCounting) {
          if (_queue.isEmpty) {
            _startRandomMatchSession();
          } else {
            _restartProgress();
          }
        }
      }
    });
  }

  Future<void> _startRandomMatchSession() async {
    _progressController.stop();
    _progressController.reset();

    setState(() {
      _isCounting = true;
      _apiLoaded = false;
      _emptyError = null;
      _displayedCount = 1;
      _targetOnlineCount = math.max(widget.initialOnlineHint, 1);
    });

    // Start fast count-up immediately while fetching online users
    _countAnimController.forward(from: 0.0);

    final result = await RandomDiscoveryApiService.fetchAvailableUsers(
      page: 1,
      filter: 'online',
      refresh: true,
    );

    if (!mounted) return;

    // Backend strictly enforces Admin policy (online-only vs. include-offline-as-active)
    final eligibleUsers = result.users;
    final realCount = math.max(result.onlineCount, eligibleUsers.length);

    setState(() {
      _queue = eligibleUsers;
      _currentIndex = 0;
      _currentPage = result.currentPage;
      _seed = result.seed;
      _hasMore = result.hasMore;
      _targetOnlineCount = math.max(realCount, 1);
      _apiLoaded = true;
      _emptyError = eligibleUsers.isEmpty
          ? (result.errorMessage ?? 'No users are available right now.')
          : null;
    });

    if (_countAnimController.isCompleted) {
      _revealCurrentUser();
    }
  }

  void _revealCurrentUser() {
    if (!mounted) return;
    setState(() {
      _displayedCount = _targetOnlineCount;
      _isCounting = false;
    });
    if (_queue.isNotEmpty) {
      _restartProgress();
    }
  }

  void _restartProgress() {
    _progressController.stop();
    _progressController.reset();
    _progressController.forward();
  }

  Future<void> _advanceToNextUser() async {
    if (_queue.isEmpty) {
      _startRandomMatchSession();
      return;
    }

    // Pre-fetch next page when approaching the end of the queue
    if (_currentIndex >= _queue.length - 3 && _hasMore && !_isFetchingMore) {
      _fetchNextPage();
    }

    if (_currentIndex + 1 < _queue.length) {
      setState(() {
        _currentIndex++;
        _showHeartBurst = false;
      });
      _restartProgress();
    } else {
      // End of current batch -> fetch a fresh random shuffle of online users
      _progressController.stop();
      final result = await RandomDiscoveryApiService.fetchAvailableUsers(
        page: 1,
        filter: 'online',
        refresh: true,
      );
      if (!mounted) return;
      final freshOnline = result.users;
      if (freshOnline.isNotEmpty) {
        setState(() {
          _queue = freshOnline;
          _currentIndex = 0;
          _currentPage = result.currentPage;
          _seed = result.seed;
          _hasMore = result.hasMore;
          _showHeartBurst = false;
        });
        _restartProgress();
      } else {
        setState(() {
          _currentIndex = 0;
          _showHeartBurst = false;
        });
        _restartProgress();
      }
    }
  }

  Future<void> _fetchNextPage() async {
    if (_isFetchingMore || !_hasMore) return;
    _isFetchingMore = true;
    final result = await RandomDiscoveryApiService.fetchAvailableUsers(
      page: _currentPage + 1,
      seed: _seed > 0 ? _seed : null,
      filter: 'online',
    );
    _isFetchingMore = false;
    if (!mounted) return;
    final existing = _queue.map((u) => u.id).toSet();
    final nextUsers = result.users
        .where((u) => !existing.contains(u.id))
        .toList();
    if (nextUsers.isNotEmpty) {
      setState(() {
        _queue.addAll(nextUsers);
        _currentPage = result.currentPage;
        _hasMore = result.hasMore;
      });
    } else {
      _hasMore = false;
    }
  }

  Future<void> _onLovePressed() async {
    final user = _currentUser;
    if (user == null) return;

    final alreadyLiked = _likedUserIds.contains(user.id) || user.isFollowed;
    setState(() {
      if (!alreadyLiked) {
        _likedUserIds.add(user.id);
        _showHeartBurst = true;
      }
    });

    if (!alreadyLiked) {
      // Follow + Like the matched user
      await Future.wait([
        RandomDiscoveryApiService.followUser(user.id),
        RandomDiscoveryApiService.likeUser(user.id),
      ]);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Liked & Followed ${user.name}'),
            backgroundColor: AppColors.neonPink,
            duration: const Duration(milliseconds: 1200),
          ),
        );
      }
      Future.delayed(const Duration(milliseconds: 900), () {
        if (mounted) setState(() => _showHeartBurst = false);
      });
    }
  }

  Future<void> _openUserProfile(RandomDiscoveryUser user) async {
    // Pause progress bar while user views profile details & optionally calls manually
    _progressController.stop();
    final res = await Navigator.push<String>(
      context,
      MaterialPageRoute(
        builder: (_) => RandomUserProfileScreen(user: user),
      ),
    );
    if (!mounted) return;
    if (res == 'unavailable' || res == 'blocked') {
      _queue.removeWhere((u) => u.id == user.id);
      _advanceToNextUser();
    } else {
      _progressController.forward();
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_isCounting) {
      return _buildFastCountingOverlay();
    }

    final user = _currentUser;
    if (user == null) {
      return _buildEmptyOnlineState();
    }

    final bool isLiked = _likedUserIds.contains(user.id) || user.isFollowed;

    return Stack(
      fit: StackFit.expand,
      children: [
        // 1. Full-screen Matched User Background Photo (tap to view profile details)
        GestureDetector(
          onTap: () => _openUserProfile(user),
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 380),
            child: SizedBox.expand(
              key: ValueKey('match_bg_${user.id}'),
              child: CachedImageLoader(
                imageUrl: user.avatarUrl,
                fit: BoxFit.cover,
              ),
            ),
          ),
        ),

        // 2. Top & Bottom Subtle Gradients for crisp readability
        IgnorePointer(
          child: Container(
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                colors: [
                  Color(0x99090420),
                  Colors.transparent,
                  Colors.transparent,
                  Color(0xCC090420),
                ],
                stops: [0.0, 0.24, 0.62, 1.0],
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
              ),
            ),
          ),
        ),

        // 3. Floating Glowing Pink/Magenta Hearts (matching screenshot)
        _buildFloatingHeartsLayer(),

        // 4. Top-Left User Info Overlay (Name, Country Pin, Green Dot Online)
        Positioned(
          top: 12,
          left: 16,
          right: 60,
          child: GestureDetector(
            onTap: () => _openUserProfile(user),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  user.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 22,
                    fontWeight: FontWeight.w800,
                    shadows: [
                      Shadow(color: Colors.black54, blurRadius: 8, offset: Offset(0, 2)),
                    ],
                  ),
                ),
                const SizedBox(height: 3),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.location_on_rounded, color: Colors.white, size: 15),
                    const SizedBox(width: 4),
                    Text(
                      user.country,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        shadows: [Shadow(color: Colors.black54, blurRadius: 6)],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 9,
                      height: 9,
                      decoration: const BoxDecoration(
                        color: Color(0xFF00E676),
                        shape: BoxShape.circle,
                        boxShadow: [
                          BoxShadow(color: Color(0xAA00E676), blurRadius: 6),
                        ],
                      ),
                    ),
                    const SizedBox(width: 6),
                    const Text(
                      'Online',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        shadows: [Shadow(color: Colors.black54, blurRadius: 6)],
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),

        // Optional subtle close/back to globe button (top-right)
        if (widget.onExit != null)
          Positioned(
            top: 10,
            right: 12,
            child: GestureDetector(
              onTap: widget.onExit,
              child: Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.42),
                  shape: BoxShape.circle,
                  border: Border.all(color: Colors.white24),
                ),
                child: const Icon(Icons.close_rounded, color: Colors.white, size: 19),
              ),
            ),
          ),

        // 5. Bottom-Left Inset Preview Card + Overlapping Heart (Like/Follow) Button
        Positioned(
          left: 16,
          bottom: 42,
          child: Stack(
            clipBehavior: Clip.none,
            alignment: Alignment.bottomCenter,
            children: [
              GestureDetector(
                onTap: () => _openUserProfile(user),
                child: Container(
                  width: 92,
                  height: 118,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: Colors.white, width: 2.2),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.45),
                        blurRadius: 12,
                        offset: const Offset(0, 4),
                      ),
                    ],
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(14),
                    child: CachedImageLoader(
                      imageUrl: user.avatarUrl,
                      fit: BoxFit.cover,
                    ),
                  ),
                ),
              ),
              Positioned(
                bottom: -18,
                child: GestureDetector(
                  onTap: _onLovePressed,
                  child: AnimatedScale(
                    scale: _showHeartBurst ? 1.28 : 1.0,
                    duration: const Duration(milliseconds: 220),
                    child: Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: isLiked
                            ? const LinearGradient(
                                colors: [Color(0xFFFF2A85), Color(0xFFFF5E9C)],
                                begin: Alignment.topLeft,
                                end: Alignment.bottomRight,
                              )
                            : const LinearGradient(
                                colors: [Color(0xFF8B7EC8), Color(0xFF6B5CA5)],
                                begin: Alignment.topLeft,
                                end: Alignment.bottomRight,
                              ),
                        border: Border.all(color: Colors.white, width: 2.4),
                        boxShadow: [
                          BoxShadow(
                            color: (isLiked ? AppColors.neonPink : const Color(0xFF8B7EC8))
                                .withValues(alpha: 0.7),
                            blurRadius: 12,
                            spreadRadius: 1,
                          ),
                        ],
                      ),
                      child: const Icon(
                        Icons.favorite_rounded,
                        color: Colors.white,
                        size: 22,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),

        // 6. Bottom-Right Own Profile Inset Card + "Skip >>" Button
        Positioned(
          right: 16,
          bottom: 42,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Container(
                width: 92,
                height: 118,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: Colors.white, width: 2.2),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.45),
                      blurRadius: 12,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(14),
                  child: CachedImageLoader(
                    imageUrl: _myAvatarUrl,
                    fit: BoxFit.cover,
                  ),
                ),
              ),
              const SizedBox(height: 10),
              GestureDetector(
                onTap: _advanceToNextUser,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 7),
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      colors: [Color(0xFF5B21B6), Color(0xFF9333EA), Color(0xFFD946EF)],
                    ),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: Colors.white.withValues(alpha: 0.7), width: 1.2),
                    boxShadow: [
                      BoxShadow(
                        color: const Color(0xFFD946EF).withValues(alpha: 0.55),
                        blurRadius: 12,
                      ),
                    ],
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        'Skip',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 13.5,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      SizedBox(width: 4),
                      Icon(Icons.keyboard_double_arrow_right_rounded, color: Colors.white, size: 17),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),

        // 7. Bottom Auto-Advance Progress Bar (pink/magenta glowing fill)
        Positioned(
          left: 16,
          right: 16,
          bottom: 12,
          child: AnimatedBuilder(
            animation: _progressController,
            builder: (context, _) {
              return Container(
                height: 11,
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.35),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: Colors.white.withValues(alpha: 0.72), width: 1.1),
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(10),
                  child: FractionallySizedBox(
                    alignment: Alignment.centerLeft,
                    widthFactor: _progressController.value.clamp(0.0, 1.0),
                    child: Container(
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(
                          colors: [Color(0xFFFF46C6), Color(0xFFD946EF), Color(0xFF9333EA)],
                        ),
                        borderRadius: BorderRadius.circular(10),
                        boxShadow: [
                          BoxShadow(
                            color: const Color(0xFFFF46C6).withValues(alpha: 0.75),
                            blurRadius: 8,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _buildFloatingHeartsLayer() {
    return IgnorePointer(
      child: AnimatedBuilder(
        animation: _heartFloatController,
        builder: (_, __) {
          final dy = math.sin(_heartFloatController.value * math.pi) * 8;
          return Stack(
            children: [
              _glowHeart(right: 18, top: 82 + dy, size: 28, opacity: 0.85),
              _glowHeart(right: 22, top: 152 - dy, size: 20, opacity: 0.78),
              _glowHeart(right: 14, top: 240 + dy * 0.8, size: 26, opacity: 0.9),
              _glowHeart(left: 14, top: 210 - dy * 0.7, size: 20, opacity: 0.72),
            ],
          );
        },
      ),
    );
  }

  Widget _glowHeart({
    double? left,
    double? right,
    double? top,
    required double size,
    required double opacity,
  }) {
    return Positioned(
      left: left,
      right: right,
      top: top,
      child: Icon(
        Icons.favorite_rounded,
        size: size,
        color: const Color(0xFFFF3ED1).withValues(alpha: opacity),
        shadows: const [
          Shadow(color: Color(0xFFD946EF), blurRadius: 16),
        ],
      ),
    );
  }

  Widget _buildFastCountingOverlay() {
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          colors: [Color(0xFF0A0422), Color(0xFF1A0942), Color(0xFF070217)],
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
        ),
      ),
      child: Stack(
        children: [
          if (widget.onExit != null)
            Positioned(
              top: 12,
              right: 14,
              child: IconButton(
                icon: const Icon(Icons.close_rounded, color: Colors.white70),
                onPressed: widget.onExit,
              ),
            ),
          Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                AnimatedBuilder(
                  animation: _heartFloatController,
                  builder: (_, __) {
                    final scale = 0.94 + (_heartFloatController.value * 0.12);
                    return Transform.scale(
                      scale: scale,
                      child: Container(
                        width: 158,
                        height: 158,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          gradient: const LinearGradient(
                            colors: [Color(0xFFFF2A85), Color(0xFF9333EA)],
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: const Color(0xFFD946EF).withValues(alpha: 0.65),
                              blurRadius: 34,
                              spreadRadius: 6,
                            ),
                          ],
                          border: Border.all(color: Colors.white.withValues(alpha: 0.6), width: 2.5),
                        ),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Text(
                              '$_displayedCount',
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 48,
                                fontWeight: FontWeight.w900,
                                height: 1.0,
                              ),
                            ),
                            const SizedBox(height: 4),
                            const Text(
                              'ONLINE',
                              style: TextStyle(
                                color: Color(0xFF69F0AE),
                                fontSize: 12,
                                fontWeight: FontWeight.w800,
                                letterSpacing: 1.4,
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
                const SizedBox(height: 24),
                const Text(
                  'Finding Available Online Users...',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 8),
                const Text(
                  'Matching you with someone online right now',
                  style: TextStyle(color: Colors.white60, fontSize: 13),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyOnlineState() {
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          colors: [Color(0xFF0A0422), Color(0xFF140836), Color(0xFF070217)],
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
        ),
      ),
      child: Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.person_search_rounded, color: Colors.white38, size: 60),
              const SizedBox(height: 14),
              Text(
                _emptyError ?? 'No online users are available right now.',
                textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 18),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.neonPink,
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                    ),
                    onPressed: _startRandomMatchSession,
                    icon: const Icon(Icons.refresh_rounded, size: 18),
                    label: const Text('Try Again'),
                  ),
                  if (widget.onExit != null) ...[
                    const SizedBox(width: 12),
                    OutlinedButton(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: Colors.white70,
                        side: const BorderSide(color: Colors.white24),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                      ),
                      onPressed: widget.onExit,
                      child: const Text('Back'),
                    ),
                  ],
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
