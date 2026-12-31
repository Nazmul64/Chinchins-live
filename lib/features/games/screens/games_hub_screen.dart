import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import '../../../core/services/live_sync_service.dart';
import '../services/game_session_api_service.dart';
import 'embedded_game_webview_screen.dart';

/// Chinchins Live Native Game Center (All 32 Existing Games via Embedded WebView).
/// Dynamically loads active & Flutter-enabled games from Laravel API.
/// Supports Featured Games, Recently Played, Categories, Search & Live Room Launch.
class GamesHubScreen extends StatefulWidget {
  final int? liveStreamId;
  final bool isHost;
  const GamesHubScreen({super.key, this.liveStreamId, this.isHost = false});

  @override
  State<GamesHubScreen> createState() => _GamesHubScreenState();
}

class _GamesHubScreenState extends State<GamesHubScreen> {
  List<Map<String, dynamic>> _games = [];
  List<Map<String, dynamic>> _featured = [];
  List<Map<String, dynamic>> _recent = [];
  List<Map<String, dynamic>> _categories = [];
  Map<String, dynamic>? _myXp;
  String _selectedCategory = 'all';
  String _searchQuery = '';
  bool _loading = true;
  bool _launching = false;
  final TextEditingController _searchCtrl = TextEditingController();
  StreamSubscription<LiveSyncEvent>? _liveSyncSub;

  @override
  void initState() {
    super.initState();
    _loadAll();
    _liveSyncSub = LiveSyncService.instance.onDomains({'games'}, () {
      if (mounted) _loadAll();
    });
  }

