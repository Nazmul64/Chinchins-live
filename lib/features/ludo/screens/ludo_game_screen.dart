import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../../core/models/gift_item.dart';
import '../../../core/services/gifts_api_service.dart';
import '../../auth/services/auth_api_service.dart';
import '../../call/services/call_api_service.dart';
import '../../call/widgets/gift_animation_overlay.dart';
import '../models/ludo_models.dart';
import '../services/ludo_api_service.dart';
import '../widgets/ludo_board_widget.dart';

/// SRS Complete Layer-Based Live Streaming Ludo Game Screen
/// Layers:
/// 1. Live Stream / Gradient Backdrop
/// 2. 4 Player Profile Cards around the Board (Avatar, Coins, Score, Glow Turn Indicator, Mic/Offline, Tap Popup)
/// 3. Server-Authoritative Ludo Board + 20s Turn Timer + 2v2 Team Scoreboard
/// 4. Floating Live Chat & Quick-Chat Strip
/// 5. Live Gift Animation Overlay (GiftAnimationOverlay) + Recipient Gift Picker
/// 6. Bottom Live Controls (Mic, Camera, Dice, Gift, Share, Surrender/Exit)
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
  final GlobalKey<GiftAnimationOverlayState> _giftOverlayKey = GlobalKey<GiftAnimationOverlayState>();
  final TextEditingController _chatCtrl = TextEditingController();

  late LudoRoomState _state;
  Timer? _syncTimer;
  Timer? _countdownTimer;
  int? _myUserId;
  int _quarterTurns = 0;
  int _localCountdown = 20;
  int _lastSeenGiftMsgId = 0;
  bool _rolling = false;
  bool _moving = false;
  bool _victoryShown = false;
  bool _isMuted = false;
  bool _isCameraOn = false;
  bool _soundEnabled = true;
  bool _showChatOverlay = true;

  @override
  void initState() {
    super.initState();
    _state = widget.initialState;
    _localCountdown = _state.match?.turnSecondsRemaining ?? _state.room.turnTimerSeconds;
    _seedLastGiftMessageId(_state.messages);
    _loadMe();
    _syncTimer = Timer.periodic(const Duration(milliseconds: 1200), (_) => _syncState());
    _countdownTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      if (_state.match?.status == 'playing' && _localCountdown > 0) {
        setState(() => _localCountdown--);
      }
    });
  }

  @override
  void dispose() {
    _syncTimer?.cancel();
    _countdownTimer?.cancel();
    _chatCtrl.dispose();
    super.dispose();
  }

  void _seedLastGiftMessageId(List<LudoChatMessageModel> msgs) {
    for (final m in msgs) {
      if (m.type == 'gift' && m.id > _lastSeenGiftMsgId) {
        _lastSeenGiftMsgId = m.id;
      }
    }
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

    // Protect against stale state_version
    final currVer = _state.match?.stateVersion ?? 0;
    final nextVer = next.match?.stateVersion ?? 0;
    if (nextVer > 0 && nextVer < currVer) return;

    // Trigger GiftAnimationOverlay for any newly received gift messages
    for (final m in next.messages) {
      if (m.type == 'gift' && m.id > _lastSeenGiftMsgId) {
        _lastSeenGiftMsgId = m.id;
        _giftOverlayKey.currentState?.playGiftAnimation(
          ActiveGiftAnimation(
            id: 'ludo_gift_${m.id}',
            giftName: (m.meta['gift_name'] ?? 'Gift').toString(),
            giftEmoji: '🎁',
            giftIconUrl: m.meta['gift_icon']?.toString(),
            senderName: (m.meta['sender_name'] ?? m.username).toString(),
            coins: int.tryParse('${m.meta['total_coins']}') ?? 0,
            combo: int.tryParse('${m.meta['quantity']}') ?? 1,
          ),
        );
      }
    }

    setState(() {
      _state = next;
      if (next.match != null) {
        _localCountdown = next.match!.turnSecondsRemaining;
      }
    });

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
    });
    try {
      final res = await LudoApiService.rollDice(widget.roomId);
      if (!mounted) return;
      if (res['state'] is Map) {
        _state = LudoRoomState.fromJson(Map<String, dynamic>.from(res['state']));
        _localCountdown = _state.match?.turnSecondsRemaining ?? _state.room.turnTimerSeconds;
      }
      setState(() {
        _rolling = false;
      });
    } catch (e) {
      if (mounted) {
        setState(() => _rolling = false);
        _toast(e.toString().replaceFirst('Exception: ', ''));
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
        _localCountdown = _state.match?.turnSecondsRemaining ?? _state.room.turnTimerSeconds;
      }
      if (res['extra_turn'] == true) {
        _toast('Bonus Roll!');
      }
      setState(() {
        _moving = false;
      });
      if (_state.match?.status == 'finished' && !_victoryShown) {
        _victoryShown = true;
        _showVictorySheet(_state.match!.results);
      }
    } catch (e) {
      if (mounted) {
        setState(() => _moving = false);
        _toast(e.toString().replaceFirst('Exception: ', ''));
      }
    }
  }

  Future<void> _sendChat(String text, {String type = 'chat'}) async {
    final clean = text.trim();
    if (clean.isEmpty) return;
    _chatCtrl.clear();
    try {
      await LudoApiService.sendChat(widget.roomId, clean, type: type);
      await _syncState();
    } catch (e) {
      _toast(e.toString().replaceFirst('Exception: ', ''));
    }
  }

  Future<void> _toggleMic() async {
    final next = !_isMuted;
    setState(() => _isMuted = next);
    await LudoApiService.updateMedia(widget.roomId, isMuted: next);
  }

  Future<void> _toggleCamera() async {
    final next = !_isCameraOn;
    setState(() => _isCameraOn = next);
    await LudoApiService.updateMedia(widget.roomId, isCameraEnabled: next);
  }

  Future<void> _confirmSurrender() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF1A1036),
        title: const Text('Surrender Match?', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800)),
        content: const Text('You will forfeit your remaining tokens in this Ludo match.', style: TextStyle(color: Colors.white70)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFFEF4444)),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Surrender', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
    if (ok == true) {
      try {
        final next = await LudoApiService.surrender(widget.roomId);
        if (mounted && next != null) {
          setState(() => _state = next);
        }
      } catch (e) {
        _toast(e.toString().replaceFirst('Exception: ', ''));
      }
    }
  }

  void _toast(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(msg), duration: const Duration(seconds: 2)),
    );
  }

  Color _colorFor(String c) {
    switch (c.toLowerCase()) {
      case 'red':
        return const Color(0xFFE32828);
      case 'green':
        return const Color(0xFF149E52);
      case 'yellow':
        return const Color(0xFFF6B71E);
      case 'blue':
        return const Color(0xFF2167DC);
      default:
        return Colors.white54;
    }
  }

  String _formatCoins(int coins) {
    if (coins >= 1000000) return '${(coins / 1000000).toStringAsFixed(1)}M';
    if (coins >= 1000) return '${(coins / 1000).toStringAsFixed(1)}K';
    return '$coins';
  }

  LudoPlayerModel? _playerByColor(String color) {
    for (final p in _state.players) {
      if (p.color == color) return p;
    }
    return null;
  }

  /// SRS 3.5: Player Interaction Popup on tapping any player avatar
  void _showPlayerPopup(LudoPlayerModel player) {
    final isMe = player.userId == _myUserId;
    bool isFollowing = false;
    bool loadingFollow = !isMe;

    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF170F30),
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) {
          if (loadingFollow) {
            loadingFollow = false;
            CallApiService.getFollowStatus(player.userId.toString()).then((res) {
              if (ctx.mounted) {
                setModalState(() => isFollowing = res['is_following'] == true);
              }
            }).catchError((_) {});
          }

          return Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(width: 40, height: 4, decoration: BoxDecoration(color: Colors.white24, borderRadius: BorderRadius.circular(2))),
                const SizedBox(height: 16),
                CircleAvatar(
                  radius: 34,
                  backgroundColor: _colorFor(player.color),
                  backgroundImage: (player.avatarUrl != null && player.avatarUrl!.isNotEmpty) ? NetworkImage(player.avatarUrl!) : null,
                  child: (player.avatarUrl == null || player.avatarUrl!.isEmpty)
                      ? Text(player.username.isNotEmpty ? player.username[0].toUpperCase() : 'P',
                          style: const TextStyle(color: Colors.white, fontSize: 24, fontWeight: FontWeight.w900))
                      : null,
                ),
                const SizedBox(height: 10),
                Text(player.username, style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w900)),
                const SizedBox(height: 4),
                Text(
                  'ID: ${player.userId} • ${player.color.toUpperCase()}${player.teamId != null ? ' • Team ${player.teamId}' : ''} • Score: ${player.score}',
                  style: const TextStyle(color: Colors.white70, fontSize: 12),
                ),
                const SizedBox(height: 6),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Icon(Icons.monetization_on_rounded, color: Color(0xFFF8C636), size: 16),
                    const SizedBox(width: 4),
                    Text('${_formatCoins(player.coins)} Coins', style: const TextStyle(color: Color(0xFFF8C636), fontWeight: FontWeight.w800, fontSize: 13)),
                  ],
                ),
                const SizedBox(height: 18),
                if (!isMe)
                  Row(
                    children: [
                      Expanded(
                        child: ElevatedButton.icon(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: isFollowing ? Colors.white12 : const Color(0xFFEC4899),
                            foregroundColor: Colors.white,
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                          ),
                          icon: Icon(isFollowing ? Icons.check_rounded : Icons.person_add_alt_1_rounded, size: 18),
                          label: Text(isFollowing ? 'Following' : 'Follow', style: const TextStyle(fontWeight: FontWeight.w800)),
                          onPressed: () async {
                            final nextFollow = !isFollowing;
                            setModalState(() => isFollowing = nextFollow);
                            if (nextFollow) {
                              await CallApiService.followUser(player.userId.toString(), source: 'live');
                            } else {
                              await CallApiService.unfollowUser(player.userId.toString());
                            }
                          },
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: ElevatedButton.icon(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFFF8C636),
                            foregroundColor: const Color(0xFF162238),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                          ),
                          icon: const Icon(Icons.card_giftcard_rounded, size: 18),
                          label: const Text('Send Gift', style: TextStyle(fontWeight: FontWeight.w900)),
                          onPressed: () {
                            Navigator.pop(ctx);
                            _showLudoGiftSheet(targetPlayer: player);
                          },
                        ),
                      ),
                    ],
                  ),
                if (!isMe) ...[
                  const SizedBox(height: 10),
                  TextButton.icon(
                    onPressed: () async {
                      Navigator.pop(ctx);
                      try {
                        await LudoApiService.reportPlayer(widget.roomId, reportedUserId: player.userId, reason: 'Inappropriate behavior / cheating');
                        _toast('Player reported to moderators.');
                      } catch (e) {
                        _toast(e.toString().replaceFirst('Exception: ', ''));
                      }
                    },
                    icon: const Icon(Icons.flag_rounded, color: Colors.redAccent, size: 18),
                    label: const Text('Report Player', style: TextStyle(color: Colors.redAccent, fontWeight: FontWeight.w700)),
                  ),
                ],
              ],
            ),
          );
        },
      ),
    );
  }

  /// SRS 7.1-7.5: Ludo Live Gift Sheet with Recipient Selection (Host / Player / All Players)
  Future<void> _showLudoGiftSheet({LudoPlayerModel? targetPlayer}) async {
    final catalog = await GiftsApiService.getGiftsCatalog();
    final gifts = catalog.isNotEmpty ? catalog : GiftsApiService.getFallbackGifts();
    if (!mounted) return;

    int? selectedReceiverId = targetPlayer?.userId ?? _state.room.hostId;
    bool sendToAll = false;
    GiftItem? selectedGift = gifts.isNotEmpty ? gifts.first : null;
    int quantity = 1;
    bool sending = false;

    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF140D2A),
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(child: Container(width: 40, height: 4, decoration: BoxDecoration(color: Colors.white24, borderRadius: BorderRadius.circular(2)))),
                const SizedBox(height: 10),
                const Text('🎁 Send Live Gift', style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w900)),
                const SizedBox(height: 10),
                // Recipient Selector Chips
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      ChoiceChip(
                        label: const Text('All Players', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800)),
                        selected: sendToAll,
                        selectedColor: const Color(0xFFEC4899),
                        backgroundColor: Colors.white10,
                        labelStyle: const TextStyle(color: Colors.white),
                        onSelected: (_) => setModalState(() => sendToAll = true),
                      ),
                      const SizedBox(width: 6),
                      ..._state.players.where((p) => p.userId != _myUserId).map((p) {
                        final active = !sendToAll && selectedReceiverId == p.userId;
                        return Padding(
                          padding: const EdgeInsets.only(right: 6),
                          child: ChoiceChip(
                            label: Text(p.username, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800)),
                            selected: active,
                            selectedColor: _colorFor(p.color),
                            backgroundColor: Colors.white10,
                            labelStyle: const TextStyle(color: Colors.white),
                            onSelected: (_) => setModalState(() {
                              sendToAll = false;
                              selectedReceiverId = p.userId;
                            }),
                          ),
                        );
                      }),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                SizedBox(
                  height: 190,
                  child: GridView.builder(
                    gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: 4,
                      childAspectRatio: 0.85,
                      crossAxisSpacing: 8,
                      mainAxisSpacing: 8,
                    ),
                    itemCount: gifts.length,
                    itemBuilder: (_, idx) {
                      final g = gifts[idx];
                      final isSel = selectedGift?.id == g.id;
                      return GestureDetector(
                        onTap: () => setModalState(() => selectedGift = g),
                        child: Container(
                          padding: const EdgeInsets.all(6),
                          decoration: BoxDecoration(
                            color: isSel ? const Color(0xFFEC4899).withValues(alpha: 0.25) : Colors.white.withValues(alpha: 0.06),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: isSel ? const Color(0xFFF8C636) : Colors.white12, width: isSel ? 1.8 : 1),
                          ),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              if (g.iconUrl.isNotEmpty)
                                Image.network(g.iconUrl, width: 34, height: 34, errorBuilder: (_, _, _) => Text(g.emoji, style: const TextStyle(fontSize: 26)))
                              else
                                Text(g.emoji, style: const TextStyle(fontSize: 26)),
                              const SizedBox(height: 4),
                              Text(g.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.w700)),
                              Text('🪙 ${g.coins}', style: const TextStyle(color: Color(0xFFF8C636), fontSize: 10, fontWeight: FontWeight.w900)),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    ...[1, 5, 10].map((q) => Padding(
                          padding: const EdgeInsets.only(right: 6),
                          child: GestureDetector(
                            onTap: () => setModalState(() => quantity = q),
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                              decoration: BoxDecoration(
                                color: quantity == q ? const Color(0xFFF8C636) : Colors.white10,
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Text('×$q', style: TextStyle(color: quantity == q ? const Color(0xFF162238) : Colors.white, fontWeight: FontWeight.w900, fontSize: 12)),
                            ),
                          ),
                        )),
                    const Spacer(),
                    ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFFEC4899),
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                        padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 11),
                      ),
                      onPressed: (sending || selectedGift == null)
                          ? null
                          : () async {
                              setModalState(() => sending = true);
                              try {
                                final ev = await LudoApiService.sendGift(
                                  widget.roomId,
                                  giftId: int.tryParse(selectedGift!.id) ?? 1,
                                  receiverId: sendToAll ? null : selectedReceiverId,
                                  quantity: quantity,
                                  sendToAll: sendToAll,
                                );
                                if (ctx.mounted) Navigator.pop(ctx);
                                _giftOverlayKey.currentState?.playGiftAnimation(
                                  ActiveGiftAnimation(
                                    id: 'local_gift_${DateTime.now().millisecondsSinceEpoch}',
                                    giftName: (ev['gift_name'] ?? selectedGift!.name).toString(),
                                    giftEmoji: selectedGift!.emoji,
                                    giftIconUrl: ev['gift_icon']?.toString() ?? selectedGift!.iconUrl,
                                    senderName: (ev['sender_name'] ?? 'You').toString(),
                                    coins: int.tryParse('${ev['total_coins']}') ?? (selectedGift!.coins * quantity),
                                    combo: quantity,
                                  ),
                                );
                                _syncState();
                              } catch (e) {
                                setModalState(() => sending = false);
                                _toast(e.toString().replaceFirst('Exception: ', ''));
                              }
                            },
                      child: sending
                          ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                          : const Text('SEND GIFT', style: TextStyle(fontWeight: FontWeight.w900)),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _showVictorySheet(List<LudoResultModel> results) {
    final winTeam = _state.match?.winningTeam;
    showModalBottomSheet(
      context: context,
      isDismissible: false,
      backgroundColor: const Color(0xFF170F30),
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (ctx) => Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('🏆', style: TextStyle(fontSize: 44)),
            const SizedBox(height: 6),
            Text(
              winTeam != null ? 'Team $winTeam Wins!' : 'Match Complete!',
              style: const TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.w900),
            ),
            const SizedBox(height: 12),
            ...results.map((r) => ListTile(
                  dense: true,
                  leading: CircleAvatar(
                    backgroundColor: r.finalRank == 1 ? const Color(0xFFF8C636) : Colors.white12,
                    child: Text('#${r.finalRank}', style: TextStyle(color: r.finalRank == 1 ? Colors.black : Colors.white, fontWeight: FontWeight.w900)),
                  ),
                  title: Text(r.username, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800)),
                  subtitle: Text('${r.totalMoves} moves • ${r.capturedTokens} captures', style: const TextStyle(color: Colors.white60, fontSize: 12)),
                  trailing: Text('+${r.xpAwarded} XP', style: const TextStyle(color: Color(0xFFF8C636), fontWeight: FontWeight.w900)),
                )),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () {
                      Navigator.pop(ctx);
                      Navigator.pop(context);
                    },
                    style: OutlinedButton.styleFrom(foregroundColor: Colors.white, side: const BorderSide(color: Colors.white24)),
                    child: const Text('Back to Room'),
                  ),
                ),
                const SizedBox(width: 10),
                if (_state.room.hostId == _myUserId)
                  Expanded(
                    child: ElevatedButton(
                      onPressed: () async {
                        Navigator.pop(ctx);
                        try {
                          final next = await LudoApiService.rematch(widget.roomId);
                          if (mounted && next != null) {
                            setState(() {
                              _state = next;
                              _victoryShown = false;
                            });
                          }
                        } catch (e) {
                          _toast(e.toString().replaceFirst('Exception: ', ''));
                        }
                      },
                      style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFFF8C636), foregroundColor: const Color(0xFF162238)),
                      child: const Text('Play Again', style: TextStyle(fontWeight: FontWeight.w900)),
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPlayerProfileCard(LudoPlayerModel? p, String cornerColor, {required bool alignRight}) {
    if (p == null) {
      return Expanded(
        child: Container(
          height: 54,
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.04),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: _colorFor(cornerColor).withValues(alpha: 0.25)),
          ),
          child: Center(
            child: Text('Open Seat', style: TextStyle(color: Colors.white.withValues(alpha: 0.35), fontSize: 11, fontWeight: FontWeight.w600)),
          ),
        ),
      );
    }

    final isTurn = _state.match?.currentTurnPlayerId == p.id && _state.match?.status == 'playing';
    final isOffline = p.connectionStatus != 'online';
    final accent = _colorFor(p.color);

    final avatar = Stack(
      clipBehavior: Clip.none,
      children: [
        Container(
          padding: const EdgeInsets.all(2),
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(color: isTurn ? const Color(0xFFF8C636) : accent, width: isTurn ? 2.5 : 2),
            boxShadow: isTurn ? [BoxShadow(color: const Color(0xFFF8C636).withValues(alpha: 0.7), blurRadius: 10)] : null,
          ),
          child: Opacity(
            opacity: isOffline ? 0.45 : 1.0,
            child: CircleAvatar(
              radius: 17,
              backgroundColor: accent.withValues(alpha: 0.4),
              backgroundImage: (p.avatarUrl != null && p.avatarUrl!.isNotEmpty) ? NetworkImage(p.avatarUrl!) : null,
              child: (p.avatarUrl == null || p.avatarUrl!.isEmpty)
                  ? Text(p.username.isNotEmpty ? p.username[0].toUpperCase() : 'P',
                      style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 13))
                  : null,
            ),
          ),
        ),
        if (p.isMuted)
          Positioned(
            right: -2,
            bottom: -2,
            child: Container(
              padding: const EdgeInsets.all(2),
              decoration: const BoxDecoration(color: Color(0xFFEF4444), shape: BoxShape.circle),
              child: const Icon(Icons.mic_off_rounded, color: Colors.white, size: 10),
            ),
          ),
        if (p.teamId != null)
          Positioned(
            left: -4,
            top: -4,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
              decoration: BoxDecoration(
                color: p.teamId == 1 ? const Color(0xFFE32828) : const Color(0xFF149E52),
                borderRadius: BorderRadius.circular(6),
              ),
              child: Text('T${p.teamId}', style: const TextStyle(color: Colors.white, fontSize: 8, fontWeight: FontWeight.w900)),
            ),
          ),
      ],
    );

    final info = Expanded(
      child: Column(
        crossAxisAlignment: alignRight ? CrossAxisAlignment.end : CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Row(
            mainAxisAlignment: alignRight ? MainAxisAlignment.end : MainAxisAlignment.start,
            children: [
              if (isTurn) const Icon(Icons.arrow_right_rounded, color: Color(0xFFF8C636), size: 16),
              Flexible(
                child: Text(
                  p.username,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w800),
                ),
              ),
            ],
          ),
          const SizedBox(height: 2),
          Row(
            mainAxisAlignment: alignRight ? MainAxisAlignment.end : MainAxisAlignment.start,
            children: [
              Text('🪙 ${_formatCoins(p.coins)}', style: const TextStyle(color: Color(0xFFF8C636), fontSize: 10, fontWeight: FontWeight.w800)),
              const SizedBox(width: 6),
              Text('${p.score}p', style: const TextStyle(color: Colors.white60, fontSize: 10, fontWeight: FontWeight.w700)),
              if (isTurn) ...[
                const SizedBox(width: 5),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                  decoration: BoxDecoration(color: const Color(0xFFF8C636), borderRadius: BorderRadius.circular(6)),
                  child: Text('${_localCountdown}s', style: const TextStyle(color: Color(0xFF162238), fontSize: 9, fontWeight: FontWeight.w900)),
                ),
              ],
            ],
          ),
        ],
      ),
    );

    return Expanded(
      child: GestureDetector(
        onTap: () => _showPlayerPopup(p),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 220),
          height: 54,
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
          decoration: BoxDecoration(
            color: isTurn ? accent.withValues(alpha: 0.28) : Colors.black.withValues(alpha: 0.35),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: isTurn ? const Color(0xFFF8C636) : accent.withValues(alpha: 0.55),
              width: isTurn ? 1.8 : 1,
            ),
            boxShadow: isTurn ? [BoxShadow(color: const Color(0xFFF8C636).withValues(alpha: 0.25), blurRadius: 10)] : null,
          ),
          child: Row(
            children: alignRight ? [info, const SizedBox(width: 8), avatar] : [avatar, const SizedBox(width: 8), info],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final match = _state.match;
    final turnPlayer = _state.players.where((p) => p.id == match?.currentTurnPlayerId).firstOrNull;
    final dice = match?.lastDiceValue;
    final validTokenIds = _isMyTurn && (match?.awaitingMove == true)
        ? (match?.validMoves.map((m) => m.tokenId).toSet() ?? <int>{})
        : <int>{};

    return GiftAnimationOverlay(
      key: _giftOverlayKey,
      child: Scaffold(
        backgroundColor: const Color(0xFF0E0720),
        body: Container(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              colors: [Color(0xFF1E0B3B), Color(0xFF110A26), Color(0xFF0A122C)],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
          ),
          child: SafeArea(
            child: Column(
              children: [
                // LAYER 1: Live Top Header (LIVE badge, Room Code, Spectators, Controls)
                Padding(
                  padding: const EdgeInsets.fromLTRB(10, 6, 10, 4),
                  child: Row(
                    children: [
                      GestureDetector(
                        onTap: () => Navigator.pop(context),
                        child: Container(
                          padding: const EdgeInsets.all(7),
                          decoration: BoxDecoration(color: Colors.white12, borderRadius: BorderRadius.circular(12)),
                          child: const Icon(Icons.arrow_back_ios_new_rounded, color: Colors.white, size: 16),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                        decoration: BoxDecoration(
                          gradient: const LinearGradient(colors: [Color(0xFFEC4899), Color(0xFFEF4444)]),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: const Text('LIVE', style: TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.w900)),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Ludo ${_state.room.gameMode.toUpperCase()} • #${_state.room.roomCode}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 13),
                            ),
                            Text(
                              '👁 ${_state.room.spectatorsCount + _state.players.length} watching${match != null && match.totalGiftsCoins > 0 ? ' • 🎁 ${_formatCoins(match.totalGiftsCoins)}' : ''}',
                              style: const TextStyle(color: Colors.white60, fontSize: 10),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        visualDensity: VisualDensity.compact,
                        tooltip: 'Rotate Board',
                        icon: const Icon(Icons.rotate_right_rounded, color: Color(0xFFF8C636), size: 20),
                        onPressed: () => setState(() => _quarterTurns = (_quarterTurns + 1) % 4),
                      ),
                      IconButton(
                        visualDensity: VisualDensity.compact,
                        tooltip: 'Toggle Sound',
                        icon: Icon(_soundEnabled ? Icons.volume_up_rounded : Icons.volume_off_rounded, color: Colors.white70, size: 20),
                        onPressed: () => setState(() => _soundEnabled = !_soundEnabled),
                      ),
                      if (!widget.isSpectator && match?.status == 'playing')
                        IconButton(
                          visualDensity: VisualDensity.compact,
                          tooltip: 'Surrender',
                          icon: const Icon(Icons.flag_outlined, color: Colors.redAccent, size: 20),
                          onPressed: _confirmSurrender,
                        ),
                    ],
                  ),
                ),

                // Optional 2v2 Team Scoreboard Strip
                if (_state.room.gameMode == '2v2' && match?.teamScores != null)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.08),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text('🔴🟡 Team 1: ${match!.teamScores!['1'] ?? 0} pts',
                              style: const TextStyle(color: Color(0xFFF8C636), fontSize: 11, fontWeight: FontWeight.w800)),
                          const Text('2 vs 2', style: TextStyle(color: Colors.white54, fontSize: 10, fontWeight: FontWeight.w900)),
                          Text('🟢🔵 Team 2: ${match.teamScores!['2'] ?? 0} pts',
                              style: const TextStyle(color: Color(0xFF4ADE80), fontSize: 11, fontWeight: FontWeight.w800)),
                        ],
                      ),
                    ),
                  ),

                // LAYER 2A: Top 2 Player Profile Cards (Red TL, Green TR)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  child: Row(
                    children: [
                      _buildPlayerProfileCard(_playerByColor('red'), 'red', alignRight: false),
                      const SizedBox(width: 8),
                      _buildPlayerProfileCard(_playerByColor('green'), 'green', alignRight: true),
                    ],
                  ),
                ),

                // LAYER 3: Center Ludo Board
                Expanded(
                  child: Center(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      child: LudoBoardWidget(
                        players: _state.players,
                        tokens: match?.tokens ?? const [],
                        movableTokenIds: validTokenIds,
                        quarterTurns: _quarterTurns,
                        onTokenTap: _onTokenTap,
                      ),
                    ),
                  ),
                ),

                // LAYER 2B: Bottom 2 Player Profile Cards (Blue BL, Yellow BR)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  child: Row(
                    children: [
                      _buildPlayerProfileCard(_playerByColor('blue'), 'blue', alignRight: false),
                      const SizedBox(width: 8),
                      _buildPlayerProfileCard(_playerByColor('yellow'), 'yellow', alignRight: true),
                    ],
                  ),
                ),

                // LAYER 4: Floating Live Chat Feed & Quick-Chat Chips
                if (_showChatOverlay)
                  Container(
                    height: 68,
                    margin: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.38),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: Colors.white12),
                    ),
                    child: _state.messages.isEmpty
                        ? const Center(
                            child: Text('Live Room Chat — Say hello or send a gift! 🎁', style: TextStyle(color: Colors.white38, fontSize: 11)),
                          )
                        : ListView.builder(
                            reverse: true,
                            itemCount: _state.messages.length,
                            itemBuilder: (_, idx) {
                              final msg = _state.messages[_state.messages.length - 1 - idx];
                              final isGift = msg.type == 'gift';
                              final isSys = msg.type == 'system';
                              return Padding(
                                padding: const EdgeInsets.symmetric(vertical: 1.5),
                                child: RichText(
                                  text: TextSpan(
                                    style: const TextStyle(fontSize: 11, height: 1.25),
                                    children: [
                                      if (!isSys && !isGift)
                                        TextSpan(
                                          text: '${msg.username}: ',
                                          style: const TextStyle(color: Color(0xFFF8C636), fontWeight: FontWeight.w800),
                                        ),
                                      TextSpan(
                                        text: isGift ? '🎁 ${msg.message}' : msg.message,
                                        style: TextStyle(
                                          color: isGift
                                              ? const Color(0xFFEC4899)
                                              : (isSys ? Colors.white54 : Colors.white.withValues(alpha: 0.9)),
                                          fontWeight: isGift ? FontWeight.w800 : FontWeight.w500,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              );
                            },
                          ),
                  ),

                // Quick Chat Chips + Chat Input Row
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
                  child: Row(
                    children: [
                      Expanded(
                        child: Container(
                          height: 34,
                          padding: const EdgeInsets.symmetric(horizontal: 10),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.08),
                            borderRadius: BorderRadius.circular(18),
                          ),
                          child: Row(
                            children: [
                              Expanded(
                                child: TextField(
                                  controller: _chatCtrl,
                                  style: const TextStyle(color: Colors.white, fontSize: 12),
                                  decoration: const InputDecoration(
                                    hintText: 'Say something...',
                                    hintStyle: TextStyle(color: Colors.white38, fontSize: 12),
                                    border: InputBorder.none,
                                    isDense: true,
                                  ),
                                  onSubmitted: (v) => _sendChat(v),
                                ),
                              ),
                              GestureDetector(
                                onTap: () => _sendChat(_chatCtrl.text),
                                child: const Icon(Icons.send_rounded, color: Color(0xFFEC4899), size: 18),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      ...['Play fast!', 'Nice!', '😂'].map((q) => Padding(
                            padding: const EdgeInsets.only(left: 4),
                            child: GestureDetector(
                              onTap: () => _sendChat(q, type: 'quick'),
                              child: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                                decoration: BoxDecoration(
                                  color: Colors.white.withValues(alpha: 0.1),
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: Text(q, style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.w700)),
                              ),
                            ),
                          )),
                    ],
                  ),
                ),

                // LAYER 6: Bottom Live Controls + Server-Authoritative Dice
                Container(
                  padding: const EdgeInsets.fromLTRB(10, 6, 10, 8),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.45),
                    border: const Border(top: BorderSide(color: Colors.white12)),
                  ),
                  child: Row(
                    children: [
                      // Mic Toggle
                      _circleCtrlBtn(
                        icon: _isMuted ? Icons.mic_off_rounded : Icons.mic_rounded,
                        color: _isMuted ? const Color(0xFFEF4444) : Colors.white12,
                        onTap: _toggleMic,
                      ),
                      const SizedBox(width: 6),
                      // Camera Toggle
                      _circleCtrlBtn(
                        icon: _isCameraOn ? Icons.videocam_rounded : Icons.videocam_off_rounded,
                        color: _isCameraOn ? const Color(0xFF149E52) : Colors.white12,
                        onTap: _toggleCamera,
                      ),
                      const SizedBox(width: 6),
                      // Chat Visibility Toggle
                      _circleCtrlBtn(
                        icon: _showChatOverlay ? Icons.chat_bubble_rounded : Icons.chat_bubble_outline_rounded,
                        color: Colors.white12,
                        onTap: () => setState(() => _showChatOverlay = !_showChatOverlay),
                      ),
                      const SizedBox(width: 8),

                      // Center Dice / Roll Button
                      Expanded(
                        child: widget.isSpectator
                            ? Container(
                                height: 42,
                                alignment: Alignment.center,
                                decoration: BoxDecoration(
                                  color: Colors.white10,
                                  borderRadius: BorderRadius.circular(14),
                                ),
                                child: Text(
                                  'SPECTATOR • ${turnPlayer?.username ?? "Waiting"}\'s Turn',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(color: Colors.white70, fontSize: 12, fontWeight: FontWeight.w800),
                                ),
                              )
                            : ElevatedButton.icon(
                                onPressed: (_isMyTurn && !(match?.awaitingMove ?? false) && !_rolling) ? _onRollDice : null,
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: _isMyTurn ? const Color(0xFFF8C636) : Colors.white12,
                                  foregroundColor: const Color(0xFF162238),
                                  disabledBackgroundColor: Colors.white10,
                                  disabledForegroundColor: Colors.white54,
                                  padding: const EdgeInsets.symmetric(vertical: 10),
                                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                                ),
                                icon: Text(dice != null ? '🎲 $dice' : '🎲', style: const TextStyle(fontSize: 18)),
                                label: Text(
                                  _rolling
                                      ? 'ROLLING...'
                                      : (_isMyTurn
                                          ? ((match?.awaitingMove ?? false) ? 'TAP TOKEN' : 'ROLL DICE')
                                          : '${turnPlayer?.username ?? "WAIT"}\'S TURN'),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 13),
                                ),
                              ),
                      ),
                      const SizedBox(width: 8),

                      // Gift Button
                      GestureDetector(
                        onTap: () => _showLudoGiftSheet(),
                        child: Container(
                          height: 42,
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                          decoration: BoxDecoration(
                            gradient: const LinearGradient(colors: [Color(0xFFEC4899), Color(0xFFF97316)]),
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: const Row(
                            children: [
                              Icon(Icons.card_giftcard_rounded, color: Colors.white, size: 18),
                              SizedBox(width: 4),
                              Text('Gift', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 12)),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),

                      // Share Room Code
                      _circleCtrlBtn(
                        icon: Icons.share_rounded,
                        color: Colors.white12,
                        onTap: () {
                          Clipboard.setData(ClipboardData(text: _state.room.roomCode));
                          _toast('Room Code ${_state.room.roomCode} copied!');
                        },
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _circleCtrlBtn({required IconData icon, required Color color, required VoidCallback onTap}) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 38,
        height: 38,
        decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        child: Icon(icon, color: Colors.white, size: 18),
      ),
    );
  }
}
