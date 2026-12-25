import 'package:flutter/material.dart';
import 'package:webview_flutter/webview_flutter.dart';

/// Mobile (Android/iOS) animated MP4/WebM avatar frame overlay.
Widget buildAnimatedVideoFrameOverlay(String videoUrl, {double size = 76, double scale = 1.45}) {
  return _MobileVideoFrameOverlay(videoUrl: videoUrl, size: size, scale: scale);
}

class _MobileVideoFrameOverlay extends StatefulWidget {
  final String videoUrl;
  final double size;
  final double scale;
  const _MobileVideoFrameOverlay({required this.videoUrl, required this.size, required this.scale});

  @override
  State<_MobileVideoFrameOverlay> createState() => _MobileVideoFrameOverlayState();
}

class _MobileVideoFrameOverlayState extends State<_MobileVideoFrameOverlay> {
  late final WebViewController _controller;

  @override
  void initState() {
    super.initState();
    final safeUrl = widget.videoUrl.replaceAll('"', '&quot;');
    final blendMode = widget.videoUrl.toLowerCase().contains('.webm') ? 'normal' : 'screen';
    final html = '''
<!DOCTYPE html>
<html>
<head>
<meta name="viewport" content="width=device-width, initial-scale=1.0">
<style>
  html, body { margin: 0; padding: 0; width: 100%; height: 100%; background: transparent; overflow: hidden; display: flex; align-items: center; justify-content: center; }
  video { width: 100%; height: 100%; object-fit: cover; transform: scale(${widget.scale}); mix-blend-mode: $blendMode; background: transparent; pointer-events: none; }
</style>
</head>
<body>
  <video src="$safeUrl" autoplay loop muted playsinline webkit-playsinline></video>
</body>
</html>
''';
    _controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(Colors.transparent)
      ..loadHtmlString(html);
  }

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: SizedBox(
        width: widget.size,
        height: widget.size,
        child: WebViewWidget(controller: _controller),
      ),
    );
  }
}
