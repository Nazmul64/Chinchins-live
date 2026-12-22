import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import '../../../core/constants/api_constants.dart';
import '../../auth/services/auth_api_service.dart';

/// Admin-Controlled Dynamic Games Hub for Chinchins Live.
/// Displays ONLY the games checkmarked as Active in `/admin/games`.
class GamesHubScreen extends StatefulWidget {
  final int? liveStreamId;
  const GamesHubScreen({super.key, this.liveStreamId});

  @override
  State<GamesHubScreen> createState() => _GamesHubScreenState();
}

class _GamesHubScreenState extends State<GamesHubScreen> {
  List<Map<String, dynamic>> _games = [];
  bool _loading = true;
  bool _playing = false;

  @override
  void initState() {
    super.initState();
    _loadGames();
  }

  Future<Map<String, String>> _headers() async {
    final token = await AuthApiService.getToken();
    return {
      'Accept': 'application/json',
      'Content-Type': 'application/json',
      if (token != null && token.isNotEmpty) 'Authorization': 'Bearer $token',
    };
  }

  Future<void> _loadGames() async {
    setState(() => _loading = true);
    try {
      final uri = Uri.parse(ApiConstants.games).replace(
        queryParameters: widget.liveStreamId != null ? {'in_live': '1'} : null,
      );
      final res = await http.get(uri, headers: await _headers()).timeout(const Duration(seconds: 8));
      if (res.statusCode == 200) {
        final decoded = jsonDecode(res.body);
        if (decoded is Map && decoded['data'] is List) {
          _games = List<Map<String, dynamic>>.from(decoded['data'].map((e) => Map<String, dynamic>.from(e)));
        }
      }
    } catch (_) {}
    if (mounted) setState(() => _loading = false);
  }

  void _openPlaySheet(Map<String, dynamic> game) {
    int selectedBet = 100;
    String resultText = 'Choose your Diamond bet & tap Play!';
    bool lastWon = false;

    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF15112A),
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModal) => Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                '${game['icon_emoji'] ?? '🎮'} ${game['name']}',
                style: const TextStyle(color: Colors.white, fontSize: 19, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 12),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: const Color(0xFF0B0914),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: lastWon ? Colors.greenAccent : const Color(0xFF9C27B0)),
                ),
                child: Text(
                  resultText,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: lastWon ? Colors.greenAccent : Colors.amberAccent,
                    fontSize: 15,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Wrap(
                spacing: 8,
                children: [10, 50, 100, 500, 1000].map((b) {
                  final active = selectedBet == b;
                  return ChoiceChip(
                    label: Text('💎 $b'),
                    selected: active,
                    selectedColor: const Color(0xFFE91E63),
                    labelStyle: TextStyle(color: active ? Colors.white : Colors.white70, fontWeight: FontWeight.bold),
                    backgroundColor: Colors.white10,
                    onSelected: (_) => setModal(() => selectedBet = b),
                  );
                }).toList(),
              ),
              const SizedBox(height: 16),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFFE91E63),
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                  ),
                  onPressed: _playing
                      ? null
                      : () async {
                          setModal(() {
                            _playing = true;
                            resultText = 'Spinning... ✨';
                          });
                          try {
                            final res = await http
                                .post(
                                  Uri.parse(ApiConstants.gamePlay(game['game_key'].toString())),
                                  headers: await _headers(),
                                  body: jsonEncode({
                                    'bet_coins': selectedBet,
                                    if (widget.liveStreamId != null) 'live_stream_id': widget.liveStreamId,
                                  }),
                                )
                                .timeout(const Duration(seconds: 10));
                            final decoded = jsonDecode(res.body);
                            if (decoded is Map && decoded['status'] == true && decoded['data'] is Map) {
                              final d = Map<String, dynamic>.from(decoded['data']);
                              lastWon = d['won'] == true;
                              resultText = lastWon
                                  ? '${d['result_summary']}\n+${d['win_coins']} 💎 (Bal: ${d['balance_after']})'
                                  : '${d['result_summary']}\n(Bal: ${d['balance_after']})';
                            } else {
                              lastWon = false;
                              resultText = decoded['message']?.toString() ?? 'Insufficient balance';
                            }
                          } catch (_) {
                            lastWon = false;
                            resultText = 'Network error';
                          }
                          setModal(() => _playing = false);
                        },
                  child: const Text('PLAY NOW ⚡', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF0B0914),
      appBar: AppBar(
        backgroundColor: const Color(0xFF0B0914),
        foregroundColor: Colors.white,
        title: const Text('Games Center 🎮', style: TextStyle(fontWeight: FontWeight.bold)),
        actions: [IconButton(icon: const Icon(Icons.refresh_rounded), onPressed: _loadGames)],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator(color: Color(0xFFE91E63)))
          : _games.isEmpty
              ? const Center(child: Text('No active games enabled by Admin yet.', style: TextStyle(color: Colors.white54)))
              : GridView.builder(
                  padding: const EdgeInsets.all(14),
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 2,
                    mainAxisSpacing: 12,
                    crossAxisSpacing: 12,
                    childAspectRatio: 0.92,
                  ),
                  itemCount: _games.length,
                  itemBuilder: (_, i) {
                    final g = _games[i];
                    return InkWell(
                      onTap: () => _openPlaySheet(g),
                      borderRadius: BorderRadius.circular(18),
                      child: Container(
                        clipBehavior: Clip.antiAlias,
                        decoration: BoxDecoration(
                          color: const Color(0xFF15112A),
                          borderRadius: BorderRadius.circular(18),
                          border: Border.all(color: const Color(0xFF9C27B0).withValues(alpha: 0.5)),
                        ),
                        child: Column(
                          children: [
                            Expanded(
                              child: (g['thumbnail_url']?.toString().isNotEmpty ?? false)
                                  ? Image.network(
                                      g['thumbnail_url'].toString(),
                                      width: double.infinity,
                                      fit: BoxFit.cover,
                                      errorBuilder: (_, __, ___) => Center(
                                        child: Text(g['icon_emoji']?.toString() ?? '🎮', style: const TextStyle(fontSize: 44)),
                                      ),
                                    )
                                  : Center(
                                      child: Text(g['icon_emoji']?.toString() ?? '🎮', style: const TextStyle(fontSize: 44)),
                                    ),
                            ),
                            Padding(
                              padding: const EdgeInsets.fromLTRB(8, 8, 8, 10),
                              child: Column(
                                children: [
                                  Text(
                                    g['name']?.toString() ?? 'Game',
                                    textAlign: TextAlign.center,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 13),
                                  ),
                                  const SizedBox(height: 6),
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
                                    decoration: BoxDecoration(
                                      gradient: const LinearGradient(colors: [Color(0xFFE91E63), Color(0xFF9C27B0)]),
                                      borderRadius: BorderRadius.circular(14),
                                    ),
                                    child: const Text('Play ▶', style: TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.bold)),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
    );
  }
}
