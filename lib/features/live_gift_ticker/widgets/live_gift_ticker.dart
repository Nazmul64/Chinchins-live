import 'dart:async';
import 'dart:collection';
import 'package:flutter/material.dart';
import '../models/gift_ticker_models.dart';
import '../services/gift_ticker_api_service.dart';

/// Controller for feeding real-time gift events into [LiveGiftTicker].
class LiveGiftTickerController extends ChangeNotifier {
  GiftTickerSettingsModel _settings = const GiftTickerSettingsModel();
  final Queue<GiftTickerEventModel> _queue = Queue<GiftTickerEventModel>();
  final Set<String> _seenUuids = <String>{};

  GiftTickerEventModel? _activeEvent;
  Timer? _hideTimer;
  DateTime? _lastActiveAt;

  GiftTickerSettingsModel get settings => _settings;
  GiftTickerEventModel? get activeEvent => _activeEvent;

  void updateSettings(GiftTickerSettingsModel newSettings) {
    _settings = newSettings;
    notifyListeners();
  }

  /// Enqueue a real-time gift event with deduplication & combo grouping.
  void pushEvent(GiftTickerEventModel event) {
    if (!_settings.enabled) return;

    // 1. Deduplication by transactionUuid
    if (_seenUuids.contains(event.transactionUuid)) return;
    _seenUuids.add(event.transactionUuid);
    if (_seenUuids.length > 200) {
      _seenUuids.remove(_seenUuids.first);
    }

    // 2. Combo grouping if same sender + same gift within comboWindowMs
    final now = DateTime.now();
    if (_settings.comboEnabled &&
        _activeEvent != null &&
        _lastActiveAt != null &&
        _activeEvent!.senderId == event.senderId &&
        _activeEvent!.giftId == event.giftId &&
        now.difference(_lastActiveAt!).inMilliseconds <= _settings.comboWindowMs) {
      _activeEvent = _activeEvent!.copyWith(
        quantity: _activeEvent!.quantity + event.quantity,
        totalCost: _activeEvent!.totalCost + event.totalCost,
        createdAt: now,
      );
      _lastActiveAt = now;
      _armHideTimer();
      notifyListeners();
      return;
    }

    // 3. Queue with configurable queueLimit
    if (_activeEvent == null) {
      _showEvent(event);
    } else {
      if (_queue.length >= _settings.queueLimit) {
        _queue.removeFirst();
      }
      _queue.addLast(event);
    }
  }

  void _showEvent(GiftTickerEventModel event) {
    _activeEvent = event;
    _lastActiveAt = DateTime.now();
    _armHideTimer();
    notifyListeners();
  }

  void _armHideTimer() {
    _hideTimer?.cancel();
    final ms = _settings.displayDurationMs.clamp(1500, 2000);
    _hideTimer = Timer(Duration(milliseconds: ms), () {
      if (_queue.isNotEmpty) {
        _showEvent(_queue.removeFirst());
      } else {
        _activeEvent = null;
        notifyListeners();
      }
    });
  }

  void clear() {
    _hideTimer?.cancel();
    _queue.clear();
    _activeEvent = null;
    notifyListeners();
  }

  @override
  void dispose() {
    _hideTimer?.cancel();
    super.dispose();
  }
}

/// Reusable, 100% database-driven Live Gift Ticker widget for Live Rooms.
class LiveGiftTicker extends StatefulWidget {
  final String roomId;
  final LiveGiftTickerController controller;
  final void Function(String targetRoomId)? onGoTap;

  const LiveGiftTicker({
    super.key,
    required this.roomId,
    required this.controller,
    this.onGoTap,
  });

  @override
  State<LiveGiftTicker> createState() => _LiveGiftTickerState();
}

class _LiveGiftTickerState extends State<LiveGiftTicker> with SingleTickerProviderStateMixin {
  late final AnimationController _shimmerCtrl;

