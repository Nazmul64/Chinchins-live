import 'dart:convert';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:webview_flutter/webview_flutter.dart';
import '../services/game_session_api_service.dart';

/// Native Embedded WebView Player for all 32 Chinchins Live HTML/CSS/JS Games.
/// Never redirects to Chrome or an external browser.
/// Supports both full-screen Game Center mode and compact Live Room overlay mode.
class EmbeddedGameWebViewScreen extends StatefulWidget {
  final String gameName;
  final String gameUrl;
  final String? sessionUid;
  final String? liveRoomId;
  final bool freePlay;
  final bool isHost;
  final bool isLiveOverlay;
  final int xpAwarded;
  final VoidCallback? onCloseOverlay;

  const EmbeddedGameWebViewScreen({
    super.key,
    required this.gameName,
    required this.gameUrl,
    this.sessionUid,
    this.liveRoomId,
    this.freePlay = true,
    this.isHost = false,
    this.isLiveOverlay = false,
    this.xpAwarded = 0,
    this.onCloseOverlay,
  });

  @override
  State<EmbeddedGameWebViewScreen> createState() => _EmbeddedGameWebViewScreenState();
}

class _EmbeddedGameWebViewScreenState extends State<EmbeddedGameWebViewScreen> {
  WebViewController? _controller;
  double _progress = 0.0;
  bool _hasError = false;
  String _errorMessage = '';
  bool _expanded = false;

  @override
  void initState() {
    super.initState();
    if (kIsWeb) {
      // On Chrome Web preview, webview_flutter is mobile-only — open game cleanly in-browser
      WidgetsBinding.instance.addPostFrameCallback((_) => _launchForWebPreview());
      return;
    }

    final allowedHost = Uri.tryParse(widget.gameUrl)?.host ?? '';

    _controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(const Color(0xFF0B0914))
      ..addJavaScriptChannel(
        'ChinchinsGameBridge',
        onMessageReceived: (JavaScriptMessage msg) {
          _handleJsMessage(msg.message);
        },
      )
      ..setNavigationDelegate(
        NavigationDelegate(
          onProgress: (int p) {
            if (mounted) setState(() => _progress = p / 100.0);
          },
          onPageStarted: (_) {
            if (mounted) setState(() => _hasError = false);
          },
          onWebResourceError: (WebResourceError error) {
            if (error.isForMainFrame == true && mounted) {
              setState(() {
                _hasError = true;
                _errorMessage = error.description;
              });
            }
          },
          onNavigationRequest: (NavigationRequest request) {
            final uri = Uri.tryParse(request.url);
            if (uri == null) return NavigationDecision.prevent;
            // Prevent unauthorized external domain redirects
            if (allowedHost.isNotEmpty && uri.host.isNotEmpty && uri.host != allowedHost) {
              return NavigationDecision.prevent;
            }
            return NavigationDecision.navigate;
          },
        ),
      )
      ..loadRequest(Uri.parse(widget.gameUrl));
  }

  Future<void> _launchForWebPreview() async {
    final uri = Uri.tryParse(widget.gameUrl);
    if (uri != null) {
      await launchUrl(uri, webOnlyWindowName: '_blank');
    }
  }

