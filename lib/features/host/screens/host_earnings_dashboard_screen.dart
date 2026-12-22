import 'package:flutter/material.dart';
import '../../../core/services/platform_engagement_api_service.dart';

/// International Standard Host & Co-Host R-Coin Earnings Dashboard.
/// Strictly separates Diamonds (Spending Wallet) from R-Coins (Creator Earnings Wallet).
class HostEarningsDashboardScreen extends StatefulWidget {
  const HostEarningsDashboardScreen({super.key});

  @override
  State<HostEarningsDashboardScreen> createState() => _HostEarningsDashboardScreenState();
}

class _HostEarningsDashboardScreenState extends State<HostEarningsDashboardScreen> {
  Map<String, dynamic>? _data;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final res = await PlatformEngagementApiService.getCreatorEarningsDashboard();
    if (!mounted) return;
    setState(() {
      _data = res;
      _loading = false;
    });
  }

  void _openWithdrawModal() {
    if (_data == null) return;
    final rules = _data!['rules'] is Map ? Map<String, dynamic>.from(_data!['rules']) : <String, dynamic>{};
    final methods = _data!['payment_methods'] is List && (_data!['payment_methods'] as List).isNotEmpty
        ? List<String>.from((_data!['payment_methods'] as List).map((e) => e.toString()))
        : ['bKash', 'Nagad', 'Bank Transfer', 'USDT'];

    final amountCtrl = TextEditingController();
    final holderCtrl = TextEditingController();
    final accCtrl = TextEditingController();
    String selectedMethod = methods.first;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF15112A),
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => Padding(
          padding: EdgeInsets.fromLTRB(18, 18, 18, MediaQuery.of(ctx).viewInsets.bottom + 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Withdraw R-Coins', style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold)),
              const SizedBox(height: 6),
              Text(
                'Available: ${_data!['available_rcoins']} R • Min: ${rules['min_withdrawal_rcoins'] ?? 1000} R',
                style: const TextStyle(color: Colors.white60, fontSize: 12),
              ),
              const SizedBox(height: 14),
              TextField(
                controller: amountCtrl,
                keyboardType: TextInputType.number,
                style: const TextStyle(color: Colors.white),
                decoration: _inputDeco('R-Coins Amount'),
              ),
              const SizedBox(height: 10),
              DropdownButtonFormField<String>(
                initialValue: selectedMethod,
                dropdownColor: const Color(0xFF1E173B),
                style: const TextStyle(color: Colors.white),
                decoration: _inputDeco('Payment Method'),
                items: methods.map((m) => DropdownMenuItem(value: m, child: Text(m))).toList(),
                onChanged: (v) {
                  if (v != null) setModalState(() => selectedMethod = v);
                },
              ),
              const SizedBox(height: 10),
              TextField(controller: holderCtrl, style: const TextStyle(color: Colors.white), decoration: _inputDeco('Account Holder Name')),
              const SizedBox(height: 10),
              TextField(controller: accCtrl, style: const TextStyle(color: Colors.white), decoration: _inputDeco('Account / Wallet Number')),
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
                  onPressed: () async {
                    final amt = double.tryParse(amountCtrl.text.trim()) ?? 0;
                    if (amt <= 0 || holderCtrl.text.trim().isEmpty || accCtrl.text.trim().isEmpty) return;
                    Navigator.pop(ctx);
                    final r = await PlatformEngagementApiService.submitCreatorWithdrawal(
                      rcoinsAmount: amt,
                      paymentMethod: selectedMethod,
                      accountHolderName: holderCtrl.text.trim(),
                      accountNumber: accCtrl.text.trim(),
                    );
                    if (!mounted) return;
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text(r['message']?.toString() ?? 'Submitted')),
                    );
                    _load();
                  },
                  child: const Text('Submit Withdrawal Request', style: TextStyle(fontWeight: FontWeight.bold)),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  InputDecoration _inputDeco(String label) => InputDecoration(
        labelText: label,
        labelStyle: const TextStyle(color: Colors.white60, fontSize: 13),
        filled: true,
        fillColor: Colors.white.withValues(alpha: 0.06),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
      );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF0B0914),
      appBar: AppBar(
        backgroundColor: const Color(0xFF0B0914),
        foregroundColor: Colors.white,
        title: const Text('Host R-Coin Earnings', style: TextStyle(fontWeight: FontWeight.bold)),
        actions: [
          IconButton(icon: const Icon(Icons.refresh_rounded), onPressed: _load),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator(color: Color(0xFFE91E63)))
          : _data == null
              ? const Center(child: Text('Unable to load earnings dashboard', style: TextStyle(color: Colors.white54)))
              : RefreshIndicator(
                  onRefresh: _load,
                  child: ListView(
                    padding: const EdgeInsets.all(16),
                    children: [
                      // Primary R-Coin Wallet Card
                      Container(
                        padding: const EdgeInsets.all(20),
                        decoration: BoxDecoration(
                          gradient: const LinearGradient(colors: [Color(0xFF7C3AED), Color(0xFFE91E63)]),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text('Available Withdrawal Balance (R-Coins)', style: TextStyle(color: Colors.white70, fontSize: 12)),
                            const SizedBox(height: 6),
                            Text(
                              '${_data!['available_rcoins']} R',
                              style: const TextStyle(color: Colors.white, fontSize: 30, fontWeight: FontWeight.w900),
                            ),
                            const SizedBox(height: 12),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text('Pending: ${_data!['pending_withdrawal_rcoins']} R', style: const TextStyle(color: Colors.white70, fontSize: 12)),
                                Text('Withdrawn: ${_data!['total_withdrawn_rcoins']} R', style: const TextStyle(color: Colors.white70, fontSize: 12)),
                              ],
                            ),
                            const SizedBox(height: 14),
                            SizedBox(
                              width: double.infinity,
                              child: ElevatedButton(
                                onPressed: _openWithdrawModal,
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: Colors.white,
                                  foregroundColor: const Color(0xFF7C3AED),
                                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                                ),
                                child: const Text('Request Withdrawal', style: TextStyle(fontWeight: FontWeight.bold)),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 14),

                      // KPI Grid: Lifetime / Today / Weekly / Monthly / Main Host / Co-Host
                      GridView.count(
                        shrinkWrap: true,
                        physics: const NeverScrollableScrollPhysics(),
                        crossAxisCount: 2,
                        mainAxisSpacing: 10,
                        crossAxisSpacing: 10,
                        childAspectRatio: 2.1,
                        children: [
                          _statTile('Lifetime Earnings', '${_data!['total_lifetime_rcoins']} R', const Color(0xFF38BDF8)),
                          _statTile('Today Earnings', '${_data!['today_rcoins']} R', const Color(0xFF10B981)),
                          _statTile('Weekly Earnings', '${_data!['weekly_rcoins']} R', const Color(0xFFF59E0B)),
                          _statTile('Monthly Earnings', '${_data!['monthly_rcoins']} R', const Color(0xFFEC4899)),
                          _statTile('Main Host Gifts', '${_data!['main_host_rcoins']} R', const Color(0xFFA855F7)),
                          _statTile('Co-Host Gifts', '${_data!['cohost_rcoins']} R', const Color(0xFF22D3EE)),
                        ],
                      ),
                      const SizedBox(height: 18),

                      // Earnings Transaction History
                      const Text('Earnings Transaction History', style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold)),
                      const SizedBox(height: 10),
                      ...((_data!['history'] as List? ?? []).map((item) {
                        final m = Map<String, dynamic>.from(item);
                        final amt = double.tryParse(m['rcoins_amount']?.toString() ?? '0') ?? 0;
                        return Container(
                          margin: const EdgeInsets.only(bottom: 8),
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.05),
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: Row(
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      m['gift_name'] != null
                                          ? '${m['gift_name']} x${m['quantity']} (${m['recipient_role']})'
                                          : (m['note']?.toString() ?? m['entry_type']?.toString() ?? 'Transaction'),
                                      style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600, fontSize: 13),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      'From: ${m['sender_name'] ?? 'System'} • 💎 ${m['diamond_value']}',
                                      style: const TextStyle(color: Colors.white54, fontSize: 11),
                                    ),
                                  ],
                                ),
                              ),
                              Text(
                                '${amt >= 0 ? '+' : ''}${amt.toStringAsFixed(2)} R',
                                style: TextStyle(
                                  color: amt >= 0 ? Colors.greenAccent : Colors.redAccent,
                                  fontWeight: FontWeight.bold,
                                  fontSize: 14,
                                ),
                              ),
                            ],
                          ),
                        );
                      })),
                    ],
                  ),
                ),
    );
  }

  Widget _statTile(String title, String val, Color accent) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.05),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: accent.withValues(alpha: 0.3)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text(title, style: const TextStyle(color: Colors.white60, fontSize: 11)),
          const SizedBox(height: 4),
          Text(val, style: TextStyle(color: accent, fontSize: 16, fontWeight: FontWeight.bold)),
        ],
      ),
    );
  }
}
