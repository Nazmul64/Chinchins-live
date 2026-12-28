import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import '../../../core/models/gift_item.dart';
import '../../../core/services/app_cache_service.dart';
import '../../../core/services/gifts_api_service.dart';
import '../../../core/services/hive_cache_service.dart';
import '../../../core/widgets/cached_image_loader.dart';
import '../../wallet/services/wallet_api_service.dart';
import '../../wallet/widgets/recharge_gems_sheet.dart';

class GiftPickerModal extends StatefulWidget {
  final ValueChanged<GiftItem> onGiftSelected;
  final void Function(GiftItem gift, List<String> receiverIds, int quantity)? onMultiGiftSelected;
  final dynamic receiverId;
  final String? receiverName;
  final String? receiverAvatarUrl;
  final String? streamId;
  /// Optional list of seated room users: [{'id': '12', 'seatNumber': 1, 'name': 'Lisa', 'avatar': '...'}]
  final List<Map<String, dynamic>>? roomRecipients;

  const GiftPickerModal({
    super.key,
    required this.onGiftSelected,
    this.onMultiGiftSelected,
    this.receiverId,
    this.receiverName,
    this.receiverAvatarUrl,
    this.streamId,
    this.roomRecipients,
  });

  /// Static helper to display the Gift Tray Modal anywhere
  static Future<void> show(
    BuildContext context, {
    required ValueChanged<GiftItem> onGiftSelected,
    void Function(GiftItem gift, List<String> receiverIds, int quantity)? onMultiGiftSelected,
    dynamic receiverId,
    String? receiverName,
    String? receiverAvatarUrl,
    String? streamId,
    List<Map<String, dynamic>>? roomRecipients,
  }) {
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      barrierColor: Colors.black.withValues(alpha: 0.65),
      builder: (ctx) => GiftPickerModal(
        onGiftSelected: onGiftSelected,
        onMultiGiftSelected: onMultiGiftSelected,
        receiverId: receiverId,
        receiverName: receiverName,
        receiverAvatarUrl: receiverAvatarUrl,
        streamId: streamId,
        roomRecipients: roomRecipients,
      ),
    );
  }

  @override
  State<GiftPickerModal> createState() => _GiftPickerModalState();
}

class _GiftPickerModalState extends State<GiftPickerModal> {
  int _selectedGiftIndex = 0;
  String _selectedCategory = 'hot';
  List<Map<String, dynamic>> _categories = [];
  List<GiftItem> _allGifts = [];
  List<GiftItem> _filteredGifts = [];
  int _userCoins = 0;
  String _formattedBalance = '0';
  bool _isLoading = true;
  bool _isSending = false;
  int _selectedQuantity = 1;
  List<int> _multipliers = [1, 10, 66, 99, 520, 1314];
  final Set<String> _selectedRecipientIds = {};
  bool _sendToAll = false;

  @override
  void initState() {
    super.initState();
    if (widget.roomRecipients != null && widget.roomRecipients!.isNotEmpty) {
      final initialId = widget.receiverId?.toString();
      if (initialId != null &&
          widget.roomRecipients!.any((r) => r['id']?.toString() == initialId)) {
        _selectedRecipientIds.add(initialId);
      } else {
        final firstId = widget.roomRecipients!.first['id']?.toString();
        if (firstId != null && firstId.isNotEmpty) {
          _selectedRecipientIds.add(firstId);
        }
      }
    }
    final cached = WalletApiService.getCachedCoins();
    _userCoins = cached;
    _formattedBalance = GiftItem.formatCoinValue(cached);
    _categories = GiftsApiService.getPredefinedGiftCategories();

    // ⚡ Zero-Loading: Initialize from Hive / RAM cache immediately in 0.00ms
    final hiveGifts = HiveCacheService.getCachedGifts();
    if (hiveGifts.isNotEmpty) {
      _allGifts = hiveGifts.map((e) => GiftItem.fromJson(e)).toList();
      _filterGiftsByCategory(_selectedCategory);
      _isLoading = false;
    } else if (AppCacheService.cachedGifts.isNotEmpty) {
      _allGifts = List.from(AppCacheService.cachedGifts);
      _filterGiftsByCategory(_selectedCategory);
      _isLoading = false;
    } else {
      _allGifts = GiftsApiService.getFallbackGifts();
      _filterGiftsByCategory(_selectedCategory);
      _isLoading = false;
    }

    _loadCatalogAndBalance();
  }

