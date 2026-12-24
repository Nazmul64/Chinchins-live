// ignore_for_file: avoid_web_libraries_in_flutter, deprecated_member_use
import 'dart:html' as html;
import 'dart:ui_web' as ui_web;
import 'package:flutter/material.dart';

int _shortVideoCounter = 0;

/// Native HTML5 <video> player for Flutter Web Shorts (TikTok-style autoplay, loop, controls).
Widget buildShortVideoPlayer(String videoUrl) {
  final viewType = 'chinchins-short-video-${_shortVideoCounter++}-${videoUrl.hashCode}';
  ui_web.platformViewRegistry.registerViewFactory(viewType, (int viewId) {
    final video = html.VideoElement()
      ..src = videoUrl
      ..autoplay = true
      ..loop = true
      ..controls = true
      ..muted = true
      ..setAttribute('playsinline', 'true')
      ..setAttribute('webkit-playsinline', 'true')
      ..style.width = '100%'
      ..style.height = '100%'
      ..style.objectFit = 'contain'
      ..style.backgroundColor = '#000000';

    // Attempt immediate playback (muted autoplay is always permitted by Chrome)
    video.onCanPlay.listen((_) {
      try {
        video.play();
      } catch (_) {}
    });

    return video;
  });

  return Container(
    color: Colors.black,
    child: HtmlElementView(viewType: viewType),
  );
}
