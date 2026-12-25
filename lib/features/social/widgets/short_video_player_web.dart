// ignore_for_file: avoid_web_libraries_in_flutter, deprecated_member_use
import 'dart:html' as html;
import 'dart:ui_web' as ui_web;
import 'package:flutter/material.dart';

/// Steady TikTok-style Autoplay HTML5 <video> player for Flutter Web Reels/Shorts.
/// Uses StatefulWidget so parent rebuilds NEVER reset or pause playback.
Widget buildShortVideoPlayer(String videoUrl) {
  return _SteadyWebShortVideo(
    key: ValueKey('short_vid_${videoUrl.hashCode}'),
    videoUrl: videoUrl,
  );
}

class _SteadyWebShortVideo extends StatefulWidget {
  final String videoUrl;
  const _SteadyWebShortVideo({super.key, required this.videoUrl});

  @override
  State<_SteadyWebShortVideo> createState() => _SteadyWebShortVideoState();
}

class _SteadyWebShortVideoState extends State<_SteadyWebShortVideo> {
  static int _counter = 0;
  late String _viewType;

  @override
  void initState() {
    super.initState();
    _register();
  }

  @override
  void didUpdateWidget(covariant _SteadyWebShortVideo oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.videoUrl != widget.videoUrl) {
      _register();
    }
  }

  void _register() {
    _viewType = 'chinchins-short-video-${_counter++}-${widget.videoUrl.hashCode}';
    ui_web.platformViewRegistry.registerViewFactory(_viewType, (int viewId) {
      final video = html.VideoElement()
        ..src = widget.videoUrl
        ..autoplay = true
        ..loop = true
        ..controls = false
        ..muted = true
        ..preload = 'auto'
        ..setAttribute('autoplay', '')
        ..setAttribute('muted', '')
        ..setAttribute('loop', '')
        ..setAttribute('playsinline', '')
        ..setAttribute('webkit-playsinline', '')
        ..style.width = '100%'
        ..style.height = '100%'
        ..style.objectFit = 'cover'
        ..style.backgroundColor = '#000000'
        ..style.cursor = 'pointer';

      void tryPlay() {
        try {
          video.play();
        } catch (_) {}
      }

      video.onLoadedData.listen((_) => tryPlay());
      video.onCanPlay.listen((_) => tryPlay());
      video.onClick.listen((_) {
        video.muted = !video.muted;
        if (video.paused) tryPlay();
      });
      Future.delayed(const Duration(milliseconds: 120), tryPlay);

      return video;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      color: Colors.black,
      child: HtmlElementView(viewType: _viewType),
    );
  }
}
