import 'package:flutter/material.dart';

/// Premium Highlight Live Video Call Button
/// - White interior (#FFFFFF)
/// - Pink-Purple Gradient Ring (#FF168B -> #8B00FF)
/// - Soft Neon Outer Glow (#D500F9) & Shadow (#8000FF)
/// - Video Camera + White Play Triangle Icon
/// - Smooth Tap Scale Animation
class AnimatedCallButton extends StatefulWidget {
  final VoidCallback onTap;
  final bool isLive;
  final double size;

  const AnimatedCallButton({
    super.key,
    required this.onTap,
    this.isLive = true,
    this.size = 64.0,
  });

  @override
  State<AnimatedCallButton> createState() => _AnimatedCallButtonState();
}

class _AnimatedCallButtonState extends State<AnimatedCallButton>
    with SingleTickerProviderStateMixin {
  late AnimationController _pulseController;
  bool _isPressed = false;

  @override
  void initState() {
    super.initState();
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1600),
    )..repeat(reverse: true);
  }

  @override
  void dispose() {
    _pulseController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.size;
    final radius = s / 2;

    return GestureDetector(
      onTapDown: (_) => setState(() => _isPressed = true),
      onTapUp: (_) {
        setState(() => _isPressed = false);
        widget.onTap();
      },
      onTapCancel: () => setState(() => _isPressed = false),
      child: AnimatedScale(
        scale: _isPressed ? 0.90 : 1.0,
        duration: const Duration(milliseconds: 110),
        curve: Curves.easeOut,
        child: AnimatedBuilder(
          animation: _pulseController,
          builder: (context, child) {
            final glowAlpha = widget.isLive ? (0.36 + 0.16 * _pulseController.value) : 0.28;
            return Container(
              width: s,
              height: s,
              padding: const EdgeInsets.all(3.2),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(radius),
                gradient: const LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    Color(0xFFE91E63), // Gradient Start (#E91E63)
                    Color(0xFF9C27B0), // Gradient End (#9C27B0)
                  ],
                ),
                boxShadow: [
                  // Soft Outer Neon Glow (#D500F9)
                  BoxShadow(
                    color: const Color(0xFFD500F9).withValues(alpha: glowAlpha),
                    blurRadius: 14,
                    spreadRadius: 1.5,
                  ),
                  // Deep Purple Shadow (#8000FF)
                  BoxShadow(
                    color: const Color(0xFF8000FF).withValues(alpha: 0.35),
                    blurRadius: 10,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: Container(
                decoration: BoxDecoration(
                  color: const Color(0xFFFFFFFF),
                  borderRadius: BorderRadius.circular(radius),
                ),
                child: Center(
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      ShaderMask(
                        shaderCallback: (bounds) => const LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: [
                            Color(0xFFE91E63),
                            Color(0xFF9C27B0),
                          ],
                        ).createShader(bounds),
                        child: Icon(
                          Icons.videocam_rounded,
                          color: Colors.white,
                          size: s * 0.54,
                        ),
                      ),
                      Transform.translate(
                        offset: Offset(-s * 0.06, 0),
                        child: Icon(
                          Icons.play_arrow_rounded,
                          color: const Color(0xFFFFFFFF),
                          size: s * 0.25,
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