  Future<void> _loadCatalogAndBalance() async {
    // 1. Fetch user balance in real-time
    try {
      final balanceData = await WalletApiService.getWalletBalance();
      if (balanceData != null && mounted) {
        final coins = balanceData['coins'] ?? balanceData['total_coins'] ?? balanceData['balance'];
        if (coins != null) {
          final int parsedCoins = coins is int ? coins : int.tryParse('$coins') ?? WalletApiService.getCachedCoins();
          setState(() {
            _userCoins = parsedCoins;
            _formattedBalance = GiftItem.formatCoinValue(parsedCoins);
          });
        }
      }
    } catch (_) {}

    // 2. Fetch full catalog from backend
    final fullData = await GiftsApiService.getGiftsCatalogFull(
      category: _selectedCategory,
    );

    if (mounted) {
      final list = fullData['gifts'] as List<GiftItem>? ?? [];
      final cats = fullData['categories_list'] as List<Map<String, dynamic>>? ?? [];
      final mults = fullData['multipliers'] as List<int>?;
      final defMult = fullData['default_multiplier'] as int?;

      setState(() {
        if (cats.isNotEmpty) {
          _categories = cats;
        }
        if (mults != null && mults.isNotEmpty) {
          _multipliers = mults;
        }
        if (defMult != null && _multipliers.contains(defMult)) {
          _selectedQuantity = defMult;
        }
        if (list.isNotEmpty) {
          _allGifts = list;
          _filterGiftsByCategory(_selectedCategory);
        }
        _isLoading = false;
      });
    }
  }

  void _filterGiftsByCategory(String cat) {
    if (cat == 'all') {
      _filteredGifts = List.from(_allGifts);
    } else {
      _filteredGifts = _allGifts
          .where((g) => g.category.toLowerCase() == cat.toLowerCase())
          .toList();
      if (_filteredGifts.isEmpty && _allGifts.isNotEmpty) {
        _filteredGifts = List.from(_allGifts);
      }
    }
    if (_selectedGiftIndex >= _filteredGifts.length) {
      _selectedGiftIndex = 0;
    }
  }

  void _onCategorySelected(String catKey) async {
    setState(() {
      _selectedCategory = catKey;
      _selectedGiftIndex = 0;
    });

    _filterGiftsByCategory(catKey);

    // Also fetch from API in background if needed
    final list = await GiftsApiService.getGiftsCatalog(category: catKey);
    if (mounted && list.isNotEmpty) {
      setState(() {
        _allGifts = list;
        _filterGiftsByCategory(catKey);
      });
    }
  }

  void _openRechargeSheet() {
    Navigator.pop(context); // Close gift tray
    RechargeGemsSheet.show(
      context,
      receiverId: widget.receiverId,
      receiverName: widget.receiverName,
      receiverAvatarUrl: widget.receiverAvatarUrl,
      onRechargeSuccess: () {
        _loadCatalogAndBalance();
      },
    );
  }

  Future<void> _handleSendGift() async {
    if (_filteredGifts.isEmpty || _selectedGiftIndex >= _filteredGifts.length) return;
    final gift = _filteredGifts[_selectedGiftIndex];
    final hasRoomRecipients = widget.roomRecipients != null && widget.roomRecipients!.isNotEmpty;
    final List<String> targetIds = hasRoomRecipients
        ? (_sendToAll
            ? widget.roomRecipients!
                .map((r) => r['id']?.toString() ?? '')
                .where((id) => id.isNotEmpty)
                .toList()
            : _selectedRecipientIds.toList())
        : (widget.receiverId != null ? [widget.receiverId.toString()] : []);
    final recipientCount = targetIds.isEmpty ? 1 : targetIds.length;
    final totalCost = gift.coins * _selectedQuantity * recipientCount;

    // Check balance
    if (_userCoins < totalCost) {
      _openRechargeSheet();
      return;
    }

    final previousCoins = _userCoins;

    // ⚡ 1. Optimistic UI: Deduct coins instantly & trigger callback without waiting for network
    setState(() {
      _userCoins -= totalCost;
      _formattedBalance = GiftItem.formatCoinValue(_userCoins);
      _isSending = false;
    });
    WalletApiService.updateCachedCoins(_userCoins);

    if (widget.onMultiGiftSelected != null && hasRoomRecipients) {
      widget.onMultiGiftSelected!(gift, targetIds, _selectedQuantity);
      Navigator.pop(context);
      return;
    }

    widget.onGiftSelected(gift);
    Navigator.pop(context); // Close tray immediately (0 latency)

    // ⚡ 2. Asynchronously dispatch gift API call in background worker
    if (widget.receiverId != null) {
      final giftId = gift.giftId > 0 ? gift.giftId : int.tryParse(gift.id) ?? 1;
      GiftsApiService.sendGift(
        receiverId: widget.receiverId,
        giftId: giftId,
        quantity: _selectedQuantity,
        context: widget.streamId != null ? 'live_stream' : 'chat',
        streamId: widget.streamId,
      ).then((res) {
        if (res['status'] == false && (res['code'] == 402 || res['code'] == 'INSUFFICIENT_BALANCE' || res['shortage'] != null)) {
          // Revert balance on server failure
          WalletApiService.updateCachedCoins(previousCoins);
        }
      }).catchError((_) {});
    }
  }

