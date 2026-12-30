import 'package:flutter/material.dart';
import '../services/game_session_api_service.dart';
import '../screens/embedded_game_webview_screen.dart';
import '../../ludo/screens/ludo_lobby_screen.dart';
import '../../carrom/screens/carrom_lobby_screen.dart';

/// Bigo-Style Live Room Game Launcher Bottom Sheet & Compact Embedded Overlay.
/// Keeps LiveKit / Agora audio & video streaming running uninterrupted.
class LiveRoomGameSheet {
  static Future<void> show({
    required BuildContext context,
    required String roomId,
    required bool isHost,
  }) async {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => _LiveRoomGameSheetBody(roomId: roomId, isHost: isHost),
    );
  }
}

class _LiveRoomGameSheetBody extends StatefulWidget {
  final String roomId;
  final bool isHost;
  const _LiveRoomGameSheetBody({required this.roomId, required this.isHost});

  @override
  State<_LiveRoomGameSheetBody> createState() => _LiveRoomGameSheetBodyState();
}

class _LiveRoomGameSheetBodyState extends State<_LiveRoomGameSheetBody> {
  List<Map<String, dynamic>> _games = [];
  Map<String, dynamic>? _activeSession;
  bool _loading = true;
  bool _busy = false;

  // If user launches or joins a game, we render the Embedded WebView right inside this sheet
  // so the host's live audio & video stay completely uninterrupted!
  String? _playingName;
  String? _playingUrl;
  String? _playingSessionUid;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final resp = await GameSessionApiService.fetchLiveRoomGames(widget.roomId);
    List<Map<String, dynamic>> loadedGames = [];
    Map<String, dynamic>? activeSess;
    if (resp != null) {
      if (resp['data'] is List) {
        loadedGames = List<Map<String, dynamic>>.from(resp['data'].map((e) => Map<String, dynamic>.from(e)));
      }
      if (resp['active_session'] is Map) {
        activeSess = Map<String, dynamic>.from(resp['active_session']);
      }
    }
    if (loadedGames.isEmpty) {
      loadedGames = await GameSessionApiService.fetchGames(inLive: true);
    }
    if (!mounted) return;
    setState(() {
      _games = loadedGames;
      _activeSession = activeSess;
      _loading = false;
    });
  }

  Future<void> _hostLaunchGame(Map<String, dynamic> game) async {
    if (_busy) return;
    final slug = (game['slug'] ?? game['game_key'] ?? '').toString().toLowerCase();
    if (slug == 'ludo' || slug == 'ludo-multiplayer') {
      Navigator.pop(context);
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => LudoLobbyScreen(
            liveRoomId: widget.roomId,
            isLiveHost: widget.isHost,
          ),
        ),
      );
      return;
    }
    if (slug == 'carrom' || slug == 'carrom-board') {
      Navigator.pop(context);
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => CarromLobbyScreen(
            contextType: 'video_live',
            contextRoomId: widget.roomId,
            isHost: widget.isHost,
          ),
        ),
      );
      return;
    }
    setState(() => _busy = true);
    final modes = (game['supported_modes'] is List)
        ? List<String>.from(game['supported_modes'].map((e) => e.toString()))
        : <String>['shared_session'];
    final resp = await GameSessionApiService.startLiveRoomSession(
      roomId: widget.roomId,
      gameId: int.tryParse(game['id'].toString()) ?? 0,
      gameplayMode: modes.first,
    );
    if (!mounted) return;
    if (resp != null && resp['status'] == true && resp['data'] is Map) {
      final d = Map<String, dynamic>.from(resp['data']);
      setState(() {
        _playingName = game['name']?.toString() ?? 'Live Game';
        _playingUrl = d['webview_url']?.toString() ?? game['launch_url']?.toString();
        _playingSessionUid = d['session_uid']?.toString();
        _busy = false;
      });
    } else {
      setState(() => _busy = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(resp?['message']?.toString() ?? 'Unable to launch live game')),
      );
    }
  }

  Future<void> _viewerJoinActiveSession() async {
    if (_activeSession == null || _busy) return;
    setState(() => _busy = true);
    final uid = _activeSession!['session_uid']?.toString() ?? '';
    final resp = await GameSessionApiService.joinSession(uid);
    if (!mounted) return;
    if (resp != null && resp['status'] == true && resp['data'] is Map) {
      final d = Map<String, dynamic>.from(resp['data']);
      final g = d['game'] is Map ? Map<String, dynamic>.from(d['game']) : {};
      setState(() {
        _playingName = g['name']?.toString() ?? 'Live Game';
        _playingUrl = d['webview_url']?.toString() ?? g['launch_url']?.toString();
        _playingSessionUid = uid;
        _busy = false;
      });
    } else {
      setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_playingUrl != null && _playingUrl!.isNotEmpty) {
      return EmbeddedGameWebViewScreen(
        gameName: _playingName ?? 'Live Game',
        gameUrl: _playingUrl!,
        sessionUid: _playingSessionUid,
        liveRoomId: widget.roomId,
        freePlay: true,
        isHost: widget.isHost,
        isLiveOverlay: true,
        onCloseOverlay: () {
          setState(() {
            _playingUrl = null;
            _playingSessionUid = null;
          });
          _load();
        },
      );
    }

    return Container(
      height: MediaQuery.of(context).size.height * 0.62,
      decoration: const BoxDecoration(
        color: Color(0xFF130F26),
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      child: Column(
        children: [
          const SizedBox(height: 10),
          Container(width: 44, height: 4, decoration: BoxDecoration(color: Colors.white24, borderRadius: BorderRadius.circular(4))),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 12, 8),
            child: Row(
              children: [
                const Text('🎮 Live Room Games', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 16)),
                const Spacer(),
                IconButton(icon: const Icon(Icons.close_rounded, color: Colors.white70), onPressed: () => Navigator.pop(context)),
              ],
            ),
          ),
          if (_activeSession != null)
            Container(
              margin: const EdgeInsets.fromLTRB(16, 0, 16, 10),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                gradient: const LinearGradient(colors: [Color(0xFF7C3AED), Color(0xFFE91E63)]),
                borderRadius: BorderRadius.circular(16),
              ),
              child: Row(
                children: [
                  const Icon(Icons.sports_esports_rounded, color: Colors.white, size: 28),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Live Game Active: ${_activeSession!['game']?['name'] ?? 'Game'}',
                          style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 13),
                        ),
                        Text(
                          '${_activeSession!['current_participants'] ?? 1}/${_activeSession!['max_participants'] ?? 6} Players • Free Play',
                          style: const TextStyle(color: Colors.white70, fontSize: 11),
                        ),
                      ],
                    ),
                  ),
                  ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.white,
                      foregroundColor: const Color(0xFF7C3AED),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                    ),
                    onPressed: _busy ? null : _viewerJoinActiveSession,
                    child: const Text('Join Game', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
                  ),
                ],
              ),
            ),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator(color: Color(0xFFE91E63)))
                : _games.isEmpty
                    ? const Center(child: Text('No Live Room games enabled by Admin.', style: TextStyle(color: Colors.white54)))
                    : GridView.builder(
                        padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: 3,
                          mainAxisSpacing: 10,
                          crossAxisSpacing: 10,
                          childAspectRatio: 0.80,
                        ),
                        itemCount: _games.length,
                        itemBuilder: (_, i) {
                          final g = _games[i];
                          return InkWell(
                            onTap: () => _hostLaunchGame(g),
                            borderRadius: BorderRadius.circular(14),
                            child: Container(
                              clipBehavior: Clip.antiAlias,
                              decoration: BoxDecoration(
                                color: const Color(0xFF1D1738),
                                borderRadius: BorderRadius.circular(14),
                                border: Border.all(color: Colors.white12),
                              ),
                              child: Column(
                                children: [
                                  Expanded(
                                    child: (g['thumbnail_url']?.toString().isNotEmpty ?? false)
                                        ? Container(
                                            color: const Color(0xFF0F172A),
                                            child: Image.network(g['thumbnail_url'].toString(), width: double.infinity, fit: BoxFit.contain),
                                          )
                                        : Center(child: Text(g['icon_emoji']?.toString() ?? '🎮', style: const TextStyle(fontSize: 30))),
                                  ),
                                  Padding(
                                    padding: const EdgeInsets.all(6),
                                    child: Text(
                                      g['name']?.toString() ?? 'Game',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      textAlign: TextAlign.center,
                                      style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w600),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
          ),
        ],
      ),
    );
  }
}
