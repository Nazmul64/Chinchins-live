import 'dart:async';
import 'dart:ui';
import 'package:flutter/material.dart';
import '../../../core/services/live_sync_service.dart';
import '../../../core/theme/app_colors.dart';
import '../../wallet/services/wallet_api_service.dart';

/// Full-screen Blurred Pending Call Screen shown immediately after a zero-balance user
/// submits a Deposit Request while trying to call a host.
/// Audio/video remain paused (blurred) until Admin approves the deposit OR a Coin Reseller
/// sends Gems — at which moment this screen auto-closes and starts the 1v1 call with zero reload.
class PendingApprovalCallScreen extends StatefulWidget {
  final int initialCoins;
  final String transactionId;
  final String paymentMethodName;
  final VoidCallback onApprovedStartCall;

  const PendingApprovalCallScreen({
    super.key,
    required this.initialCoins,
    required this.transactionId,
    required this.paymentMethodName,
    required this.onApprovedStartCall,
  });

  @override
  State<PendingApprovalCallScreen> createState() => _PendingApprovalCallScreenState();
}

class _PendingApprovalCallScreenState extends State<PendingApprovalCallScreen>
    with SingleTickerProviderStateMixin {
  late AnimationController _pulseCtrl;
  Timer? _pollTimer;
  StreamSubscription<LiveSyncEvent>? _syncSub;
  bool _handled = false;
  int _liveCoins = 0;

  @override
  void initState() {
    super.initState();
    _liveCoins = widget.initialCoins;
    _pulseCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1400),
    )..repeat(reverse: true);

    // 1. Listen to global LiveSyncService (instant reaction to Admin approval OR Reseller coin send)
    _syncSub = LiveSyncService.instance.stream.listen((event) {
      if (_handled || !mounted) return;
      final u = event.user;
      if (u != null) {
        final c = int.tryParse('${u['coins'] ?? _liveCoins}') ?? _liveCoins;
        _handleCoinsCheck(c);
      }
    });

    // 2. Direct 2-second live balance poll (bypassing cache) as belt-and-suspenders
    _pollTimer = Timer.periodic(const Duration(seconds: 2), (_) => _pollBalance());
  }

  @override
  void dispose() {
    _pollTimer?.cancel();
    _syncSub?.cancel();
    _pulseCtrl.dispose();
    super.dispose();
  }

  Future<void> _pollBalance() async {
    if (_handled || !mounted) return;
    try {
      final data = await WalletApiService.getWalletBalance(forceRefresh: true);
      if (!mounted || _handled || data == null) return;
      final c = int.tryParse('${data['coins'] ?? data['balance'] ?? _liveCoins}') ?? _liveCoins;
      _handleCoinsCheck(c);
    } catch (_) {}
  }

  void _handleCoinsCheck(int latestCoins) {
    if (_handled || !mounted) return;
    if (latestCoins != _liveCoins) {
      setState(() => _liveCoins = latestCoins);
    }
    if (latestCoins > widget.initialCoins) {
      _handled = true;
      _pollTimer?.cancel();
      _syncSub?.cancel();
      final added = latestCoins - widget.initialCoins;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('✅ +$added Gems Approved! Connecting your call now...'),
          backgroundColor: const Color(0xFF10B981),
          duration: const Duration(seconds: 2),
        ),
      );

      // Pop PendingApprovalCallScreen -> DepositScreen -> PaymentOptionsScreen
      final nav = Navigator.of(context);
      if (nav.canPop()) nav.pop();
      if (nav.canPop()) nav.pop();
      if (nav.canPop()) nav.pop();

      WidgetsBinding.instance.addPostFrameCallback((_) {
        widget.onApprovedStartCall();
      });
    }
  }

  void _cancelCall() {
    _handled = true;
    _pollTimer?.cancel();
    _syncSub?.cancel();
    final nav = Navigator.of(context);
    if (nav.canPop()) nav.pop();
    if (nav.canPop()) nav.pop();
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      child: Scaffold(
        backgroundColor: const Color(0xFF0E091A),
        body: Stack(
          fit: StackFit.expand,
          children: [
            // Blurred ambient call background
            Container(
              decoration: const BoxDecoration(
                gradient: RadialGradient(
                  center: Alignment(0, -0.35),
                  radius: 1.25,
                  colors: [
                    Color(0xFF5B1F69),
                    Color(0xFF23113A),
                    Color(0xFF0C0716),
                  ],
                ),
              ),
            ),
            BackdropFilter(
              filter: ImageFilter.blur(sigmaX: 22, sigmaY: 22),
              child: Container(
                color: Colors.black.withValues(alpha: 0.45),
              ),
            ),

            // Foreground Pending Call UI
            SafeArea(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
                child: Column(
                  children: [
                    // Top Pending Status Pill
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
                      decoration: BoxDecoration(
                        color: Colors.amber.withValues(alpha: 0.16),
                        borderRadius: BorderRadius.circular(30),
                        border: Border.all(color: Colors.amber.withValues(alpha: 0.65)),
                      ),
                      child: const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          SizedBox(
                            width: 10,
                            height: 10,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.amber,
                            ),
                          ),
                          SizedBox(width: 8),
                          Text(
                            'PENDING • WAITING FOR APPROVAL',
                            style: TextStyle(
                              color: Colors.amber,
                              fontSize: 11,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 0.8,
                            ),
                          ),
                        ],
                      ),
                    ),

                    const Spacer(),

                    // Pulsing Blurred Call Avatar Ring
                    AnimatedBuilder(
                      animation: _pulseCtrl,
                      builder: (context, child) {
                        final scale = 1.0 + (_pulseCtrl.value * 0.12);
                        return Transform.scale(
                          scale: scale,
                          child: Container(
                            width: 132,
                            height: 132,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              gradient: LinearGradient(
                                colors: [
                                  AppColors.neonPink.withValues(alpha: 0.35),
                                  AppColors.neonPurple.withValues(alpha: 0.35),
                                ],
                              ),
                              border: Border.all(
                                color: AppColors.neonPink.withValues(alpha: 0.8),
                                width: 2.5,
                              ),
                              boxShadow: [
                                BoxShadow(
                                  color: AppColors.neonPink.withValues(alpha: 0.35),
                                  blurRadius: 28,
                                  spreadRadius: 4,
                                ),
                              ],
                            ),
                            child: const Icon(
                              Icons.videocam_off_rounded,
                              color: Colors.white,
                              size: 52,
                            ),
                          ),
                        );
                      },
                    ),

                    const SizedBox(height: 26),

                    const Text(
                      'Call Pending',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 26,
                        fontWeight: FontWeight.w900,
                        letterSpacing: 0.3,
                      ),
                    ),
                    const SizedBox(height: 10),
                    const Text(
                      'Your deposit has been submitted!\nPlease wait for Admin approval or Coin Reseller top-up.\nYour call will connect automatically once Gems arrive.',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: Colors.white70,
                        fontSize: 13.5,
                        height: 1.5,
                      ),
                    ),

                    const SizedBox(height: 24),

                    // Deposit & Live Balance Card
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.08),
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(color: Colors.white.withValues(alpha: 0.16)),
                      ),
                      child: Column(
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              const Text('Payment Method', style: TextStyle(color: Colors.white60, fontSize: 12)),
                              Text(
                                widget.paymentMethodName,
                                style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.bold),
                              ),
                            ],
                          ),
                          const Divider(color: Colors.white12, height: 18),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              const Text('Transaction ID', style: TextStyle(color: Colors.white60, fontSize: 12)),
                              Text(
                                widget.transactionId,
                                style: const TextStyle(color: Colors.amber, fontSize: 13, fontWeight: FontWeight.bold),
                              ),
                            ],
                          ),
                          const Divider(color: Colors.white12, height: 18),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              const Text('Live Balance', style: TextStyle(color: Colors.white60, fontSize: 12)),
                              Row(
                                children: [
                                  const Icon(Icons.diamond_rounded, color: AppColors.gemYellow, size: 15),
                                  const SizedBox(width: 4),
                                  Text(
                                    '$_liveCoins Gems',
                                    style: const TextStyle(color: AppColors.gemYellow, fontSize: 13, fontWeight: FontWeight.bold),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),

                    const Spacer(),

                    // Cancel Call Button
                    Column(
                      children: [
                        GestureDetector(
                          onTap: _cancelCall,
                          child: Container(
                            width: 66,
                            height: 66,
                            decoration: const BoxDecoration(
                              color: Color(0xFFEF4444),
                              shape: BoxShape.circle,
                              boxShadow: [
                                BoxShadow(
                                  color: Color(0x66EF4444),
                                  blurRadius: 18,
                                  spreadRadius: 2,
                                ),
                              ],
                            ),
                            child: const Icon(Icons.call_end_rounded, color: Colors.white, size: 32),
                          ),
                        ),
                        const SizedBox(height: 8),
                        const Text(
                          'Cancel Call',
                          style: TextStyle(color: Colors.white70, fontSize: 12.5, fontWeight: FontWeight.w600),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
