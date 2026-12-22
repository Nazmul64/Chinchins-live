import 'package:flutter/material.dart';
import '../../../core/services/platform_engagement_api_service.dart';

/// Dynamic Games Hub Screen — Displays ONLY Admin-checked (`is_enabled = true`) games
/// from GET /api/games with built-in instant interactive play & live Diamond balance sync.
class GamesHubScreen extends StatefulWidget {
  final bool liveRoomOnly;
  final String? liveStreamId;

  const GamesHubScreen({
    super.key,
    this.liveRoomOnly = false,
    this.liveStreamId,
  });

  @override
  State<GamesHubScreen> createState() => _GamesHubScreenState();
}

class _GamesHubScreenState extends State<GamesHubScreen> {
  String _selectedCat = 'all';
  List<Map<String, dynamic>> _games = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _loadGames();
  }

  Future<void> _loadGames() async {
    setState(() => _loading = true);
    final list = await PlatformEngagementApiService.getGames(
      liveRoomOnly: widget.liveRoomOnly,
      category: _selectedCat,
    );
    if (!mounted) return;
    setState(() {
      _games = list;
      _loading = false;
    });
  }

  void _openQuickPlayModal(Map<String, dynamic> game) {
    int bet = int.tryParse(game['min_bet_coins']?.toString() ?? '10') ?? 10;
    if (bet < 10) bet = 10;
    bool playing = false;
    String statusText = 'Pick your bet & tap PLAY!';
    bool lastWin = false;
    List<String> reels = [
      game['icon_emoji']?.toString() ?? '🎮',
      '💎',
      game['icon_emoji']?.toString() ?? '🎮',
    ];

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF141028),
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => Padding(
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(width: 40, height: 4, decoration: BoxDecoration(color: Colors.white24, borderRadius: BorderRadius.circular(4))),
              const SizedBox(height: 14),
              Text(
                '${game['icon_emoji'] ?? '🎮'} ${game['name'] ?? 'Game'}',
                style: const TextStyle(color: Colors.white, fontSize: 19, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 6),
              Text(
                game['description']?.toString() ?? '',
                textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.white60, fontSize: 12),
              ),
              const SizedBox(height: 18),

              // Interactive Reel / Stage Display
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: reels.map((sym) => Container(
                  width: 72,
                  height: 72,
                  margin: const EdgeInsets.symmetric(horizontal: 6),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.07),
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(
                      color: lastWin ? Colors.greenAccent : const Color(0xFFE91E63).withValues(alpha: 0.7),
                      width: 1.5,
                    ),
                  ),
                  child: Center(child: Text(sym, style: const TextStyle(fontSize: 34))),
                )).toList(),
              ),
              const SizedBox(height: 14),
              Text(
                statusText,
                style: TextStyle(
                  color: lastWin ? Colors.greenAccent : const Color(0xFFFFD54F),
                  fontWeight: FontWeight.bold,
                  fontSize: 14,
                ),
              ),
              const SizedBox(height: 16),

              // Bet Amount Chips
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [10, 50, 100, 500].map((val) {
                  final sel = bet == val;
                  return ChoiceChip(
                    label: Text('💎 $val'),
                    selected: sel,
                    selectedColor: const Color(0xFFE91E63),
                    backgroundColor: Colors.white10,
                    labelStyle: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
                    onSelected: (_) => setModalState(() => bet = val),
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
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                  ),
                  onPressed: playing
                      ? null
                      : () async {
                          setModalState(() {
                            playing = true;
                            statusText = 'Playing...';
                          });
                          final res = await PlatformEngagementApiService.playGame(
                            slug: game['slug'].toString(),
                            betCoins: bet,
                            liveStreamId: widget.liveStreamId,
                          );
                          setModalState(() {
                            playing = false;
                            if (res['status'] == true && res['data'] is Map) {
                              final d = Map<String, dynamic>.from(res['data']);
                              lastWin = d['result_status'] == 'win';
                              statusText = res['message']?.toString() ?? 'Round Complete';
                              final payload = d['result_payload'];
                              if (payload is Map && payload['reels'] is List && (payload['reels'] as List).length == 3) {
                                reels = List<String>.from((payload['reels'] as List).map((e) => e.toString()));
                              }
                            } else {
                              lastWin = false;
                              statusText = res['message']?.toString() ?? 'Unable to play';
                            }
                          });
                        },
                  child: playing
                      ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                      : Text('⚡ PLAY NOW (💎 $bet)', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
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
    final cats = const [
      {'k': 'all', 'l': 'All'},
      {'k': 'lottery', 'l': 'Lottery'},
      {'k': 'crash', 'l': 'Crash'},
      {'k': 'slot', 'l': 'Slots'},
      {'k': 'card', 'l': 'Card'},
      {'k': 'arcade', 'l': 'Arcade'},
    ];

    return Scaffold(
      backgroundColor: const Color(0xFF0B0914),
      appBar: AppBar(
        backgroundColor: const Color(0xFF0B0914),
        foregroundColor: Colors.white,
        title: const Text('🎮 Games Center', style: TextStyle(fontWeight: FontWeight.bold)),
        actions: [IconButton(icon: const Icon(Icons.refresh_rounded), onPressed: _loadGames)],
      ),
      body: Column(
        children: [
          SizedBox(
            height: 44,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 14),
              children: cats.map((c) {
                final active = _selectedCat == c['k'];
                return Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ChoiceChip(
                    label: Text(c['l']!),
                    selected: active,
                    selectedColor: const Color(0xFF7C3AED),
                    backgroundColor: Colors.white10,
                    labelStyle: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w600),
                    onSelected: (_) {
                      setState(() => _selectedCat = c['k']!);
                      _loadGames();
                    },
                  ),
                );
              }).toList(),
            ),
          ),
          const SizedBox(height: 10),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator(color: Color(0xFFE91E63)))
                : _games.isEmpty
                    ? const Center(child: Text('No active games enabled by Admin.', style: TextStyle(color: Colors.white54)))
                    : GridView.builder(
                        padding: const EdgeInsets.all(14),
                        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: 2,
                          crossAxisSpacing: 12,
                          mainAxisSpacing: 12,
                          childAspectRatio: 0.92,
                        ),
                        itemCount: _games.length,
                        itemBuilder: (_, i) {
                          final g = _games[i];
                          return InkWell(
                            onTap: () => _openQuickPlayModal(g),
                            borderRadius: BorderRadius.circular(18),
                            child: Container(
                              padding: const EdgeInsets.all(14),
                              decoration: BoxDecoration(
                                gradient: LinearGradient(
                                  begin: Alignment.topLeft,
                                  end: Alignment.bottomRight,
                                  colors: [
                                    const Color(0xFF1F143A),
                                    const Color(0xFF120D24),
                                  ],
                                ),
                                borderRadius: BorderRadius.circular(18),
                                border: Border.all(color: const Color(0xFF9C27B0).withValues(alpha: 0.45)),
                              ),
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Text(g['icon_emoji']?.toString() ?? '🎮', style: const TextStyle(fontSize: 42)),
                                  const SizedBox(height: 10),
                                  Text(
                                    g['name']?.toString() ?? 'Game',
                                    textAlign: TextAlign.center,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 13),
                                  ),
                                  const SizedBox(height: 4),
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                                    decoration: BoxDecoration(
                                      color: const Color(0xFFE91E63).withValues(alpha: 0.25),
                                      borderRadius: BorderRadius.circular(12),
                                    ),
                                    child: Text(
                                      'PLAY • 💎 ${g['min_bet_coins'] ?? 10}+',
                                      style: const TextStyle(color: Color(0xFFFFD54F), fontSize: 10, fontWeight: FontWeight.bold),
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
