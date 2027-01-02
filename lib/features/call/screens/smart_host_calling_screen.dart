import 'dart:async';
import 'package:flutter/material.dart';
import '../../../core/models/model_profile.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/cached_image_loader.dart';
import '../services/smart_host_call_service.dart';
import '../services/streaming_service.dart';

/// Host-Initiated Smart Calling & Platform-Sponsored Free Trial Hub
/// - Random Call (Laravel picks eligible available user including zero-balance users)
/// - Direct Call from Available Online User Pool
/// - Transparent Host-Only Local Camera Snapshot Toggle & Consent
/// - Smart Call History
class SmartHostCallingScreen extends StatefulWidget {
  const SmartHostCallingScreen({super.key});

  @override
  State<SmartHostCallingScreen> createState() => _SmartHostCallingScreenState();
}

class _SmartHostCallingScreenState extends State<SmartHostCallingScreen> {
  List<Map<String, dynamic>> _availableUsers = [];
  List<Map<String, dynamic>> _history = [];
  bool _isLoading = true;
  bool _isCallingRandom = false;
  bool _snapshotEnabled = false;
  bool _snapshotConsent = false;
  String _captureMode = 'manual';
  int _selectedTab = 0;

  @override
  void initState() {
    super.initState();
    _loadAll();
  }

  Future<void> _loadAll() async {
    setState(() => _isLoading = true);
    await SmartHostCallService.updatePresence(isOnline: true, availability: 'available');
    final results = await Future.wait([
      SmartHostCallService.getAvailableUsers(),
      SmartHostCallService.getHostSnapshotConfig(),
      SmartHostCallService.getCallHistory(),
    ]);
    if (!mounted) return;
    final snapCfg = results[1] as Map<String, dynamic>?;
    setState(() {
      _availableUsers = results[0] as List<Map<String, dynamic>>;
      _history = results[2] as List<Map<String, dynamic>>;
      _snapshotEnabled = snapCfg?['host_toggle_enabled'] == true;
      _snapshotConsent = snapCfg?['host_consent_accepted'] == true;
      _captureMode = (snapCfg?['capture_mode'] ?? 'manual').toString();
      _isLoading = false;
    });
  }

