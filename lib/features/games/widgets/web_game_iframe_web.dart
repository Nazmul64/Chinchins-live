// ignore_for_file: avoid_web_libraries_in_flutter, deprecated_member_use
import 'dart:html' as html;
import 'dart:ui_web' as ui_web;
import 'package:flutter/material.dart';

int _iframeCounter = 0;

/// Renders the game directly INSIDE the Flutter Web screen via an embedded HTML iframe
/// (never opens a new browser tab or leaves the app).
Widget buildWebGameIframe(String url) {
  final viewType = 'chinchins-game-iframe-${_iframeCounter++}-${url.hashCode}';
  ui_web.platformViewRegistry.registerViewFactory(viewType, (int viewId) {
    final iframe = html.IFrameElement()
      ..src = url
      ..style.border = 'none'
      ..style.width = '100%'
      ..style.height = '100%'
      ..allow = 'autoplay; fullscreen; microphone; camera'
      ..allowFullscreen = true;
    return iframe;
  });

  return HtmlElementView(viewType: viewType);
}
