import 'package:flutter/material.dart';
import '../models/cohost_models.dart';
import '../services/cohost_api_service.dart';

/// Host A Co-host Invitation Bottom Sheet:
/// - Lists eligible online hosts
/// - Search filter
/// - Send Co-host invitation
/// - Displays pending invitation status with Cancel button
class CohostInviteSheet extends StatefulWidget {
  final int liveStreamId;
  final VoidCallback? onInviteSent;

  const CohostInviteSheet({
    super.key,
    required this.liveStreamId,
    this.onInviteSent,
  });

  @override
  State<CohostInviteSheet> createState() => _CohostInviteSheetState();
}

class _CohostInviteSheetState extends State<CohostInviteSheet> {
  final TextEditingController _searchCtrl = TextEditingController();
  List<CohostUser> _hosts = [];
  List<CohostInvitationModel> _outgoing = [];
  bool _loading = true;
  int? _sendingToId;

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadData() async {
    setState(() => _loading = true);
    final results = await Future.wait([
      CohostApiService.getEligibleHosts(search: _searchCtrl.text),
      CohostApiService.getInvitations(),
    ]);
    if (!mounted) return;
    setState(() {
      _hosts = results[0] as List<CohostUser>;
      _outgoing = (results[1] as Map<String, List<CohostInvitationModel>>)['outgoing'] ?? [];
      _loading = false;
    });
  }

  Future<void> _invite(CohostUser host) async {
    setState(() => _sendingToId = host.id);
    final res = await CohostApiService.inviteHost(
      liveStreamId: widget.liveStreamId,
      inviteeId: host.id,
    );
    if (!mounted) return;
    setState(() => _sendingToId = null);

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(res['message']?.toString() ?? 'Invitation processed'),
        backgroundColor: res['status'] == true ? const Color(0xFF7C3AED) : Colors.redAccent,
      ),
    );
    if (res['status'] == true) {
      widget.onInviteSent?.call();
      _loadData();
    }
  }

  Future<void> _cancelInvite(CohostInvitationModel inv) async {
    final ok = await CohostApiService.cancelInvitation(inv.invitationId);
    if (!mounted) return;
    if (ok) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Pending invitation cancelled.')),
      );
      _loadData();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      height: MediaQuery.of(context).size.height * 0.68,
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 20),
      decoration: const BoxDecoration(
        color: Color(0xFF141126),
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Center(
            child: Container(
              width: 42,
              height: 4,
              decoration: BoxDecoration(color: Colors.white24, borderRadius: BorderRadius.circular(4)),
            ),
          ),
          const SizedBox(height: 14),
          const Row(
            children: [
              Icon(Icons.bolt_rounded, color: Color(0xFFFFD54F), size: 22),
              SizedBox(width: 8),
              Text(
                'Invite Co-Host (VS Live)',
                style: TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.bold),
              ),
            ],
          ),
          const SizedBox(height: 12),

          // Pending Outgoing Invitations
          if (_outgoing.isNotEmpty) ...[
            Container(
              padding: const EdgeInsets.all(10),
              margin: const EdgeInsets.only(bottom: 12),
              decoration: BoxDecoration(
                color: const Color(0xFF7C3AED).withValues(alpha: 0.18),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: const Color(0xFF7C3AED).withValues(alpha: 0.45)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Pending Invitation',
                    style: TextStyle(color: Color(0xFFFFD54F), fontSize: 12, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 6),
                  ..._outgoing.map((inv) => Row(
                        children: [
                          CircleAvatar(
                            radius: 16,
                            backgroundImage: (inv.invitee?.avatarUrl.isNotEmpty ?? false)
                                ? NetworkImage(inv.invitee!.avatarUrl)
                                : null,
                            child: (inv.invitee?.avatarUrl.isEmpty ?? true)
                                ? const Icon(Icons.person, size: 16)
                                : null,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              '${inv.invitee?.name ?? 'Host'} (Waiting... ${inv.secondsLeft}s)',
                              style: const TextStyle(color: Colors.white, fontSize: 13),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          TextButton(
                            onPressed: () => _cancelInvite(inv),
                            child: const Text('Cancel', style: TextStyle(color: Colors.redAccent)),
                          ),
                        ],
                      )),
                ],
              ),
            ),
          ],

          // Search Box
          TextField(
            controller: _searchCtrl,
            style: const TextStyle(color: Colors.white, fontSize: 14),
            onSubmitted: (_) => _loadData(),
            decoration: InputDecoration(
              hintText: 'Search online hosts by name or ID...',
              hintStyle: const TextStyle(color: Colors.white38),
              prefixIcon: const Icon(Icons.search, color: Colors.white54),
              filled: true,
              fillColor: Colors.white.withValues(alpha: 0.07),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: BorderSide.none,
              ),
            ),
          ),
          const SizedBox(height: 12),

          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator(color: Color(0xFFFF168B)))
                : _hosts.isEmpty
                    ? const Center(
                        child: Text(
                          'No eligible online hosts available right now.',
                          style: TextStyle(color: Colors.white54),
                        ),
                      )
                    : ListView.separated(
                        itemCount: _hosts.length,
                        separatorBuilder: (_, __) => const Divider(color: Colors.white10, height: 1),
                        itemBuilder: (_, i) {
                          final h = _hosts[i];
                          final isSending = _sendingToId == h.id;
                          return ListTile(
                            contentPadding: const EdgeInsets.symmetric(vertical: 4),
                            leading: CircleAvatar(
                              radius: 22,
                              backgroundImage: h.avatarUrl.isNotEmpty ? NetworkImage(h.avatarUrl) : null,
                              child: h.avatarUrl.isEmpty ? const Icon(Icons.person) : null,
                            ),
                            title: Text(h.name, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600)),
                            subtitle: Text(
                              'ID: ${h.accountId ?? h.id} • ${h.country ?? 'Online'}',
                              style: const TextStyle(color: Colors.white54, fontSize: 12),
                            ),
                            trailing: ElevatedButton(
                              onPressed: isSending ? null : () => _invite(h),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: const Color(0xFFFF168B),
                                foregroundColor: Colors.white,
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
                                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                              ),
                              child: isSending
                                  ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                                  : const Text('Invite', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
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
