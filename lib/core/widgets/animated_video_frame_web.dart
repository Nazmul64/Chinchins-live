// ignore_for_file: avoid_web_libraries_in_flutter, deprecated_member_use
import 'dart:html' as html;
import 'dart:ui_web' as ui_web;
import 'package:flutter/material.dart';

/// Renders a steady, non-flickering animated WebM/MP4 avatar frame on Flutter Web.
/// Uses a StatefulWidget that registers the HtmlElementView ONCE per URL/size/scale
/// so parent countdown setState() rebuilds NEVER destroy or restart the video!
Widget buildAnimatedVideoFrameOverlay(String videoUrl, {double size = 76, double scale = 1.45}) {
  return _SteadyWebVideoFrame(
    key: ValueKey('steady_vid_frame_${videoUrl}_${size}_$scale'),
    videoUrl: videoUrl,
    size: size,
    scale: scale,
  );
}

class _SteadyWebVideoFrame extends StatefulWidget {
  final String videoUrl;
  final double size;
  final double scale;

  const _SteadyWebVideoFrame({
    super.key,
    required this.videoUrl,
    required this.size,
    required this.scale,
  });

  @override
  State<_SteadyWebVideoFrame> createState() => _SteadyWebVideoFrameState();
}

class _SteadyWebVideoFrameState extends State<_SteadyWebVideoFrame> {
  static int _counter = 0;
  late String _viewType;

  @override
  void initState() {
    super.initState();
    _registerView();
  }

  @override
  void didUpdateWidget(covariant _SteadyWebVideoFrame oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.videoUrl != widget.videoUrl || oldWidget.scale != widget.scale) {
      _registerView();
    }
  }

  void _registerView() {
    final isTransparentWebm = widget.videoUrl.toLowerCase().contains('.webm');
    final blendMode = isTransparentWebm ? 'normal' : 'screen';
    _viewType = 'chinchins-steady-frame-${_counter++}-${widget.videoUrl.hashCode}';

    ui_web.platformViewRegistry.registerViewFactory(_viewType, (int viewId) {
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
        ..src = widget.videoUrl
        ..autoplay = true
        ..loop = true
        ..muted = true
        ..controls = false
        ..setAttribute('playsinline', 'true')
        ..setAttribute('webkit-playsinline', 'true')
        ..style.width = '100%'
        ..style.height = '100%'
        ..style.objectFit = 'cover'
        ..style.transform = 'scale(${widget.scale})'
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
  }

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: SizedBox(
        width: widget.size,
        height: widget.size,
        child: HtmlElementView(viewType: _viewType),
      ),
    );
  }
}
