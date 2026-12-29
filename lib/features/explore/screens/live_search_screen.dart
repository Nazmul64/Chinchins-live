import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import '../../../core/constants/api_constants.dart';
import '../../../core/models/model_profile.dart';
import '../../../core/services/hive_cache_service.dart';
import '../../../core/services/platform_engagement_api_service.dart';
import '../../../core/widgets/cached_image_loader.dart';
import '../../auth/services/auth_api_service.dart';
import '../../call/screens/live_room_screen.dart';
import '../../call/services/call_api_service.dart';
import '../../call/services/live_streaming_api_service.dart';
import '../../profile/screens/host_profile_screen.dart';

class LiveSearchScreen extends StatefulWidget {
  const LiveSearchScreen({super.key});

  @override
  State<LiveSearchScreen> createState() => _LiveSearchScreenState();
}

class _LiveSearchScreenState extends State<LiveSearchScreen> {
  final TextEditingController _searchController = TextEditingController();
  final FocusNode _searchFocusNode = FocusNode();
  Timer? _debounce;

  List<Map<String, dynamic>> _liveItems = [];
  List<Map<String, dynamic>> _searchResults = [];
  final Set<String> _followedHostIds = {};
  final Set<String> _followBusyIds = {};

  bool _isSearching = false;
  bool _isLoading = false;
  bool _showAll = false;
  String _query = '';

  @override
  void initState() {
    super.initState();
    // Instant hydration from Hive cache (0ms delay)
    final cached = HiveCacheService.getCachedLiveStreams();
    if (cached.isNotEmpty) {
      _liveItems = cached;
    }
    _loadLiveHosts();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _searchController.dispose();
    _searchFocusNode.dispose();
    super.dispose();
  }

