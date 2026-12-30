import 'dart:async';
import 'package:flutter/material.dart';
import '../services/live_gaming_api_service.dart';
import '../../games/screens/embedded_game_webview_screen.dart';

/// Unified Live Streaming Gaming Overlay (SRS v1.0).
/// Keeps Agora / LiveKit voice & video running while showing:
/// - Seat & Invitation Lobby (Host can Play OR Moderate Only)
/// - Player Profile Overlay (Avatar, Name, VIP Badge, Speaking Glow, Mic Status)
/// - Existing 10 Games reused directly via EmbeddedGameWebViewScreen
class LiveGamingRoomOverlay extends StatefulWidget {
  final String roomId;
  final bool isHost;
  final Map<String, dynamic> game;
  final Map<String, dynamic>? existingSession;
  final VoidCallback onClose;

  const LiveGamingRoomOverlay({
    super.key,
    required this.roomId,
    required this.isHost,
    required this.game,
    this.existingSession,
    required this.onClose,
  });

  @override
  State<LiveGamingRoomOverlay> createState() => _LiveGamingRoomOverlayState();
}

class _LiveGamingRoomOverlayState extends State<LiveGamingRoomOverlay> {
  Map<String, dynamic>? _session;
  bool _hostIsPlaying = true;
  int _maxPlayers = 4;
  String _selectedMode = 'multiplayer';
  bool _micMuted = false;
  bool _busy = false;
  int _countdown = 0;
  Timer? _pollTimer;

  @override
  void initState() {
    super.initState();
    _session = widget.existingSession;
    final counts = widget.game['supported_player_counts'];
    if (counts is List && counts.isNotEmpty) {
      _maxPlayers = int.tryParse(counts.last.toString()) ?? 4;
    }
    final modes = widget.game['supported_modes'];
    if (modes is List && modes.isNotEmpty) {
      _selectedMode = modes.first.toString();
    }
    if (_session != null) {
      _startPolling();
    }
  }

  @override
  void dispose() {
    _pollTimer?.cancel();
    super.dispose();
  }

  void _startPolling() {
    _pollTimer?.cancel();
    _pollTimer = Timer.periodic(const Duration(seconds: 3), (_) async {
      final sid = int.tryParse(_session?['id']?.toString() ?? '');
      if (sid == null) return;
      final res = await LiveGamingApiService.getSession(sid);
      if (mounted && res != null && res['success'] == true && res['data'] is Map) {
        setState(() => _session = Map<String, dynamic>.from(res['data']));
      }
    });
  }