  Future<void> _handleJsMessage(String raw) async {
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return;
      final type = decoded['type']?.toString();
      if (widget.sessionUid != null && type == 'state_update' && decoded['state'] is Map) {
        await GameSessionApiService.pushSessionState(
          widget.sessionUid!,
          Map<String, dynamic>.from(decoded['state']),
        );
      } else if (widget.sessionUid != null && type == 'game_complete') {
        await GameSessionApiService.completeSession(
          widget.sessionUid!,
          summary: decoded['summary']?.toString() ?? 'Round finished!',
        );
      } else if (type == 'close_game') {
        _closeGame();
      }
    } catch (_) {}
  }

  Future<void> _closeGame() async {
    if (widget.sessionUid != null) {
      await GameSessionApiService.leaveSession(widget.sessionUid!);
    }
    if (widget.onCloseOverlay != null) {
      widget.onCloseOverlay!();
    } else if (mounted) {
      Navigator.of(context).pop();
    }
  }

  Widget _buildWebViewBody() {
    if (kIsWeb || _controller == null) {
      return Container(
        color: const Color(0xFF0B0914),
        alignment: Alignment.center,
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.sports_esports_rounded, color: Color(0xFFE91E63), size: 54),
            const SizedBox(height: 14),
            Text(
              widget.gameName,
              style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            const Text(
              'Android/iOS-এ এটি সরাসরি Embedded WebView-তে চলে।\nChrome Web প্রিভিউতে গেমটি খেলতে নিচের বাটনে চাপুন:',
              textAlign: TextAlign.center,
              style: TextStyle(color: Colors.white70, fontSize: 13),
            ),
            const SizedBox(height: 18),
            ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFFE91E63),
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 12),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
              ),
              onPressed: _launchForWebPreview,
              icon: const Icon(Icons.play_arrow_rounded),
              label: const Text('Play Game Now', style: TextStyle(fontWeight: FontWeight.bold)),
            ),
          ],
        ),
      );
    }

    return Stack(
      children: [
        WebViewWidget(controller: _controller!),
        if (_progress < 1.0 && !_hasError)
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: LinearProgressIndicator(
              value: _progress > 0 ? _progress : null,
              color: const Color(0xFFE91E63),
              backgroundColor: Colors.white10,
              minHeight: 3,
            ),
          ),
        if (_hasError)
          Container(
            color: const Color(0xFF0B0914),
            alignment: Alignment.center,
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.wifi_off_rounded, color: Colors.pinkAccent, size: 48),
                const SizedBox(height: 12),
                const Text(
                  'Unable to load game right now',
                  style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 16),
                ),
                const SizedBox(height: 6),
                Text(
                  _errorMessage,
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Colors.white54, fontSize: 12),
                ),
                const SizedBox(height: 16),
                ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFFE91E63), foregroundColor: Colors.white),
                  onPressed: () {
                    setState(() => _hasError = false);
                    _controller?.reload();
                  },
                  icon: const Icon(Icons.refresh_rounded, size: 18),
                  label: const Text('Retry'),
                ),
              ],
            ),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    // Compact / Expandable Live Room Overlay Mode (keeps LiveKit/Agora audio & video alive!)
    if (widget.isLiveOverlay) {
      final height = MediaQuery.of(context).size.height * (_expanded ? 0.80 : 0.56);
      return Container(
        height: height,
        decoration: const BoxDecoration(
          color: Color(0xFF0B0914),
          borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
          border: Border(top: BorderSide(color: Color(0xFF9C27B0), width: 1.5)),
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: const BoxDecoration(
                gradient: LinearGradient(colors: [Color(0xFF1F1538), Color(0xFF120C22)]),
              ),
              child: Row(
                children: [
                  const Icon(Icons.sports_esports_rounded, color: Colors.amberAccent, size: 18),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      widget.gameName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 13),
                    ),
                  ),
                  if (widget.freePlay)
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                      margin: const EdgeInsets.only(right: 6),
                      decoration: BoxDecoration(
                        color: Colors.green.withValues(alpha: 0.25),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: Colors.greenAccent, width: 0.8),
                      ),
                      child: const Text('FREE PLAY', style: TextStyle(color: Colors.greenAccent, fontSize: 9, fontWeight: FontWeight.bold)),
                    ),
                  IconButton(
                    icon: Icon(_expanded ? Icons.compress_rounded : Icons.expand_rounded, color: Colors.white70, size: 18),
                    visualDensity: VisualDensity.compact,
                    onPressed: () => setState(() => _expanded = !_expanded),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close_rounded, color: Colors.white, size: 20),
                    visualDensity: VisualDensity.compact,
                    onPressed: _closeGame,
                  ),
                ],
              ),
            ),
            Expanded(child: _buildWebViewBody()),
          ],
        ),
      );
    }

    // Full-Screen Native Game Center Mode
    return Scaffold(
      backgroundColor: const Color(0xFF0B0914),
      appBar: AppBar(
        backgroundColor: const Color(0xFF120D24),
        foregroundColor: Colors.white,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 18),
          onPressed: _closeGame,
        ),
        title: Row(
          children: [
            Expanded(
              child: Text(
                widget.gameName,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
              ),
            ),
            if (widget.freePlay)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: Colors.green.withValues(alpha: 0.22),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: Colors.greenAccent, width: 0.8),
                ),
                child: Text(
                  widget.xpAwarded > 0 ? '+${widget.xpAwarded} XP' : 'FREE PLAY',
                  style: const TextStyle(color: Colors.greenAccent, fontSize: 10, fontWeight: FontWeight.bold),
                ),
              ),
          ],
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh_rounded, size: 20),
            onPressed: () => kIsWeb ? _launchForWebPreview() : _controller?.reload(),
          ),
        ],
      ),
      body: _buildWebViewBody(),
    );
  }
}
