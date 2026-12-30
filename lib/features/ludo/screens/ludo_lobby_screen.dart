import 'package:flutter/material.dart';
import '../models/ludo_models.dart';
import '../services/ludo_api_service.dart';
import 'ludo_waiting_room_screen.dart';
import 'ludo_game_screen.dart';

/// SRS 7.2 Ludo Lobby Screen (Dark Purple / Neon Pink / Royal Blue Theme)
/// Supports Public Match, Private Room (Create / Join by Code), Live Room Ludo & Leaderboard.
class LudoLobbyScreen extends StatefulWidget {
  final String? liveRoomId;
  final bool isLiveHost;

  const LudoLobbyScreen({
    super.key,
    this.liveRoomId,
    this.isLiveHost = false,
  });

  @override
  State<LudoLobbyScreen> createState() => _LudoLobbyScreenState();
}

class _LudoLobbyScreenState extends State<LudoLobbyScreen> {
  List<Map<String, dynamic>> _rooms = [];
  List<Map<String, dynamic>> _leaders = [];
  bool _loading = true;
  bool _busy = false;
  int _selectedPlayers = 4;
  String _selectedGameMode = '4p';
  String _selectedRoomType = 'public';
  final TextEditingController _codeCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    if (widget.liveRoomId != null) {
      _selectedRoomType = 'live_room';
    }
    _refresh();
  }

  @override
  void dispose() {
    _codeCtrl.dispose();
    super.dispose();
  }

  Future<void> _refresh() async {
    setState(() => _loading = true);
    final results = await Future.wait([
      LudoApiService.listRooms(liveRoomId: widget.liveRoomId),
      LudoApiService.fetchLeaderboard(),
    ]);
    if (!mounted) return;
    setState(() {
      _rooms = results[0];
      _leaders = results[1];
      _loading = false;
    });
  }

  Future<void> _createRoom() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final state = await LudoApiService.createRoom(
        roomType: widget.liveRoomId != null ? 'live_room' : _selectedRoomType,
        gameMode: _selectedGameMode,
        maxPlayers: _selectedPlayers,
        liveRoomId: widget.liveRoomId,
      );
      if (!mounted || state == null) return;
      _openRoom(state, isSpectator: false);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.toString().replaceFirst('Exception: ', ''))));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _joinRoom(int roomId) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final res = await LudoApiService.joinRoom(roomId);
      final state = LudoRoomState.fromJson(Map<String, dynamic>.from(res['state']));
      final isSpectator = res['role']?.toString() == 'spectator';
      if (!mounted) return;
      _openRoom(state, isSpectator: isSpectator);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.toString().replaceFirst('Exception: ', ''))));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _joinByCode() async {
    final code = _codeCtrl.text.trim().toUpperCase();
    if (code.isEmpty || _busy) return;
    setState(() => _busy = true);
    try {
      final res = await LudoApiService.joinByCode(code);
      final state = LudoRoomState.fromJson(Map<String, dynamic>.from(res['state']));
      final isSpectator = res['role']?.toString() == 'spectator';
      if (!mounted) return;
      _openRoom(state, isSpectator: isSpectator);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.toString().replaceFirst('Exception: ', ''))));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _openRoom(LudoRoomState state, {required bool isSpectator}) {
    if (state.room.status == 'playing' && state.match != null) {
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => LudoGameScreen(
            roomId: state.room.id,
            initialState: state,
            isSpectator: isSpectator,
            isInsideLiveRoom: widget.liveRoomId != null,
          ),
        ),
      ).then((_) => _refresh());
    } else {
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => LudoWaitingRoomScreen(
            roomId: state.room.id,
            initialState: state,
            isInsideLiveRoom: widget.liveRoomId != null,
          ),
        ),
      ).then((_) => _refresh());
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF0E091E),
      appBar: AppBar(
        backgroundColor: const Color(0xFF170F30),
        elevation: 0,
        title: Row(
          children: [
            const Text('🎲 ', style: TextStyle(fontSize: 22)),
            Text(
              widget.liveRoomId != null ? 'Live Room Ludo' : 'Ludo Multiplayer Lobby',
              style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 17),
            ),
          ],
        ),
        actions: [
          IconButton(icon: const Icon(Icons.refresh_rounded, color: Colors.white70), onPressed: _refresh),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _refresh,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            // Create Match Card
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [Color(0xFF2B1354), Color(0xFF1A235A)],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: const Color(0xFFEC4899).withValues(alpha: 0.45)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Create Multiplayer Room', style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w900)),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      {'mode': '1v1', 'cnt': 2, 'label': '1 vs 1'},
                      {'mode': '3p', 'cnt': 3, 'label': '3 Players'},
                      {'mode': '4p', 'cnt': 4, 'label': '4 Players'},
                      {'mode': '2v2', 'cnt': 4, 'label': '2v2 Team'},
                    ].map((item) {
                      final mode = item['mode'] as String;
                      final cnt = item['cnt'] as int;
                      final label = item['label'] as String;
                      final active = _selectedGameMode == mode;
                      return Expanded(
                        child: GestureDetector(
                          onTap: () => setState(() {
                            _selectedGameMode = mode;
                            _selectedPlayers = cnt;
                          }),
                          child: Container(
                            margin: const EdgeInsets.only(right: 6),
                            padding: const EdgeInsets.symmetric(vertical: 10),
                            decoration: BoxDecoration(
                              color: active ? const Color(0xFFEC4899) : Colors.white.withValues(alpha: 0.08),
                              borderRadius: BorderRadius.circular(12),
                              border: mode == '2v2' && !active
                                  ? Border.all(color: const Color(0xFFF8C636).withValues(alpha: 0.4))
                                  : null,
                            ),
                            child: Text(
                              label,
                              textAlign: TextAlign.center,
                              style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 12),
                            ),
                          ),
                        ),
                      );
                    }).toList(),
                  ),
                  if (widget.liveRoomId == null) ...[
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        _typeChip('public', 'Public Room'),
                        const SizedBox(width: 8),
                        _typeChip('private', 'Private Room'),
                      ],
                    ),
                  ],
                  const SizedBox(height: 14),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton(
                      onPressed: _busy ? null : _createRoom,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFFF8C636),
                        foregroundColor: const Color(0xFF162238),
                        padding: const EdgeInsets.symmetric(vertical: 13),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                      ),
                      child: _busy
                          ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
                          : const Text('CREATE LUDO ROOM', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 15)),
                    ),
                  ),
                ],
              ),
            ),

            const SizedBox(height: 14),

            // Join Private Room by Code
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: const Color(0xFF17102E),
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: Colors.white12),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _codeCtrl,
                      textCapitalization: TextCapitalization.characters,
                      style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, letterSpacing: 2),
                      decoration: const InputDecoration(
                        hintText: 'Enter Room Code...',
                        hintStyle: TextStyle(color: Colors.white38, letterSpacing: 0),
                        border: InputBorder.none,
                        isDense: true,
                      ),
                    ),
                  ),
                  ElevatedButton(
                    onPressed: _busy ? null : _joinByCode,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF7C3AED),
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                    child: const Text('JOIN', style: TextStyle(fontWeight: FontWeight.w800)),
                  ),
                ],
              ),
            ),

            const SizedBox(height: 18),
            const Text('Active Rooms', style: TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.w800)),
            const SizedBox(height: 8),

            if (_loading)
              const Padding(
                padding: EdgeInsets.all(24),
                child: Center(child: CircularProgressIndicator(color: Color(0xFFEC4899))),
              )
            else if (_rooms.isEmpty)
              Container(
                padding: const EdgeInsets.all(22),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.05),
                  borderRadius: BorderRadius.circular(16),
                ),
                child: const Text(
                  'No open Ludo rooms right now. Tap CREATE LUDO ROOM above to start!',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Colors.white60, fontSize: 13),
                ),
              )
            else
              ..._rooms.map((r) {
                final id = int.tryParse('${r['id']}') ?? 0;
                final isPlaying = r['status'] == 'playing';
                return Container(
                  margin: const EdgeInsets.only(bottom: 10),
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: const Color(0xFF1A1235),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: Colors.white12),
                  ),
                  child: Row(
                    children: [
                      CircleAvatar(
                        backgroundColor: const Color(0xFFEC4899).withValues(alpha: 0.2),
                        child: const Text('🎲', style: TextStyle(fontSize: 20)),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '${r['host_name'] ?? 'Host'}\'s Room • ${r['room_code']}',
                              style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 14),
                            ),
                            const SizedBox(height: 3),
                            Text(
                              '${r['current_players']}/${r['max_players']} Players • ${isPlaying ? 'In Match (Spectate)' : 'Waiting'}',
                              style: const TextStyle(color: Colors.white60, fontSize: 12),
                            ),
                          ],
                        ),
                      ),
                      ElevatedButton(
                        onPressed: _busy ? null : () => _joinRoom(id),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: isPlaying ? const Color(0xFF2563EB) : const Color(0xFF16A34A),
                          foregroundColor: Colors.white,
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                        ),
                        child: Text(isPlaying ? 'Watch' : 'Join', style: const TextStyle(fontWeight: FontWeight.w800)),
                      ),
                    ],
                  ),
                );
              }),

            if (_leaders.isNotEmpty) ...[
              const SizedBox(height: 18),
              const Text('🏆 Top Ludo Champions', style: TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.w800)),
              const SizedBox(height: 8),
              ..._leaders.take(5).toList().asMap().entries.map((entry) {
                final rank = entry.key + 1;
                final row = entry.value;
                return ListTile(
                  dense: true,
                  contentPadding: const EdgeInsets.symmetric(horizontal: 10),
                  leading: CircleAvatar(
                    radius: 15,
                    backgroundColor: const Color(0xFFF8C636),
                    child: Text('#$rank', style: const TextStyle(color: Colors.black, fontWeight: FontWeight.w900, fontSize: 11)),
                  ),
                  title: Text('${row['name'] ?? 'Player'}', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700)),
                  trailing: Text(
                    '${row['total_wins'] ?? 0}W • ${row['total_xp'] ?? 0} XP',
                    style: const TextStyle(color: Color(0xFFF8C636), fontWeight: FontWeight.w800, fontSize: 12),
                  ),
                );
              }),
            ],
          ],
        ),
      ),
    );
  }

  Widget _typeChip(String val, String label) {
    final active = _selectedRoomType == val;
    return Expanded(
      child: GestureDetector(
        onTap: () => setState(() => _selectedRoomType = val),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 9),
          decoration: BoxDecoration(
            color: active ? const Color(0xFF7C3AED) : Colors.white.withValues(alpha: 0.08),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Text(label, textAlign: TextAlign.center, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 12.5)),
        ),
      ),
    );
  }
}
