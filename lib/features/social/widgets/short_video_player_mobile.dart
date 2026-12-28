import 'package:flutter/material.dart';
import 'package:webview_flutter/webview_flutter.dart';

/// Mobile (Android/iOS) inline HTML5 video player using already-bundled webview_flutter.
/// Auto-plays with sound enabled automatically.
Widget buildShortVideoPlayer(String videoUrl) {
  return _MobileShortVideoPlayer(videoUrl: videoUrl);
}

class _MobileShortVideoPlayer extends StatefulWidget {
  final String videoUrl;
  const _MobileShortVideoPlayer({required this.videoUrl});

  @override
  State<_MobileShortVideoPlayer> createState() => _MobileShortVideoPlayerState();
}

class _MobileShortVideoPlayerState extends State<_MobileShortVideoPlayer> {
  late final WebViewController _controller;

  @override
  void initState() {
    super.initState();
    final safeUrl = widget.videoUrl.replaceAll('"', '&quot;');
    final html = '''
<!DOCTYPE html>
<html>
<head>
<meta name="viewport" content="width=device-width, initial-scale=1.0, maximum-scale=1.0">
<style>
  html, body { margin: 0; padding: 0; width: 100%; height: 100%; background: #000; overflow: hidden; display: flex; align-items: center; justify-content: center; }
  video { width: 100%; height: 100%; object-fit: cover; background: #000; }
</style>
</head>
<body>
  <video id="v" src="$safeUrl" autoplay loop playsinline webkit-playsinline preload="auto"></video>
  <script>
    const v = document.getElementById('v');
    function go() {
      v.muted = false;
      v.volume = 1.0;
      const p = v.play();
      if (p && p.catch) {
        p.catch(() => {
          v.muted = true;
          v.play().catch(() => {});
          const unlock = () => {
            v.muted = false;
            v.volume = 1.0;
            v.play().catch(() => {});
            document.removeEventListener('touchstart', unlock);
            document.removeEventListener('click', unlock);
          };
          document.addEventListener('touchstart', unlock, { once: true });
          document.addEventListener('click', unlock, { once: true });
        });
      }
    }
    v.addEventListener('canplay', go);
    window.addEventListener('load', go);
    v.addEventListener('click', () => {
      if (v.muted) { v.muted = false; v.volume = 1.0; }
      if (v.paused) go(); else v.pause();
    });
    setTimeout(go, 150);
  </script>
</body>
</html>
''';
    _controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(Colors.black)
      ..loadHtmlString(html);
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      color: Colors.black,
      child: WebViewWidget(controller: _controller),
    );
  }
}
