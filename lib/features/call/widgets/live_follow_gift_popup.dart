import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../../../core/models/model_profile.dart';
import '../../../core/widgets/cached_image_loader.dart';

/// Auto-appearing & auto-dismissing Live Stream Follow & Free Gift Popup Overlay
/// Matches the glowing neon-purple curved bottom card design.
class LiveFollowGiftPopup extends StatefulWidget {
  final ModelProfile host;
  final VoidCallback onFollowTap;
  final VoidCallback onFollowAndSendGiftTap;
  final VoidCallback onDismiss;
  final Duration visibleDuration;

  const LiveFollowGiftPopup({
    super.key,
    required this.host,
    required this.onFollowTap,
    required this.onFollowAndSendGiftTap,
    required this.onDismiss,
    this.visibleDuration = const Duration(milliseconds: 2200),
  });

  @override
  State<LiveFollowGiftPopup> createState() => _LiveFollowGiftPopupState();
}

class _LiveFollowGiftPopupState extends State<LiveFollowGiftPopup>
    with SingleTickerProviderStateMixin {
  late AnimationController _animController;
  late Animation<Offset> _slideAnim;
  late Animation<double> _fadeAnim;
  bool _isDismissing = false;

  @override
  void initState() {
    super.initState();
    _animController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 380),
      reverseDuration: const Duration(milliseconds: 320),
    );

    _slideAnim = Tween<Offset>(
      begin: const Offset(0, 1.0),
      end: Offset.zero,
    ).animate(CurvedAnimation(
      parent: _animController,
      curve: Curves.easeOutCubic,
      reverseCurve: Curves.easeInCubic,
    ));

    _fadeAnim = Tween<double>(begin: 0.0, end: 1.0).animate(CurvedAnimation(
      parent: _animController,
      curve: Curves.easeOut,
    ));

    _animController.forward();

    // Auto-dismiss cleanly after ~2 seconds
    Future.delayed(widget.visibleDuration, () {
      _dismissSmoothly();
    });
  }

  Future<void> _dismissSmoothly() async {
    if (_isDismissing || !mounted) return;
    _isDismissing = true;
    try {
      await _animController.reverse();
    } catch (_) {}
    if (mounted) {
      widget.onDismiss();
    }
  }

  @override
  void dispose() {
    _animController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final bottomPadding = MediaQuery.of(context).padding.bottom;

    return SlideTransition(
      position: _slideAnim,
      child: FadeTransition(
        opacity: _fadeAnim,
        child: Material(
          color: Colors.transparent,
          child: SizedBox(
            width: double.infinity,
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                // Curved Neon-Purple Glowing Bottom Panel
                ClipPath(
                  clipper: _WavyTopCardClipper(),
                  child: Container(
                    width: double.infinity,
                    padding: EdgeInsets.fromLTRB(18, 28, 18, 18 + bottomPadding),
                    decoration: const BoxDecoration(
                      gradient: LinearGradient(
                        colors: [
                          Color(0xF53B0F7A),
                          Color(0xF822084F),
                          Color(0xFC140433),
                        ],
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                      ),
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        // Header Row: Follow 💕 HostName 💕 and Send + Free Gift
                        _buildHeaderTitle(),
                        const SizedBox(height: 16),

                        // Middle Glass Card: Host Avatar with Pink Crown + Glossy 3D Follow Heart
                        _buildMiddleCard(),
                        const SizedBox(height: 16),

                        // Bottom Full-Width Gradient CTA Button
                        _buildBottomCtaButton(),
                      ],
                    ),
                  ),
                ),

                // Glowing Neon Magenta/Purple Wavy Top Border Stroke
                Positioned.fill(
                  child: IgnorePointer(
                    child: CustomPaint(
                      painter: _WavyTopBorderPainter(),
                    ),
                  ),
                ),

                // Decorative Floating Pink Hearts on Top-Left & Top-Right
                Positioned(
                  left: 14,
                  top: 22,
                  child: IgnorePointer(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        _buildGlowHeart(24, const Color(0xFFFF4DB8)),
                        const SizedBox(width: 2),
                        _buildGlowHeart(13, const Color(0xFFFF77CC)),
                      ],
                    ),
                  ),
                ),
                Positioned(
                  right: 14,
                  top: 22,
                  child: IgnorePointer(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        _buildGlowHeart(13, const Color(0xFFFF77CC)),
                        const SizedBox(width: 2),
                        _buildGlowHeart(24, const Color(0xFFFF4DB8)),
                      ],
                    ),
                  ),
                ),

                // Decorative Gift Boxes flanking bottom-left & bottom-right
                Positioned(
                  left: -6,
                  bottom: 12 + bottomPadding,
                  child: IgnorePointer(
                    child: Transform.rotate(
                      angle: 0.2,
                      child: _buildCornerGiftBox(42),
                    ),
                  ),
                ),
                Positioned(
                  right: -6,
                  bottom: 12 + bottomPadding,
                  child: IgnorePointer(
                    child: Transform.rotate(
                      angle: -0.2,
                      child: _buildCornerGiftBox(42),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildHeaderTitle() {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24),
          child: Wrap(
            alignment: WrapAlignment.center,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 4,
            children: [
              const Text(
                'Follow',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 17.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const Text('💕', style: TextStyle(fontSize: 16)),
              Text(
                widget.host.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 19,
                  fontWeight: FontWeight.w900,
                  fontStyle: FontStyle.italic,
                  shadows: [
                    Shadow(color: Color(0xFFFF2A85), blurRadius: 8),
                  ],
                ),
              ),
              const Text('💕', style: TextStyle(fontSize: 16)),
              const Text(
                'and Send',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 17.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 6),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 56,
              height: 1.3,
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [
                    Colors.transparent,
                    const Color(0xFFD946EF).withValues(alpha: 0.85),
                  ],
                ),
              ),
            ),
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 10),
              child: Text(
                'Free Gift',
                style: TextStyle(
                  color: Color(0xFFFFD54F),
                  fontSize: 22,
                  fontWeight: FontWeight.w900,
                  letterSpacing: 0.4,
                  shadows: [
                    Shadow(color: Color(0x99FF9800), blurRadius: 10),
                  ],
                ),
              ),
            ),
            Container(
              width: 56,
              height: 1.3,
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [
                    const Color(0xFFD946EF).withValues(alpha: 0.85),
                    Colors.transparent,
                  ],
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildMiddleCard() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 18),
      decoration: BoxDecoration(
        color: const Color(0xFF1A073D).withValues(alpha: 0.72),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(
          color: const Color(0xFF9333EA).withValues(alpha: 0.65),
          width: 1.3,
        ),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF9333EA).withValues(alpha: 0.25),
            blurRadius: 16,
            spreadRadius: 1,
          ),
        ],
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
        children: [
          // Left: Host Circular Avatar with Glowing Halo + Pink Crown on Top
          Stack(
            clipBehavior: Clip.none,
            alignment: Alignment.center,
            children: [
              Container(
                width: 108,
                height: 108,
                padding: const EdgeInsets.all(3),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: const LinearGradient(
                    colors: [Color(0xFFFFFFFF), Color(0xFFD946EF), Color(0xFF8B5CF6)],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: const Color(0xFFA855F7).withValues(alpha: 0.75),
                      blurRadius: 20,
                      spreadRadius: 2,
                    ),
                  ],
                ),
                child: ClipOval(
                  child: CachedImageLoader(
                    imageUrl: widget.host.avatarUrl,
                    fit: BoxFit.cover,
                    width: 102,
                    height: 102,
                  ),
                ),
              ),
              // Cute Pink Crown perched on top of avatar
              Positioned(
                top: -15,
                child: SizedBox(
                  width: 34,
                  height: 24,
                  child: CustomPaint(painter: _PinkCrownPainter()),
                ),
              ),
            ],
          ),

          const SizedBox(width: 12),

          // Right: Glossy 3D Pink-Coral Heart with Gift Box on Top + "Follow"
          GestureDetector(
            onTap: () {
              widget.onFollowTap();
              _dismissSmoothly();
            },
            child: SizedBox(
              width: 128,
              height: 112,
              child: Stack(
                clipBehavior: Clip.none,
                alignment: Alignment.center,
                children: [
                  // Glossy 3D Heart
                  Positioned(
                    top: 12,
                    child: SizedBox(
                      width: 116,
                      height: 98,
                      child: CustomPaint(
                        painter: _GlossyHeartPainter(),
                        child: const Center(
                          child: Padding(
                            padding: EdgeInsets.only(bottom: 8),
                            child: Text(
                              'Follow',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 22,
                                fontWeight: FontWeight.w900,
                                letterSpacing: 0.3,
                                shadows: [
                                  Shadow(color: Colors.black26, blurRadius: 6, offset: Offset(0, 2)),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  // Cute Gift Box perched on top cleft of the heart
                  Positioned(
                    top: -2,
                    child: _buildCornerGiftBox(28),
                  ),
                  // Sparkles around the heart
                  const Positioned(
                    left: 2,
                    top: 18,
                    child: Icon(Icons.auto_awesome, color: Color(0xFFE879F9), size: 15),
                  ),
                  const Positioned(
                    right: 2,
                    top: 34,
                    child: Icon(Icons.auto_awesome, color: Color(0xFFFFE082), size: 14),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBottomCtaButton() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14),
      child: GestureDetector(
        onTap: () {
          widget.onFollowAndSendGiftTap();
          _dismissSmoothly();
        },
        child: Container(
          width: double.infinity,
          height: 54,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(28),
            gradient: const LinearGradient(
              colors: [
                Color(0xFF4F28F5),
                Color(0xFFA21CAF),
                Color(0xFFFF1A9B),
              ],
              begin: Alignment.centerLeft,
              end: Alignment.centerRight,
            ),
            border: Border.all(
              color: Colors.white.withValues(alpha: 0.45),
              width: 1.3,
            ),
            boxShadow: [
              BoxShadow(
                color: const Color(0xFFD946EF).withValues(alpha: 0.55),
                blurRadius: 18,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: const Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.card_giftcard_rounded, color: Colors.white, size: 24),
              SizedBox(width: 10),
              Text(
                'Follow and send gifts',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 17.5,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0.2,
                ),
              ),
              SizedBox(width: 6),
              Icon(Icons.chevron_right_rounded, color: Colors.white, size: 24),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildGlowHeart(double size, Color color) {
    return Icon(
      Icons.favorite_rounded,
      size: size,
      color: color,
      shadows: [
        Shadow(color: color.withValues(alpha: 0.8), blurRadius: 10),
      ],
    );
  }

  Widget _buildCornerGiftBox(double size) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(size * 0.22),
        gradient: const LinearGradient(
          colors: [Color(0xFFFF6EC7), Color(0xFFFF2A85)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        border: Border.all(color: const Color(0xFFFFE082), width: 1.3),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFFFF2A85).withValues(alpha: 0.5),
            blurRadius: 10,
          ),
        ],
      ),
      child: Stack(
        alignment: Alignment.center,
        children: [
          // Vertical gold ribbon
          Container(
            width: size * 0.18,
            height: size,
            color: const Color(0xFFFFD54F),
          ),
          // Horizontal gold ribbon
          Container(
            width: size,
            height: size * 0.18,
            color: const Color(0xFFFFD54F),
          ),
        ],
      ),
    );
  }
}

class _WavyTopCardClipper extends CustomClipper<Path> {
  @override
  Path getClip(Size size) {
    final path = Path();
    path.moveTo(0, 26);
    path.quadraticBezierTo(size.width * 0.18, 2, size.width * 0.42, 16);
    path.quadraticBezierTo(size.width * 0.50, 20, size.width * 0.58, 16);
    path.quadraticBezierTo(size.width * 0.82, 2, size.width, 26);
    path.lineTo(size.width, size.height);
    path.lineTo(0, size.height);
    path.close();
    return path;
  }

  @override
  bool shouldReclip(covariant CustomClipper<Path> oldClipper) => false;
}

class _WavyTopBorderPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final path = Path();
    path.moveTo(0, 26);
    path.quadraticBezierTo(size.width * 0.18, 2, size.width * 0.42, 16);
    path.quadraticBezierTo(size.width * 0.50, 20, size.width * 0.58, 16);
    path.quadraticBezierTo(size.width * 0.82, 2, size.width, 26);

    // Outer glow stroke
    final glowPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 5.0
      ..color = const Color(0xFFE879F9).withValues(alpha: 0.7)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 7);
    canvas.drawPath(path, glowPaint);

    // Crisp neon highlight stroke
    final strokePaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.0
      ..shader = const LinearGradient(
        colors: [
          Color(0xFFC084FC),
          Color(0xFFFFFFFF),
          Color(0xFFF472B6),
          Color(0xFFFFFFFF),
          Color(0xFFC084FC),
        ],
      ).createShader(Rect.fromLTWH(0, 0, size.width, 30));
    canvas.drawPath(path, strokePaint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _PinkCrownPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final path = Path()
      ..moveTo(w * 0.15, h * 0.88)
      ..lineTo(w * 0.08, h * 0.32)
      ..lineTo(w * 0.34, h * 0.56)
      ..lineTo(w * 0.50, h * 0.16)
      ..lineTo(w * 0.66, h * 0.56)
      ..lineTo(w * 0.92, h * 0.32)
      ..lineTo(w * 0.85, h * 0.88)
      ..close();

    canvas.drawPath(
      path,
      Paint()
        ..color = const Color(0xFFFF2A85).withValues(alpha: 0.6)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5),
    );
    canvas.drawPath(
      path,
      Paint()
        ..shader = const LinearGradient(
          colors: [Color(0xFFFF9CE3), Color(0xFFFF2A85)],
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
        ).createShader(Rect.fromLTWH(0, 0, w, h)),
    );
    final dotPaint = Paint()..color = const Color(0xFFFFE4F4);
    canvas.drawCircle(Offset(w * 0.08, h * 0.28), 2.3, dotPaint);
    canvas.drawCircle(Offset(w * 0.50, h * 0.12), 2.7, dotPaint);
    canvas.drawCircle(Offset(w * 0.92, h * 0.28), 2.3, dotPaint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _GlossyHeartPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    final heartPath = Path()
      ..moveTo(w * 0.50, h * 0.95)
      ..cubicTo(w * 0.10, h * 0.68, w * 0.02, h * 0.36, w * 0.16, h * 0.16)
      ..cubicTo(w * 0.28, h * 0.0, w * 0.46, h * 0.06, w * 0.50, h * 0.22)
      ..cubicTo(w * 0.54, h * 0.06, w * 0.72, h * 0.0, w * 0.84, h * 0.16)
      ..cubicTo(w * 0.98, h * 0.36, w * 0.90, h * 0.68, w * 0.50, h * 0.95)
      ..close();

    // Outer neon pink-coral glow
    canvas.drawPath(
      heartPath,
      Paint()
        ..color = const Color(0xFFFF2A85).withValues(alpha: 0.6)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 14),
    );

    // Rich 3D glossy gradient fill
    canvas.drawPath(
      heartPath,
      Paint()
        ..shader = const LinearGradient(
          colors: [
            Color(0xFFFF9BD2),
            Color(0xFFFF4D8D),
            Color(0xFFFF2A6D),
            Color(0xFFFF8A50),
          ],
          stops: [0.0, 0.35, 0.72, 1.0],
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
        ).createShader(Rect.fromLTWH(0, 0, w, h)),
    );

    // Glossy specular shine on top-left lobe
    canvas.save();
    canvas.translate(w * 0.27, h * 0.24);
    canvas.rotate(-math.pi / 6);
    canvas.drawOval(
      Rect.fromCenter(center: Offset.zero, width: w * 0.18, height: h * 0.09),
      Paint()
        ..color = Colors.white.withValues(alpha: 0.48)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2),
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
