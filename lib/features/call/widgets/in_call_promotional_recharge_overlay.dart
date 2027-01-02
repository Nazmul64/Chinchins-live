import 'dart:async';
import 'dart:ui';
import 'package:flutter/material.dart';
import '../../../core/models/model_profile.dart';
import '../../../core/widgets/cached_image_loader.dart';
import '../../wallet/services/wallet_api_service.dart';
import '../../wallet/widgets/in_call_recharge_gems_sheet.dart';
import '../services/smart_host_call_service.dart';

/// MODULE 06, 07, 08, 09, 10: In-Call Promotional Recharge Overlay
/// - Renders OVER the active Video Call Screen (never navigates away before decision)
/// - Background Layer: Dynamic auto-sliding Host Promotional Carousel (strictly separate from active Call Host!)
/// - Foreground Layer: Dynamic Coin Packages from Laravel, Current Balance, Continue Button & X Button
/// - X Button: Ends the ENTIRE Video Call cleanly and navigates User to Home Screen
/// - Continue -> Recharge Success: Calls POST /api/smart-calls/{id}/continue and resumes Paid Mode if call still active
class InCallPromotionalRechargeOverlay extends StatefulWidget {
  final ModelProfile activeHost;
  final int? callSessionId;
  final int userGems;
  final int ratePerMinute;
  final VoidCallback onTerminateCallToHome;
  final Function(int addedGems) onContinuePaidCall;

  const InCallPromotionalRechargeOverlay({
    super.key,
    required this.activeHost,
    this.callSessionId,
    required this.userGems,
    required this.ratePerMinute,
    required this.onTerminateCallToHome,
    required this.onContinuePaidCall,
  });

  static Future<void> show(
    BuildContext context, {
    required ModelProfile activeHost,
    int? callSessionId,
    required int userGems,
    required int ratePerMinute,
    required VoidCallback onTerminateCallToHome,
    required Function(int addedGems) onContinuePaidCall,
  }) {
    return showGeneralDialog(
      context: context,
      barrierDismissible: false,
      barrierLabel: 'InCallRechargeOverlay',
      barrierColor: Colors.black.withValues(alpha: 0.55),
      transitionDuration: const Duration(milliseconds: 220),
      pageBuilder: (ctx, anim1, anim2) => InCallPromotionalRechargeOverlay(
        activeHost: activeHost,
        callSessionId: callSessionId,
        userGems: userGems,
        ratePerMinute: ratePerMinute,
        onTerminateCallToHome: onTerminateCallToHome,
        onContinuePaidCall: onContinuePaidCall,
      ),
    );
  }

  @override
  State<InCallPromotionalRechargeOverlay> createState() => _InCallPromotionalRechargeOverlayState();
}

class _InCallPromotionalRechargeOverlayState extends State<InCallPromotionalRechargeOverlay> {
  List<Map<String, dynamic>> _carouselItems = [];
  List<Map<String, dynamic>> _packages = [];
  int _selectedPackageIdx = 0;
  int _carouselIndex = 0;
  bool _carouselAutoSlide = true;
  int _slideDurationMs = 3500;
  String _animationType = 'fade';
  bool _isTerminating = false;
  bool _isRecharging = false;
  late int _currentGems;
  Timer? _carouselTimer;

  @override
  void initState() {
    super.initState();
    _currentGems = widget.userGems;
    _loadDynamicData();
  }

  @override
  void dispose() {
    _carouselTimer?.cancel();
    super.dispose();
  }

  Future<void> _loadDynamicData() async {
    final excludeId = int.tryParse(widget.activeHost.id);
    final results = await Future.wait([
      SmartHostCallService.getHostCarousel(excludeHostId: excludeId),
      WalletApiService.getCoinPackages(),
    ]);
    if (!mounted) return;

    final carousel = results[0] as Map<String, dynamic>;
    final rawItems = (carousel['items'] is List)
        ? (carousel['items'] as List).whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList()
        : <Map<String, dynamic>>[];

    final pkgs = (results[1] is List)
        ? (results[1] as List).whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList()
        : <Map<String, dynamic>>[];

    setState(() {
      _carouselItems = rawItems;
      _carouselAutoSlide = carousel['auto_slide'] != false;
      _slideDurationMs = int.tryParse('${carousel['slide_duration_ms'] ?? 3500}') ?? 3500;
      _animationType = (carousel['animation_type'] ?? 'fade').toString();
      _packages = pkgs;
    });

    if (_carouselAutoSlide && _carouselItems.length > 1) {
      _carouselTimer?.cancel();
      _carouselTimer = Timer.periodic(Duration(milliseconds: _slideDurationMs.clamp(1500, 12000)), (_) {
        if (!mounted || _carouselItems.isEmpty) return;
        setState(() {
          _carouselIndex = (_carouselIndex + 1) % _carouselItems.length;
        });
      });
    }
  }