  @override
  void dispose() {
    _liveSyncSub?.cancel();
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadAll() async {
    setState(() => _loading = true);
    final inLive = widget.liveStreamId != null;
    final results = await Future.wait([
      GameSessionApiService.fetchGames(
        inLive: inLive,
        category: _selectedCategory,
        search: _searchQuery,
      ),
      if (!inLive) GameSessionApiService.fetchFeaturedGames() else Future.value(<Map<String, dynamic>>[]),
      if (!inLive) GameSessionApiService.fetchRecentGames() else Future.value(<Map<String, dynamic>>[]),
      GameSessionApiService.fetchCategories(),
    ]);
    final xpData = await GameSessionApiService.fetchMyXp();
    if (!mounted) return;
    setState(() {
      _games = results[0];
      _featured = results[1];
      _recent = results[2];
      _categories = results[3];
      _myXp = xpData;
      _loading = false;
    });
  }

  Future<void> _openLeaderboardSheet() async {
    final list = await GameSessionApiService.fetchLeaderboard();
    if (!mounted) return;
    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF130F26),
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (_) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(width: 42, height: 4, decoration: BoxDecoration(color: Colors.white24, borderRadius: BorderRadius.circular(4))),
            const SizedBox(height: 12),
            const Text('🏆 Free Games XP Leaderboard', style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold)),
            const SizedBox(height: 12),
            if (list.isEmpty)
              const Padding(
                padding: EdgeInsets.all(24),
                child: Text('Play any free game to climb the leaderboard!', style: TextStyle(color: Colors.white54)),
              )
            else
              Flexible(
                child: ListView.separated(
                  shrinkWrap: true,
                  itemCount: list.length,
                  separatorBuilder: (_, __) => const Divider(color: Colors.white10, height: 1),
                  itemBuilder: (_, i) {
                    final p = list[i];
                    return ListTile(
                      dense: true,
                      leading: CircleAvatar(
                        radius: 16,
                        backgroundColor: i == 0 ? Colors.amber : (i == 1 ? Colors.blueGrey : const Color(0xFF7C3AED)),
                        child: Text('#${p['rank']}', style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.bold)),
                      ),
                      title: Text(p['name']?.toString() ?? 'Player', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600, fontSize: 13)),
                      subtitle: Text('Lv.${p['game_level'] ?? 1} • ${p['games_played'] ?? 0} Played • ${p['games_won'] ?? 0} Wins', style: const TextStyle(color: Colors.white54, fontSize: 11)),
                      trailing: Text('${p['total_xp'] ?? 0} XP', style: const TextStyle(color: Colors.amberAccent, fontWeight: FontWeight.bold, fontSize: 13)),
                    );
                  },
                ),
              ),
          ],
        ),
      ),
    );
  }

  Future<void> _filterGames() async {
    final list = await GameSessionApiService.fetchGames(
      inLive: widget.liveStreamId != null,
      category: _selectedCategory,
      search: _searchQuery,
    );
    if (mounted) setState(() => _games = list);
  }

  Future<void> _launchEmbeddedGame(Map<String, dynamic> game) async {
    if (_launching) return;
    setState(() => _launching = true);

    try {
      String? webviewUrl;
      String? sessionUid;
      int xpAwarded = 0;
      final bool freePlay = (game['economy'] is Map) ? (game['economy']['free_play_mode'] == true) : true;

      if (widget.liveStreamId != null) {
        final modes = (game['supported_modes'] is List)
            ? List<String>.from(game['supported_modes'].map((e) => e.toString()))
            : <String>['shared_session'];
        final resp = await GameSessionApiService.startLiveRoomSession(
          roomId: widget.liveStreamId.toString(),
          gameId: int.tryParse(game['id'].toString()) ?? 0,
          gameplayMode: modes.first,
        );
        if (resp != null && resp['status'] == true && resp['data'] is Map) {
          final data = Map<String, dynamic>.from(resp['data']);
          webviewUrl = data['webview_url']?.toString();
          sessionUid = data['session_uid']?.toString();
        }
      } else {
        final resp = await GameSessionApiService.launchGame(
          game['slug']?.toString() ?? game['id'].toString(),
        );
        if (resp != null && resp['status'] == true) {
          webviewUrl = resp['webview_url']?.toString() ?? resp['direct_url']?.toString();
          sessionUid = resp['session_uid']?.toString();
          xpAwarded = int.tryParse(resp['xp_awarded']?.toString() ?? '0') ?? 0;
        }
      }

      webviewUrl ??= game['launch_url']?.toString();

      if (mounted && webviewUrl != null && webviewUrl.isNotEmpty) {
        await Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) => EmbeddedGameWebViewScreen(
              gameName: game['name']?.toString() ?? 'Game',
              gameUrl: webviewUrl!,
              sessionUid: sessionUid,
              liveRoomId: widget.liveStreamId?.toString(),
              freePlay: freePlay,
              isHost: widget.isHost,
              xpAwarded: xpAwarded,
            ),
          ),
        );
      } else if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('This game is currently unavailable.')),
        );
      }
    } finally {
      if (mounted) setState(() => _launching = false);
    }
  }

  Widget _buildThumbnailImage(String url, String fallbackEmoji) {
    final cleanPath = url.split('?').first.toLowerCase();
    if (cleanPath.endsWith('.svg')) {
      return SvgPicture.network(
        url,
        fit: BoxFit.contain,
        width: double.infinity,
        height: double.infinity,
        placeholderBuilder: (_) => Center(
          child: Text(fallbackEmoji, style: const TextStyle(fontSize: 42)),
        ),
      );
    }
    return Image.network(
      url,
      fit: BoxFit.contain,
      width: double.infinity,
      height: double.infinity,
      errorBuilder: (_, __, ___) => Center(
        child: Text(fallbackEmoji, style: const TextStyle(fontSize: 42)),
      ),
    );
  }

  Widget _buildGameCard(Map<String, dynamic> g) {
    final caps = g['capabilities'] is Map ? Map<String, dynamic>.from(g['capabilities']) : {};
    final econ = g['economy'] is Map ? Map<String, dynamic>.from(g['economy']) : {};
    final bool isFree = econ['free_play_mode'] != false;
    final String modeBadge = caps['multiplayer'] == true
        ? 'MULTI'
        : (caps['one_to_one'] == true ? '1v1' : 'SOLO');

    return InkWell(
      onTap: () => _launchEmbeddedGame(g),
      borderRadius: BorderRadius.circular(18),
      child: Container(
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: const Color(0xFF15112A),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: const Color(0xFF9C27B0).withValues(alpha: 0.45)),
        ),
        child: Column(
          children: [
            Expanded(
              child: Stack(
                fit: StackFit.expand,
                children: [
                  (g['thumbnail_url']?.toString().isNotEmpty ?? false)
                      ? Container(
                          color: const Color(0xFF0F172A),
                          child: _buildThumbnailImage(
                            g['thumbnail_url'].toString(),
                            g['icon_emoji']?.toString() ?? '🎮',
                          ),
                        )
                      : Center(
                          child: Text(g['icon_emoji']?.toString() ?? '🎮', style: const TextStyle(fontSize: 42)),
                        ),
                  Positioned(
                    top: 6,
                    left: 6,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                      decoration: BoxDecoration(
                        color: isFree ? Colors.green.withValues(alpha: 0.85) : Colors.amber.withValues(alpha: 0.9),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        isFree ? 'FREE' : 'LIVE',
                        style: const TextStyle(color: Colors.white, fontSize: 9, fontWeight: FontWeight.bold),
                      ),
                    ),
                  ),
                  Positioned(
                    top: 6,
                    right: 6,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.65),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        modeBadge,
                        style: const TextStyle(color: Colors.amberAccent, fontSize: 9, fontWeight: FontWeight.bold),
                      ),
                    ),
                  ),
                ],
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
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF0B0914),
      appBar: AppBar(
        backgroundColor: const Color(0xFF0B0914),
        foregroundColor: Colors.white,
        title: Text(
          widget.liveStreamId != null ? 'Live Room Games 🎮' : 'Games Center 🎮',
          style: const TextStyle(fontWeight: FontWeight.bold),
        ),
        actions: [
          IconButton(icon: const Icon(Icons.emoji_events_rounded, color: Colors.amberAccent), tooltip: 'Leaderboard', onPressed: _openLeaderboardSheet),
          IconButton(icon: const Icon(Icons.refresh_rounded), onPressed: _loadAll),
        ],
      ),
      body: Stack(
        children: [
          _loading
              ? const Center(child: CircularProgressIndicator(color: Color(0xFFE91E63)))
              : CustomScrollView(
                  slivers: [
                    // Free Entertainment XP Wallet Banner (Separate from Coin Wallet)
                    if (_myXp != null)
                      SliverToBoxAdapter(
                        child: Container(
                          margin: const EdgeInsets.fromLTRB(14, 6, 14, 6),
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                          decoration: BoxDecoration(
                            gradient: const LinearGradient(colors: [Color(0xFF2E1065), Color(0xFF831843)]),
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(color: Colors.white12),
                          ),
                          child: Row(
                            children: [
                              const Icon(Icons.bolt_rounded, color: Colors.amberAccent, size: 24),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      'Lv.${_myXp!['game_level'] ?? 1} • ${_myXp!['total_xp'] ?? 0} XP  (Rank #${_myXp!['global_rank'] ?? 1})',
                                      style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 13),
                                    ),
                                    const Text(
                                      '100% Free Entertainment • Entry Fee: 0 Coins',
                                      style: TextStyle(color: Colors.white70, fontSize: 11),
                                    ),
                                  ],
                                ),
                              ),
                              InkWell(
                                onTap: _openLeaderboardSheet,
                                child: Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                                  decoration: BoxDecoration(color: Colors.white12, borderRadius: BorderRadius.circular(12)),
                                  child: const Text('🏆 Rank', style: TextStyle(color: Colors.amberAccent, fontSize: 11, fontWeight: FontWeight.bold)),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    // Search Bar
                    SliverToBoxAdapter(
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(14, 6, 14, 10),
                        child: TextField(
                          controller: _searchCtrl,
                          style: const TextStyle(color: Colors.white, fontSize: 14),
                          onChanged: (v) {
                            _searchQuery = v;
                            _filterGames();
                          },
                          decoration: InputDecoration(
                            hintText: 'Search 32 games...',
                            hintStyle: const TextStyle(color: Colors.white38),
                            prefixIcon: const Icon(Icons.search_rounded, color: Colors.white54),
                            filled: true,
                            fillColor: const Color(0xFF16122B),
                            contentPadding: const EdgeInsets.symmetric(vertical: 0, horizontal: 16),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(24),
                              borderSide: BorderSide.none,
                            ),
                          ),
                        ),
                      ),
                    ),

                    // Category Chips
                    SliverToBoxAdapter(
                      child: SizedBox(
                        height: 40,
                        child: ListView(
                          scrollDirection: Axis.horizontal,
                          padding: const EdgeInsets.symmetric(horizontal: 14),
                          children: [
                            Padding(
                              padding: const EdgeInsets.only(right: 8),
                              child: ChoiceChip(
                                label: const Text('All'),
                                selected: _selectedCategory == 'all',
                                selectedColor: const Color(0xFFE91E63),
                                backgroundColor: const Color(0xFF16122B),
                                labelStyle: TextStyle(color: _selectedCategory == 'all' ? Colors.white : Colors.white70, fontSize: 12),
                                onSelected: (_) {
                                  setState(() => _selectedCategory = 'all');
                                  _filterGames();
                                },
                              ),
                            ),
                            ..._categories.map((c) {
                              final key = c['key']?.toString() ?? '';
                              final selected = _selectedCategory == key;
                              return Padding(
                                padding: const EdgeInsets.only(right: 8),
                                child: ChoiceChip(
                                  label: Text('${c['emoji'] ?? '🎮'} ${c['name'] ?? key}'),
                                  selected: selected,
                                  selectedColor: const Color(0xFFE91E63),
                                  backgroundColor: const Color(0xFF16122B),
                                  labelStyle: TextStyle(color: selected ? Colors.white : Colors.white70, fontSize: 12),
                                  onSelected: (_) {
                                    setState(() => _selectedCategory = key);
                                    _filterGames();
                                  },
                                ),
                              );
                            }),
                          ],
                        ),
                      ),
                    ),

                    // Featured Games Strip
                    if (_featured.isNotEmpty && _searchQuery.isEmpty && _selectedCategory == 'all')
                      SliverToBoxAdapter(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Padding(
                              padding: EdgeInsets.fromLTRB(14, 14, 14, 8),
                              child: Text('⭐ Featured Games', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 15)),
                            ),
                            SizedBox(
                              height: 150,
                              child: ListView.separated(
                                scrollDirection: Axis.horizontal,
                                padding: const EdgeInsets.symmetric(horizontal: 14),
                                itemCount: _featured.length,
                                separatorBuilder: (_, __) => const SizedBox(width: 10),
                                itemBuilder: (_, i) => SizedBox(width: 130, child: _buildGameCard(_featured[i])),
                              ),
                            ),
                          ],
                        ),
                      ),

                    // Recently Played Strip
                    if (_recent.isNotEmpty && _searchQuery.isEmpty && _selectedCategory == 'all')
                      SliverToBoxAdapter(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Padding(
                              padding: EdgeInsets.fromLTRB(14, 14, 14, 8),
                              child: Text('🕒 Recently Played', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 15)),
                            ),
                            SizedBox(
                              height: 145,
                              child: ListView.separated(
                                scrollDirection: Axis.horizontal,
                                padding: const EdgeInsets.symmetric(horizontal: 14),
                                itemCount: _recent.length,
                                separatorBuilder: (_, __) => const SizedBox(width: 10),
                                itemBuilder: (_, i) => SizedBox(width: 125, child: _buildGameCard(_recent[i])),
                              ),
                            ),
                          ],
                        ),
                      ),

                    // All Games Grid Header
                    SliverToBoxAdapter(
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(14, 14, 14, 8),
                        child: Text(
                          '🎮 All Games (${_games.length})',
                          style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 15),
                        ),
                      ),
                    ),

                    if (_games.isEmpty)
                      const SliverFillRemaining(
                        child: Center(
                          child: Text('No active games enabled by Admin yet.', style: TextStyle(color: Colors.white54)),
                        ),
                      )
                    else
                      SliverPadding(
                        padding: const EdgeInsets.fromLTRB(14, 0, 14, 24),
                        sliver: SliverGrid(
                          delegate: SliverChildBuilderDelegate(
                            (_, i) => _buildGameCard(_games[i]),
                            childCount: _games.length,
                          ),
                          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                            crossAxisCount: 2,
                            mainAxisSpacing: 12,
                            crossAxisSpacing: 12,
                            childAspectRatio: 0.90,
                          ),
                        ),
                      ),
                  ],
                ),
          if (_launching)
            Container(
              color: Colors.black54,
              child: const Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    CircularProgressIndicator(color: Color(0xFFE91E63)),
                    SizedBox(height: 12),
                    Text('Launching game inside Chinchins Live...', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}
