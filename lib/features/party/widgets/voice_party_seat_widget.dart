import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/animated_video_frame_mobile.dart'
    if (dart.library.html) '../../../core/widgets/animated_video_frame_web.dart';
import '../../../core/widgets/cached_image_loader.dart';

class VoicePartySeatWidget extends StatefulWidget {
  final int seatIndex;
  final String? userName;
  final String? avatarUrl;
  final String? frameSvgUrl;
  final bool isSpeaking;
  final bool isMuted;
  final bool isLocked;
  final bool isHost;
  final bool isTopGifter;
  final int level;
  final int coinsReceived;
  final VoidCallback onTap;

  const VoicePartySeatWidget({
    super.key,
    required this.seatIndex,
    this.userName,
    this.avatarUrl,
    this.frameSvgUrl,
    this.isSpeaking = false,
    this.isMuted = false,
    this.isLocked = false,
    this.isHost = false,
    this.isTopGifter = false,
    this.level = 1,
    this.coinsReceived = 0,
    required this.onTap,
  });

  @override
  State<VoicePartySeatWidget> createState() => _VoicePartySeatWidgetState();
}

class _VoicePartySeatWidgetState extends State<VoicePartySeatWidget>
    with SingleTickerProviderStateMixin {
  late AnimationController _pulseController;
  late Animation<double> _pulseAnimation;

  @override
  void initState() {
    super.initState();
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    );
    _pulseAnimation = Tween<double>(begin: 1.0, end: 1.14).animate(
      CurvedAnimation(parent: _pulseController, curve: Curves.easeInOut),
    );

    if (widget.isSpeaking) {
      _pulseController.repeat(reverse: true);
    }
  }

  @override
  void didUpdateWidget(VoicePartySeatWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.isSpeaking && !_pulseController.isAnimating) {
      _pulseController.repeat(reverse: true);
    } else if (!widget.isSpeaking && _pulseController.isAnimating) {
      _pulseController.stop();
      _pulseController.reset();
    }
  }

  @override
  void dispose() {
    _pulseController.dispose();
    super.dispose();
  }

  List<Color> _occupiedRingColors() {
    if (widget.isHost) {
      return const [Color(0xFFFFD700), Color(0xFFFF8C00), Color(0xFFFFE57F), Color(0xFFD97706)];
    }
    switch (widget.seatIndex % 3) {
      case 0:
        return const [Color(0xFFFF6B00), Color(0xFFFFD54F), Color(0xFF38BDF8), Color(0xFF0EA5E9)]; // Fire & Ice
      case 1:
        return const [Color(0xFFEC4899), Color(0xFFA855F7), Color(0xFFF472B6), Color(0xFF8B5CF6)]; // Royal Pink/Purple
      default:
        return const [Color(0xFF00E5FF), Color(0xFF6366F1), Color(0xFFA855F7), Color(0xFF06B6D4)]; // Neon Cyan
    }
  }

  @override
  Widget build(BuildContext context) {
    final hasUser = (widget.userName != null && widget.userName!.isNotEmpty) ||
        (widget.avatarUrl != null && widget.avatarUrl!.isNotEmpty);
    final cleanFrame = widget.frameSvgUrl != null && widget.frameSvgUrl!.isNotEmpty
        ? CachedImageLoader.normalize(widget.frameSvgUrl!)
        : null;

    return GestureDetector(
      onTap: widget.onTap,
      behavior: HitTestBehavior.opaque,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 4),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              width: 68,
              height: 68,
              child: Stack(
                alignment: Alignment.center,
                clipBehavior: Clip.none,
                children: [
                  // Speaking Glowing Pulse Halo
                  if (hasUser && widget.isSpeaking)
                    AnimatedBuilder(
                      animation: _pulseAnimation,
                      builder: (context, child) {
                        return Transform.scale(
                          scale: _pulseAnimation.value,
                          child: Container(
                            width: 62,
                            height: 62,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: const Color(0xFF10B981).withValues(alpha: 0.85),
                                width: 2.2,
                              ),
                              boxShadow: [
                                BoxShadow(
                                  color: const Color(0xFF10B981).withValues(alpha: 0.45),
                                  blurRadius: 14,
                                  spreadRadius: 2,
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),

                  if (hasUser) ...[
                    // Ornate Gradient Ring behind Avatar
                    Container(
                      width: 60,
                      height: 60,
                      padding: const EdgeInsets.all(3),
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: SweepGradient(colors: _occupiedRingColors()),
                        boxShadow: [
                          BoxShadow(
                            color: _occupiedRingColors().first.withValues(alpha: 0.45),
                            blurRadius: 10,
                            spreadRadius: 1,
                          ),
                        ],
                      ),
                      child: Container(
                        padding: const EdgeInsets.all(1.5),
                        decoration: const BoxDecoration(
                          shape: BoxShape.circle,
                          color: Color(0xFF120C1E),
                        ),
                        child: ClipOval(
                          child: (widget.avatarUrl != null && widget.avatarUrl!.isNotEmpty)
                              ? CachedImageLoader(
                                  imageUrl: widget.avatarUrl!,
                                  fit: BoxFit.cover,
                                )
                              : Center(
                                  child: Text(
                                    widget.userName?.isNotEmpty == true
                                        ? widget.userName![0].toUpperCase()
                                        : 'U',
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 20,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ),
                        ),
                      ),
                    ),

                    // Custom Avatar Frame Overlay (supports SVIP animated MP4/WebM, GIF, PNG, WebP & SVG — identical to Profile!)
                    if (cleanFrame != null && cleanFrame.isNotEmpty)
                      Positioned(
                        left: -10,
                        right: -10,
                        top: -10,
                        bottom: -10,
                        child: IgnorePointer(
                          child: (cleanFrame.toLowerCase().contains('.mp4') ||
                                  cleanFrame.toLowerCase().contains('.webm') ||
                                  cleanFrame.toLowerCase().contains('.mov') ||
                                  cleanFrame.toLowerCase().contains('.m4v'))
                              ? Center(
                                  child: buildAnimatedVideoFrameOverlay(
                                    cleanFrame,
                                    size: 86,
                                    scale: 1.15,
                                  ),
                                )
                              : (cleanFrame.toLowerCase().contains('.svg')
                                  ? SvgPicture.network(
                                      cleanFrame,
                                      fit: BoxFit.contain,
                                      placeholderBuilder: (_) => const SizedBox.shrink(),
                                    )
                                  : Image.network(
                                      cleanFrame,
                                      fit: BoxFit.contain,
                                      errorBuilder: (_, _, _) => const SizedBox.shrink(),
                                    )),
                        ),
                      ),

                    // Host / Top Gifter Medal Badge at top
                    if (widget.isHost || widget.isTopGifter)
                      Positioned(
                        top: -4,
                        child: Container(
                          width: 20,
                          height: 20,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            gradient: const LinearGradient(
                              colors: [Color(0xFFFFE066), Color(0xFFF59E0B)],
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                            ),
                            border: Border.all(color: Colors.white, width: 1.2),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.amber.withValues(alpha: 0.6),
                                blurRadius: 6,
                              ),
                            ],
                          ),
                          child: Icon(
                            widget.isHost ? Icons.workspace_premium_rounded : Icons.emoji_events_rounded,
                            color: Colors.white,
                            size: 12,
                          ),
                        ),
                      ),

                    // Green / Red Mic Indicator Badge at bottom-right
                    Positioned(
                      bottom: 2,
                      right: 2,
                      child: Container(
                        width: 20,
                        height: 20,
                        decoration: BoxDecoration(
                          color: widget.isMuted ? const Color(0xFFEF4444) : const Color(0xFF10B981),
                          shape: BoxShape.circle,
                          border: Border.all(color: const Color(0xFF120C1E), width: 1.8),
                        ),
                        child: Icon(
                          widget.isMuted ? Icons.mic_off_rounded : Icons.mic_rounded,
                          color: Colors.white,
                          size: 11,
                        ),
                      ),
                    ),
                  ] else ...[
                    // Empty Seat: Golden Braided Ring + Dark Center + Orange Chair Icon
                    Container(
                      width: 60,
                      height: 60,
                      padding: const EdgeInsets.all(4),
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: const SweepGradient(
                          colors: [
                            Color(0xFFFFE57F),
                            Color(0xFFB47B2B),
                            Color(0xFFFFF3C4),
                            Color(0xFF9A641E),
                            Color(0xFFFFE57F),
                            Color(0xFFB47B2B),
                            Color(0xFFFFE57F),
                          ],
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: const Color(0xFFF59E0B).withValues(alpha: 0.28),
                            blurRadius: 8,
                          ),
                        ],
                      ),
                      child: Container(
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: const Color(0xFF0A0A0F),
                          border: Border.all(
                            color: const Color(0xFFFFD54F).withValues(alpha: 0.35),
                            width: 1,
                          ),
                        ),
                        child: Center(
                          child: Icon(
                            widget.isLocked ? Icons.lock_rounded : Icons.event_seat_rounded,
                            color: widget.isLocked ? AppColors.gemYellow : const Color(0xFFFF9800),
                            size: 26,
                          ),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 4),

            // Username or Seat Number (3, 4, 5...)
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 74),
              child: Text(
                hasUser ? (widget.userName ?? 'User') : '${widget.seatIndex}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: hasUser ? Colors.white : Colors.white70,
                  fontSize: 11.5,
                  fontWeight: hasUser ? FontWeight.w600 : FontWeight.w500,
                  shadows: const [
                    Shadow(color: Colors.black87, blurRadius: 4),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