  Future<void> _loadLiveHosts({String? search}) async {
    if (mounted) {
      setState(() => _isLoading = _liveItems.isEmpty);
    }
    try {
      final results = await Future.wait([
        LiveStreamingApiService.getActiveLiveStreams(
          page: 1,
          perPage: 40,
          search: search,
        ),
        PlatformEngagementApiService.getFakeLiveStreams(),
      ]);

      final realStreams = results[0];
      final fakeStreams = results[1];

      final normalizedFake = fakeStreams.map((f) => <String, dynamic>{
            'id': f['id'],
            'live_stream_id': f['id'],
            'room_id': f['room_name'] ?? 'fake_live_${f['id']}',
            'channel_name': f['room_name'] ?? 'fake_live_${f['id']}',
            'title': f['title'] ?? 'Live Stream',
            'cover_image_url':
                f['thumbnail_url'] ?? (f['host'] is Map ? f['host']['avatar_url'] : ''),
            'stream_url': f['stream_url'],
            'viewer_count': f['viewer_count'] ?? 0,
            'is_live': true,
            'is_fake': true,
            'host': f['host'],
            'user': f['host'],
          });

      final merged = <Map<String, dynamic>>[
        ...realStreams.map((e) => {...e, 'is_live': true}),
        ...normalizedFake,
      ];

      if (mounted) {
        setState(() {
          if (search == null || search.trim().isEmpty) {
            _liveItems = merged;
            HiveCacheService.saveLiveStreams(merged);
          } else {
            final q = search.trim().toLowerCase();
            final filteredFake = normalizedFake.where((item) {
              final host = item['host'] is Map ? item['host'] as Map : const {};
              final name = (host['display_name'] ?? host['name'] ?? '').toString().toLowerCase();
              final accountId = (host['account_id'] ?? host['id'] ?? '').toString().toLowerCase();
              final title = (item['title'] ?? '').toString().toLowerCase();
              return name.contains(q) || accountId.contains(q) || title.contains(q);
            });
            _searchResults = [
              ...realStreams.map((e) => {...e, 'is_live': true}),
              ...filteredFake,
            ];
          }
          _isLoading = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  Future<void> _performSearch(String rawQuery) async {
    final q = rawQuery.trim();
    setState(() {
      _query = q;
      _isSearching = q.isNotEmpty;
    });

    if (q.isEmpty) {
      setState(() {
        _searchResults = [];
        _isLoading = false;
      });
      return;
    }

    setState(() => _isLoading = true);

    try {
      final token = await AuthApiService.getToken();
      final headers = <String, String>{
        'Accept': 'application/json',
        if (token != null && token.isNotEmpty) 'Authorization': 'Bearer $token',
      };

      // Query active live streams + global user search API in parallel
      final liveFuture = LiveStreamingApiService.getActiveLiveStreams(
        page: 1,
        perPage: 30,
        search: q,
      );
      final userFuture = http
          .get(Uri.parse(ApiConstants.searchUsers(q)), headers: headers)
          .timeout(const Duration(seconds: 8));

      final results = await Future.wait([liveFuture, userFuture]);
      final liveMatches = (results[0] as List<Map<String, dynamic>>)
          .map((e) => {...e, 'is_live': true})
          .toList();

      // Also match against currently loaded live items locally (covers tags/fake lives)
      final qLower = q.toLowerCase();
      final seenHostIds = <String>{};
      final combined = <Map<String, dynamic>>[];

      for (final item in liveMatches) {
        final hid = _extractHostId(item);
        if (hid.isNotEmpty) seenHostIds.add(hid);
        combined.add(item);
      }

      for (final item in _liveItems) {
        final hid = _extractHostId(item);
        if (hid.isNotEmpty && seenHostIds.contains(hid)) continue;
        final name = _extractHostName(item).toLowerCase();
        final title = (item['title'] ?? '').toString().toLowerCase();
        final hostMap = item['host'] is Map ? item['host'] as Map : const {};
        final accountId = (hostMap['account_id'] ?? hostMap['id'] ?? '').toString().toLowerCase();
        if (name.contains(qLower) || accountId.contains(qLower) || title.contains(qLower)) {
          if (hid.isNotEmpty) seenHostIds.add(hid);
          combined.add(item);
        }
      }

      // Append matching database users from /api/search?q=...
      final userResp = results[1] as http.Response;
      if (userResp.statusCode == 200) {
        final decoded = jsonDecode(userResp.body);
        final dynamic usersRaw = (decoded is Map)
            ? (decoded['users'] ?? (decoded['data'] is Map ? decoded['data']['users'] : null))
            : null;
        if (usersRaw is List) {
          for (final u in usersRaw) {
            if (u is! Map) continue;
            final map = Map<String, dynamic>.from(u);
            final hid = (map['id'] ?? map['account_id'] ?? '').toString();
            if (hid.isEmpty || seenHostIds.contains(hid)) continue;
            final name = (map['display_name'] ?? map['name'] ?? '').toString().toLowerCase();
            if (name == 'admin' || name.contains('administrator')) continue;
            seenHostIds.add(hid);
            final isLive = map['is_live'] == true || map['is_live'] == 1;
            combined.add({
              'id': map['active_live_stream_id'] ?? map['id'],
              'host_id': map['id'],
              'is_live': isLive,
              'viewer_count': map['viewer_count'] ?? map['followers_count'] ?? 0,
              'cover_image_url': map['avatar_url'] ?? map['avatar'] ?? '',
              'host': map,
              'user': map,
            });
          }
        }
      }

      if (mounted && _query == q) {
        setState(() {
          _searchResults = combined;
          _isLoading = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  void _onSearchChanged(String val) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 320), () {
      _performSearch(val);
    });
  }

  String _extractHostId(Map<String, dynamic> item) {
    final host = item['host'] is Map
        ? item['host'] as Map
        : (item['user'] is Map ? item['user'] as Map : const {});
    return (host['id'] ?? item['host_id'] ?? item['user_id'] ?? item['id'] ?? '').toString();
  }

  String _extractHostName(Map<String, dynamic> item) {
    final host = item['host'] is Map
        ? item['host'] as Map
        : (item['user'] is Map ? item['user'] as Map : const {});
    final raw = host['display_name'] ?? host['nickname'] ?? host['name'] ?? item['title'] ?? 'Host';
    return raw.toString().trim().isEmpty ? 'Host' : raw.toString().trim();
  }

  ModelProfile _toModelProfile(Map<String, dynamic> item, int index) {
    final hostMap = item['host'] is Map
        ? Map<String, dynamic>.from(item['host'] as Map)
        : (item['user'] is Map ? Map<String, dynamic>.from(item['user'] as Map) : <String, dynamic>{});
    return ModelProfile.fromJson({
      'id': (hostMap['id'] ?? item['host_id'] ?? item['id'] ?? index).toString(),
      'account_id': (hostMap['account_id'] ?? hostMap['id'] ?? '').toString(),
      'name': hostMap['display_name'] ?? hostMap['nickname'] ?? hostMap['name'] ?? item['title'] ?? 'Live Host',
      'avatar_url': hostMap['avatar_url'] ?? hostMap['avatar'] ?? item['cover_image_url'] ?? item['cover_image'] ?? '',
      'gender': hostMap['gender'] ?? 'female',
      'location': hostMap['country'] ?? 'Global',
      'level': hostMap['level'] ?? 1,
      'is_live': item['is_live'] == true,
      ...hostMap,
    });
  }

  Future<void> _toggleFollowHost(String hostId, String hostName) async {
    if (hostId.isEmpty || _followBusyIds.contains(hostId)) return;
    final wasFollowing = _followedHostIds.contains(hostId);

    setState(() {
      _followBusyIds.add(hostId);
      if (wasFollowing) {
        _followedHostIds.remove(hostId);
      } else {
        _followedHostIds.add(hostId);
      }
    });

    try {
      final res = wasFollowing
          ? await CallApiService.unfollowUser(hostId)
          : await CallApiService.followUser(hostId, source: 'search');
      if (res['success'] != true && res['status'] != true && mounted) {
        // Revert if API rejected
        setState(() {
          if (wasFollowing) {
            _followedHostIds.add(hostId);
          } else {
            _followedHostIds.remove(hostId);
          }
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          if (wasFollowing) {
            _followedHostIds.add(hostId);
          } else {
            _followedHostIds.remove(hostId);
          }
        });
      }
    } finally {
      if (mounted) {
        setState(() => _followBusyIds.remove(hostId));
      }
    }
  }

  void _openItem(Map<String, dynamic> item, int index) {
    final hostModel = _toModelProfile(item, index);
    final isLive = item['is_live'] == true || item['channel_name'] != null;
    if (isLive) {
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => LiveRoomScreen(
            host: hostModel,
            liveId: item['id'] ?? item['live_stream_id'],
            channelName: item['channel_name']?.toString() ?? 'live_${hostModel.id}',
            title: item['title']?.toString(),
            isHost: false,
            initialSessionData: item,
          ),
        ),
      );
    } else {
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => HostProfileScreen(model: hostModel),
        ),
      );
    }
  }

  String _formatViewerCount(dynamic raw) {
    final n = raw is int ? raw : (int.tryParse('${raw ?? 0}') ?? 0);
    if (n >= 1000000) return '${(n / 1000000).toStringAsFixed(1)}M';
    if (n >= 1000) return '${(n / 1000).toStringAsFixed(1)}K';
    return '$n';
  }

  @override
  Widget build(BuildContext context) {
    final sourceList = _isSearching ? _searchResults : _liveItems;
    final displayList =
        (!_isSearching && !_showAll && sourceList.length > 9) ? sourceList.take(9).toList() : sourceList;

    return Scaffold(
      backgroundColor: const Color(0xFF0E0424),
      body: Stack(
        children: [
          // Deep purple cosmic gradient background
          Positioned.fill(
            child: Container(
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  colors: [
                    Color(0xFF140730),
                    Color(0xFF0D0422),
                    Color(0xFF090218),
                  ],
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                ),
              ),
            ),
          ),

          // Decorative glowing purple/magenta silk wave accent + crown (top banner area)
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            height: 230,
            child: CustomPaint(
              painter: _SearchHeaderWavePainter(),
            ),
          ),

          // Main Content
          SafeArea(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const SizedBox(height: 8),
                // Top Search Bar + Cancel Pill
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  child: Row(
                    children: [
                      // Search Pill Input
                      Expanded(
                        child: Container(
                          height: 44,
                          decoration: BoxDecoration(
                            color: const Color(0xFF28184D).withValues(alpha: 0.85),
                            borderRadius: BorderRadius.circular(24),
                            border: Border.all(
                              color: const Color(0xFF6D44B8).withValues(alpha: 0.55),
                              width: 1.1,
                            ),
                            boxShadow: [
                              BoxShadow(
                                color: const Color(0xFF7C3AED).withValues(alpha: 0.18),
                                blurRadius: 12,
                                offset: const Offset(0, 3),
                              ),
                            ],
                          ),
                          child: Row(
                            children: [
                              const SizedBox(width: 14),
                              const Icon(
                                Icons.search_rounded,
                                color: Colors.white,
                                size: 22,
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: TextField(
                                  controller: _searchController,
                                  focusNode: _searchFocusNode,
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 14.5,
                                    fontWeight: FontWeight.w500,
                                  ),
                                  textInputAction: TextInputAction.search,
                                  onChanged: _onSearchChanged,
                                  onSubmitted: _performSearch,
                                  decoration: InputDecoration(
                                    hintText: 'Search name, ID or tag...',
                                    hintStyle: TextStyle(
                                      color: Colors.white.withValues(alpha: 0.62),
                                      fontSize: 14,
                                      fontWeight: FontWeight.w400,
                                    ),
                                    border: InputBorder.none,
                                    isDense: true,
                                    contentPadding: const EdgeInsets.symmetric(vertical: 10),
                                  ),
                                ),
                              ),
                              if (_searchController.text.isNotEmpty)
                                GestureDetector(
                                  onTap: () {
                                    _searchController.clear();
                                    _performSearch('');
                                  },
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(horizontal: 10),
                                    child: Icon(
                                      Icons.close_rounded,
                                      color: Colors.white.withValues(alpha: 0.7),
                                      size: 18,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      // "x cancel" Pill Button matching screenshot
                      GestureDetector(
                        onTap: () => Navigator.of(context).pop(),
                        child: Container(
                          height: 44,
                          padding: const EdgeInsets.symmetric(horizontal: 14),
                          decoration: BoxDecoration(
                            color: const Color(0xFF281752).withValues(alpha: 0.9),
                            borderRadius: BorderRadius.circular(24),
                            border: Border.all(
                              color: const Color(0xFF6D44B8).withValues(alpha: 0.55),
                              width: 1.1,
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Container(
                                width: 20,
                                height: 20,
                                decoration: BoxDecoration(
                                  color: const Color(0xFF5B3AA6).withValues(alpha: 0.8),
                                  shape: BoxShape.circle,
                                ),
                                child: const Icon(
                                  Icons.close_rounded,
                                  color: Colors.white,
                                  size: 13,
                                ),
                              ),
                              const SizedBox(width: 6),
                              const Text(
                                'cancel',
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 14.5,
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

                // Floating Golden Crown & Sparkle accent row (right side, matching screenshot)
                SizedBox(
                  height: 62,
                  child: Stack(
                    clipBehavior: Clip.none,
                    children: [
                      Positioned(
                        right: 26,
                        top: 6,
                        child: _buildGlowingCrown(),
                      ),
                      Positioned(
                        right: 96,
                        top: 28,
                        child: Icon(
                          Icons.auto_awesome,
                          color: const Color(0xFFFFD6A5).withValues(alpha: 0.9),
                          size: 18,
                        ),
                      ),
                    ],
                  ),
                ),

                // Section Header: "| You may also like" + "See All >"
                Padding(
                  padding: const EdgeInsets.fromLTRB(14, 0, 14, 12),
                  child: Row(
                    children: [
                      Container(
                        width: 4,
                        height: 20,
                        decoration: BoxDecoration(
                          gradient: const LinearGradient(
                            colors: [Color(0xFFFF2A85), Color(0xFFA855F7)],
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                          ),
                          borderRadius: BorderRadius.circular(4),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        _isSearching ? 'Search Results' : 'You may also like',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 18,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0.2,
                        ),
                      ),
                      const Spacer(),
                      if (!_isSearching)
                        GestureDetector(
                          onTap: () {
                            setState(() => _showAll = !_showAll);
                            _loadLiveHosts();
                          },
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                _showAll ? 'Show Less' : 'See All',
                                style: TextStyle(
                                  color: Colors.white.withValues(alpha: 0.88),
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              const SizedBox(width: 2),
                              Icon(
                                Icons.chevron_right_rounded,
                                color: Colors.white.withValues(alpha: 0.88),
                                size: 18,
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),

                // 3-Column Live Hosts Grid
                Expanded(
                  child: _isLoading
                      ? const Center(
                          child: CircularProgressIndicator(
                            color: Color(0xFFFF2A85),
                            strokeWidth: 2.5,
                          ),
                        )
                      : displayList.isEmpty
                          ? _buildEmptyState()
                          : RefreshIndicator(
                              color: const Color(0xFFFF2A85),
                              backgroundColor: const Color(0xFF1D0D3E),
                              onRefresh: () => _isSearching
                                  ? _performSearch(_query)
                                  : _loadLiveHosts(),
                              child: GridView.builder(
                                padding: const EdgeInsets.fromLTRB(12, 0, 12, 24),
                                physics: const AlwaysScrollableScrollPhysics(
                                  parent: BouncingScrollPhysics(),
                                ),
                                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                                  crossAxisCount: 3,
                                  childAspectRatio: 0.68,
                                  crossAxisSpacing: 8,
                                  mainAxisSpacing: 10,
                                ),
                                itemCount: displayList.length,
                                itemBuilder: (context, index) {
                                  return _buildLiveCard(displayList[index], index);
                                },
                              ),
                            ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildLiveCard(Map<String, dynamic> item, int index) {
    final hostId = _extractHostId(item);
    final hostName = _extractHostName(item);
    final hostMap = item['host'] is Map
        ? item['host'] as Map
        : (item['user'] is Map ? item['user'] as Map : const {});
    final coverUrl = (item['cover_image'] ??
            item['cover_image_url'] ??
            hostMap['avatar_url'] ??
            hostMap['avatar'] ??
            '')
        .toString();
    final isLive = item['is_live'] == true || item['channel_name'] != null;
    final viewerCount = _formatViewerCount(item['viewer_count'] ?? item['viewers'] ?? 0);
    final isFollowed = _followedHostIds.contains(hostId);
    final isVip = hostMap['is_verified'] == true ||
        (int.tryParse('${hostMap['level'] ?? 0}') ?? 0) >= 5;

    return GestureDetector(
      onTap: () => _openItem(item, index),
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(14),
          color: const Color(0xFF1C0F38),
          border: Border.all(
            color: Colors.white.withValues(alpha: 0.14),
            width: 0.8,
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.38),
              blurRadius: 8,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(13.5),
          child: Stack(
            fit: StackFit.expand,
            children: [
              // Host Cover / Avatar Photo
              CachedImageLoader(
                imageUrl: coverUrl,
                fit: BoxFit.cover,
              ),

              // Bottom Gradient Scrim
              Positioned.fill(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: [
                        Colors.black.withValues(alpha: 0.12),
                        Colors.transparent,
                        const Color(0xFF160830).withValues(alpha: 0.92),
                      ],
                      stops: const [0.0, 0.52, 1.0],
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                    ),
                  ),
                ),
              ),

              // Top-Left Red "● LIVE" Pill Badge
              if (isLive)
                Positioned(
                  top: 6,
                  left: 6,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2.5),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF41F3A),
                      borderRadius: BorderRadius.circular(10),
                      boxShadow: [
                        BoxShadow(
                          color: const Color(0xFFF41F3A).withValues(alpha: 0.45),
                          blurRadius: 6,
                        ),
                      ],
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 5,
                          height: 5,
                          decoration: const BoxDecoration(
                            color: Colors.white,
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 3.5),
                        const Text(
                          'LIVE',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 9,
                            fontWeight: FontWeight.w900,
                            letterSpacing: 0.4,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),

              // Bottom Host Name, Viewer Count, and Circular "+" Follow Button
              Positioned(
                left: 7,
                right: 6,
                bottom: 7,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Expanded(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (isVip) ...[
                                const Text('👑', style: TextStyle(fontSize: 10.5)),
                                const SizedBox(width: 3),
                              ],
                              Flexible(
                                child: Text(
                                  hostName,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w800,
                                    shadows: [
                                      Shadow(color: Colors.black54, blurRadius: 4),
                                    ],
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 3),
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Container(
                                width: 14,
                                height: 14,
                                decoration: const BoxDecoration(
                                  color: Color(0xFFFF2A85),
                                  shape: BoxShape.circle,
                                ),
                                child: const Icon(
                                  Icons.person_rounded,
                                  color: Colors.white,
                                  size: 10,
                                ),
                              ),
                              const SizedBox(width: 4),
                              Text(
                                viewerCount,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 4),
                    // Circular Glowing "+" Follow Button
                    GestureDetector(
                      onTap: () => _toggleFollowHost(hostId, hostName),
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 220),
                        width: 26,
                        height: 26,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          gradient: isFollowed
                              ? const LinearGradient(
                                  colors: [Color(0xFFFF2A85), Color(0xFF9333EA)],
                                )
                              : const LinearGradient(
                                  colors: [Color(0xFF3E2478), Color(0xFF24144D)],
                                ),
                          border: Border.all(
                            color: Colors.white.withValues(alpha: 0.88),
                            width: 1.4,
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: (isFollowed
                                      ? const Color(0xFFFF2A85)
                                      : const Color(0xFFA855F7))
                                  .withValues(alpha: 0.45),
                              blurRadius: 6,
                            ),
                          ],
                        ),
                        child: Icon(
                          isFollowed ? Icons.check_rounded : Icons.add_rounded,
                          color: Colors.white,
                          size: 16,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildGlowingCrown() {
    return Transform.rotate(
      angle: 0.12,
      child: SizedBox(
        width: 62,
        height: 46,
        child: CustomPaint(
          painter: _GoldenCrownPainter(),
        ),
      ),
    );
  }

  Widget _buildEmptyState() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              _isSearching ? Icons.search_off_rounded : Icons.live_tv_rounded,
              color: const Color(0xFFA855F7).withValues(alpha: 0.7),
              size: 54,
            ),
            const SizedBox(height: 12),
            Text(
              _isSearching
                  ? 'No live hosts or users found for "$_query"'
                  : 'No hosts are live right now',
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 15,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              _isSearching
                  ? 'Try searching another name, ID, or tag.'
                  : 'Pull down to refresh active broadcasts.',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: Colors.white.withValues(alpha: 0.6),
                fontSize: 12.5,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SearchHeaderWavePainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    // Glowing magenta/purple flowing ribbon wave matching Screenshot 1
    final glowPaint = Paint()
      ..shader = RadialGradient(
        center: const Alignment(0.75, -0.1),
        radius: 0.9,
        colors: [
          const Color(0xFFE040FB).withValues(alpha: 0.55),
          const Color(0xFF7C3AED).withValues(alpha: 0.22),
          Colors.transparent,
        ],
      ).createShader(Rect.fromLTWH(0, 0, size.width, size.height));
    canvas.drawRect(Rect.fromLTWH(0, 0, size.width, size.height), glowPaint);

    // Secondary soft wave ribbon
    final wavePath1 = Path()
      ..moveTo(0, size.height * 0.42)
      ..cubicTo(
        size.width * 0.28,
        size.height * 0.22,
        size.width * 0.58,
        size.height * 0.68,
        size.width,
        size.height * 0.28,
      )
      ..lineTo(size.width, size.height * 0.72)
      ..cubicTo(
        size.width * 0.65,
        size.height * 0.95,
        size.width * 0.30,
        size.height * 0.48,
        0,
        size.height * 0.66,
      )
      ..close();

    final wavePaint1 = Paint()
      ..shader = LinearGradient(
        colors: [
          const Color(0xFF9333EA).withValues(alpha: 0.38),
          const Color(0xFFEC4899).withValues(alpha: 0.42),
          const Color(0xFF7C3AED).withValues(alpha: 0.25),
        ],
        begin: Alignment.centerLeft,
        end: Alignment.centerRight,
      ).createShader(Rect.fromLTWH(0, 0, size.width, size.height))
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 12);

    canvas.drawPath(wavePath1, wavePaint1);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _GoldenCrownPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    // Soft golden outer glow
    final glowPaint = Paint()
      ..color = const Color(0xFFFFB74D).withValues(alpha: 0.38)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 10);

    final crownPath = Path()
      ..moveTo(w * 0.14, h * 0.82)
      ..lineTo(w * 0.08, h * 0.30)
      ..lineTo(w * 0.33, h * 0.56)
      ..lineTo(w * 0.50, h * 0.18)
      ..lineTo(w * 0.67, h * 0.56)
      ..lineTo(w * 0.92, h * 0.30)
      ..lineTo(w * 0.86, h * 0.82)
      ..close();

    canvas.drawPath(crownPath, glowPaint);

    final bodyPaint = Paint()
      ..shader = const LinearGradient(
        colors: [
          Color(0xFFFFF3C4),
          Color(0xFFFFB74D),
          Color(0xFFF48FB1),
        ],
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
      ).createShader(Rect.fromLTWH(0, 0, w, h));

    canvas.drawPath(crownPath, bodyPaint);

    // Base band
    final baseRect = RRect.fromRectAndRadius(
      Rect.fromLTWH(w * 0.13, h * 0.78, w * 0.74, h * 0.14),
      const Radius.circular(6),
    );
    canvas.drawRRect(
      baseRect,
      Paint()
        ..shader = const LinearGradient(
          colors: [Color(0xFFFFE082), Color(0xFFF06292)],
        ).createShader(baseRect.outerRect),
    );

    // Crown tips (pearls)
    final pearlPaint = Paint()..color = const Color(0xFFFFF8E1);
    canvas.drawCircle(Offset(w * 0.08, h * 0.26), 3.4, pearlPaint);
    canvas.drawCircle(Offset(w * 0.50, h * 0.14), 4.0, pearlPaint);
    canvas.drawCircle(Offset(w * 0.92, h * 0.26), 3.4, pearlPaint);

    // Subtle specular highlight
    final highlight = Paint()
      ..color = Colors.white.withValues(alpha: 0.45)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2;
    canvas.drawPath(crownPath, highlight);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
