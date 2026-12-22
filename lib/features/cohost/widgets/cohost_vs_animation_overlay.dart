import 'dart:async';
import 'package:flutter/material.dart';

/// Temporary 2-second Animated VS Joining Overlay.
///
/// - Renders the custom electric Blue / Pink / Gold Lightning VS graphic
///   (`assets/images/vs_battle_badge.jpg`) using `BlendMode.screen` so the
///   black background becomes completely transparent over both live video feeds.
/// - Non-blocking (`IgnorePointer`): never interrupts video rendering, mic audio,
///   or RTC connections.
/// - Auto-fades out smoothly after ~2 seconds.
class CohostVsAnimationOverlay extends StatefulWidget {
  final String hostAName;
  final String hostBName;
  final VoidCallback? onCompleted;

  const CohostVsAnimationOverlay({
    super.key,
    required this.hostAName,
    required this.hostBName,
    this.onCompleted,
  });

  @override
  State<CohostVsAnimationOverlay> createState() => _CohostVsAnimationOverlayState();
}

class _CohostVsAnimationOverlayState extends State<CohostVsAnimationOverlay>
    with TickerProviderStateMixin {
  late final AnimationController _entranceController;
  late final AnimationController _exitController;
  late final Animation<double> _scaleAnim;
  late final Animation<double> _entranceOpacity;
  late final Animation<double> _exitOpacity;
  Timer? _hideTimer;

  @override
  void initState() {
    super.initState();

    _entranceController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 380),
    );
    _exitController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 360),
    );

    _scaleAnim = TweenSequence<double>([
      TweenSequenceItem(
        tween: Tween<double>(begin: 0.25, end: 1.12).chain(CurveTween(curve: Curves.easeOutBack)),
        weight: 70,
      ),
      TweenSequenceItem(
        tween: Tween<double>(begin: 1.12, end: 1.0).chain(CurveTween(curve: Curves.easeInOut)),
        weight: 30,
      ),
    ]).animate(_entranceController);

    _entranceOpacity = CurvedAnimation(parent: _entranceController, curve: Curves.easeOut);
    _exitOpacity = Tween<double>(begin: 1.0, end: 0.0).animate(
      CurvedAnimation(parent: _exitController, curve: Curves.easeIn),
    );

    _entranceController.forward();

    // Hold for ~2 seconds then smoothly fade out
    _hideTimer = Timer(const Duration(milliseconds: 2000), () {
      if (!mounted) return;
      _exitController.forward().then((_) {
        if (mounted) widget.onCompleted?.call();
      });
    });
  }

  @override
  void dispose() {
    _hideTimer?.cancel();
    _entranceController.dispose();
    _exitController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      ignoring: true,
      child: Center(
        child: AnimatedBuilder(
          animation: Listenable.merge([_entranceController, _exitController]),
          builder: (context, child) {
            final opacity = (_entranceOpacity.value * _exitOpacity.value).clamp(0.0, 1.0);
            final scale = _scaleAnim.value * (1.0 + 0.08 * _exitController.value);
            return Opacity(
              opacity: opacity,
              child: Transform.scale(
                scale: scale,
                child: child,
              ),
            );
          },
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Glowing Blue / Gold Lightning / Pink VS Emblem
              SizedBox(
                width: 260,
                height: 165,
                child: ShaderMask(
                  shaderCallback: (rect) => const RadialGradient(
                    center: Alignment.center,
                    radius: 0.56,
                    colors: [Colors.white, Colors.white, Colors.transparent],
                    stops: [0.0, 0.72, 1.0],
                  ).createShader(rect),
                  blendMode: BlendMode.dstIn,
                  child: Image.asset(
                    'assets/images/vs_battle_badge.jpg',
                    fit: BoxFit.contain,
                    color: Colors.white,
                    colorBlendMode: BlendMode.screen,
                  ),
                ),
              ),
              const SizedBox(height: 6),
              // Host A vs Host B Neon Name Bar
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.72),
                  borderRadius: BorderRadius.circular(24),
                  border: Border.all(
                    color: const Color(0xFFFFD54F).withValues(alpha: 0.65),
                    width: 1.2,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: const Color(0xFFD500F9).withValues(alpha: 0.45),
                      blurRadius: 16,
                    ),
                  ],
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 110),
                      child: Text(
                        widget.hostAName,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Color(0xFF38BDF8),
                          fontWeight: FontWeight.w800,
                          fontSize: 13,
                        ),
                      ),
                    ),
                    const Padding(
                      padding: EdgeInsets.symmetric(horizontal: 8),
                      child: Text(
                        '⚡ VS ⚡',
                        style: TextStyle(
                          color: Color(0xFFFFD54F),
                          fontWeight: FontWeight.w900,
                          fontSize: 12,
                        ),
                      ),
                    ),
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 110),
                      child: Text(
                        widget.hostBName,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Color(0xFFFF2A85),
                          fontWeight: FontWeight.w800,
                          fontSize: 13,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
