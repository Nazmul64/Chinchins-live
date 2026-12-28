// ignore_for_file: avoid_web_libraries_in_flutter, deprecated_member_use
import 'dart:html' as html;
import 'dart:ui_web' as ui_web;
import 'package:flutter/material.dart';

/// Steady TikTok-style Autoplay HTML5 <video> player for Flutter Web Reels/Shorts.
/// Attempts unmuted autoplay with sound automatically; if the browser blocks
/// unmuted autoplay before a user gesture, falls back to muted playback and
/// automatically unmutes on the first interaction anywhere on the page.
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
  html.VideoElement? _video;
  dynamic _unlockListener;

  @override
  void initState() {
    super.initState();
    _register();
  }

  @override
  void didUpdateWidget(covariant _SteadyWebShortVideo oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.videoUrl != widget.videoUrl) {
      _cleanupUnlock();
      _register();
    }
  }

  @override
  void dispose() {
    _cleanupUnlock();
    try {
      _video?.pause();
      _video?.muted = true;
      _video?.src = '';
      _video?.load();
    } catch (_) {}
    _video = null;
    super.dispose();
  }

  void _cleanupUnlock() {
    if (_unlockListener != null) {
      html.document.removeEventListener('pointerdown', _unlockListener);
      _unlockListener = null;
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
        ..muted = false
        ..volume = 1.0
        ..preload = 'auto'
        ..setAttribute('autoplay', '')
        ..setAttribute('loop', '')
        ..setAttribute('playsinline', '')
        ..setAttribute('webkit-playsinline', '')
        ..style.width = '100%'
        ..style.height = '100%'
        ..style.objectFit = 'cover'
        ..style.backgroundColor = '#000000'
        ..style.cursor = 'pointer';

      _video = video;

      Future<void> tryPlayWithSound() async {
        try {
          video.muted = false;
          video.volume = 1.0;
          await video.play();
          _cleanupUnlock();
        } catch (_) {
          // Browser blocked unmuted autoplay before gesture: start muted immediately
          // and auto-unmute on the very first pointerdown anywhere.
          try {
            video.muted = true;
            await video.play();
          } catch (_) {}
          if (_unlockListener == null) {
            _unlockListener = (html.Event _) {
              try {
                video.muted = false;
                video.volume = 1.0;
                if (video.paused) video.play();
              } catch (_) {}
              _cleanupUnlock();
            };
            html.document.addEventListener('pointerdown', _unlockListener);
          }
        }
      }

      video.onLoadedData.listen((_) => tryPlayWithSound());
      video.onCanPlay.listen((_) => tryPlayWithSound());
      video.onClick.listen((_) {
        if (video.muted) {
          video.muted = false;
          video.volume = 1.0;
        }
        if (video.paused) {
          tryPlayWithSound();
        } else {
          video.pause();
        }
      });
      Future.delayed(const Duration(milliseconds: 120), tryPlayWithSound);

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
