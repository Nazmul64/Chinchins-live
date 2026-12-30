import 'package:flutter/material.dart';
import '../models/carrom_models.dart';
import '../services/carrom_api_service.dart';
import 'carrom_game_screen.dart';

/// BIGO-Style Carrom Multiplayer Lobby (1v1 & 2v2 Team) for Video Live & Voice Rooms.
class CarromLobbyScreen extends StatefulWidget {
  final String contextType; // video_live | voice_room | standalone
  final String? contextRoomId;
  final bool isHost;

  const CarromLobbyScreen({
    super.key,
    this.contextType = 'video_live',
    this.contextRoomId,
    this.isHost = false,
  });

  @override
  State<CarromLobbyScreen> createState() => _CarromLobbyScreenState();
}

class _CarromLobbyScreenState extends State<CarromLobbyScreen> {
  List<Map<String, dynamic>> _rooms = [];
  bool _loading = true;
  bool _busy = false;
  String _modeKey = '1v1';
  final TextEditingController _codeCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _codeCtrl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final list = await CarromApiService.listRooms(
      contextRoomId: widget.contextRoomId,
      contextType: widget.contextRoomId != null ? widget.contextType : null,
    );
    if (mounted) {
      setState(() {
        _rooms = list;
        _loading = false;
      });
    }
  }

  Future<void> _create() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final state = await CarromApiService.createRoom(
        modeKey: _modeKey,
        contextType: widget.contextType,
        contextRoomId: widget.contextRoomId,
      );
      if (!mounted) return;
      _openGame(state, isSpectator: false);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.toString().replaceFirst('Exception: ', ''))));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _join(int roomId, {bool asSpectator = false}) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final res = await CarromApiService.joinRoom(roomId, asSpectator: asSpectator);
      final state = CarromRoomState.fromJson(Map<String, dynamic>.from(res['state']));
      if (!mounted) return;
      _openGame(state, isSpectator: res['role']?.toString() == 'spectator');
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.toString().replaceFirst('Exception: ', ''))));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _joinByCode() async {
    if (_codeCtrl.text.trim().isEmpty || _busy) return;
    setState(() => _busy = true);
    try {
      final res = await CarromApiService.joinByCode(_codeCtrl.text.trim());
      final state = CarromRoomState.fromJson(Map<String, dynamic>.from(res['state']));
      if (!mounted) return;
      _openGame(state, isSpectator: res['role']?.toString() == 'spectator');
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.toString().replaceFirst('Exception: ', ''))));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _openGame(CarromRoomState state, {required bool isSpectator}) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => CarromGameScreen(
          roomId: state.roomId,
          initialState: state,
          isSpectator: isSpectator,
        ),
      ),
    ).then((_) => _load());
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF140D0A),
      appBar: AppBar(
        backgroundColor: const Color(0xFF22150E),
        title: const Text('🎯 Carrom Multiplayer', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 17)),
        actions: [IconButton(icon: const Icon(Icons.refresh, color: Colors.amberAccent), onPressed: _load)],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              gradient: const LinearGradient(colors: [Color(0xFF3E2212), Color(0xFF24130A)]),
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: const Color(0xFFF5B830).withValues(alpha: 0.55)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Create Live Carrom Match', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 16)),
                const SizedBox(height: 12),
                Row(
                  children: [
                    _modeBtn('1v1', '1 vs 1 Classic'),
                    const SizedBox(width: 10),
                    _modeBtn('2v2', '2 vs 2 Team'),
                  ],
                ),
                const SizedBox(height: 14),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    onPressed: _busy ? null : _create,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFFF5B830),
                      foregroundColor: const Color(0xFF2A1A05),
                      padding: const EdgeInsets.symmetric(vertical: 13),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                    ),
                    child: const Text('CREATE CARROM ROOM', style: TextStyle(fontWeight: FontWeight.w900)),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            decoration: BoxDecoration(
              color: const Color(0xFF22150E),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: Colors.white12),
            ),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _codeCtrl,
                    textCapitalization: TextCapitalization.characters,
                    style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800),
                    decoration: const InputDecoration(hintText: 'Enter Room Code...', hintStyle: TextStyle(color: Colors.white38), border: InputBorder.none),
                  ),
                ),
                ElevatedButton(
                  onPressed: _busy ? null : _joinByCode,
                  style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFFEC4899), foregroundColor: Colors.white),
                  child: const Text('JOIN'),
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),
          const Text('Active Carrom Rooms', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 15)),
          const SizedBox(height: 8),
          if (_loading)
            const Center(child: Padding(padding: EdgeInsets.all(24), child: CircularProgressIndicator(color: Color(0xFFF5B830))))
          else if (_rooms.isEmpty)
            const Padding(
              padding: EdgeInsets.all(20),
              child: Text('No active Carrom matches yet. Create one above!', textAlign: TextAlign.center, style: TextStyle(color: Colors.white54)),
            )
          else
            ..._rooms.map((r) {
              final id = int.tryParse('${r['id']}') ?? 0;
              final isPlaying = r['status'] == 'playing';
              return Container(
                margin: const EdgeInsets.only(bottom: 10),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(color: const Color(0xFF22150E), borderRadius: BorderRadius.circular(16), border: Border.all(color: Colors.white12)),
                child: Row(
                  children: [
                    const CircleAvatar(backgroundColor: Color(0xFF4D3A2A), child: Text('🎯')),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('${r['host_name'] ?? 'Host'} • ${r['room_code']} (${r['mode_key']})', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 13.5)),
                          Text('${r['current_players']}/${r['max_players']} Players • 👁️ ${r['spectator_count'] ?? 0}', style: const TextStyle(color: Colors.white60, fontSize: 11.5)),
                        ],
                      ),
                    ),
                    ElevatedButton(
                      onPressed: _busy ? null : () => _join(id, asSpectator: isPlaying),
                      style: ElevatedButton.styleFrom(backgroundColor: isPlaying ? Colors.blueAccent : Colors.green, foregroundColor: Colors.white),
                      child: Text(isPlaying ? 'Spectate' : 'Join'),
                    ),
                  ],
                ),
              );
            }),
        ],
      ),
    );
  }

  Widget _modeBtn(String key, String label) {
    final active = _modeKey == key;
    return Expanded(
      child: GestureDetector(
        onTap: () => setState(() => _modeKey = key),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 10),
          decoration: BoxDecoration(
            color: active ? const Color(0xFFF5B830) : Colors.white.withValues(alpha: 0.08),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Text(
            label,
            textAlign: TextAlign.center,
            style: TextStyle(color: active ? const Color(0xFF2A1A05) : Colors.white, fontWeight: FontWeight.w800, fontSize: 13),
          ),
        ),
      ),
    );
  }
}
