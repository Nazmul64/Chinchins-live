import 'package:flutter/material.dart';
import '../../../core/widgets/cached_image_loader.dart';
import '../../../core/widgets/gift_player_bridge.dart';
import '../../../core/widgets/animated_video_frame_mobile.dart'
    if (dart.library.html) '../../../core/widgets/animated_video_frame_web.dart';

class ActiveGiftAnimation {
  final String id;
  final String giftName;
  final String giftEmoji;
  final String? giftIconUrl;
  final String senderName;
  final int coins;
  final int combo;

  ActiveGiftAnimation({
    required this.id,
    required this.giftName,
    required this.giftEmoji,
    this.giftIconUrl,
    required this.senderName,
    required this.coins,
    this.combo = 1,
  });
}

class GiftAnimationOverlay extends StatefulWidget {
  final Widget? child;

  const GiftAnimationOverlay({super.key, this.child});

  static GiftAnimationOverlayState? of(BuildContext context) {
    return context.findAncestorStateOfType<GiftAnimationOverlayState>();
  }

  @override
  State<GiftAnimationOverlay> createState() => GiftAnimationOverlayState();
}

class GiftAnimationOverlayState extends State<GiftAnimationOverlay> with TickerProviderStateMixin {
  final List<ActiveGiftAnimation> _activeGifts = [];
  late AnimationController _animController;
  late Animation<double> _scaleAnimation;
  late Animation<double> _opacityAnimation;
  ActiveGiftAnimation? _currentGift;