  Future<void> _createRoomSession() async {
    if (_busy) return;
    setState(() => _busy = true);
    final res = await LiveGamingApiService.createSession(
      liveRoomId: widget.roomId,
      gameId: int.tryParse(widget.game['id']?.toString() ?? ''),
      gameType: (widget.game['slug'] ?? widget.game['game_key'] ?? 'ludo-classic').toString(),
      gameMode: _selectedMode,
      maxPlayers: _maxPlayers,
      hostIsPlaying: _hostIsPlaying,
    );
    if (!mounted) return;
    if (res != null && res['success'] == true && res['data'] is Map) {
      setState(() {
        _session = Map<String, dynamic>.from(res['data']);
        _busy = false;
      });
      _startPolling();
    } else {
      setState(() => _busy = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(res?['message']?.toString() ?? 'Could not create gaming session')),
      );
    }
  }

  Future<void> _joinSeat(int seatNum) async {
    final sid = int.tryParse(_session?['id']?.toString() ?? '');
    if (sid == null || _busy) return;
    setState(() => _busy = true);
    final res = await LiveGamingApiService.joinSession(sid, seatNumber: seatNum);
    if (!mounted) return;
    if (res != null && res['success'] == true && res['data'] is Map) {
      setState(() => _session = Map<String, dynamic>.from(res['data']));
    }
    setState(() => _busy = false);
  }

  Future<void> _promptInvite(int seatNum) async {
    final sid = int.tryParse(_session?['id']?.toString() ?? '');
    if (sid == null) return;
    final ctrl = TextEditingController();
    final uid = await showDialog<int>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF1A1533),
        title: Text('Invite Player to Seat $seatNum', style: const TextStyle(color: Colors.white)),
        content: TextField(
          controller: ctrl,
          keyboardType: TextInputType.number,
          style: const TextStyle(color: Colors.white),
          decoration: const InputDecoration(
            hintText: 'Enter Viewer User ID',
            hintStyle: TextStyle(color: Colors.white54),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, int.tryParse(ctrl.text.trim())),
            child: const Text('Send Invite'),
          ),
        ],
      ),
    );
    if (uid != null && uid > 0) {
      await LiveGamingApiService.invitePlayer(sid, uid, seatNumber: seatNum);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Invitation sent to User #$uid')),
        );
      }
    }
  }

  Future<void> _startMatchWithCountdown() async {
    final sid = int.tryParse(_session?['id']?.toString() ?? '');
    if (sid == null || _busy) return;
    setState(() {
      _busy = true;
      _countdown = 3;
    });
    for (int i = 3; i >= 1; i--) {
      if (!mounted) return;
      setState(() => _countdown = i);
      await Future.delayed(const Duration(milliseconds: 700));
    }
    final res = await LiveGamingApiService.startSession(sid);
    if (!mounted) return;
    setState(() {
      _countdown = 0;
      _busy = false;
      if (res != null && res['success'] == true && res['data'] is Map) {
        _session = Map<String, dynamic>.from(res['data']);
      }
    });
  }

  Future<void> _toggleMyMic() async {
    final sid = int.tryParse(_session?['id']?.toString() ?? '');
    setState(() => _micMuted = !_micMuted);
    if (sid != null) {
      await LiveGamingApiService.toggleMute(sid, isMuted: _micMuted);
    }
  }

  Future<void> _endOrLeave() async {
    final sid = int.tryParse(_session?['id']?.toString() ?? '');
    if (sid != null) {
      if (widget.isHost) {
        await LiveGamingApiService.endSession(sid);
      } else {
        await LiveGamingApiService.leaveSession(sid);
      }
    }
    widget.onClose();
  }

  @override
  Widget build(BuildContext context) {
    final status = _session?['session_status']?.toString() ?? 'setup';
    final players = (_session?['players'] is List)
        ? List<Map<String, dynamic>>.from(_session!['players'].map((e) => Map<String, dynamic>.from(e)))
        : <Map<String, dynamic>>[];

    // ACTIVE PLAYING VIEW: Player Avatar + Voice Overlay + Existing Game WebView!
    if (status == 'playing' && _session?['launch_url'] != null) {
      return Container(
        height: MediaQuery.of(context).size.height * 0.86,
        decoration: const BoxDecoration(
          color: Color(0xFF0E0B1E),
          borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
        ),
        child: Column(
          children: [
            // Top Player Profile & Voice Activity Overlay Bar
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: const BoxDecoration(
                color: Color(0xFF1A1438),
                borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: SizedBox(
                      height: 46,
                      child: ListView.separated(
                        scrollDirection: Axis.horizontal,
                        itemCount: players.length,
                        separatorBuilder: (_, _) => const SizedBox(width: 8),
                        itemBuilder: (_, idx) => _buildPlayerChip(players[idx]),
                      ),
                    ),
                  ),
                  IconButton(
                    icon: Icon(_micMuted ? Icons.mic_off : Icons.mic, color: _micMuted ? Colors.redAccent : Colors.greenAccent),
                    onPressed: _toggleMyMic,
                    tooltip: 'Voice Mic',
                  ),
                  IconButton(
                    icon: const Icon(Icons.close_rounded, color: Colors.white70),
                    onPressed: _endOrLeave,
                    tooltip: widget.isHost ? 'End Game' : 'Leave Game',
                  ),
                ],
              ),
            ),
            // Existing Game Reused Untouched via Embedded WebView!
            Expanded(
              child: EmbeddedGameWebViewScreen(
                gameName: _session?['game_name']?.toString() ?? widget.game['name']?.toString() ?? 'Live Game',
                gameUrl: _session!['launch_url'].toString(),
                sessionUid: _session?['session_uid']?.toString(),
                liveRoomId: widget.roomId,
                freePlay: true,
                isHost: widget.isHost,
                isLiveOverlay: true,
                onCloseOverlay: _endOrLeave,
              ),
            ),
          ],
        ),
      );
    }

    // SETUP / SEAT LOBBY VIEW
    return Container(
      height: MediaQuery.of(context).size.height * 0.68,
      padding: const EdgeInsets.fromLTRB(18, 14, 18, 18),
      decoration: const BoxDecoration(
        color: Color(0xFF130F26),
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.sports_esports_rounded, color: Color(0xFFEC4899)),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  widget.game['name']?.toString() ?? 'Live Game',
                  style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w800),
                ),
              ),
              IconButton(
                icon: const Icon(Icons.close, color: Colors.white70),
                onPressed: widget.onClose,
              ),
            ],
          ),
          const SizedBox(height: 8),
          if (_session == null) ...[
            // Host Setup: Choose Play vs Moderate + Max Players
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              activeThumbColor: const Color(0xFF22C55E),
              title: const Text('Host Participates as Player', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w600)),
              subtitle: const Text('Turn off to moderate while viewers play', style: TextStyle(color: Colors.white54, fontSize: 12)),
              value: _hostIsPlaying,
              onChanged: (v) => setState(() => _hostIsPlaying = v),
            ),
            const SizedBox(height: 10),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFFEC4899),
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                ),
                onPressed: _busy ? null : _createRoomSession,
                icon: const Icon(Icons.meeting_room_rounded, color: Colors.white),
                label: Text(_busy ? 'Creating Room...' : 'Open Live Game Seats', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800)),
              ),
            ),
          ] else ...[
            Text(
              'Player Seats (${players.length}/${_session!['max_players']}) • RTC: ${_session!['rtc_provider'].toString().toUpperCase()}',
              style: const TextStyle(color: Colors.white70, fontSize: 13, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 12),
            Expanded(
              child: GridView.builder(
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 2,
                  mainAxisSpacing: 10,
                  crossAxisSpacing: 10,
                  childAspectRatio: 2.2,
                ),
                itemCount: int.tryParse(_session!['max_players'].toString()) ?? 4,
                itemBuilder: (_, i) {
                  final seatNo = i + 1;
                  final seated = players.where((p) => p['seat_number'] == seatNo).toList();
                  if (seated.isNotEmpty) {
                    return _buildSeatFilled(seated.first);
                  }
                  return InkWell(
                    onTap: () => widget.isHost ? _promptInvite(seatNo) : _joinSeat(seatNo),
                    borderRadius: BorderRadius.circular(14),
                    child: Container(
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.06),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: Colors.white24),
                      ),
                      child: Center(
                        child: Text(
                          widget.isHost ? '+ Invite Seat $seatNo' : '+ Join Seat $seatNo',
                          style: const TextStyle(color: Color(0xFF38BDF8), fontWeight: FontWeight.w700),
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
            if (_countdown > 0)
              Center(
                child: Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Text('Starting in $_countdown...', style: const TextStyle(color: Color(0xFFFACC15), fontSize: 22, fontWeight: FontWeight.w900)),
                ),
              ),
            if (widget.isHost)
              SizedBox(
                width: double.infinity,
                child: ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF22C55E),
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                  ),
                  onPressed: _busy ? null : _startMatchWithCountdown,
                  icon: const Icon(Icons.play_arrow_rounded, color: Colors.white),
                  label: const Text('START LIVE GAME', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w900)),
                ),
              ),
          ],
        ],
      ),
    );
  }

  Widget _buildSeatFilled(Map<String, dynamic> p) {
    final muted = p['is_muted'] == true;
    final speaking = p['is_speaking'] == true;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: const Color(0xFF201A42),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: speaking ? Colors.greenAccent : const Color(0xFFFACC15), width: 1.5),
      ),
      child: Row(
        children: [
          CircleAvatar(
            radius: 18,
            backgroundImage: (p['avatar'] != null && p['avatar'].toString().isNotEmpty)
                ? NetworkImage(p['avatar'].toString())
                : null,
            child: (p['avatar'] == null || p['avatar'].toString().isEmpty)
                ? Text((p['name'] ?? 'P').toString().substring(0, 1).toUpperCase())
                : null,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(p['name']?.toString() ?? 'Player', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 13)),
                Text(p['player_role'] == 'host' ? 'Host' : 'Ready', style: const TextStyle(color: Color(0xFF4ADE80), fontSize: 11)),
              ],
            ),
          ),
          Icon(muted ? Icons.mic_off : Icons.mic, size: 16, color: muted ? Colors.redAccent : Colors.greenAccent),
        ],
      ),
    );
  }

  Widget _buildPlayerChip(Map<String, dynamic> p) {
    final muted = p['is_muted'] == true;
    final speaking = p['is_speaking'] == true;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: const Color(0xFF251E4A),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: speaking ? Colors.greenAccent : Colors.white24, width: speaking ? 2 : 1),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          CircleAvatar(
            radius: 14,
            backgroundImage: (p['avatar'] != null && p['avatar'].toString().isNotEmpty)
                ? NetworkImage(p['avatar'].toString())
                : null,
            child: (p['avatar'] == null || p['avatar'].toString().isEmpty)
                ? Text((p['name'] ?? 'P').toString().substring(0, 1).toUpperCase(), style: const TextStyle(fontSize: 11))
                : null,
          ),
          const SizedBox(width: 6),
          Text(p['name']?.toString() ?? 'Player', style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w700)),
          const SizedBox(width: 4),
          Icon(muted ? Icons.mic_off : Icons.mic, size: 13, color: muted ? Colors.redAccent : Colors.greenAccent),
        ],
      ),
    );
  }
}
