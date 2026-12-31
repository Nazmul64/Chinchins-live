import 'package:flutter/material.dart';
import 'package:webview_flutter/webview_flutter.dart';

/// Autoplay, muted, looping transparent HTML5 <video> for the Home Screen
/// draggable floating promo widget on Android/iOS using bundled webview_flutter.
/// Wrapped in IgnorePointer so drag & tap gestures go directly to Flutter's GestureDetector.
Widget buildFloatingPromoVideo(String videoUrl) {
  return _MobileFloatingPromoVideo(
    key: ValueKey('floating_promo_vid_${videoUrl.hashCode}'),
    videoUrl: videoUrl,
  );
}

class _MobileFloatingPromoVideo extends StatefulWidget {
  final String videoUrl;
  const _MobileFloatingPromoVideo({super.key, required this.videoUrl});

  @override
  State<_MobileFloatingPromoVideo> createState() => _MobileFloatingPromoVideoState();
}

class _MobileFloatingPromoVideoState extends State<_MobileFloatingPromoVideo> {
  late final WebViewController _controller;

  @override
  void initState() {
    super.initState();
    _controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(Colors.transparent);
    _loadVideoHtml(widget.videoUrl);
  }

  @override
  void didUpdateWidget(covariant _MobileFloatingPromoVideo oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.videoUrl != widget.videoUrl) {
      _loadVideoHtml(widget.videoUrl);
    }
  }

  void _loadVideoHtml(String url) {
    final safeUrl = url.replaceAll('"', '&quot;');
    final html = '''
<!DOCTYPE html>
<html>
<head>
<meta name="viewport" content="width=device-width, initial-scale=1.0, maximum-scale=1.0">
<style>
  html, body {
    margin: 0;
    padding: 0;
    width: 100%;
    height: 100%;
    background: transparent;
    overflow: hidden;
    display: flex;
    align-items: center;
    justify-content: center;
  }
  video {
    width: 100%;
    height: 100%;
    object-fit: fill;
    border-radius: 16px;
    background: transparent;
    border: none;
    outline: none;
    pointer-events: none;
    user-select: none;
    -webkit-user-select: none;
    -webkit-touch-callout: none;
  }
</style>
</head>
<body oncontextmenu="return false;">
  <video id="v" src="$safeUrl" autoplay loop muted playsinline webkit-playsinline disablepictureinpicture disableremoteplayback controlslist="nodownload nofullscreen noremoteplayback" preload="auto"></video>
  <script>
    const v = document.getElementById('v');
    function go() {
      v.muted = true;
      const p = v.play();
      if (p && p.catch) p.catch(() => {});
    }
    v.addEventListener('canplay', go);
    window.addEventListener('load', go);
    setTimeout(go, 100);
  </script>
</body>
</html>
''';
    _controller.loadHtmlString(html);
  }

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: WebViewWidget(controller: _controller),
    );
  }
}