  @override
  void initState() {
    super.initState();
    _animController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2400),
    );

    _scaleAnimation = TweenSequence<double>([
      TweenSequenceItem(tween: Tween(begin: 0.2, end: 1.2).chain(CurveTween(curve: Curves.elasticOut)), weight: 40),
      TweenSequenceItem(tween: Tween(begin: 1.2, end: 1.0).chain(CurveTween(curve: Curves.easeIn)), weight: 20),
      TweenSequenceItem(tween: Tween(begin: 1.0, end: 1.1), weight: 20),
      TweenSequenceItem(tween: Tween(begin: 1.1, end: 0.0).chain(CurveTween(curve: Curves.easeInBack)), weight: 20),
    ]).animate(_animController);

    _opacityAnimation = TweenSequence<double>([
      TweenSequenceItem(tween: Tween(begin: 0.0, end: 1.0), weight: 15),
      TweenSequenceItem(tween: Tween(begin: 1.0, end: 1.0), weight: 65),
      TweenSequenceItem(tween: Tween(begin: 1.0, end: 0.0), weight: 20),
    ]).animate(_animController);

    _animController.addStatusListener((status) {
      if (status == AnimationStatus.completed) {
        if (_activeGifts.isNotEmpty) {
          _activeGifts.removeAt(0);
        }
        if (_activeGifts.isNotEmpty) {
          _playNextGift();
        } else {
          setState(() => _currentGift = null);
        }
      }
    });
  }

  @override
  void dispose() {
    _animController.dispose();
    super.dispose();
  }

  void playGiftAnimation(ActiveGiftAnimation gift) {
    _activeGifts.add(gift);
    if (!_animController.isAnimating) {
      _playNextGift();
    }
  }

  void playGiftAnimationDynamic({
    required String giftName,
    String? animationUrl,
    String? senderName,
    int? coins,
    int combo = 1,
  }) {
    playGiftAnimation(
      ActiveGiftAnimation(
        id: DateTime.now().millisecondsSinceEpoch.toString(),
        giftName: giftName,
        giftEmoji: '🎁',
        giftIconUrl: animationUrl,
        senderName: senderName ?? 'Viewer',
        coins: coins ?? 100,
        combo: combo,
      ),
    );
  }

  void _playNextGift() {
    if (_activeGifts.isEmpty) return;
    setState(() {
      _currentGift = _activeGifts.first;
    });
    _animController.forward(from: 0.0);
  }

  @override
  Widget build(BuildContext context) {
    final screenSize = MediaQuery.of(context).size;
    return Stack(
      fit: StackFit.passthrough,
      children: [
        if (widget.child != null) widget.child!,
        if (_currentGift != null)
          Positioned.fill(
            child: IgnorePointer(
              child: AnimatedBuilder(
                animation: _animController,
                builder: (context, child) {
                  return FadeTransition(
                    opacity: _opacityAnimation,
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        // 1. FULL-SCREEN Gift Animation (Video / SVGA / Lottie / Image — edge-to-edge, NO grey box!)
                        if (_currentGift!.giftIconUrl != null && _currentGift!.giftIconUrl!.isNotEmpty)
                          Positioned.fill(
                            child: _buildFullScreenGiftVisual(_currentGift!.giftIconUrl!, screenSize),
                          )
                        else
                          Center(
                            child: ScaleTransition(
                              scale: _scaleAnimation,
                              child: Text(
                                _currentGift!.giftEmoji,
                                style: const TextStyle(fontSize: 120),
                              ),
                            ),
                          ),

                        // 2. Top Live Gift Ticker Banner (matching Admin Live Gift Ticker design!)
                        Positioned(
                          top: MediaQuery.of(context).padding.top + 62,
                          left: 14,
                          right: 14,
                          child: Center(
                            child: _buildTopGiftTickerBanner(_currentGift!),
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
          ),
      ],
    );
  }

  bool _isVideoUrl(String? raw) {
    if (raw == null || raw.isEmpty) return false;
    final l = raw.split('?').first.toLowerCase();
    return l.endsWith('.mp4') || l.endsWith('.webm') || l.endsWith('.mov') || l.endsWith('.m4v');
  }

  Widget _buildFullScreenGiftVisual(String rawUrl, Size screenSize) {
    final clean = CachedImageLoader.normalize(rawUrl);
    final maxDim = screenSize.width > screenSize.height ? screenSize.width : screenSize.height;
    if (_isVideoUrl(clean)) {
      return Center(
        child: SizedBox(
          width: screenSize.width,
          height: screenSize.height,
          child: buildAnimatedVideoFrameOverlay(clean, size: maxDim, scale: 1.0),
        ),
      );
    }
    if (isGiftPlayerFormat(clean)) {
      return SizedBox(
        width: screenSize.width,
        height: screenSize.height,
        child: buildGiftPlayerAssetView(
          clean,
          width: screenSize.width,
          height: screenSize.height,
          loops: 0,
        ),
      );
    }
    return CachedImageLoader(
      imageUrl: clean,
      width: screenSize.width,
      height: screenSize.height,
      fit: BoxFit.contain,
    );
  }

  Widget _buildTopGiftTickerBanner(ActiveGiftAnimation gift) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFFE11D48), Color(0xFFF97316), Color(0xFFEF4444)],
          begin: Alignment.centerLeft,
          end: Alignment.centerRight,
        ),
        borderRadius: BorderRadius.circular(28),
        border: Border.all(color: const Color(0xFFFFD54F), width: 1.6),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFFE11D48).withValues(alpha: 0.55),
            blurRadius: 16,
            spreadRadius: 1,
          ),
        ],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 28,
            height: 28,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: Colors.black.withValues(alpha: 0.35),
              border: Border.all(color: const Color(0xFFFFD54F), width: 1.2),
            ),
            child: const Center(
              child: Icon(Icons.card_giftcard_rounded, color: Color(0xFFFFD54F), size: 15),
            ),
          ),
          const SizedBox(width: 8),
          Flexible(
            child: RichText(
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              text: TextSpan(
                style: const TextStyle(fontSize: 12.5, color: Colors.white, fontWeight: FontWeight.w700),
                children: [
                  TextSpan(
                    text: gift.senderName,
                    style: const TextStyle(color: Color(0xFFFFF176), fontWeight: FontWeight.w900),
                  ),
                  const TextSpan(text: ' Sent '),
                  TextSpan(
                    text: gift.giftName,
                    style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(width: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
            decoration: BoxDecoration(
              color: Colors.black.withValues(alpha: 0.35),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Text(
              '×${gift.combo > 0 ? gift.combo : 1}',
              style: const TextStyle(
                color: Color(0xFFFFD54F),
                fontSize: 12,
                fontWeight: FontWeight.w900,
                fontStyle: FontStyle.italic,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
