import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import '../../../core/constants/api_constants.dart';
import '../../../core/services/live_sync_service.dart';
import '../../../core/theme/app_colors.dart';
import '../../auth/services/auth_api_service.dart';

/// Dedicated Host Earnings Dashboard (Separate from Viewer Coin Wallet).
/// Displays Total Gift Earnings, Available Diamonds, Pending Diamonds, Withdrawn Amount,
/// Daily/Weekly/Monthly Earnings, Gift Ledger History, and Withdrawal submission — synced live via AJAX.
class HostEarningsScreen extends StatefulWidget {
  const HostEarningsScreen({super.key});

  @override
  State<HostEarningsScreen> createState() => _HostEarningsScreenState();
}

class _HostEarningsScreenState extends State<HostEarningsScreen> {
  bool _loading = true;
  bool _submitting = false;
  Map<String, dynamic> _summary = {};
  List<Map<String, dynamic>> _history = [];
  StreamSubscription<LiveSyncEvent>? _syncSub;

  final _amountCtrl = TextEditingController();
  final _accountCtrl = TextEditingController();
  String _method = 'bKash';

  @override
  void initState() {
    super.initState();
    _loadAll();
    _syncSub = LiveSyncService.instance.onDomains(
      {'wallet', 'gifts', 'hosts'},
      () {
        if (mounted) _loadAll();
      },
      onUserChange: true,
    );
  }

  @override
  void dispose() {
    _syncSub?.cancel();
    _amountCtrl.dispose();
    _accountCtrl.dispose();
    super.dispose();
  }

  Future<Map<String, String>> _headers() async {
    final token = await AuthApiService.getToken();
    return {
      'Accept': 'application/json',
      'Content-Type': 'application/json',
      'Cache-Control': 'no-cache',
      if (token != null && token.isNotEmpty) 'Authorization': 'Bearer $token',
    };
  }