  /// X Button: Strictly terminates the ENTIRE Video Call and returns User to Home Screen!
  Future<void> _handlePressCloseX() async {
    if (_isTerminating) return;
    setState(() => _isTerminating = true);

    if (widget.callSessionId != null && widget.callSessionId! > 0) {
      await SmartHostCallService.endCall(
        callSessionId: widget.callSessionId!,
        endReason: 'recharge_popup_closed',
      );
    }

    if (!mounted) return;
    Navigator.of(context).pop(); // Close overlay
    widget.onTerminateCallToHome(); // Terminate RTC, stop billing & navigate Home
  }

  /// System Back Button: Require confirmation so user doesn't accidentally kill an active call
  Future<void> _handleSystemBack() async {
    if (_isTerminating) return;
    final shouldEnd = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF1A152B),
        title: const Text('End Video Call?', style: TextStyle(color: Colors.white, fontSize: 16)),
        content: const Text(
          'Closing the recharge popup will end your current video call and return you to the Home screen.',
          style: TextStyle(color: Colors.white70, fontSize: 13),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Stay')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.redAccent),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('End Call', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
    if (shouldEnd == true) {
      await _handlePressCloseX();
    }
  }

  /// Continue Button: Proceeds with existing Recharge flow -> on verified success, resumes Paid Call!
  Future<void> _handleContinueRecharge() async {
    if (_isRecharging || _isTerminating) return;
    setState(() => _isRecharging = true);

    await InCallRechargeGemsSheet.show(
      context,
      model: widget.activeHost,
      userGems: _currentGems,
      ratePerMinute: widget.ratePerMinute,
      onClose: () {},
      onRechargeSuccess: (addedGems) async {
        if (!mounted) return;
        setState(() => _currentGems += addedGems);

        // Verify with Laravel whether the original Call Session is still active before resuming Paid Mode
        if (widget.callSessionId != null && widget.callSessionId! > 0) {
          final cont = await SmartHostCallService.continueCall(widget.callSessionId!);
          if (!mounted) return;
          if (cont['call_ended'] == true) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                content: Text('Coins added! The previous call has already ended.'),
                backgroundColor: Colors.orange,
              ),
            );
            Navigator.of(context).pop();
            widget.onTerminateCallToHome();
            return;
          }
        }

