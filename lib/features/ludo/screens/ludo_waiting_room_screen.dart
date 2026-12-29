import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../auth/services/auth_api_service.dart';
import '../models/ludo_models.dart';
import '../services/ludo_api_service.dart';
import '../widgets/ludo_board_widget.dart';
import 'ludo_game_screen.dart';

/// SRS 7.3 Player Waiting Room — 4 Player Slots, Avatars, Colors, Ready, Room Code & Host Start.
class LudoWaitingRoomScreen extends StatefulWidget {
  final int roomId;
  final LudoRoomState initialState;
  final bool isInsideLiveRoom;

  const LudoWaitingRoomScreen({
    super.key,
    required this.roomId,
    required this.initialState,
    this.isInsideLiveRoom = false,
  });

  @override
  State<LudoWaitingRoomScreen> createState() => _LudoWaitingRoomScreenState();
}

class _LudoWaitingRoomScreenState extends State<LudoWaitingRoomScreen> {
  late LudoRoomState _state;
  Timer? _syncTimer;
  int? _myUserId;
  bool _busy = false;
  bool _navigatedToGame = false;

  @override
  void initState() {
    super.initState();
    _state = widget.initialState;
    _loadMe();
    _syncTimer = Timer.periodic(const Duration(seconds: 2), (_) => _pollState());
  }

  @override
  void dispose() {
    _syncTimer?.cancel();
    super.dispose();
  }

  Future<void> _loadMe() async {
    final user = await AuthApiService.getSavedUser();
    if (mounted && user != null) {
      setState(() => _myUserId = int.tryParse('${user['id']}'));
    }
  }

  Future<void> _pollState() async {
    final next = await LudoApiService.fetchState(widget.roomId);
    if (!mounted || next == null) return;
    setState(() => _state = next);

    if (next.room.status == 'playing' && next.match != null && !_navigatedToGame) {
      _navigatedToGame = true;
      _syncTimer?.cancel();
      final isPlayer = next.players.any((p) => p.userId == _myUserId);
      Navigator.pushReplacement(
        context,
        MaterialPageRoute(
          builder: (_) => LudoGameScreen(
            roomId: widget.roomId,
            initialState: next,
            isSpectator: !isPlayer,
            isInsideLiveRoom: widget.isInsideLiveRoom,
          ),
        ),
      );
    }
  }

  Future<void> _toggleReady() async {
    if (_busy) return;
    final me = _state.players.where((p) => p.userId == _myUserId).firstOrNull;
    if (me == null) return;
    setState(() => _busy = true);
    final updated = await LudoApiService.setReady(widget.roomId, !me.isReady);
    if (mounted) {
      if (updated != null) _state = updated;
      setState(() => _busy = false);
    }
  }

  Future<void> _startMatch() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final updated = await LudoApiService.startMatch(widget.roomId);
      if (!mounted || updated == null) return;
      _navigatedToGame = true;
      _syncTimer?.cancel();
      Navigator.pushReplacement(
        context,
        MaterialPageRoute(
          builder: (_) => LudoGameScreen(
            roomId: widget.roomId,
            initialState: updated,
            isSpectator: false,
            isInsideLiveRoom: widget.isInsideLiveRoom,
          ),
        ),
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.toString().replaceFirst('Exception: ', ''))));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isHost = _myUserId != null && _myUserId == _state.room.hostId;
    final me = _state.players.where((p) => p.userId == _myUserId).firstOrNull;
    final slots = ['red', 'green', 'yellow', 'blue'];

    return Scaffold(
      backgroundColor: const Color(0xFF0E091E),
      appBar: AppBar(
        backgroundColor: const Color(0xFF170F30),
        title: Text('Waiting Room • ${_state.room.roomCode}', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 16)),
        actions: [
          IconButton(
            icon: const Icon(Icons.copy_rounded, color: Color(0xFFF8C636)),
            onPressed: () {
              Clipboard.setData(ClipboardData(text: _state.room.roomCode));
              ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Room code copied!')));
            },
          ),
        ],
      ),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                gradient: const LinearGradient(colors: [Color(0xFF2B1354), Color(0xFF1A235A)]),
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: Colors.white12),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('ROOM CODE', style: TextStyle(color: Colors.white54, fontSize: 11, fontWeight: FontWeight.w700)),
                      Text(_state.room.roomCode, style: const TextStyle(color: Color(0xFFF8C636), fontSize: 24, fontWeight: FontWeight.w900, letterSpacing: 3)),
                    ],
                  ),
                  Chip(
                    backgroundColor: const Color(0xFFEC4899),
                    label: Text(
                      '${_state.players.length} / ${_state.room.maxPlayers} Players',
                      style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            Expanded(
              child: GridView.builder(
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 2,
                  mainAxisSpacing: 12,
                  crossAxisSpacing: 12,
                  childAspectRatio: 1.05,
                ),
                itemCount: _state.room.maxPlayers,
                itemBuilder: (_, idx) {
                  final colorKey = slots[idx];
                  final col = LudoBoardWidget.colorMap[colorKey] ?? Colors.red;
                  final player = _state.players.where((p) => p.color == colorKey).firstOrNull;
                  return Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: const Color(0xFF181132),
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(color: col.withValues(alpha: player != null ? 0.9 : 0.25), width: 2),
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        CircleAvatar(
                          radius: 28,
                          backgroundColor: col.withValues(alpha: 0.25),
                          backgroundImage: (player?.avatarUrl != null && player!.avatarUrl!.isNotEmpty)
                              ? NetworkImage(player.avatarUrl!)
                              : null,
                          child: (player?.avatarUrl == null || player!.avatarUrl!.isEmpty)
                              ? Icon(player != null ? Icons.person : Icons.hourglass_empty_rounded, color: col, size: 28)
                              : null,
                        ),
                        const SizedBox(height: 8),
                        Text(
                          player?.username ?? 'Waiting...',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 14),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          player == null ? 'OPEN SLOT' : (player.isReady ? 'READY ✓' : 'JOINED'),
                          style: TextStyle(
                            color: player?.isReady == true ? const Color(0xFF22C55E) : Colors.white54,
                            fontSize: 11,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                if (me != null && !isHost)
                  Expanded(
                    child: ElevatedButton(
                      onPressed: _busy ? null : _toggleReady,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: me.isReady ? Colors.grey : const Color(0xFF16A34A),
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                      ),
                      child: Text(me.isReady ? 'CANCEL READY' : 'READY', style: const TextStyle(fontWeight: FontWeight.w900)),
                    ),
                  ),
                if (isHost)
                  Expanded(
                    child: ElevatedButton(
                      onPressed: (_busy || _state.players.length < 2) ? null : _startMatch,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFFF8C636),
                        foregroundColor: const Color(0xFF162238),
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                      ),
                      child: Text(
                        _state.players.length < 2 ? 'WAITING FOR PLAYERS (MIN 2)' : 'START MATCH 🎲',
                        style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 15),
                      ),
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
