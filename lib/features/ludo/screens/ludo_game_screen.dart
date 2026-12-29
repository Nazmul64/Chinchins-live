import 'dart:async';
import 'package:flutter/material.dart';
import '../../auth/services/auth_api_service.dart';
import '../models/ludo_models.dart';
import '../services/ludo_api_service.dart';
import '../widgets/ludo_board_widget.dart';

/// SRS 7.4 Main Multiplayer Ludo Game Screen
/// Server-authoritative Dice Roll & Token Movement, Spectator Mode, Board Rotate,
/// Live Room Dual Layout Toggle, Reconnection & Victory Screen.
class LudoGameScreen extends StatefulWidget {
  final int roomId;
  final LudoRoomState initialState;
  final bool isSpectator;
  final bool isInsideLiveRoom;

  const LudoGameScreen({
    super.key,
    required this.roomId,
    required this.initialState,
    this.isSpectator = false,
    this.isInsideLiveRoom = false,
  });

  @override
  State<LudoGameScreen> createState() => _LudoGameScreenState();
}

class _LudoGameScreenState extends State<LudoGameScreen> {
  late LudoRoomState _state;
  Timer? _syncTimer;
  int? _myUserId;
  int _quarterTurns = 0;
  bool _rolling = false;
  bool _moving = false;
  bool _victoryShown = false;
  String? _bannerText;