  Future<void> _toggleSnapshot(bool nextValue) async {
    if (nextValue && !_snapshotConsent) {
      final agreed = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          backgroundColor: const Color(0xFF1A162B),
          title: const Text('Host Local Camera Snapshot Consent', style: TextStyle(color: Colors.white, fontSize: 16)),
          content: const Text(
            'When enabled, snapshots are captured ONLY from your own local host camera feed during video calls and delivered to the user\'s chat conversation. The user\'s video or screen is never captured. You can disable this anytime.',
            style: TextStyle(color: Colors.white70, fontSize: 13),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
            ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: AppColors.neonPink),
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('I Agree & Enable', style: TextStyle(color: Colors.white)),
            ),
          ],
        ),
      );
      if (agreed != true) return;
      _snapshotConsent = true;
    }

    final ok = await SmartHostCallService.updateHostSnapshotConfig(
      enabled: nextValue,
      consentAccepted: _snapshotConsent || nextValue,
      captureMode: _captureMode,
    );
    if (ok && mounted) {
      setState(() => _snapshotEnabled = nextValue);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(nextValue ? 'Host local-camera snapshot sharing enabled.' : 'Host snapshot sharing disabled.'),
          backgroundColor: nextValue ? Colors.green : Colors.orange,
        ),
      );
    }
  }

  Future<void> _launchRandomCall() async {
    if (_isCallingRandom) return;
    setState(() => _isCallingRandom = true);
    final res = await SmartHostCallService.initiateRandomCall(callType: 'video');
    if (!mounted) return;
    setState(() => _isCallingRandom = false);
    _handleCallResponse(res);
  }

  Future<void> _launchDirectCall(Map<String, dynamic> user) async {
    final targetId = int.tryParse('${user['id']}') ?? 0;
    if (targetId <= 0) return;
    final res = await SmartHostCallService.initiateDirectCall(targetUserId: targetId, callType: 'video');
    if (!mounted) return;
    _handleCallResponse(res);
  }

  void _handleCallResponse(Map<String, dynamic> res) {
    if (res['success'] != true || res['data'] is! Map) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(res['message']?.toString() ?? 'Unable to start call right now.'),
          backgroundColor: Colors.redAccent,
        ),
      );
      return;
    }

    final data = Map<String, dynamic>.from(res['data']);
    final receiver = data['receiver'] is Map ? Map<String, dynamic>.from(data['receiver']) : <String, dynamic>{};
    final int callId = int.tryParse('${data['call_id'] ?? data['call_session_id'] ?? 0}') ?? 0;
    final String channelName = (data['channel_name'] ?? 'smart_call_$callId').toString();
    final bool isFreeTrial = data['is_free_trial'] == true || data['is_promotional'] == true;
    final int trialDuration = int.tryParse('${data['trial_duration'] ?? data['free_duration_seconds'] ?? 0}') ?? 0;
    final int ratePerMinute = int.tryParse('${data['rate_per_minute'] ?? 100}') ?? 100;

    final targetModel = ModelProfile.fromJson({
      'id': (receiver['id'] ?? '').toString(),
      'account_id': (receiver['account_id'] ?? receiver['id'] ?? '').toString(),
      'name': (receiver['name'] ?? 'User').toString(),
      'avatar': (receiver['avatar'] ?? '').toString(),
      'video_call_rate': ratePerMinute,
    });

    StreamingService.startDynamicCall(
      context: context,
      model: targetModel,
      callId: callId > 0 ? callId : null,
      channelName: channelName,
      callType: 'video',
      isFreeTrial: isFreeTrial,
      freeDurationSeconds: trialDuration,
      ratePerMinute: ratePerMinute,
      isIncoming: false,
      initialSessionData: data,
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.backgroundDark,
      appBar: AppBar(
        backgroundColor: const Color(0xFF151029),
        title: const Text('Smart Host Calling', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 17)),
        iconTheme: const IconThemeData(color: Colors.white),
        actions: [
          IconButton(icon: const Icon(Icons.refresh_rounded), onPressed: _loadAll),
        ],
      ),
      body: Column(
        children: [
          // Top Action Banner: Random Call + Host Snapshot Consent Toggle
          Container(
            margin: const EdgeInsets.all(14),
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              gradient: const LinearGradient(colors: [Color(0xFF2B144D), Color(0xFF1A1230)]),
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: const Color(0xFFFF2A6D).withValues(alpha: 0.4)),
            ),
            child: Column(
              children: [
                Row(
                  children: [
                    Expanded(
                      child: ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFFFF2A6D),
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                        ),
                        onPressed: _isCallingRandom ? null : _launchRandomCall,
                        icon: _isCallingRandom
                            ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                            : const Icon(Icons.shuffle_rounded, color: Colors.white),
                        label: const Text(
                          'Start Random Free-Trial Call',
                          style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Host Local-Camera Snapshot to Chat', style: TextStyle(color: Colors.white, fontSize: 12.5, fontWeight: FontWeight.w600)),
                          Text('Captures ONLY your own host camera with visible indicator', style: TextStyle(color: Colors.white54, fontSize: 10.5)),
                        ],
                      ),
                    ),
                    Switch(
                      value: _snapshotEnabled,
                      activeTrackColor: const Color(0xFFFF2A6D),
                      onChanged: _toggleSnapshot,
                    ),
                  ],
                ),
              ],
            ),
          ),

          // Tabs: Available Pool vs Call History
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14),
            child: Row(
              children: [
                Expanded(
                  child: ChoiceChip(
                    label: Text('Available Users (${_availableUsers.length})'),
                    selected: _selectedTab == 0,
                    onSelected: (_) => setState(() => _selectedTab = 0),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: ChoiceChip(
                    label: Text('Call History (${_history.length})'),
                    selected: _selectedTab == 1,
                    onSelected: (_) => setState(() => _selectedTab = 1),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),

          Expanded(
            child: _isLoading
                ? const Center(child: CircularProgressIndicator(color: AppColors.neonPink))
                : (_selectedTab == 0 ? _buildAvailableList() : _buildHistoryList()),
          ),
        ],
      ),
    );
  }

  Widget _buildAvailableList() {
    if (_availableUsers.isEmpty) {
      return const Center(
        child: Text('No available online users right now. Pull or tap refresh.', style: TextStyle(color: Colors.white60)),
      );
    }
    return RefreshIndicator(
      onRefresh: _loadAll,
      child: ListView.builder(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
        itemCount: _availableUsers.length,
        itemBuilder: (ctx, i) {
          final u = _availableUsers[i];
          final promo = u['promotional_eligible'] == true;
          final trialSec = u['trial_duration'] ?? 0;
          return Card(
            color: const Color(0xFF1B162C),
            margin: const EdgeInsets.only(bottom: 10),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
            child: ListTile(
              leading: ClipOval(
                child: CachedImageLoader(
                  imageUrl: (u['avatar'] ?? '').toString(),
                  width: 44,
                  height: 44,
                  memCacheWidth: 128,
                ),
              ),
              title: Text((u['name'] ?? 'User').toString(), style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
              subtitle: Text(
                promo ? 'Free Trial Eligible • ${trialSec}s Platform Sponsored' : 'Paid Call Available',
                style: TextStyle(color: promo ? Colors.greenAccent : Colors.white60, fontSize: 11.5),
              ),
              trailing: ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFFFF2A6D),
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
                onPressed: () => _launchDirectCall(u),
                icon: const Icon(Icons.videocam_rounded, color: Colors.white, size: 16),
                label: const Text('Call', style: TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.bold)),
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildHistoryList() {
    if (_history.isEmpty) {
      return const Center(child: Text('No call history yet.', style: TextStyle(color: Colors.white60)));
    }
    return ListView.builder(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
      itemCount: _history.length,
      itemBuilder: (ctx, i) {
        final s = _history[i];
        final isPromo = s['is_promotional'] == true || s['is_free_trial'] == true;
        return Card(
          color: const Color(0xFF1B162C),
          margin: const EdgeInsets.only(bottom: 8),
          child: ListTile(
            leading: Icon(
              isPromo ? Icons.card_giftcard_rounded : Icons.videocam_rounded,
              color: isPromo ? Colors.greenAccent : AppColors.neonPink,
            ),
            title: Text(
              'Call #${s['id']} • ${s['status']}',
              style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600, fontSize: 13.5),
            ),
            subtitle: Text(
              'Duration: ${s['duration_seconds'] ?? 0}s • Trial: ${s['trial_duration'] ?? 0}s • Coins: ${s['coins_deducted'] ?? 0}',
              style: const TextStyle(color: Colors.white60, fontSize: 11.5),
            ),
          ),
        );
      },
    );
  }
}