        if (!mounted) return;
        Navigator.of(context).pop(); // Close overlay
        widget.onContinuePaidCall(addedGems); // Resume Paid Calling on existing active call
      },
    );

    if (mounted) {
      setState(() => _isRecharging = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final activePromoItem = _carouselItems.isNotEmpty ? _carouselItems[_carouselIndex % _carouselItems.length] : null;
    final bgImageUrl = activePromoItem?['profile_image']?.toString() ?? widget.activeHost.avatarUrl;
    final promoMessage = activePromoItem?['promotional_message']?.toString() ?? 'Recharge & call me!';

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _handleSystemBack();
      },
      child: Material(
        color: Colors.transparent,
        child: Stack(
          fit: StackFit.expand,
          children: [
            // BACKGROUND LAYER: Dynamic Auto-Sliding Host Promotional Carousel (Strictly UI-only, never changes active Call Host!)
            AnimatedSwitcher(
              duration: const Duration(milliseconds: 500),
              transitionBuilder: (child, anim) {
                if (_animationType == 'scale') {
                  return ScaleTransition(scale: Tween(begin: 1.04, end: 1.0).animate(anim), child: FadeTransition(opacity: anim, child: child));
                }
                return FadeTransition(opacity: anim, child: child);
              },
              child: SizedBox.expand(
                key: ValueKey(bgImageUrl),
                child: CachedImageLoader(
                  imageUrl: bgImageUrl,
                  fit: BoxFit.cover,
                  memCacheWidth: 720,
                ),
              ),
            ),

            // Darkened Blur Scrim over Background Carousel
            BackdropFilter(
              filter: ImageFilter.blur(sigmaX: 6, sigmaY: 6),
              child: Container(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [
                      Colors.black.withValues(alpha: 0.45),
                      const Color(0xFF100B1C).withValues(alpha: 0.88),
                      const Color(0xFF0A0714).withValues(alpha: 0.96),
                    ],
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                  ),
                ),
              ),
            ),

            // FOREGROUND LAYER: Header, X Button, Packages, Current Balance & Continue Button
            SafeArea(
              child: Column(
                children: [
                  // Top Bar: Connected Call Context + Close (X) Button that ENDS CALL
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                          decoration: BoxDecoration(
                            color: Colors.black54,
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(color: Colors.white24),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(Icons.videocam_rounded, color: Color(0xFFFF2A6D), size: 15),
                              const SizedBox(width: 6),
                              Text(
                                'In Call: ${widget.activeHost.name}',
                                style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w600),
                              ),
                            ],
                          ),
                        ),
                        // Close (X) Button — Ends the entire video call & returns Home
                        InkWell(
                          onTap: _isTerminating ? null : _handlePressCloseX,
                          borderRadius: BorderRadius.circular(24),
                          child: Container(
                            width: 38,
                            height: 38,
                            decoration: BoxDecoration(
                              color: Colors.black.withValues(alpha: 0.6),
                              shape: BoxShape.circle,
                              border: Border.all(color: Colors.white30),
                            ),
                            child: _isTerminating
                                ? const Padding(
                                    padding: EdgeInsets.all(10),
                                    child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                                  )
                                : const Icon(Icons.close_rounded, color: Colors.white, size: 22),
                          ),
                        ),
                      ],
                    ),
                  ),

                  const Spacer(),

                  // Bottom Recharge Modal Card
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.fromLTRB(16, 18, 16, 20),
                    decoration: BoxDecoration(
                      color: const Color(0xFF171226).withValues(alpha: 0.96),
                      borderRadius: const BorderRadius.vertical(top: Radius.circular(26)),
                      border: Border.all(color: const Color(0xFFFF2A6D).withValues(alpha: 0.35)),
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    promoMessage,
                                    style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w800),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                  const SizedBox(height: 3),
                                  Text(
                                    'Free trial ended • ${widget.ratePerMinute} Gems/min to continue',
                                    style: const TextStyle(color: Colors.white60, fontSize: 12),
                                  ),
                                ],
                              ),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                              decoration: BoxDecoration(
                                color: const Color(0xFFFFB300).withValues(alpha: 0.16),
                                borderRadius: BorderRadius.circular(14),
                                border: Border.all(color: const Color(0xFFFFB300).withValues(alpha: 0.5)),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Icon(Icons.diamond_rounded, color: Color(0xFFFFD54F), size: 15),
                                  const SizedBox(width: 4),
                                  Text(
                                    '$_currentGems',
                                    style: const TextStyle(color: Color(0xFFFFD54F), fontWeight: FontWeight.bold, fontSize: 12.5),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 14),

                        // Dynamic Coin Packages Grid from Laravel
                        if (_packages.isNotEmpty)
                          GridView.builder(
                            shrinkWrap: true,
                            physics: const NeverScrollableScrollPhysics(),
                            itemCount: _packages.length > 6 ? 6 : _packages.length,
                            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                              crossAxisCount: 3,
                              crossAxisSpacing: 8,
                              mainAxisSpacing: 8,
                              childAspectRatio: 1.05,
                            ),
                            itemBuilder: (_, idx) {
                              final p = _packages[idx];
                              final isSel = idx == _selectedPackageIdx;
                              final coins = p['coins'] ?? p['coin_amount'] ?? p['gems'] ?? 0;
                              final bonus = int.tryParse('${p['bonus_coins'] ?? 0}') ?? 0;
                              final price = p['price'] ?? p['amount'] ?? 0;
                              final currency = (p['currency_symbol'] ?? p['currency'] ?? '৳').toString();
                              final discount = int.tryParse('${p['discount_percentage'] ?? 0}') ?? 0;

                              return GestureDetector(
                                onTap: () => setState(() => _selectedPackageIdx = idx),
                                child: Container(
                                  padding: const EdgeInsets.all(8),
                                  decoration: BoxDecoration(
                                    color: isSel ? const Color(0xFF2D1942) : const Color(0xFF211C33),
                                    borderRadius: BorderRadius.circular(14),
                                    border: Border.all(
                                      color: isSel ? const Color(0xFFFF2A6D) : Colors.white12,
                                      width: isSel ? 1.8 : 0.8,
                                    ),
                                  ),
                                  child: Column(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      if (discount > 0)
                                        Container(
                                          padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                                          margin: const EdgeInsets.only(bottom: 3),
                                          decoration: BoxDecoration(
                                            color: const Color(0xFFFF2A6D),
                                            borderRadius: BorderRadius.circular(6),
                                          ),
                                          child: Text('-$discount%', style: const TextStyle(color: Colors.white, fontSize: 9, fontWeight: FontWeight.bold)),
                                        ),
                                      Text(
                                        '$coins',
                                        style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 14),
                                      ),
                                      if (bonus > 0)
                                        Text('+$bonus bonus', style: const TextStyle(color: Color(0xFFFFD54F), fontSize: 9.5)),
                                      const SizedBox(height: 4),
                                      Text(
                                        '$currency$price',
                                        style: const TextStyle(color: Colors.greenAccent, fontWeight: FontWeight.bold, fontSize: 12),
                                      ),
                                    ],
                                  ),
                                ),
                              );
                            },
                          )
                        else
                          const Padding(
                            padding: EdgeInsets.symmetric(vertical: 12),
                            child: Center(child: Text('Loading recharge packages...', style: TextStyle(color: Colors.white60, fontSize: 12))),
                          ),

                        const SizedBox(height: 16),

                        // Continue Button -> Opens existing Recharge Payment Flow & resumes Paid Call
                        SizedBox(
                          width: double.infinity,
                          child: ElevatedButton(
                            style: ElevatedButton.styleFrom(
                              backgroundColor: const Color(0xFFFF2A6D),
                              padding: const EdgeInsets.symmetric(vertical: 14),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                            ),
                            onPressed: _isRecharging ? null : _handleContinueRecharge,
                            child: _isRecharging
                                ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                                : const Text(
                                    'Continue & Resume Call',
                                    style: TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.bold),
                                  ),
                          ),
                        ),
                      ],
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
