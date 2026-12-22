import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';

/// Seamless Blended Animated VS Overlay using the exact high-impact VS artwork
/// (`assets/images/vs_battle_badge.jpg`) combined with live 60fps VFX:
/// - `BlendMode.screen` + elliptical radial feather mask removes all black background & edges
/// - Dramatic elastic slam-in + micro impact shake
/// - Expanding Neon Shockwave Ring + 22 Flying Sparks bursting outward
/// - Continuous energy pulse for ~2 seconds, then smooth fade + scale dissolve
/// - 100% non-blocking (`IgnorePointer`), zero interruption to RTC video/audio.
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
  late final AnimationController _impactController;
  late final AnimationController _pulseController;
  late final AnimationController _exitController;
  Timer? _hideTimer;
  late final List<_SparkParticle> _sparks;

  @override
  void initState() {
    super.initState();

    final rng = math.Random(42);
    _sparks = List.generate(22, (i) {
      final angle = (i / 22.0) * math.pi * 2 + (rng.nextDouble() - 0.5) * 0.25;
      final speed = 80.0 + rng.nextDouble() * 120.0;
      final size = 2.0 + rng.nextDouble() * 3.5;
      final color = i % 3 == 0
          ? const Color(0xFFFFD54F)
          : (i % 3 == 1 ? const Color(0xFF00E5FF) : const Color(0xFFFF168B));
      return _SparkParticle(angle: angle, distance: speed, size: size, color: color);
    });

    _impactController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 700),
    )..forward();

    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 750),
    )..repeat(reverse: true);

    _exitController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 360),
    );

    // Hold ~2 seconds then smoothly dissolve
    _hideTimer = Timer(const Duration(milliseconds: 2050), () {
      if (!mounted) return;
      _exitController.forward().then((_) {
        if (mounted) widget.onCompleted?.call();
      });
    });
  }

  @override
  void dispose() {
    _hideTimer?.cancel();
    _impactController.dispose();
    _pulseController.dispose();
    _exitController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      ignoring: true,
      child: Center(
        child: AnimatedBuilder(
          animation: Listenable.merge([_impactController, _pulseController, _exitController]),
          builder: (context, child) {
            final t = _impactController.value;
            final pulse = _pulseController.value;
            final exitT = _exitController.value;

            final fadeIn = (t / 0.20).clamp(0.0, 1.0);
            final fadeOut = (1.0 - exitT).clamp(0.0, 1.0);
            final masterOpacity = fadeIn * fadeOut;

            // Elastic slam-in scale (0.20 -> 1.12 -> 1.0)
            final slam = Curves.easeOutBack.transform((t / 0.45).clamp(0.0, 1.0));
            final scale = (0.20 + 0.80 * slam) * (1.0 + 0.03 * pulse) * (1.0 + 0.14 * exitT);

            // Micro impact shake on arrival
            double shakeX = 0;
            double shakeY = 0;
            if (t > 0.22 && t < 0.50) {
              final decay = 1.0 - ((t - 0.22) / 0.28);
              shakeX = math.sin(t * 95) * 6.5 * decay;
              shakeY = math.cos(t * 80) * 4.5 * decay;
            }

            final burstProgress = ((t - 0.18) / 0.82).clamp(0.0, 1.0);

            return Opacity(
              opacity: masterOpacity,
              child: Transform.translate(
                offset: Offset(shakeX, shakeY),
                child: Transform.scale(
                  scale: scale,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      SizedBox(
                        width: 310,
                        height: 205,
                        child: Stack(
                          alignment: Alignment.center,
                          children: [
                            // 1. Expanding Shockwave Ring & 22 Flying Sparks
                            CustomPaint(
                              size: const Size(310, 205),
                              painter: _VsBurstPainter(
                                pulse: pulse,
                                burstProgress: burstProgress,
                                sparks: _sparks,
                              ),
                            ),

                            // 2. Seamless Screen-Blended VS Graphic (zero black box, zero edges)
                            SizedBox(
                              width: 280,
                              height: 185,
                              child: ShaderMask(
                                shaderCallback: (rect) => const RadialGradient(
                                  center: Alignment.center,
                                  radius: 0.52,
                                  colors: [
                                    Colors.white,
                                    Colors.white,
                                    Colors.transparent,
                                  ],
                                  stops: [0.0, 0.62, 1.0],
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
                          ],
                        ),
                      ),

                      // 3. Host A vs Host B Neon Name Pill
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.62),
                          borderRadius: BorderRadius.circular(24),
                          border: Border.all(
                            color: const Color(0xFFFFD54F).withValues(alpha: 0.7),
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
                              constraints: const BoxConstraints(maxWidth: 115),
                              child: Text(
                                widget.hostAName,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: Color(0xFF38F9FF),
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
                              constraints: const BoxConstraints(maxWidth: 115),
                              child: Text(
                                widget.hostBName,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: Color(0xFFFF4D9E),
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
          },
        ),
      ),
    );
  }
}

class _SparkParticle {
  final double angle;
  final double distance;
  final double size;
  final Color color;
  const _SparkParticle({
    required this.angle,
    required this.distance,
    required this.size,
    required this.color,
  });
}

class _VsBurstPainter extends CustomPainter {
  final double pulse;
  final double burstProgress;
  final List<_SparkParticle> sparks;

  _VsBurstPainter({
    required this.pulse,
    required this.burstProgress,
    required this.sparks,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);

    // Expanding Neon Shockwave Ring
    if (burstProgress > 0 && burstProgress < 1.0) {
      final ease = Curves.easeOutCubic.transform(burstProgress);
      final ringRadius = 24.0 + ease * 130.0;
      final ringAlpha = (1.0 - burstProgress).clamp(0.0, 1.0);
      final ringPaint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 4.2 * (1.0 - ease * 0.7)
        ..shader = const LinearGradient(
          colors: [Color(0xFF00E5FF), Color(0xFFFFD54F), Color(0xFFFF168B)],
        ).createShader(Rect.fromCircle(center: center, radius: ringRadius))
        ..colorFilter = ColorFilter.mode(
          Colors.white.withValues(alpha: ringAlpha),
          BlendMode.modulate,
        );
      canvas.drawCircle(center, ringRadius, ringPaint);
    }

    // 22 Flying Neon Sparks
    if (burstProgress > 0) {
      final ease = Curves.easeOutQuart.transform(burstProgress);
      final sparkAlpha = (1.0 - burstProgress * 0.92).clamp(0.0, 1.0);
      for (final sp in sparks) {
        final dx = center.dx + math.cos(sp.angle) * sp.distance * ease;
        final dy = center.dy + math.sin(sp.angle) * sp.distance * ease;
        final p = Paint()
          ..color = sp.color.withValues(alpha: sparkAlpha)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2.5);
        canvas.drawCircle(Offset(dx, dy), sp.size * (1.0 - 0.35 * ease), p);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _VsBurstPainter oldDelegate) => true;
}