  /// Render SVG gift artwork or beautiful emoji fallback (never purple person placeholder!)
  Widget _buildGiftIcon(GiftItem gift) {
    final String? rawUrl = (gift.svgUrl != null && gift.svgUrl!.isNotEmpty)
        ? gift.svgUrl
        : (gift.imageUrl.isNotEmpty ? gift.imageUrl : gift.pngUrl);

    if (rawUrl != null && rawUrl.trim().isNotEmpty) {
      String cleanUrl = CachedImageLoader.normalize(rawUrl.trim());

      if (cleanUrl.contains('localhost') || cleanUrl.contains('127.0.0.1')) {
        cleanUrl = cleanUrl.replaceAll(
          RegExp(r'https?://(localhost|127\.0\.0\.1)(:\d+)?/'),
          'https://chinchins.live/',
        );
      }

      if (cleanUrl.toLowerCase().endsWith('.svg') || cleanUrl.toLowerCase().contains('.svg?')) {
        return SvgPicture.network(
          cleanUrl,
          width: 44,
          height: 44,
          fit: BoxFit.contain,
          placeholderBuilder: (_) => Center(
            child: Text(gift.emoji, style: const TextStyle(fontSize: 28)),
          ),
        );
      }

      return CachedImageLoader(
        imageUrl: cleanUrl,
        width: 44,
        height: 44,
        fit: BoxFit.contain,
        placeholder: Center(
          child: Text(gift.emoji, style: const TextStyle(fontSize: 28)),
        ),
      );
    }

    return Center(
      child: Text(gift.emoji, style: const TextStyle(fontSize: 28)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final selectedGift = (_filteredGifts.isNotEmpty && _selectedGiftIndex < _filteredGifts.length)
        ? _filteredGifts[_selectedGiftIndex]
        : null;
    final hasRoomRecipients = widget.roomRecipients != null && widget.roomRecipients!.isNotEmpty;
    final int recipientCount = hasRoomRecipients
        ? (_sendToAll ? widget.roomRecipients!.length : (_selectedRecipientIds.isEmpty ? 1 : _selectedRecipientIds.length))
        : 1;
    final int totalCost = selectedGift != null ? (selectedGift.coins * _selectedQuantity * recipientCount) : 0;

    return Container(
      height: hasRoomRecipients ? 515 : 480,
      decoration: const BoxDecoration(
        color: Color(0xFF1A0F2E),
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      child: SafeArea(
        top: false,
        child: Column(
          children: [
            // Top Drag Handle
            Container(
              width: 38,
              height: 4,
              margin: const EdgeInsets.symmetric(vertical: 8),
              decoration: BoxDecoration(
                color: Colors.white24,
                borderRadius: BorderRadius.circular(2),
              ),
            ),

            // Multi-Seat Recipient Selector Row (for Voice / Video Party Rooms)
            if (hasRoomRecipients)
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 2, 14, 10),
                child: Row(
                  children: [
                    Expanded(
                      child: SizedBox(
                        height: 54,
                        child: ListView.separated(
                          scrollDirection: Axis.horizontal,
                          itemCount: widget.roomRecipients!.length,
                          separatorBuilder: (_, _) => const SizedBox(width: 10),
                          itemBuilder: (context, idx) {
                            final r = widget.roomRecipients![idx];
                            final id = r['id']?.toString() ?? '';
                            final seatNum = r['seatNumber'] ?? (idx + 1);
                            final avatar = r['avatar']?.toString() ?? '';
                            final name = r['name']?.toString() ?? 'U';
                            final isSelected = _sendToAll || _selectedRecipientIds.contains(id);

                            return GestureDetector(
                              onTap: () {
                                setState(() {
                                  _sendToAll = false;
                                  if (_selectedRecipientIds.contains(id) && _selectedRecipientIds.length > 1) {
                                    _selectedRecipientIds.remove(id);
                                  } else {
                                    _selectedRecipientIds
                                      ..clear()
                                      ..add(id);
                                  }
                                });
                              },
                              child: SizedBox(
                                width: 46,
                                height: 54,
                                child: Stack(
                                  alignment: Alignment.topCenter,
                                  children: [
                                    Container(
                                      width: 44,
                                      height: 44,
                                      padding: const EdgeInsets.all(2),
                                      decoration: BoxDecoration(
                                        shape: BoxShape.circle,
                                        border: Border.all(
                                          color: isSelected ? const Color(0xFF38BDF8) : Colors.white24,
                                          width: isSelected ? 2.2 : 1.0,
                                        ),
                                      ),
                                      child: Opacity(
                                        opacity: isSelected ? 1.0 : 0.55,
                                        child: ClipOval(
                                          child: avatar.isNotEmpty
                                              ? CachedImageLoader(imageUrl: avatar, fit: BoxFit.cover)
                                              : Container(
                                                  color: const Color(0xFF2D1B4E),
                                                  child: Center(
                                                    child: Text(
                                                      name.isNotEmpty ? name[0].toUpperCase() : 'U',
                                                      style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
                                                    ),
                                                  ),
                                                ),
                                        ),
                                      ),
                                    ),
                                    Positioned(
                                      bottom: 0,
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                                        decoration: BoxDecoration(
                                          color: isSelected ? const Color(0xFF7C3AED) : const Color(0xFF2D1B4E),
                                          borderRadius: BorderRadius.circular(8),
                                          border: Border.all(color: Colors.white24, width: 0.7),
                                        ),
                                        child: Text(
                                          '$seatNum',
                                          style: const TextStyle(
                                            color: Colors.white,
                                            fontSize: 9.5,
                                            fontWeight: FontWeight.bold,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            );
                          },
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    GestureDetector(
                      onTap: () {
                        setState(() {
                          _sendToAll = !_sendToAll;
                          if (!_sendToAll && _selectedRecipientIds.isEmpty && widget.roomRecipients!.isNotEmpty) {
                            _selectedRecipientIds.add(widget.roomRecipients!.first['id']?.toString() ?? '');
                          }
                        });
                      },
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                        decoration: BoxDecoration(
                          color: _sendToAll ? const Color(0xFF7C3AED) : Colors.white.withValues(alpha: 0.08),
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(
                            color: _sendToAll ? const Color(0xFFA855F7) : Colors.white24,
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.chevron_left_rounded,
                              color: _sendToAll ? Colors.white : Colors.white70,
                              size: 16,
                            ),
                            const SizedBox(width: 2),
                            Text(
                              'All',
                              style: TextStyle(
                                color: _sendToAll ? Colors.white : Colors.white70,
                                fontSize: 12.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),

            // 1. Header Row (only when not using party-room compact bottom balance bar)
            if (!hasRoomRecipients)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    GestureDetector(
                      onTap: _openRechargeSheet,
                      child: Row(
                        children: [
                          const Icon(Icons.diamond_rounded, color: Color(0xFFF59E0B), size: 20),
                          const SizedBox(width: 6),
                          Text(
                            _formattedBalance,
                            style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.bold,
                              fontSize: 16,
                            ),
                          ),
                          const SizedBox(width: 4),
                          const Icon(Icons.chevron_right_rounded, color: Colors.white54, size: 20),
                        ],
                      ),
                    ),
                    TextButton(
                      onPressed: _openRechargeSheet,
                      style: TextButton.styleFrom(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                      ),
                      child: const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            'Recharge >',
                            style: TextStyle(
                              color: Color(0xFFF43F5E),
                              fontWeight: FontWeight.bold,
                              fontSize: 13,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),

            // 2. 12 Categories Horizontal Scrolling Bar
            SizedBox(
              height: 38,
              child: ListView.builder(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 12),
                physics: const BouncingScrollPhysics(),
                itemCount: _categories.length,
                itemBuilder: (context, index) {
                  final cat = _categories[index];
                  final catKey = cat['key']?.toString() ?? 'all';
                  final isSelected = catKey == _selectedCategory;
                  final count = cat['count'] != null ? ' (${cat['count']})' : '';
                  final emoji = cat['emoji']?.toString() ?? '🎁';
                  final label = cat['label']?.toString() ?? catKey.toUpperCase();

                  return Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      label: Text('$emoji $label$count'),
                      selected: isSelected,
                      selectedColor: const Color(0xFFF43F5E),
                      backgroundColor: const Color(0xFF1E2139),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                        side: BorderSide(
                          color: isSelected ? const Color(0xFFF43F5E) : Colors.transparent,
                        ),
                      ),
                      labelStyle: TextStyle(
                        color: isSelected ? Colors.white : Colors.white70,
                        fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
                        fontSize: 11.5,
                      ),
                      onSelected: (_) => _onCategorySelected(catKey),
                    ),
                  );
                },
              ),
            ),
            const SizedBox(height: 8),

            // 3. 4-Column Gifts Grid View
            Expanded(
              child: _isLoading && _filteredGifts.isEmpty
                  ? const Center(
                      child: CircularProgressIndicator(color: Color(0xFFF43F5E)),
                    )
                  : GridView.builder(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                      physics: const BouncingScrollPhysics(),
                      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: 4,
                        childAspectRatio: 0.76,
                        crossAxisSpacing: 8,
                        mainAxisSpacing: 8,
                      ),
                      itemCount: _filteredGifts.length,
                      itemBuilder: (context, index) {
                        final gift = _filteredGifts[index];
                        final isSelected = _selectedGiftIndex == index;

                        return GestureDetector(
                          onTap: () {
                            setState(() {
                              _selectedGiftIndex = index;
                            });
                          },
                          child: Container(
                            decoration: BoxDecoration(
                              color: isSelected
                                  ? const Color(0xFF2A1B3D)
                                  : const Color(0xFF1E2139),
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(
                                color: isSelected
                                    ? const Color(0xFFF43F5E)
                                    : Colors.white.withValues(alpha: 0.06),
                                width: isSelected ? 1.8 : 1.0,
                              ),
                              boxShadow: isSelected
                                  ? [
                                      BoxShadow(
                                        color: const Color(0xFFF43F5E).withValues(alpha: 0.3),
                                        blurRadius: 8,
                                        offset: const Offset(0, 2),
                                      ),
                                    ]
                                  : null,
                            ),
                            child: Stack(
                              children: [
                                // Top Badge (e.g. HOT, MUST WIN, x500 WIN, SVIP)
                                if (gift.badge != null && gift.badge!.isNotEmpty)
                                  Positioned(
                                    top: 0,
                                    left: 0,
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
                                      decoration: const BoxDecoration(
                                        gradient: LinearGradient(
                                          colors: [Color(0xFFF43F5E), Color(0xFFFB7185)],
                                        ),
                                        borderRadius: BorderRadius.only(
                                          topLeft: Radius.circular(13),
                                          bottomRight: Radius.circular(8),
                                        ),
                                      ),
                                      child: Text(
                                        gift.badge!,
                                        style: const TextStyle(
                                          color: Colors.white,
                                          fontSize: 8,
                                          fontWeight: FontWeight.w900,
                                        ),
                                      ),
                                    ),
                                  ),

                                // Center Content
                                Padding(
                                  padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
                                  child: Column(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      const SizedBox(height: 6),
                                      Expanded(
                                        child: Center(
                                          child: _buildGiftIcon(gift),
                                        ),
                                      ),
                                      const SizedBox(height: 4),
                                      Text(
                                        gift.name,
                                        style: const TextStyle(
                                          color: Colors.white,
                                          fontSize: 11,
                                          fontWeight: FontWeight.bold,
                                        ),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                      const SizedBox(height: 2),
                                      Row(
                                        mainAxisAlignment: MainAxisAlignment.center,
                                        children: [
                                          const Icon(Icons.diamond_rounded, color: Color(0xFFF59E0B), size: 10),
                                          const SizedBox(width: 2),
                                          Text(
                                            gift.displayCoins,
                                            style: const TextStyle(
                                              color: Color(0xFFF59E0B),
                                              fontSize: 10,
                                              fontWeight: FontWeight.bold,
                                            ),
                                          ),
                                        ],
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
            ),

            // 4. Bottom Action Row: Coin Balance (party room) + Quantity + Send Button
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 8, 14, 12),
              child: hasRoomRecipients
                  ? Row(
                      children: [
                        GestureDetector(
                          onTap: _openRechargeSheet,
                          child: Row(
                            children: [
                              Container(
                                width: 20,
                                height: 20,
                                decoration: const BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: Color(0xFFFFC107),
                                ),
                                child: const Icon(Icons.monetization_on_rounded, color: Color(0xFF92400E), size: 14),
                              ),
                              const SizedBox(width: 6),
                              Text(
                                _formattedBalance,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.bold,
                                  fontSize: 15,
                                ),
                              ),
                              const SizedBox(width: 2),
                              const Icon(Icons.chevron_right_rounded, color: Colors.white60, size: 18),
                            ],
                          ),
                        ),
                        const Spacer(),
                        // Quantity Dropdown Pill
                        Container(
                          height: 38,
                          padding: const EdgeInsets.symmetric(horizontal: 10),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.08),
                            borderRadius: BorderRadius.circular(19),
                            border: Border.all(color: Colors.white24),
                          ),
                          child: DropdownButtonHideUnderline(
                            child: DropdownButton<int>(
                              value: _multipliers.contains(_selectedQuantity) ? _selectedQuantity : _multipliers.first,
                              dropdownColor: const Color(0xFF23153C),
                              icon: const Icon(Icons.keyboard_arrow_down_rounded, color: Colors.white70, size: 18),
                              style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 13),
                              items: _multipliers
                                  .map((q) => DropdownMenuItem<int>(value: q, child: Text('$q')))
                                  .toList(),
                              onChanged: (val) {
                                if (val != null) setState(() => _selectedQuantity = val);
                              },
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        // Purple Send Button
                        SizedBox(
                          height: 38,
                          child: ElevatedButton(
                            style: ElevatedButton.styleFrom(
                              backgroundColor: const Color(0xFF7C3AED),
                              padding: const EdgeInsets.symmetric(horizontal: 28),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(20),
                              ),
                              elevation: 4,
                            ),
                            onPressed: selectedGift == null || _isSending ? null : _handleSendGift,
                            child: _isSending
                                ? const SizedBox(
                                    width: 18,
                                    height: 18,
                                    child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                                  )
                                : const Text(
                                    'Send',
                                    style: TextStyle(
                                      color: Colors.white,
                                      fontSize: 14,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                          ),
                        ),
                      ],
                    )
                  : Row(
                      children: [
                        // Dynamic Multipliers
                        Expanded(
                          child: SizedBox(
                            height: 40,
                            child: ListView.separated(
                              scrollDirection: Axis.horizontal,
                              physics: const BouncingScrollPhysics(),
                              itemCount: _multipliers.length,
                              separatorBuilder: (_, _) => const SizedBox(width: 6),
                              itemBuilder: (context, i) {
                                final q = _multipliers[i];
                                final isQSelected = _selectedQuantity == q;
                                return GestureDetector(
                                  onTap: () {
                                    setState(() {
                                      _selectedQuantity = q;
                                    });
                                  },
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                    decoration: BoxDecoration(
                                      color: isQSelected ? const Color(0xFFF43F5E) : const Color(0xFF1E2139),
                                      borderRadius: BorderRadius.circular(12),
                                      border: Border.all(
                                        color: isQSelected ? const Color(0xFFF43F5E) : Colors.white12,
                                        width: isQSelected ? 1.5 : 1.0,
                                      ),
                                    ),
                                    child: Center(
                                      child: Text(
                                        'x$q',
                                        style: TextStyle(
                                          color: isQSelected ? Colors.white : Colors.white70,
                                          fontSize: 12,
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                                    ),
                                  ),
                                );
                              },
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),

                        // Send Button
                        ElevatedButton(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFFF43F5E),
                            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(22),
                            ),
                            elevation: 4,
                          ),
                          onPressed: selectedGift == null || _isSending ? null : _handleSendGift,
                          child: _isSending
                              ? const SizedBox(
                                  width: 20,
                                  height: 20,
                                  child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                                )
                              : Text(
                                  selectedGift != null
                                      ? 'Send Gift ($totalCost 💎)'
                                      : 'Send Gift 🎁',
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.bold,
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                        ),
                      ],
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