  @override
  void initState() {
    super.initState();
    _shimmerCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2200),
    )..repeat();
    _loadDynamicSettings();
  }

  Future<void> _loadDynamicSettings() async {
    final settings = await GiftTickerApiService.getSettings(widget.roomId);
    if (!mounted) return;
    widget.controller.updateSettings(settings);
  }

  @override
  void dispose() {
    _shimmerCtrl.dispose();
    super.dispose();
  }

  bool _isRasterImageUrl(String? url) {
    if (url == null || url.isEmpty) return false;
    final clean = url.split('?').first.toLowerCase();
    return clean.endsWith('.png') ||
        clean.endsWith('.jpg') ||
        clean.endsWith('.jpeg') ||
        clean.endsWith('.webp') ||
        clean.endsWith('.gif');
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) {
        final settings = widget.controller.settings;
        final event = widget.controller.activeEvent;

        if (!settings.enabled || event == null) {
          return const SizedBox.shrink();
        }

        final borderColor = GiftTickerSettingsModel.parseHex(settings.borderColor, const Color(0xFFF5C451));
        final textColor = GiftTickerSettingsModel.parseHex(settings.textColor, Colors.white);
        final usernameColor = GiftTickerSettingsModel.parseHex(settings.usernameColor, const Color(0xFFFFE47A));
        final giftNameColor = GiftTickerSettingsModel.parseHex(settings.giftNameColor, Colors.white);
        final gradientColors = settings.parsedGradientColors();
        final useImageBg = settings.backgroundType == 'image' && _isRasterImageUrl(settings.bannerMediaUrl);

        return AnimatedSwitcher(
          duration: const Duration(milliseconds: 340),
          switchInCurve: Curves.easeOutCubic,
          switchOutCurve: Curves.easeInCubic,
          transitionBuilder: (child, animation) {
            switch (settings.animationType) {
              case 'fade':
                return FadeTransition(opacity: animation, child: child);
              case 'scale':
                return ScaleTransition(scale: animation, child: FadeTransition(opacity: animation, child: child));
              case 'slide_right':
                return SlideTransition(
                  position: Tween<Offset>(begin: const Offset(-1.0, 0), end: Offset.zero).animate(animation),
                  child: FadeTransition(opacity: animation, child: child),
                );
              case 'slide_left':
              default:
                return SlideTransition(
                  position: Tween<Offset>(begin: const Offset(1.0, 0), end: Offset.zero).animate(animation),
                  child: FadeTransition(opacity: animation, child: child),
                );
            }
          },
          child: Center(
            key: ValueKey('${event.transactionUuid}_${event.quantity}'),
            child: FractionallySizedBox(
              widthFactor: (settings.bannerWidthPercent / 100.0).clamp(0.5, 1.0),
              child: Container(
                height: settings.bannerHeight.clamp(32.0, 120.0),
                decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(settings.borderRadius),
              border: Border.all(color: borderColor, width: settings.borderWidth),
              gradient: LinearGradient(
                colors: gradientColors,
                begin: Alignment.centerLeft,
                end: Alignment.centerRight,
              ),
              boxShadow: [
                BoxShadow(
                  color: borderColor.withValues(alpha: 0.42),
                  blurRadius: 12,
                  spreadRadius: 0.5,
                  offset: const Offset(0, 3),
                ),
              ],
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(
                (settings.borderRadius - settings.borderWidth).clamp(0.0, 60.0),
              ),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  if (useImageBg)
                    Image.network(
                      settings.bannerMediaUrl!,
                      fit: BoxFit.cover,
                      errorBuilder: (_, _, _) => const SizedBox.shrink(),
                    ),

                  // Animated gold ornament shimmer sweep
                  AnimatedBuilder(
                    animation: _shimmerCtrl,
                    builder: (_, _) {
                      final x = (_shimmerCtrl.value * 2.6) - 1.3;
                      return FractionallySizedBox(
                        widthFactor: 1.0,
                        child: Container(
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment(x - 0.35, -0.4),
                              end: Alignment(x + 0.35, 0.4),
                              colors: [
                                Colors.transparent,
                                borderColor.withValues(alpha: 0.28),
                                Colors.white.withValues(alpha: 0.22),
                                Colors.transparent,
                              ],
                            ),
                          ),
                        ),
                      );
                    },
                  ),

                  // Ticker foreground content (kept strictly inside frame; short initial for sender name)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    child: Row(
                      children: [
                        // Sender Avatar (dynamic size from Admin)
                        _buildAvatar(event.senderAvatar, event.senderUsername, borderColor, settings.tickerAvatarSize.clamp(16.0, 48.0)),
                        const SizedBox(width: 6),

                        // Sender Initial + Action + Gift Text
                        Expanded(
                          child: Row(
                            children: [
                              Text(
                                event.senderUsername.trim().isNotEmpty
                                    ? event.senderUsername.trim()[0].toUpperCase()
                                    : 'U',
                                maxLines: 1,
                                style: TextStyle(
                                  color: usernameColor,
                                  fontWeight: FontWeight.w900,
                                  fontSize: 12.5,
                                  shadows: const [Shadow(color: Colors.black54, blurRadius: 3)],
                                ),
                              ),
                              Text(
                                ' Sent ',
                                style: TextStyle(
                                  color: textColor,
                                  fontWeight: FontWeight.w600,
                                  fontSize: 11.5,
                                ),
                              ),
                              if (event.receiverAvatar != null && event.receiverAvatar!.isNotEmpty) ...[
                                _buildMiniAvatar(event.receiverAvatar!, event.receiverUsername),
                                const SizedBox(width: 3),
                              ],
                              Flexible(
                                child: Text(
                                  event.receiverUsername.isNotEmpty
                                      ? event.receiverUsername.trim()[0].toUpperCase()
                                      : event.giftName,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: giftNameColor,
                                    fontWeight: FontWeight.w700,
                                    fontSize: 12,
                                    shadows: const [Shadow(color: Colors.black54, blurRadius: 3)],
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 4),

                        // Gift Icon
                        _buildGiftIcon(event.giftImage),
                        const SizedBox(width: 5),

                        // Animated Quantity / Combo Count
                        TweenAnimationBuilder<double>(
                          key: ValueKey('qty_${event.quantity}'),
                          tween: Tween(begin: 1.35, end: 1.0),
                          duration: const Duration(milliseconds: 240),
                          curve: Curves.elasticOut,
                          builder: (_, scale, child) => Transform.scale(scale: scale, child: child),
                          child: Text(
                            'x${event.quantity}',
                            style: const TextStyle(
                              color: Color(0xFFFFE47A),
                              fontWeight: FontWeight.w900,
                              fontStyle: FontStyle.italic,
                              fontSize: 16,
                              shadows: [
                                Shadow(color: Colors.black87, blurRadius: 4, offset: Offset(0, 1)),
                              ],
                            ),
                          ),
                        ),

                        // Optional "Go" button (bigger, crisp pill inside the ticker frame)
                        if (settings.showGoButton && widget.onGoTap != null && (event.targetRoomId ?? '').isNotEmpty) ...[
                          const SizedBox(width: 6),
                          GestureDetector(
                            onTap: () => widget.onGoTap?.call(event.targetRoomId!),
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 5),
                              decoration: BoxDecoration(
                                gradient: const LinearGradient(
                                  colors: [Color(0xFF00D4FF), Color(0xFF007BFF)],
                                ),
                                borderRadius: BorderRadius.circular(999),
                                border: Border.all(color: Colors.white, width: 1.0),
                                boxShadow: [
                                  BoxShadow(
                                    color: const Color(0xFF007BFF).withValues(alpha: 0.45),
                                    blurRadius: 6,
                                  ),
                                ],
                              ),
                              child: const Text(
                                'Go',
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w900,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildAvatar(String? url, String name, Color borderColor, double size) {
    final hasValid = _isRasterImageUrl(url);
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(color: borderColor, width: 1.5),
        color: const Color(0xFF2B1220),
      ),
      child: ClipOval(
        child: hasValid
            ? Image.network(
                url!,
                fit: BoxFit.cover,
                errorBuilder: (_, _, _) => _avatarFallback(name),
              )
            : _avatarFallback(name),
      ),
    );
  }

  Widget _buildMiniAvatar(String url, String name) {
    if (!_isRasterImageUrl(url)) return const SizedBox.shrink();
    return Container(
      width: 20,
      height: 20,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(color: Colors.white70, width: 1),
      ),
      child: ClipOval(
        child: Image.network(
          url,
          fit: BoxFit.cover,
          errorBuilder: (_, _, _) => const SizedBox.shrink(),
        ),
      ),
    );
  }

  Widget _avatarFallback(String name) {
    final letter = name.trim().isNotEmpty ? name.trim()[0].toUpperCase() : 'U';
    return Center(
      child: Text(
        letter,
        style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 12),
      ),
    );
  }

  Widget _buildGiftIcon(String? url) {
    if (_isRasterImageUrl(url)) {
      return SizedBox(
        width: 28,
        height: 28,
        child: Image.network(
          url!,
          fit: BoxFit.contain,
          errorBuilder: (_, _, _) => const Icon(Icons.card_giftcard, color: Color(0xFFFFD54F), size: 22),
        ),
      );
    }
    return const Icon(Icons.card_giftcard, color: Color(0xFFFFD54F), size: 22);
  }
}