  Future<void> _loadAll() async {
    try {
      final h = await _headers();
      final ts = DateTime.now().millisecondsSinceEpoch;
      final results = await Future.wait([
        http.get(Uri.parse('${ApiConstants.baseUrl}/v1/host/earnings/summary?_t=$ts'), headers: h).timeout(const Duration(seconds: 8)),
        http.get(Uri.parse('${ApiConstants.baseUrl}/v1/host/earnings/history?_t=$ts'), headers: h).timeout(const Duration(seconds: 8)),
      ]);

      if (!mounted) return;
      if (results[0].statusCode == 200) {
        final d = jsonDecode(results[0].body);
        if (d is Map && d['data'] is Map) {
          _summary = Map<String, dynamic>.from(d['data'] as Map);
        }
      }
      if (results[1].statusCode == 200) {
        final d = jsonDecode(results[1].body);
        if (d is Map && d['data'] is List) {
          _history = (d['data'] as List).whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
        }
      }
    } catch (_) {}
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _submitWithdrawal() async {
    final amt = double.tryParse(_amountCtrl.text.trim()) ?? 0;
    final acc = _accountCtrl.text.trim();
    if (amt <= 0 || acc.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Enter valid Diamonds amount and account number'), backgroundColor: Colors.redAccent),
      );
      return;
    }

    setState(() => _submitting = true);
    try {
      final h = await _headers();
      final res = await http.post(
        Uri.parse('${ApiConstants.baseUrl}/v1/host/withdrawals'),
        headers: h,
        body: jsonEncode({
          'amount': amt,
          'payment_method': _method,
          'account_number': acc,
        }),
      ).timeout(const Duration(seconds: 10));

      if (!mounted) return;
      final d = jsonDecode(res.body);
      final ok = res.statusCode == 200 && (d['status'] == true || d['success'] == true);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(d['message']?.toString() ?? (ok ? 'Withdrawal submitted!' : 'Failed')),
          backgroundColor: ok ? const Color(0xFF10B981) : Colors.redAccent,
        ),
      );
      if (ok) {
        _amountCtrl.clear();
        _loadAll();
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error: $e'), backgroundColor: Colors.redAccent),
        );
      }
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  Widget _statTile(String label, String val, Color color) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: const Color(0xFF1B1530),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: color.withValues(alpha: 0.35)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label, style: const TextStyle(color: Colors.white60, fontSize: 11)),
            const SizedBox(height: 4),
            Text(val, style: TextStyle(color: color, fontSize: 16, fontWeight: FontWeight.w900)),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final avail = _summary['available_diamonds'] ?? 0;
    final pending = _summary['pending_diamonds'] ?? 0;
    final withdrawn = _summary['withdrawn_amount'] ?? 0;
    final lifetime = _summary['total_gift_earnings'] ?? 0;
    final daily = _summary['daily_earnings'] ?? 0;
    final weekly = _summary['weekly_earnings'] ?? 0;
    final monthly = _summary['monthly_earnings'] ?? 0;
    final cfg = _summary['config'] is Map ? _summary['config'] as Map : {};

    return Scaffold(
      backgroundColor: AppColors.backgroundDark,
      appBar: AppBar(
        backgroundColor: AppColors.surfaceDark,
        title: const Text('Host Earnings & Withdraw', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 17)),
        centerTitle: true,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new_rounded, color: Colors.white, size: 20),
          onPressed: () => Navigator.pop(context),
        ),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator(color: AppColors.neonPink))
          : RefreshIndicator(
              onRefresh: _loadAll,
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  // Hero Available Diamonds Card
                  Container(
                    padding: const EdgeInsets.all(18),
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(colors: [Color(0xFF4C1D95), Color(0xFF831843)]),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('Available Host Diamonds', style: TextStyle(color: Colors.white70, fontSize: 12.5)),
                        const SizedBox(height: 6),
                        Text('💎 $avail', style: const TextStyle(color: Colors.white, fontSize: 30, fontWeight: FontWeight.w900)),
                        const SizedBox(height: 8),
                        Text(
                          'Host Share: ${cfg['host_share_percent'] ?? 70}%  •  Lifetime: 💎 $lifetime',
                          style: const TextStyle(color: Color(0xFFFFE082), fontSize: 12, fontWeight: FontWeight.w600),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),

                  Row(
                    children: [
                      _statTile('Pending', '💎 $pending', Colors.amber),
                      const SizedBox(width: 8),
                      _statTile('Withdrawn', '💎 $withdrawn', const Color(0xFF4ADE80)),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      _statTile('Daily', '💎 $daily', const Color(0xFF38BDF8)),
                      const SizedBox(width: 8),
                      _statTile('Weekly', '💎 $weekly', const Color(0xFFA78BFA)),
                      const SizedBox(width: 8),
                      _statTile('Monthly', '💎 $monthly', const Color(0xFFF472B6)),
                    ],
                  ),
                  const SizedBox(height: 18),

                  // Quick Withdrawal Request Card
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: const Color(0xFF1B1530),
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(color: Colors.white12),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('Request Host Withdrawal', style: TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.w800)),
                        const SizedBox(height: 12),
                        DropdownButtonFormField<String>(
                          value: _method,
                          dropdownColor: const Color(0xFF1B1530),
                          style: const TextStyle(color: Colors.white),
                          decoration: const InputDecoration(labelText: 'Payment Method', labelStyle: TextStyle(color: Colors.white60)),
                          items: const [
                            DropdownMenuItem(value: 'bKash', child: Text('bKash')),
                            DropdownMenuItem(value: 'Nagad', child: Text('Nagad')),
                            DropdownMenuItem(value: 'Rocket', child: Text('Rocket')),
                            DropdownMenuItem(value: 'Bank', child: Text('Bank Transfer')),
                          ],
                          onChanged: (v) => setState(() => _method = v ?? 'bKash'),
                        ),
                        const SizedBox(height: 10),
                        TextField(
                          controller: _amountCtrl,
                          keyboardType: TextInputType.number,
                          style: const TextStyle(color: Colors.white),
                          decoration: InputDecoration(
                            labelText: 'Diamonds Amount (Min: ${cfg['min_withdrawal'] ?? 1000})',
                            labelStyle: const TextStyle(color: Colors.white60),
                          ),
                        ),
                        const SizedBox(height: 10),
                        TextField(
                          controller: _accountCtrl,
                          style: const TextStyle(color: Colors.white),
                          decoration: const InputDecoration(
                            labelText: 'Account / Phone Number',
                            labelStyle: TextStyle(color: Colors.white60),
                          ),
                        ),
                        const SizedBox(height: 14),
                        SizedBox(
                          width: double.infinity,
                          height: 46,
                          child: ElevatedButton(
                            style: ElevatedButton.styleFrom(
                              backgroundColor: const Color(0xFF10B981),
                              foregroundColor: Colors.white,
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                            ),
                            onPressed: _submitting ? null : _submitWithdrawal,
                            child: _submitting
                                ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                                : const Text('Submit Withdrawal Request', style: TextStyle(fontWeight: FontWeight.w800)),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 18),

                  const Text('Gift Earnings Ledger', style: TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.w800)),
                  const SizedBox(height: 8),
                  if (_history.isEmpty)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 24),
                      child: Center(child: Text('No earnings transactions yet.', style: TextStyle(color: Colors.white54))),
                    )
                  else
                    ..._history.map((h) => Container(
                          margin: const EdgeInsets.only(bottom: 8),
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: const Color(0xFF1B1530),
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(color: Colors.white10),
                          ),
                          child: Row(
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      '${h['gift_name'] ?? h['entry_type']} (${h['sender_name'] ?? 'System'})',
                                      style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w700),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      'Ref: ${h['ledger_ref']} • ${h['note'] ?? ''}',
                                      style: const TextStyle(color: Colors.white54, fontSize: 11),
                                    ),
                                  ],
                                ),
                              ),
                              Text(
                                '💎 ${h['host_share']}',
                                style: TextStyle(
                                  color: (num.tryParse('${h['host_share']}') ?? 0) >= 0 ? const Color(0xFF4ADE80) : Colors.redAccent,
                                  fontWeight: FontWeight.w900,
                                  fontSize: 14,
                                ),
                              ),
                            ],
                          ),
                        )),
                ],
              ),
            ),
    );
  }
}
