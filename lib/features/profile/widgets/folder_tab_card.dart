import 'package:flutter/material.dart';
import '../../../core/widgets/cached_image_loader.dart';
import '../../../core/widgets/gift_player_bridge.dart';
import '../../../core/widgets/animated_video_frame_mobile.dart'
    if (dart.library.html) '../../../core/widgets/animated_video_frame_web.dart';

/// Custom Clipper that draws the exact luxury Folder-Tab Card shape from reference screenshots:
/// Raised rounded left header tab sloping smoothly down to a notched right shelf for the 3D icon!
class FolderTabCardClipper extends CustomClipper<Path> {
  final double tabHeight;
  final double tabWidthRatio;
  final double radius;

  const FolderTabCardClipper({
    this.tabHeight = 36,
    this.tabWidthRatio = 0.56,
    this.radius = 20,
  });

  @override
  Path getClip(Size size) {
    final w = size.width;
    final h = size.height;
    final r = radius;
    final th = tabHeight;
    final tabEnd = w * tabWidthRatio;
    final slopeWidth = 28.0;

    final path = Path();
    // Start top-left rounded corner
    path.moveTo(0, r);
    path.quadraticBezierTo(0, 0, r, 0);

    // Top edge of left folder tab
    path.lineTo(tabEnd - r * 0.6, 0);
    // Smooth curve sloping down from tab to right shelf
    path.quadraticBezierTo(tabEnd + 4, 0, tabEnd + slopeWidth * 0.45, th * 0.52);
    path.quadraticBezierTo(tabEnd + slopeWidth * 0.85, th, tabEnd + slopeWidth + 10, th);

    // Right shelf top edge
    path.lineTo(w - r, th);
    path.quadraticBezierTo(w, th, w, th + r);

    // Right edge & bottom-right corner
    path.lineTo(w, h - r);
    path.quadraticBezierTo(w, h, w - r, h);

    // Bottom edge & bottom-left corner
    path.lineTo(r, h);
    path.quadraticBezierTo(0, h, 0, h - r);

    path.close();
    return path;
  }

  @override
  bool shouldReclip(covariant FolderTabCardClipper oldClipper) {
    return oldClipper.tabHeight != tabHeight ||
        oldClipper.tabWidthRatio != tabWidthRatio ||
        oldClipper.radius != radius;
  }
}

/// Reusable Luxury Folder-Tab Showcase Card matching the exact Gifts Received & Gallery shape.
/// Supports Admin-uploaded background image AND Admin-uploaded floating top-right 3D icon!
class FolderTabShowcaseCard extends StatelessWidget {
  final Widget headerTitle;
  final Widget child;
  final List<Color> gradientColors;
  final Color innerTrayColor;
  final String? bgImageUrl;
  final String? topRightIconUrl;
  final Widget fallbackTopRightIcon;
  final VoidCallback? onHeaderTap;

  const FolderTabShowcaseCard({
    super.key,
    required this.headerTitle,
    required this.child,
    required this.gradientColors,
    required this.innerTrayColor,
    this.bgImageUrl,
    this.topRightIconUrl,
    required this.fallbackTopRightIcon,
    this.onHeaderTap,
  });

  @override
  Widget build(BuildContext context) {
    final hasBg = bgImageUrl != null && bgImageUrl!.isNotEmpty;
    final hasTopIcon = topRightIconUrl != null && topRightIconUrl!.isNotEmpty;

    return Stack(
      clipBehavior: Clip.none,
      children: [
        // Floating Top-Right 3D Decoration Image/Video (Admin Uploadable!)
        // Soft bottom fade + tucked behind the card rim so it blends as ONE unified graphic!
        Positioned(
          top: 4,
          right: 12,
          child: IgnorePointer(
            child: ShaderMask(
              shaderCallback: (Rect bounds) {
                return const LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Colors.white,
                    Colors.white,
                    Color(0xD8FFFFFF),
                    Colors.transparent,
                  ],
                  stops: [0.0, 0.52, 0.78, 1.0],
                ).createShader(bounds);
              },
              blendMode: BlendMode.dstIn,
              child: SizedBox(
                width: 112,
                height: 88,
                child: hasTopIcon
                    ? _buildTopIconMedia(topRightIconUrl!)
                    : Align(
                        alignment: Alignment.topCenter,
                        child: Transform.scale(
                          scale: 1.45,
                          child: fallbackTopRightIcon,
                        ),
                      ),
              ),
            ),
          ),
        ),

        // Main Folder-Tab Shaped Outer Shell (sits in front so bottom half of 3D icon tucks behind it!)
        Padding(
          padding: const EdgeInsets.only(top: 12),
          child: ClipPath(
            clipper: const FolderTabCardClipper(
              tabHeight: 34,
              tabWidthRatio: 0.56,
              radius: 20,
            ),
            child: Container(
              width: double.infinity,
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: gradientColors,
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
              ),
              child: Stack(
                children: [
                  if (hasBg)
                    Positioned.fill(
                      child: CachedImageLoader(
                        imageUrl: bgImageUrl!,
                        fit: BoxFit.cover,
                      ),
                    ),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Folder Tab Header Row
                      GestureDetector(
                        onTap: onHeaderTap,
                        behavior: HitTestBehavior.opaque,
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(16, 10, 128, 8),
                          child: headerTitle,
                        ),
                      ),

                      // Rounded Inner Content Tray (transparent when custom bg image is uploaded; colored fallback when no bg image)
                      Container(
                        width: double.infinity,
                        margin: const EdgeInsets.fromLTRB(10, 2, 10, 10),
                        padding: const EdgeInsets.all(10),
                        decoration: hasBg
                            ? null
                            : BoxDecoration(
                                color: innerTrayColor,
                                borderRadius: BorderRadius.circular(16),
                                border: Border.all(
                                  color: Colors.white.withValues(alpha: 0.08),
                                  width: 0.8,
                                ),
                              ),
                        child: child,
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildTopIconMedia(String url) {
    final clean = CachedImageLoader.normalize(url);
    final lower = clean.toLowerCase();
    final isVid = lower.endsWith('.mp4') ||
        lower.endsWith('.webm') ||
        lower.endsWith('.mov') ||
        lower.endsWith('.m4v');
    if (isVid) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(14),
        child: buildAnimatedVideoFrameOverlay(clean, size: 96, scale: 1.06),
      );
    }
    if (isGiftPlayerFormat(clean)) {
      return buildGiftPlayerAssetView(clean, width: 112, height: 88, loops: 0);
    }
    return CachedImageLoader(
      imageUrl: clean,
      width: 112,
      height: 88,
      fit: BoxFit.contain,
    );
  }
}
