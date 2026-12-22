import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';

/// 100% Native 60fps Cinematic VS Battle Joining Animation Overlay.
///
/// Zero static image box or borders — purely rendered live with Flutter Canvas & Motion:
/// 1. Electric Blue 3D "V" slams in from the LEFT
/// 2. Neon Pink/Magenta 3D "S" slams in from the RIGHT
/// 3. Fiery Golden Lightning Bolt slashes diagonally down the center on collision
/// 4. Expanding Neon Shockwave Ring + 22 Flying Golden/Cyan/Pink Sparks burst outward
/// 5. Micro impact shake + continuous neon energy pulse for ~2 seconds
/// 6. Smooth fade + zoom-out exit without interrupting RTC video or microphone audio.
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
  late final AnimationController _impactController; // 0..1 over 700ms (slam + shockwave + sparks)
  late final AnimationController _pulseController;  // continuous neon breathing
  late final AnimationController _exitController;   // smooth fade-out
  Timer? _hideTimer;

  // Deterministic spark particles for smooth 60fps burst
  late final List<_SparkParticle> _sparks;

  @override
  void initState() {
    super.initState();

    final rng = math.Random(42);
    _sparks = List.generate(22, (i) {
      final angle = (i / 22.0) * math.pi * 2 + (rng.nextDouble() - 0.5) * 0.25;
      final speed = 75.0 + rng.nextDouble() * 115.0;
      final size = 2.0 + rng.nextDouble() * 3.5;
      final color = i % 3 == 0
          ? const Color(0xFFFFD54F)
          : (i % 3 == 1 ? const Color(0xFF00E5FF) : const Color(0xFFFF2A85));
      return _SparkParticle(angle: angle, distance: speed, size: size, color: color);
    });

    _impactController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 720),
    )..forward();

    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 800),
    )..repeat(reverse: true);

    _exitController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 360),
    );

    // Hold for ~2 seconds then smoothly dissolve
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
          builder: (context, _) {
            final t = _impactController.value;
            final pulse = _pulseController.value;
            final exitT = _exitController.value;

            // Entrance opacity & exit dissolve
            final fadeIn = (t / 0.18).clamp(0.0, 1.0);
            final fadeOut = (1.0 - exitT).clamp(0.0, 1.0);
            final masterOpacity = fadeIn * fadeOut;

            // V slams from left (-140 -> 0), S slams from right (+140 -> 0)
            final slamCurve = Curves.easeOutBack.transform((t / 0.42).clamp(0.0, 1.0));
            final vOffsetX = -140.0 * (1.0 - slamCurve);
            final sOffsetX = 140.0 * (1.0 - slamCurve);

            // Micro screen-impact shake right at collision (t = 0.30..0.52)
            double shakeX = 0;
            double shakeY = 0;
            if (t > 0.28 && t < 0.54) {
              final decay = 1.0 - ((t - 0.28) / 0.26);
              shakeX = math.sin(t * 90) * 6.0 * decay;
              shakeY = math.cos(t * 75) * 4.0 * decay;
            }

            // Lightning slash progress (0..1 during t = 0.24..0.55)
            final boltProgress = ((t - 0.22) / 0.28).clamp(0.0, 1.0);
            // Shockwave & sparks burst progress (0..1 during t = 0.28..1.0)
            final burstProgress = ((t - 0.26) / 0.74).clamp(0.0, 1.0);

            final exitScale = 1.0 + 0.12 * exitT;

            return Opacity(
              opacity: masterOpacity,
              child: Transform.translate(
                offset: Offset(shakeX, shakeY),
                child: Transform.scale(
                  scale: exitScale,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      SizedBox(
                        width: 320,
                        height: 190,
                        child: Stack(
                          alignment: Alignment.center,
                          children: [
                            // 1. Dual Neon Energy Aura (Blue Left + Pink Right)
                            CustomPaint(
                              size: const Size(320, 190),
                              painter: _VsEnergyAuraPainter(
                                pulse: pulse,
                                burstProgress: burstProgress,
                                sparks: _sparks,
                              ),
                            ),

                            // 2. Electric Blue 3D Metallic "V" slamming from Left
                            Transform.translate(
                              offset: Offset(vOffsetX - 48, 0),
                              child: Transform.scale(
                                scale: 0.96 + 0.05 * pulse,
                                child: _build3DLetter(
                                  letter: 'V',
                                  topColor: const Color(0xFF38F9FF),
                                  bottomColor: const Color(0xFF0047FF),
                                  glowColor: const Color(0xFF00D4FF),
                                  tilt: -0.08,
                                ),
                              ),
                            ),

                            // 3. Neon Hot-Pink 3D Metallic "S" slamming from Right
                            Transform.translate(
                              offset: Offset(sOffsetX + 52, 0),
                              child: Transform.scale(
                                scale: 0.96 + 0.05 * (1.0 - pulse),
                                child: _build3DLetter(
                                  letter: 'S',
                                  topColor: const Color(0xFFFF4D9E),
                                  bottomColor: const Color(0xFFD5006D),
                                  glowColor: const Color(0xFFFF168B),
                                  tilt: 0.08,
                                ),
                              ),
                            ),

                            // 4. Fiery Golden Diagonal Lightning Bolt Slash
                            if (boltProgress > 0)
                              CustomPaint(
                                size: const Size(140, 190),
                                painter: _GoldenLightningPainter(
                                  progress: boltProgress,
                                  pulse: pulse,
                                ),
                              ),
                          ],
                        ),
                      ),

                      const SizedBox(height: 2),

                      // 5. Host A vs Host B Neon Name Pill
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.65),
                          borderRadius: BorderRadius.circular(24),
                          border: Border.all(
                            color: const Color(0xFFFFD54F).withValues(alpha: 0.7),
                            width: 1.2,
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: const Color(0xFFD500F9).withValues(alpha: 0.4),
                              blurRadius: 14,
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

  Widget _build3DLetter({
    required String letter,
    required Color topColor,
    required Color bottomColor,
    required Color glowColor,
    required double tilt,
  }) {
    const double fontSize = 104;
    return Transform.rotate(
      angle: tilt,
      child: Stack(
        alignment: Alignment.center,
        children: [
          // Deep 3D Extrusion Shadow
          Transform.translate(
            offset: const Offset(4, 6),
            child: Text(
              letter,
              style: TextStyle(
                fontSize: fontSize,
                fontWeight: FontWeight.w900,
                fontStyle: FontStyle.italic,
                color: Colors.black.withValues(alpha: 0.7),
                shadows: [
                  Shadow(color: glowColor.withValues(alpha: 0.9), blurRadius: 28),
                  Shadow(color: glowColor.withValues(alpha: 0.6), blurRadius: 48),
                ],
              ),
            ),
          ),
          // Chrome Metallic White Outer Bevel Stroke
          Text(
            letter,
            style: TextStyle(
              fontSize: fontSize,
              fontWeight: FontWeight.w900,
              fontStyle: FontStyle.italic,
              foreground: Paint()
                ..style = PaintingStyle.stroke
                ..strokeWidth = 7.5
                ..color = Colors.white,
            ),
          ),
          // Vibrant Gradient Fill
          ShaderMask(
            shaderCallback: (bounds) => LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [topColor, bottomColor],
            ).createShader(bounds),
            child: Text(
              letter,
              style: const TextStyle(
                fontSize: fontSize,
                fontWeight: FontWeight.w900,
                fontStyle: FontStyle.italic,
                color: Colors.white,
              ),
            ),
          ),
        ],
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

class _VsEnergyAuraPainter extends CustomPainter {
  final double pulse;
  final double burstProgress;
  final List<_SparkParticle> sparks;

  _VsEnergyAuraPainter({
    required this.pulse,
    required this.burstProgress,
    required this.sparks,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);

    // Left Blue Energy Cloud
    final leftAura = Paint()
      ..shader = RadialGradient(
        colors: [
          const Color(0xFF00D4FF).withValues(alpha: 0.45 + 0.15 * pulse),
          const Color(0xFF0055FF).withValues(alpha: 0.16),
          Colors.transparent,
        ],
      ).createShader(Rect.fromCircle(center: Offset(center.dx - 55, center.dy), radius: 95));
    canvas.drawCircle(Offset(center.dx - 55, center.dy), 95, leftAura);

    // Right Pink Energy Cloud
    final rightAura = Paint()
      ..shader = RadialGradient(
        colors: [
          const Color(0xFFFF168B).withValues(alpha: 0.45 + 0.15 * (1.0 - pulse)),
          const Color(0xFFD500F9).withValues(alpha: 0.16),
          Colors.transparent,
        ],
      ).createShader(Rect.fromCircle(center: Offset(center.dx + 55, center.dy), radius: 95));
    canvas.drawCircle(Offset(center.dx + 55, center.dy), 95, rightAura);

    // Expanding Impact Shockwave Ring
    if (burstProgress > 0 && burstProgress < 1.0) {
      final ease = Curves.easeOutCubic.transform(burstProgress);
      final ringRadius = 18.0 + ease * 135.0;
      final ringAlpha = (1.0 - burstProgress).clamp(0.0, 1.0);
      final ringPaint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 4.5 * (1.0 - ease * 0.7)
        ..shader = const LinearGradient(
          colors: [Color(0xFF00E5FF), Color(0xFFFFD54F), Color(0xFFFF168B)],
        ).createShader(Rect.fromCircle(center: center, radius: ringRadius))
        ..colorFilter = ColorFilter.mode(
          Colors.white.withValues(alpha: ringAlpha),
          BlendMode.modulate,
        );
      canvas.drawCircle(center, ringRadius, ringPaint);
    }

    // Flying Sparks Burst
    if (burstProgress > 0) {
      final ease = Curves.easeOutQuart.transform(burstProgress);
      final sparkAlpha = (1.0 - burstProgress * 0.95).clamp(0.0, 1.0);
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
  bool shouldRepaint(covariant _VsEnergyAuraPainter oldDelegate) => true;
}

class _GoldenLightningPainter extends CustomPainter {
  final double progress;
  final double pulse;

  _GoldenLightningPainter({required this.progress, required this.pulse});

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    final path = Path()
      ..moveTo(w * 0.72, h * 0.04)
      ..lineTo(w * 0.36, h * 0.47)
      ..lineTo(w * 0.56, h * 0.49)
      ..lineTo(w * 0.26, h * 0.96)
      ..lineTo(w * 0.66, h * 0.53)
      ..lineTo(w * 0.48, h * 0.51)
      ..close();

    canvas.save();
    // Clip top-to-bottom as lightning slashes down
    canvas.clipRect(Rect.fromLTWH(0, 0, w, h * progress));

    // Outer Fiery Orange-Gold Glow
    final glowPaint = Paint()
      ..color = const Color(0xFFFF8F00).withValues(alpha: 0.75 + 0.2 * pulse)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 14);
    canvas.drawPath(path, glowPaint);

    // Core Golden-Yellow Fill
    final fillPaint = Paint()
      ..shader = const LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [Color(0xFFFFFFFF), Color(0xFFFFEE58), Color(0xFFFF9100)],
      ).createShader(Rect.fromLTWH(0, 0, w, h));
    canvas.drawPath(path, fillPaint);

    // Bright White Hot Edge
    final strokePaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6
      ..color = Colors.white.withValues(alpha: 0.9);
    canvas.drawPath(path, strokePaint);

    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _GoldenLightningPainter oldDelegate) => true;
}
