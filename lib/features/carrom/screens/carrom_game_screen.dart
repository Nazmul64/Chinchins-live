import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../auth/services/auth_api_service.dart';
import '../models/carrom_models.dart';
import '../services/carrom_api_service.dart';
import '../widgets/carrom_board_widget.dart';

/// BIGO-Style Live Multiplayer Carrom Game Screen (1v1 & 2v2 Team + Spectator Mode)
class CarromGameScreen extends StatefulWidget {
  final int roomId;
  final CarromRoomState initialState;
  final bool isSpectator;

  const CarromGameScreen({
    super.key,
    required this.roomId,
    required this.initialState,
    this.isSpectator = false,
  });

  @override
  State<CarromGameScreen> createState() => _CarromGameScreenState();
}

class _CarromGameScreenState extends State<CarromGameScreen> {
  late CarromRoomState _state;
  Timer? _syncTimer;
  int? _myUserId;
  double _strikerX = 500;
  double _aimX = 0;
  double _aimY = -1;
  double _power = 0.65;
  bool _submitting = false;
  bool _victoryShown = false;

  @override
  void initState() {
    super.initState();
    _state = widget.initialState;
    _loadMe();
    _syncTimer = Timer.periodic(const Duration(milliseconds: 1200), (_) => _sync());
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

  Future<void> _sync() async {
    final next = await CarromApiService.fetchState(widget.roomId);
    if (!mounted || next == null) return;
    setState(() => _state = next);
    if (next.sessionStatus == 'finished' && !_victoryShown) {
      _victoryShown = true;
      _showVictoryDialog();
    }
  }

  bool get _isHost => _myUserId != null && _myUserId == _state.hostId;
  bool get _isMyTurn =>
      !widget.isSpectator &&
      _myUserId != null &&
      _state.sessionStatus == 'playing' &&
      _state.currentTurnUserId == _myUserId;

  double get _myStrikerY {
    final seat = _state.currentTurnSeat ?? 1;
    return (seat == 2 || seat == 4) ? 180.0 : 820.0;
  }

  Future<void> _shoot(double ax, double ay, double pwr) async {
    if (!_isMyTurn || _submitting) return;
    setState(() => _submitting = true);
    try {
      final updated = await CarromApiService.submitShot(
        roomId: widget.roomId,
        strikerX: _strikerX,
        aimX: ax,
        aimY: ay,
        power: pwr,
      );
      if (mounted) {
        setState(() {
          _state = updated;
          _submitting = false;
        });
        if (updated.sessionStatus == 'finished' && !_victoryShown) {
          _victoryShown = true;
          _showVictoryDialog();
        }
      }
    } catch (e) {
      if (mounted) {
        setState(() => _submitting = false);
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.toString().replaceFirst('Exception: ', ''))));
      }
    }
  }

  void _showVictoryDialog() {
    final results = _state.session?['results'] is List ? _state.session!['results'] as List : [];
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF22150E),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text('🏆 Carrom Match Complete!', textAlign: TextAlign.center, style: TextStyle(color: Color(0xFFF5B830), fontWeight: FontWeight.w900)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: results.map((r) {
            final m = Map<String, dynamic>.from(r);
            return ListTile(
              dense: true,
              leading: Text('#${m['final_rank']}', style: const TextStyle(color: Color(0xFFF5B830), fontWeight: FontWeight.w900)),
              title: Text('${m['username']}', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700)),
              trailing: Text('${m['final_score']} pts', style: const TextStyle(color: Colors.greenAccent, fontWeight: FontWeight.w800)),
            );
          }).toList(),
        ),
        actions: [
          TextButton(onPressed: () { Navigator.pop(ctx); Navigator.pop(context); }, child: const Text('Back to Live', style: TextStyle(color: Colors.white70))),
          if (_isHost)
            ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFFF5B830), foregroundColor: Colors.black),
              onPressed: () async {
                Navigator.pop(ctx);
                _victoryShown = false;
                final next = await CarromApiService.rematch(widget.roomId);
                if (mounted && next != null) setState(() => _state = next);
              },
              child: const Text('Play Again'),
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isWaiting = _state.status == 'waiting';
    final isPaused = _state.sessionStatus == 'paused';

    return Scaffold(
      backgroundColor: const Color(0xFF1A0F0A),
      appBar: AppBar(
        backgroundColor: const Color(0xFF26170F),
        title: Text(
          '🎯 Carrom ${_state.modeKey.toUpperCase()} • ${_state.roomCode}',
          style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 15),
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.copy, color: Color(0xFFF5B830), size: 20),
            onPressed: () {
              Clipboard.setData(ClipboardData(text: _state.roomCode));
              ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Room code copied!')));
            },
          ),
          if (_isHost && !isWaiting)
            IconButton(
              icon: Icon(isPaused ? Icons.play_arrow_rounded : Icons.pause_rounded, color: Colors.white),
              onPressed: () async {
                final next = await CarromApiService.pauseOrResume(widget.roomId, pause: !isPaused);
                if (mounted && next != null) setState(() => _state = next);
              },
            ),
        ],
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(10),
          child: Column(
            children: [
              // Player Seats & Scores Strip (1v1 or 2v2)
              SizedBox(
                height: 60,
                child: Row(
                  children: _state.players.map((p) {
                    final active = p.userId == _state.currentTurnUserId && !isWaiting;
                    return Expanded(
                      child: Container(
                        margin: const EdgeInsets.symmetric(horizontal: 3),
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                        decoration: BoxDecoration(
                          color: active ? const Color(0xFF3E2613) : const Color(0xFF22150E),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: active ? const Color(0xFFF5B830) : Colors.white12, width: 1.5),
                        ),
                        child: Row(
                          children: [
                            CircleAvatar(
                              radius: 14,
                              backgroundColor: p.coinColor == 'white' ? const Color(0xFFEFE6D0) : const Color(0xFF1D1C22),
                              backgroundImage: (p.avatarUrl != null && p.avatarUrl!.isNotEmpty) ? NetworkImage(p.avatarUrl!) : null,
                              child: (p.avatarUrl == null || p.avatarUrl!.isEmpty)
                                  ? Text(p.username[0].toUpperCase(), style: TextStyle(color: p.coinColor == 'white' ? Colors.black : Colors.white, fontSize: 11, fontWeight: FontWeight.w900))
                                  : null,
                            ),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(p.username, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w800)),
                                  Text('${p.score} pts • ${p.coinColor}', style: const TextStyle(color: Color(0xFFF5B830), fontSize: 10, fontWeight: FontWeight.w700)),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  }).toList(),
                ),
              ),

              const SizedBox(height: 6),
              Text(
                widget.isSpectator
                    ? '👁️ Spectator Mode (${_state.spectatorCount} watching)'
                    : (isWaiting
                        ? 'Waiting for players (${_state.players.length}/${_state.maxPlayers})...'
                        : (_state.lastNote.isNotEmpty ? _state.lastNote : (_isMyTurn ? 'Your turn: slide striker, pull back & release!' : 'Waiting for opponent shot...'))),
                style: const TextStyle(color: Color(0xFFF6EEE2), fontSize: 12.5, fontWeight: FontWeight.w700),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 8),

              // Carrom Board
              Expanded(
                child: Center(
                  child: CarromBoardWidget(
                    coins: _state.coins,
                    strikerX: _strikerX,
                    strikerY: _myStrikerY,
                    canAim: _isMyTurn && !_submitting,
                    onAimChanged: (ax, ay, pwr) {
                      _aimX = ax;
                      _aimY = ay;
                      _power = pwr;
                    },
                    onReleaseShoot: _shoot,
                  ),
                ),
              ),

              const SizedBox(height: 8),

              // Bottom Controls
              if (isWaiting && _isHost)
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    onPressed: _state.players.length >= 2
                        ? () async {
                            final next = await CarromApiService.startGame(widget.roomId);
                            if (mounted) setState(() => _state = next);
                          }
                        : null,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFFF5B830),
                      foregroundColor: const Color(0xFF2A1A05),
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                    ),
                    child: Text(_state.players.length < 2 ? 'WAITING FOR OPPONENT...' : 'START CARROM MATCH 🎯', style: const TextStyle(fontWeight: FontWeight.w900)),
                  ),
                )
              else if (!widget.isSpectator)
                Row(
                  children: [
                    Expanded(
                      child: Slider(
                        value: _strikerX,
                        min: 230,
                        max: 770,
                        activeColor: const Color(0xFFF5B830),
                        onChanged: _isMyTurn ? (v) => setState(() => _strikerX = v) : null,
                      ),
                    ),
                    ElevatedButton(
                      onPressed: (_isMyTurn && !_submitting) ? () => _shoot(_aimX, _aimY, _power) : null,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFFF5B830),
                        foregroundColor: const Color(0xFF2A1A05),
                        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 13),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                      ),
                      child: _submitting
                          ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                          : const Text('SHOOT', style: TextStyle(fontWeight: FontWeight.w900)),
                    ),
                  ],
                ),
            ],
          ),
        ),
      ),
    );
  }
}
