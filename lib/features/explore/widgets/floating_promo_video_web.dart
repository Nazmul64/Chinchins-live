// ignore_for_file: avoid_web_libraries_in_flutter, deprecated_member_use
import 'dart:html' as html;
import 'dart:ui_web' as ui_web;
import 'package:flutter/material.dart';

/// Autoplay, muted, looping transparent HTML5 <video> for the Home Screen
/// draggable floating promo widget on Flutter Web.
/// `pointer-events: none` ensures drag & tap gestures go directly to Flutter's GestureDetector.
Widget buildFloatingPromoVideo(String videoUrl) {
  return _WebFloatingPromoVideo(
    key: ValueKey('floating_promo_vid_${videoUrl.hashCode}'),
    videoUrl: videoUrl,
  );
}

class _WebFloatingPromoVideo extends StatefulWidget {
  final String videoUrl;
  const _WebFloatingPromoVideo({super.key, required this.videoUrl});

  @override
  State<_WebFloatingPromoVideo> createState() => _WebFloatingPromoVideoState();
}

class _WebFloatingPromoVideoState extends State<_WebFloatingPromoVideo> {
  static int _counter = 0;
  late String _viewType;
  html.VideoElement? _video;

  @override
  void initState() {
    super.initState();
    _register();
  }

  @override
  void didUpdateWidget(covariant _WebFloatingPromoVideo oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.videoUrl != widget.videoUrl) {
      _disposeVideo();
      _register();
    }
  }

  void _disposeVideo() {
    try {
      _video?.pause();
      _video?.muted = true;
      _video?.src = '';
      _video?.load();
    } catch (_) {}
    _video = null;
  }

  @override
  void dispose() {
    _disposeVideo();
    super.dispose();
  }

  void _register() {
    _viewType = 'chinchins-floating-promo-video-${_counter++}-${widget.videoUrl.hashCode}';
    ui_web.platformViewRegistry.registerViewFactory(_viewType, (int viewId) {
      final video = html.VideoElement()
        ..src = widget.videoUrl
        ..autoplay = true
        ..loop = true
        ..muted = true
        ..controls = false
        ..preload = 'auto'
        ..setAttribute('autoplay', '')
        ..setAttribute('loop', '')
        ..setAttribute('muted', '')
        ..setAttribute('playsinline', '')
        ..setAttribute('webkit-playsinline', '')
        ..setAttribute('disablepictureinpicture', '')
        ..setAttribute('disableremoteplayback', '')
        ..setAttribute('controlslist', 'nodownload nofullscreen noremoteplayback')
        ..setAttribute('draggable', 'false')
        ..style.width = '100%'
        ..style.height = '100%'
        ..style.display = 'block'
        ..style.objectFit = 'fill'
        ..style.borderRadius = '16px'
        ..style.backgroundColor = 'transparent'
        ..style.border = 'none'
        ..style.outline = 'none'
        ..style.pointerEvents = 'none'
        ..style.userSelect = 'none';

      video.onContextMenu.listen((e) => e.preventDefault());

      _video = video;

      void tryPlay() {
        try {
          video.muted = true;
          video.play().catchError((_) {});
        } catch (_) {}
      }

      video.onLoadedData.listen((_) => tryPlay());
      video.onCanPlay.listen((_) => tryPlay());
      Future.delayed(const Duration(milliseconds: 80), tryPlay);

      return video;
    });
  }

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: HtmlElementView(viewType: _viewType),
    );
  }
}
