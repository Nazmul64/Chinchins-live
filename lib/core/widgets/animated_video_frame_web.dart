// ignore_for_file: avoid_web_libraries_in_flutter, deprecated_member_use
import 'dart:html' as html;
import 'dart:ui_web' as ui_web;
import 'package:flutter/material.dart';

int _avatarVideoFrameCounter = 0;

/// Renders a transparent-effect animated MP4 avatar frame on Flutter Web
/// using CSS mix-blend-mode: screen (pure black background becomes 100% transparent,
/// letting the glowing flames/crown animate seamlessly around the circular avatar).
Widget buildAnimatedVideoFrameOverlay(String videoUrl, {double size = 76, double scale = 1.45}) {
  final isTransparentWebm = videoUrl.toLowerCase().contains('.webm');
  final blendMode = isTransparentWebm ? 'normal' : 'screen';
  final viewType = 'chinchins-avatar-frame-${_avatarVideoFrameCounter++}-${videoUrl.hashCode}';
  ui_web.platformViewRegistry.registerViewFactory(viewType, (int viewId) {
    final wrapper = html.DivElement()
      ..style.width = '100%'
      ..style.height = '100%'
      ..style.pointerEvents = 'none'
      ..style.overflow = 'visible'
      ..style.display = 'flex'
      ..style.alignItems = 'center'
      ..style.justifyContent = 'center'
      ..style.background = 'transparent'
      ..style.mixBlendMode = blendMode;

    final video = html.VideoElement()
      ..src = videoUrl
      ..autoplay = true
      ..loop = true
      ..muted = true
      ..controls = false
      ..setAttribute('playsinline', 'true')
      ..setAttribute('webkit-playsinline', 'true')
      ..style.width = '100%'
      ..style.height = '100%'
      ..style.objectFit = 'cover'
      ..style.transform = 'scale($scale)'
      ..style.pointerEvents = 'none'
      ..style.mixBlendMode = blendMode
      ..style.background = 'transparent';

    video.onCanPlay.listen((_) {
      try {
        video.play();
      } catch (_) {}
    });

    wrapper.append(video);
    return wrapper;
  });

  return IgnorePointer(
    child: SizedBox(
      width: size,
      height: size,
      child: HtmlElementView(viewType: viewType),
    ),
  );
}