  @override
  void initState() {
    super.initState();
    _state = widget.initialState;
    _loadMe();
    _syncTimer = Timer.periodic(const Duration(milliseconds: 1200), (_) => _syncState());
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

  Future<void> _syncState() async {
    final next = await LudoApiService.fetchState(widget.roomId);
    if (!mounted || next == null) return;
    setState(() => _state = next);
    if (next.match?.status == 'finished' && !_victoryShown) {
      _victoryShown = true;
      _showVictorySheet(next.match!.results);
    }
  }

  bool get _isMyTurn {
    if (widget.isSpectator || _myUserId == null) return false;
    final m = _state.match;
    return m != null && m.status == 'playing' && m.currentTurnUserId == _myUserId;
  }

  Future<void> _onRollDice() async {
    if (!_isMyTurn || _rolling || _moving) return;
    if (_state.match?.awaitingMove == true) return;
    setState(() {
      _rolling = true;
      _bannerText = 'Rolling dice...';
    });
    try {
      final res = await LudoApiService.rollDice(widget.roomId);
      if (!mounted) return;
      final dice = res['dice_value'];
      if (res['state'] is Map) {
        _state = LudoRoomState.fromJson(Map<String, dynamic>.from(res['state']));
      }
      setState(() {
        _rolling = false;
        _bannerText = 'Rolled $dice!';
      });
    } catch (e) {
      if (mounted) {
        setState(() => _rolling = false);
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.toString().replaceFirst('Exception: ', ''))));
      }
    }
  }

  Future<void> _onTokenTap(LudoTokenModel token) async {
    if (!_isMyTurn || _moving || _rolling) return;
    setState(() => _moving = true);
    try {
      final res = await LudoApiService.moveToken(widget.roomId, token.id);
      if (!mounted) return;
      if (res['state'] is Map) {
        _state = LudoRoomState.fromJson(Map<String, dynamic>.from(res['state']));
      }
      final extra = res['extra_turn'] == true;
      setState(() {
        _moving = false;
        _bannerText = extra ? 'Bonus Roll!' : null;
      });
      if (_state.match?.status == 'finished' && !_victoryShown) {
        _victoryShown = true;
        _showVictorySheet(_state.match!.results);
      }
    } catch (e) {
      if (mounted) {
        setState(() => _moving = false);
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.toString().replaceFirst('Exception: ', ''))));
      }
    }
  }

  void _showVictorySheet(List<LudoResultModel> results) {
    final winner = results.isNotEmpty ? results.first : null;
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF1A1035),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
        title: const Text('🏆 Match Finished!', textAlign: TextAlign.center, style: TextStyle(color: Color(0xFFF8C636), fontWeight: FontWeight.w900)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (winner != null)
              Text('${winner.username} Wins!', style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w800)),
            const SizedBox(height: 12),
            ...results.map((r) => ListTile(
                  dense: true,
                  leading: Text('#${r.finalRank}', style: const TextStyle(color: Color(0xFFF8C636), fontWeight: FontWeight.w900)),
                  title: Text(r.username, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700)),
                  trailing: Text('+${r.xpAwarded} XP', style: const TextStyle(color: Color(0xFF22C55E), fontWeight: FontWeight.w800)),
                )),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () {
              Navigator.pop(ctx);
              Navigator.pop(context);
            },
            child: const Text('Back to Live', style: TextStyle(color: Colors.white70)),
          ),
          if (_myUserId == _state.room.hostId)
            ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFFF8C636), foregroundColor: Colors.black),
              onPressed: () async {
                Navigator.pop(ctx);
                _victoryShown = false;
                final next = await LudoApiService.rematch(widget.roomId);
                if (mounted && next != null) setState(() => _state = next);
              },
              child: const Text('Play Again', style: TextStyle(fontWeight: FontWeight.w900)),
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final match = _state.match;
    final movableIds = (_isMyTurn && match != null && match.awaitingMove)
        ? match.validMoves.map((m) => m.tokenId).toSet()
        : <int>{};

    final turnPlayer = _state.players.where((p) => p.id == match?.currentTurnPlayerId).firstOrNull;
    final canRoll = _isMyTurn && match != null && !match.awaitingMove && !_rolling && !_moving;

    return Scaffold(
      backgroundColor: const Color(0xFF140A24),
      appBar: AppBar(
        backgroundColor: const Color(0xFF1E1138),
        elevation: 0,
        title: Row(
          children: [
            const Text('🎲 ', style: TextStyle(fontSize: 18)),
            Expanded(
              child: Text(
                widget.isSpectator
                    ? 'Spectating • ${_state.room.roomCode}'
                    : (_isMyTurn ? 'Your Turn!' : '${turnPlayer?.username ?? 'Player'}\'s Turn'),
                style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 15),
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.rotate_right_rounded, color: Color(0xFFF8C636)),
            tooltip: 'Rotate Board 90°',
            onPressed: () => setState(() => _quarterTurns = (_quarterTurns + 1) % 4),
          ),
          IconButton(
            icon: const Icon(Icons.sync_rounded, color: Colors.white70),
            tooltip: 'Reconnect / Sync',
            onPressed: () async {
              final next = await LudoApiService.reconnect(widget.roomId);
              if (mounted && next != null) setState(() => _state = next);
            },
          ),
        ],
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          child: Column(
            children: [
              // Player Strip with Avatars, Colors, Progress (0/4) & Turn Highlight
              SizedBox(
                height: 62,
                child: Row(
                  children: _state.players.map((p) {
                    final active = p.id == match?.currentTurnPlayerId;
                    final col = LudoBoardWidget.colorMap[p.color] ?? Colors.red;
                    final finished = match?.tokens.where((t) => t.playerId == p.id && t.position == 56).length ?? 0;
                    return Expanded(
                      child: Container(
                        margin: const EdgeInsets.symmetric(horizontal: 3),
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
                        decoration: BoxDecoration(
                          color: active ? const Color(0xFFFFF3D1) : const Color(0xFF1D133A),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: active ? const Color(0xFFF8C636) : col.withValues(alpha: 0.4), width: 1.5),
                        ),
                        child: Row(
                          children: [
                            CircleAvatar(
                              radius: 14,
                              backgroundColor: col,
                              backgroundImage: (p.avatarUrl != null && p.avatarUrl!.isNotEmpty) ? NetworkImage(p.avatarUrl!) : null,
                              child: (p.avatarUrl == null || p.avatarUrl!.isEmpty)
                                  ? Text(p.username.isNotEmpty ? p.username[0].toUpperCase() : 'P', style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w900))
                                  : null,
                            ),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    p.username,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(color: active ? const Color(0xFF162238) : Colors.white, fontSize: 11, fontWeight: FontWeight.w800),
                                  ),
                                  Text(
                                    '$finished / 4',
                                    style: TextStyle(color: active ? Colors.black54 : Colors.white54, fontSize: 10, fontWeight: FontWeight.w700),
                                  ),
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

              const SizedBox(height: 10),

              // Center Wooden Ludo Board
              Expanded(
                child: Center(
                  child: LudoBoardWidget(
                    players: _state.players,
                    tokens: match?.tokens ?? const [],
                    movableTokenIds: movableIds,
                    quarterTurns: _quarterTurns,
                    onTokenTap: _onTokenTap,
                  ),
                ),
              ),

              const SizedBox(height: 10),

              // Bottom Dice & Action Controls
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                decoration: BoxDecoration(
                  color: const Color(0xFF1D133A),
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: Colors.white12),
                ),
                child: Row(
                  children: [
                    // Server Dice Display
                    Container(
                      width: 52,
                      height: 52,
                      decoration: BoxDecoration(
                        color: const Color(0xFFFDF6E3),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: const Color(0xFFF8C636), width: 2),
                      ),
                      alignment: Alignment.center,
                      child: _rolling
                          ? const SizedBox(width: 24, height: 24, child: CircularProgressIndicator(strokeWidth: 2.5, color: Color(0xFFE52629)))
                          : Text(
                              match?.lastDiceValue != null ? '${match!.lastDiceValue}' : '🎲',
                              style: const TextStyle(color: Color(0xFF162238), fontSize: 24, fontWeight: FontWeight.w900),
                            ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            widget.isSpectator
                                ? 'Spectator Mode'
                                : (_bannerText ?? (canRoll ? 'Tap ROLL DICE!' : (movableIds.isNotEmpty ? 'Tap a glowing pawn to move' : 'Waiting for ${turnPlayer?.username ?? 'player'}...'))),
                            style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 13),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            'Turn #${match?.currentTurnNumber ?? 1} • Server Validated',
                            style: const TextStyle(color: Colors.white54, fontSize: 11),
                          ),
                        ],
                      ),
                    ),
                    if (!widget.isSpectator)
                      ElevatedButton(
                        onPressed: canRoll ? _onRollDice : null,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFFF8C636),
                          foregroundColor: const Color(0xFF162238),
                          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 13),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                        ),
                        child: const Text('ROLL DICE', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 14)),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
